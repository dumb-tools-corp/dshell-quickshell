#include "commands.hpp"
#include "common.hpp"

#include <array>
#include <cstdint>
#include <cstdio>
#include <iostream>
#include <string>
#include <string_view>
#include <vector>

namespace dshell {
namespace {

struct QrVersionSpec {
    int ver;
    int total_cw;
    int data_cw;
    int ec_cw;
    int blocks;
    std::vector<int> align;
};

const std::vector<QrVersionSpec>& qr_versions() {
    static const std::vector<QrVersionSpec> kVersions = {
        {1, 26,  19,  7,  1, {}},
        {2, 44,  34,  10, 1, {6, 18}},
        {3, 70,  55,  15, 1, {6, 22}},
        {4, 100, 80,  20, 1, {6, 26}},
        {5, 134, 108, 26, 1, {6, 30}},
        {6, 172, 136, 18, 2, {6, 34}},
        {7, 196, 156, 20, 2, {6, 22, 38}},
        {8, 242, 194, 24, 2, {6, 24, 42}},
        {9, 292, 232, 30, 2, {6, 26, 46}},
    };
    return kVersions;
}

uint32_t version_info_bits(int ver) {
    uint32_t rem = static_cast<uint32_t>(ver) << 12;
    for (int bit = 17; bit >= 12; --bit) {
        if (rem & (1u << bit)) rem ^= 0x1F25u << (bit - 12);
    }
    return (static_cast<uint32_t>(ver) << 12) | rem;
}

struct GfTables {
    std::array<uint8_t, 512> exp{};
    std::array<uint8_t, 256> log{};
    GfTables() {
        int x = 1;
        for (int i = 0; i < 255; ++i) {
            exp[static_cast<size_t>(i)] = static_cast<uint8_t>(x);
            log[static_cast<size_t>(x)] = static_cast<uint8_t>(i);
            x <<= 1;
            if (x & 0x100) x ^= 0x11D;
        }
        for (int i = 255; i < 512; ++i) {
            exp[static_cast<size_t>(i)] = exp[static_cast<size_t>(i - 255)];
        }
    }
};

const GfTables& gf_tables() {
    static const GfTables kGf;
    return kGf;
}

uint8_t gf_mul(uint8_t a, uint8_t b) {
    if (a == 0 || b == 0) return 0;
    const auto& gf = gf_tables();
    return gf.exp[static_cast<size_t>(gf.log[a]) + static_cast<size_t>(gf.log[b])];
}

std::vector<uint8_t> rs_generator(int degree) {
    const auto& gf = gf_tables();
    std::vector<uint8_t> g = {1};
    for (int i = 0; i < degree; ++i) {
        std::vector<uint8_t> ng(g.size() + 1, 0);
        uint8_t root = gf.exp[static_cast<size_t>(i)];
        for (size_t j = 0; j < g.size(); ++j) {
            ng[j] ^= g[j];
            ng[j + 1] ^= gf_mul(g[j], root);
        }
        g = std::move(ng);
    }
    return g;
}

std::vector<uint8_t> rs_remainder(const std::vector<uint8_t>& data, int ec_len) {
    auto gen = rs_generator(ec_len);
    std::vector<uint8_t> res(static_cast<size_t>(ec_len), 0);
    for (uint8_t b : data) {
        uint8_t factor = b ^ res[0];
        for (int j = 0; j + 1 < ec_len; ++j) {
            res[static_cast<size_t>(j)] = res[static_cast<size_t>(j + 1)];
        }
        res[static_cast<size_t>(ec_len - 1)] = 0;
        for (int j = 0; j < ec_len; ++j) {
            res[static_cast<size_t>(j)] ^= gf_mul(gen[static_cast<size_t>(j + 1)], factor);
        }
    }
    return res;
}

bool encode_qr_matrix(const std::string& payload, std::vector<std::vector<uint8_t>>& out_mat, std::string& out_err) {
    const auto& versions = qr_versions();
    const QrVersionSpec* spec = nullptr;
    for (const auto& s : versions) {
        if (static_cast<int>(payload.size()) + 2 <= s.data_cw) {
            spec = &s;
            break;
        }
    }
    if (!spec) {
        out_err = "Wi-Fi QR payload too long (" + std::to_string(payload.size()) +
                  " bytes; max " + std::to_string(versions.back().data_cw - 2) + " bytes)";
        return false;
    }

    int ver = spec->ver;
    int data_cw = spec->data_cw;
    int ec_cw = spec->ec_cw;
    int blocks = spec->blocks;
    int size = 17 + 4 * ver;

    std::vector<uint8_t> bits;
    bits.reserve(static_cast<size_t>(data_cw * 8));
    auto push_bits = [&](uint32_t val, int n) {
        for (int sh = n - 1; sh >= 0; --sh) {
            bits.push_back(static_cast<uint8_t>((val >> sh) & 1u));
        }
    };

    push_bits(0b0100u, 4);
    push_bits(static_cast<uint32_t>(payload.size()), 8);
    for (unsigned char ch : payload) push_bits(static_cast<uint32_t>(ch), 8);
    int max_bits = data_cw * 8;
    push_bits(0, std::min(4, max_bits - static_cast<int>(bits.size())));
    while (bits.size() % 8 != 0) bits.push_back(0);

    std::vector<uint8_t> codewords;
    codewords.reserve(static_cast<size_t>(data_cw));
    for (size_t i = 0; i < bits.size(); i += 8) {
        uint8_t v = 0;
        for (size_t j = 0; j < 8; ++j) v = static_cast<uint8_t>((v << 1) | bits[i + j]);
        codewords.push_back(v);
    }
    static constexpr uint8_t pad_seq[2] = {0xEC, 0x11};
    int pi = 0;
    while (static_cast<int>(codewords.size()) < data_cw) {
        codewords.push_back(pad_seq[pi & 1]);
        ++pi;
    }

    int blk_len = data_cw / blocks;
    std::vector<std::vector<uint8_t>> d_blocks(static_cast<size_t>(blocks));
    std::vector<std::vector<uint8_t>> e_blocks(static_cast<size_t>(blocks));
    for (int b = 0; b < blocks; ++b) {
        auto start_it = codewords.begin() + b * blk_len;
        d_blocks[static_cast<size_t>(b)].assign(start_it, start_it + blk_len);
        e_blocks[static_cast<size_t>(b)] = rs_remainder(d_blocks[static_cast<size_t>(b)], ec_cw);
    }

    std::vector<uint8_t> final_cw;
    final_cw.reserve(static_cast<size_t>(data_cw + blocks * ec_cw));
    for (int i = 0; i < blk_len; ++i) {
        for (int b = 0; b < blocks; ++b) final_cw.push_back(d_blocks[static_cast<size_t>(b)][static_cast<size_t>(i)]);
    }
    for (int i = 0; i < ec_cw; ++i) {
        for (int b = 0; b < blocks; ++b) final_cw.push_back(e_blocks[static_cast<size_t>(b)][static_cast<size_t>(i)]);
    }

    out_mat.assign(static_cast<size_t>(size), std::vector<uint8_t>(static_cast<size_t>(size), 0));
    std::vector<std::vector<uint8_t>> func(static_cast<size_t>(size), std::vector<uint8_t>(static_cast<size_t>(size), 0));

    auto set_func = [&](int r, int c, bool val) {
        if (r >= 0 && r < size && c >= 0 && c < size) {
            out_mat[static_cast<size_t>(r)][static_cast<size_t>(c)] = val ? 1 : 0;
            func[static_cast<size_t>(r)][static_cast<size_t>(c)] = 1;
        }
    };

    auto draw_finder = [&](int r0, int c0) {
        for (int dr = -1; dr <= 7; ++dr) {
            for (int dc = -1; dc <= 7; ++dc) {
                int r = r0 + dr;
                int c = c0 + dc;
                if (r < 0 || r >= size || c < 0 || c >= size) continue;
                bool dark = (dr >= 0 && dr <= 6 && dc >= 0 && dc <= 6) &&
                            (dr == 0 || dr == 6 || dc == 0 || dc == 6 ||
                             (dr >= 2 && dr <= 4 && dc >= 2 && dc <= 4));
                set_func(r, c, dark);
            }
        }
    };

    draw_finder(0, 0);
    draw_finder(0, size - 7);
    draw_finder(size - 7, 0);

    for (int i = 8; i < size - 8; ++i) {
        set_func(6, i, (i % 2) == 0);
        set_func(i, 6, (i % 2) == 0);
    }

    for (int ar : spec->align) {
        for (int ac : spec->align) {
            if (func[static_cast<size_t>(ar)][static_cast<size_t>(ac)]) continue;
            for (int dr = -2; dr <= 2; ++dr) {
                for (int dc = -2; dc <= 2; ++dc) {
                    set_func(ar + dr, ac + dc, std::max(std::abs(dr), std::abs(dc)) != 1);
                }
            }
        }
    }

    for (int i = 0; i < 9; ++i) {
        if (i != 6) {
            set_func(8, i, false);
            set_func(i, 8, false);
        }
    }
    for (int i = 0; i < 8; ++i) {
        set_func(8, size - 1 - i, false);
        set_func(size - 1 - i, 8, false);
    }
    set_func(size - 8, 8, true);

    if (ver >= 7) {
        uint32_t vbits = version_info_bits(ver);
        for (int i = 0; i < 18; ++i) {
            bool bit = ((vbits >> i) & 1u) != 0;
            int r = i / 3;
            int c_off = size - 11 + (i % 3);
            set_func(r, c_off, bit);
            set_func(c_off, r, bit);
        }
    }

    std::vector<uint8_t> data_bits;
    data_bits.reserve(final_cw.size() * 8);
    for (uint8_t cw : final_cw) {
        for (int sh = 7; sh >= 0; --sh) data_bits.push_back(static_cast<uint8_t>((cw >> sh) & 1u));
    }

    size_t bi = 0;
    bool up = true;
    int c = size - 1;
    while (c > 0) {
        if (c == 6) --c;
        for (int step = 0; step < size; ++step) {
            int r = up ? (size - 1 - step) : step;
            for (int dc : {0, -1}) {
                int cc = c + dc;
                if (!func[static_cast<size_t>(r)][static_cast<size_t>(cc)]) {
                    uint8_t bit = (bi < data_bits.size()) ? data_bits[bi] : 0;
                    ++bi;
                    if (((r + cc) & 1) == 0) bit ^= 1u;
                    out_mat[static_cast<size_t>(r)][static_cast<size_t>(cc)] = bit;
                }
            }
        }
        up = !up;
        c -= 2;
    }

    constexpr uint32_t fmt = 0x77C4u;
    for (int i = 0; i < 6; ++i) {
        uint8_t b = static_cast<uint8_t>((fmt >> (14 - i)) & 1u);
        out_mat[8][static_cast<size_t>(i)] = b;
        out_mat[static_cast<size_t>(size - 1 - i)][8] = b;
    }
    out_mat[8][7] = static_cast<uint8_t>((fmt >> 8) & 1u);
    out_mat[static_cast<size_t>(size - 7)][8] = static_cast<uint8_t>((fmt >> 8) & 1u);
    out_mat[8][8] = static_cast<uint8_t>((fmt >> 7) & 1u);
    out_mat[8][static_cast<size_t>(size - 8)] = static_cast<uint8_t>((fmt >> 7) & 1u);
    out_mat[7][8] = static_cast<uint8_t>((fmt >> 6) & 1u);
    out_mat[8][static_cast<size_t>(size - 7)] = static_cast<uint8_t>((fmt >> 6) & 1u);
    for (int i = 0; i < 6; ++i) {
        uint8_t b = static_cast<uint8_t>((fmt >> (5 - i)) & 1u);
        out_mat[static_cast<size_t>(5 - i)][8] = b;
        out_mat[8][static_cast<size_t>(size - 6 + i)] = b;
    }

    return true;
}

std::string matrix_to_svg_uri(const std::vector<std::vector<uint8_t>>& mat) {
    int n = static_cast<int>(mat.size());
    constexpr int q = 4;
    int dim = n + 2 * q;
    std::string rects;
    rects.reserve(static_cast<size_t>(n * n * 8));
    for (int r = 0; r < n; ++r) {
        const auto& row = mat[static_cast<size_t>(r)];
        int c = 0;
        while (c < n) {
            if (row[static_cast<size_t>(c)]) {
                int start = c;
                while (c < n && row[static_cast<size_t>(c)]) ++c;
                int run = c - start;
                rects += "M" + std::to_string(start + q) + " " + std::to_string(r + q) +
                         "h" + std::to_string(run) + "v1h-" + std::to_string(run) + "z";
            } else {
                ++c;
            }
        }
    }
    std::string svg =
        "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 " + std::to_string(dim) + " " + std::to_string(dim) +
        "' shape-rendering='crispEdges'><rect width='" + std::to_string(dim) + "' height='" + std::to_string(dim) +
        "' fill='#ffffff'/><path fill='#111111' d='" + rects + "'/></svg>";
    return "data:image/svg+xml;utf8," + url_encode(svg);
}

std::string escape_wifi(std::string_view s) {
    std::string out;
    out.reserve(s.size() + 8);
    for (char ch : s) {
        if (ch == '\\' || ch == ';' || ch == ',' || ch == ':' || ch == '"') out.push_back('\\');
        out.push_back(ch);
    }
    return out;
}

std::vector<std::string> split_nmcli_terse(std::string_view line) {
    std::vector<std::string> parts;
    std::string buf;
    size_t i = 0;
    while (i < line.size()) {
        char ch = line[i];
        if (ch == '\\' && i + 1 < line.size()) {
            buf.push_back(line[i + 1]);
            i += 2;
        } else if (ch == ':') {
            parts.push_back(std::move(buf));
            buf.clear();
            ++i;
        } else {
            buf.push_back(ch);
            ++i;
        }
    }
    parts.push_back(std::move(buf));
    return parts;
}

std::vector<std::string> split_lines(std::string_view text) {
    std::vector<std::string> lines;
    size_t start = 0;
    while (start <= text.size()) {
        size_t pos = text.find('\n', start);
        if (pos == std::string_view::npos) {
            std::string_view sub = text.substr(start);
            if (!sub.empty() && sub.back() == '\r') sub.remove_suffix(1);
            lines.emplace_back(sub);
            break;
        }
        std::string_view sub = text.substr(start, pos - start);
        if (!sub.empty() && sub.back() == '\r') sub.remove_suffix(1);
        lines.emplace_back(sub);
        start = pos + 1;
    }
    return lines;
}

bool query_nmcli(const std::string& conn_name, std::string& out_ssid, std::string& out_sec, std::string& out_psk) {
    std::string target = trim(conn_name);
    if (target.empty()) {
        std::string raw;
        int rc = 0;
        if (run_capture_timeout({"nmcli", "-t", "-f", "NAME,TYPE,ACTIVE", "connection", "show", "--active"}, 3000, raw, rc) && rc == 0) {
            for (const auto& line : split_lines(raw)) {
                auto parts = split_nmcli_terse(line);
                if (parts.size() >= 3 && parts[1] == "802-11-wireless" && parts[2] == "yes") {
                    target = parts[0];
                    break;
                }
            }
        }
    }

    std::string ssid, key_mgmt, psk;
    if (target == "dshell-hotspot-ap0") {
        std::string runtime = get_env_str("XDG_RUNTIME_DIR", "/tmp");
        std::string raw = read_file_trimmed(fs::path(runtime) / "dshell-hotspot-creds");
        auto lines = split_lines(raw);
        if (lines.size() >= 3 && !trim(lines[0]).empty()) {
            out_ssid = trim(lines[0]);
            out_sec = trim(lines[1]).empty() ? "WPA" : trim(lines[1]);
            out_psk = trim(lines[2]);
            return true;
        }
    }
    if (!target.empty()) {
        std::string raw;
        int rc = 0;
        if (run_capture_timeout(
                {"nmcli", "-s", "-g",
                 "802-11-wireless.ssid,802-11-wireless-security.key-mgmt,802-11-wireless-security.psk",
                 "connection", "show", "--", target},
                3000, raw, rc) && rc == 0) {
            auto lines = split_lines(raw);
            ssid = !lines.empty() ? trim(lines[0]) : target;
            key_mgmt = lines.size() > 1 ? to_lower(trim(lines[1])) : "";
            psk = lines.size() > 2 ? trim(lines[2]) : "";
        }
    }

    if (ssid.empty()) {
        std::string raw;
        int rc = 0;
        if (run_capture_timeout({"nmcli", "device", "wifi", "show-password"}, 3000, raw, rc) && rc == 0) {
            for (const auto& line : split_lines(raw)) {
                if (line.rfind("SSID:", 0) == 0) ssid = trim(std::string_view(line).substr(5));
                else if (line.rfind("Security:", 0) == 0) key_mgmt = to_lower(trim(std::string_view(line).substr(9)));
                else if (line.rfind("Password:", 0) == 0) psk = trim(std::string_view(line).substr(9));
            }
        }
    }

    if (ssid.empty()) return false;

    if (psk.empty() || key_mgmt.find("none") != std::string::npos) out_sec = "nopass";
    else if (key_mgmt.find("wep") != std::string::npos) out_sec = "WEP";
    else out_sec = "WPA";

    out_ssid = std::move(ssid);
    out_psk = std::move(psk);
    return true;
}

} // namespace

int cmd_wifi_qr(int argc, char** argv) {
    std::string conn = (argc >= 1 && argv[0]) ? argv[0] : "";
    std::string ssid, sec, psk;
    if (!query_nmcli(conn, ssid, sec, psk)) {
        std::cout << "{\"ok\": false, \"error\": \"No active Wi-Fi credentials found\"}\n";
        return 0;
    }

    std::string payload = "WIFI:T:" + sec + ";S:" + escape_wifi(ssid) + ";P:" + escape_wifi(psk) + ";;";
    std::vector<std::vector<uint8_t>> mat;
    std::string err;
    if (!encode_qr_matrix(payload, mat, err)) {
        std::cout << "{\"ok\": false, \"error\": \"" << json_escape(err) << "\"}\n";
        return 0;
    }

    std::string uri = matrix_to_svg_uri(mat);
    std::cout << "{\"ok\": true, \"ssid\": \"" << json_escape(ssid)
              << "\", \"security\": \"" << json_escape(sec)
              << "\", \"password\": \"" << json_escape(psk)
              << "\", \"svgUri\": \"" << json_escape(uri) << "\"}\n";
    return 0;
}

} // namespace dshell
