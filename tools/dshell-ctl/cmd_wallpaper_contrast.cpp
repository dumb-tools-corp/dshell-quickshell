#include "commands.hpp"
#include "common.hpp"
#include "json_mini.hpp"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <string>
#include <string_view>
#include <sys/stat.h>
#include <unistd.h>
#include <utility>
#include <vector>

namespace dshell {
namespace {

std::string cache_key_hex(std::string_view input) {
    uint64_t h1 = 14695981039346656037ULL;
    uint64_t h2 = 1099511628211ULL;
    for (unsigned char c : input) {
        h1 ^= c;
        h1 *= 1099511628211ULL;
        h2 = (h2 ^ c) * 14695981039346656037ULL + 0x9e3779b97f4a7c15ULL;
    }
    char buf[32];
    std::snprintf(buf, sizeof(buf), "%016llx%04x",
                  static_cast<unsigned long long>(h1),
                  static_cast<unsigned int>(h2 & 0xFFFFu));
    return buf;
}

fs::path luma_cache_dir() {
    std::string runtime = get_env_str("XDG_RUNTIME_DIR");
    fs::path d = runtime.empty()
        ? fs::path("/tmp/qs-wp-luma-" + std::to_string(::getuid()))
        : (fs::path(runtime) / "qs-wp-luma");
    std::error_code ec;
    fs::create_directories(d, ec);
    fs::permissions(d, fs::perms::owner_all, fs::perm_options::replace, ec);
    return d;
}

std::string find_awww_cache_file(const std::string& monitor) {
    fs::path base(expand_home("~/.cache/awww"));
    std::error_code ec;
    if (!fs::exists(base, ec) || !fs::is_directory(base, ec)) return "";

    std::vector<std::pair<fs::file_time_type, fs::path>> candidates;
    for (const auto& entry : fs::directory_iterator(base, ec)) {
        if (!entry.is_directory(ec)) continue;
        if (!monitor.empty()) {
            fs::path p = entry.path() / monitor;
            if (fs::is_regular_file(p, ec)) {
                candidates.emplace_back(fs::last_write_time(p, ec), p);
            }
        } else {
            for (const auto& fn : fs::directory_iterator(entry.path(), ec)) {
                if (fn.is_regular_file(ec)) {
                    candidates.emplace_back(fs::last_write_time(fn.path(), ec), fn.path());
                }
            }
        }
    }

    if (candidates.empty() && !monitor.empty()) {
        return find_awww_cache_file("");
    }
    if (candidates.empty()) return "";

    std::sort(candidates.begin(), candidates.end(), [](const auto& a, const auto& b) {
        return a.first > b.first;
    });
    return candidates.front().second.string();
}

std::string parse_path_from_awww_cache(const std::string& cache_path) {
    if (cache_path.empty()) return "";
    std::ifstream ifs(cache_path, std::ios::binary);
    if (!ifs) return "";
    std::string raw((std::istreambuf_iterator<char>(ifs)), std::istreambuf_iterator<char>());

    std::error_code ec;
    size_t i = 0;
    while (i < raw.size()) {
        if (raw[i] == '/') {
            size_t start = i;
            while (i < raw.size()) {
                unsigned char c = static_cast<unsigned char>(raw[i]);
                if (c < 0x20 || c == 0x7F) break;
                ++i;
            }
            std::string cand = trim(std::string_view(raw.data() + start, i - start));
            if (cand.size() > 1 && fs::is_regular_file(cand, ec)) {
                fs::path real = fs::canonical(cand, ec);
                return ec ? cand : real.string();
            }
        } else {
            ++i;
        }
    }
    return "";
}

std::string resolve_wallpaper(const std::string& monitor) {
    std::string cf = find_awww_cache_file(monitor);
    std::string p = parse_path_from_awww_cache(cf);
    if (!p.empty()) return p;

    std::error_code ec;
    for (const char* tool : {"awww", "swww"}) {
        if (!command_exists(tool)) continue;
        std::string out;
        int rc = 0;
        if (!run_capture_timeout({tool, "query"}, 1500, out, rc) || rc != 0) continue;

        std::string fallback;
        size_t pos = 0;
        while (pos <= out.size()) {
            size_t nl = out.find('\n', pos);
            std::string_view ln = (nl == std::string_view::npos)
                ? std::string_view(out).substr(pos)
                : std::string_view(out).substr(pos, nl - pos);
            pos = (nl == std::string_view::npos) ? out.size() + 1 : nl + 1;

            size_t img_pos = ln.find("image: ");
            if (img_pos == std::string_view::npos) continue;
            std::string img_path = trim(ln.substr(img_pos + 7));
            fs::path real_p = fs::exists(img_path, ec) ? fs::canonical(img_path, ec) : fs::path(img_path);
            std::string real = ec ? img_path : real_p.string();

            if (!monitor.empty() &&
                (ln.find(": " + monitor + ":") != std::string_view::npos ||
                 ln.rfind(monitor + ":", 0) == 0)) {
                return real;
            }
            if (fallback.empty() && fs::is_regular_file(real, ec)) {
                fallback = real;
            }
        }
        if (!fallback.empty()) return fallback;
    }
    return "";
}

bool parse_ppm(const std::string& data, int& out_w, int& out_h, std::vector<uint8_t>& out_rgb) {
    size_t idx = 0;
    size_t n = data.size();
    std::vector<std::string_view> tokens;
    while (tokens.size() < 4 && idx < n) {
        unsigned char c = static_cast<unsigned char>(data[idx]);
        if (c == 9 || c == 10 || c == 13 || c == 32) {
            ++idx;
            continue;
        }
        if (c == '#') {
            while (idx < n && data[idx] != '\n') ++idx;
            continue;
        }
        size_t start = idx;
        while (idx < n) {
            unsigned char ch = static_cast<unsigned char>(data[idx]);
            if (ch == 9 || ch == 10 || ch == 13 || ch == 32 || ch == '#') break;
            ++idx;
        }
        tokens.emplace_back(data.data() + start, idx - start);
    }
    if (tokens.size() < 4 || tokens[0] != "P6") return false;
    if (idx < n) {
        unsigned char c = static_cast<unsigned char>(data[idx]);
        if (c == 9 || c == 10 || c == 13 || c == 32) ++idx;
    }
    out_w = std::stoi(std::string(tokens[1]));
    out_h = std::stoi(std::string(tokens[2]));
    if (out_w <= 0 || out_h <= 0) return false;
    size_t expected = static_cast<size_t>(out_w) * static_cast<size_t>(out_h) * 3;
    if (idx + expected > data.size()) return false;
    out_rgb.assign(
        reinterpret_cast<const uint8_t*>(data.data() + idx),
        reinterpret_cast<const uint8_t*>(data.data() + idx + expected)
    );
    return true;
}

void prune_old_caches(const fs::path& keep_path) {
    std::error_code ec;
    fs::path dir = luma_cache_dir();
    std::vector<std::pair<fs::file_time_type, fs::path>> files;
    for (const auto& ent : fs::directory_iterator(dir, ec)) {
        if (ent.is_regular_file(ec) && ent.path().extension() == ".ppm") {
            files.emplace_back(fs::last_write_time(ent.path(), ec), ent.path());
        }
    }
    if (files.size() <= 10) return;
    std::sort(files.begin(), files.end(), [](const auto& a, const auto& b) {
        return a.first > b.first;
    });
    for (size_t i = 8; i < files.size(); ++i) {
        if (files[i].second != keep_path) {
            fs::remove(files[i].second, ec);
        }
    }
}

bool load_wallpaper_rgb(const std::string& wp_path, int cw, int ch, std::vector<uint8_t>& out_rgb, std::string& out_key) {
    struct stat st{};
    if (::stat(wp_path.c_str(), &st) != 0) return false;

    long long mtime_ns = static_cast<long long>(st.st_mtim.tv_sec) * 1000000000LL +
                         static_cast<long long>(st.st_mtim.tv_nsec);
    std::string raw_key = wp_path + "|" + std::to_string(st.st_size) + "|" +
                          std::to_string(mtime_ns) + "|" + std::to_string(cw) + "x" + std::to_string(ch);
    out_key = cache_key_hex(raw_key);

    fs::path cache_path = luma_cache_dir() / (out_key + ".ppm");
    size_t needed = static_cast<size_t>(cw) * static_cast<size_t>(ch) * 3;

    std::error_code ec;
    if (fs::is_regular_file(cache_path, ec) && fs::file_size(cache_path, ec) > needed) {
        std::ifstream ifs(cache_path, std::ios::binary);
        if (ifs) {
            std::string cached((std::istreambuf_iterator<char>(ifs)), std::istreambuf_iterator<char>());
            int pw = 0, ph = 0;
            if (parse_ppm(cached, pw, ph, out_rgb) && pw == cw && ph == ch && out_rgb.size() == needed) {
                return true;
            }
        }
    }

    std::string magick = command_exists("magick") ? "magick" : (command_exists("convert") ? "convert" : "");
    if (!magick.empty()) {
        std::string dim = std::to_string(cw) + "x" + std::to_string(ch);
        std::string raw_ppm;
        int rc = 0;
        if (run_capture_timeout(
                {magick, wp_path + "[0]", "-auto-orient",
                 "-resize", dim + "^",
                 "-gravity", "center",
                 "-extent", dim,
                 "-depth", "8",
                 "ppm:-"},
                5000, raw_ppm, rc) && rc == 0) {
            int pw = 0, ph = 0;
            if (parse_ppm(raw_ppm, pw, ph, out_rgb) && pw == cw && ph == ch && out_rgb.size() == needed) {
                std::string header = "P6\n" + std::to_string(cw) + " " + std::to_string(ch) + "\n255\n";
                std::string payload = header;
                payload.append(reinterpret_cast<const char*>(out_rgb.data()), out_rgb.size());
                if (atomic_write_bytes(cache_path, payload, false, 0644)) {
                    prune_old_caches(cache_path);
                }
                return true;
            }
        }
    }

    if (command_exists("ffmpeg")) {
        std::string vf = "scale=" + std::to_string(cw) + ":" + std::to_string(ch) +
                         ":force_original_aspect_ratio=increase,crop=" + std::to_string(cw) + ":" + std::to_string(ch);
        std::string raw_rgb;
        int rc = 0;
        if (run_capture_timeout(
                {"ffmpeg", "-v", "error", "-i", wp_path, "-frames:v", "1",
                 "-vf", vf, "-f", "rawvideo", "-pix_fmt", "rgb24", "pipe:1"},
                5000, raw_rgb, rc) && rc == 0 && raw_rgb.size() >= needed) {
            out_rgb.assign(
                reinterpret_cast<const uint8_t*>(raw_rgb.data()),
                reinterpret_cast<const uint8_t*>(raw_rgb.data() + needed)
            );
            std::string header = "P6\n" + std::to_string(cw) + " " + std::to_string(ch) + "\n255\n";
            std::string payload = header + raw_rgb.substr(0, needed);
            if (atomic_write_bytes(cache_path, payload, false, 0644)) {
                prune_old_caches(cache_path);
            }
            return true;
        }
    }

    return false;
}

struct RegionMetrics {
    bool isLight = false;
    double score = 0.1;
    double luma = 0.1;
    double spread = 0.0;
    bool busy = false;
    bool split = false;
};

RegionMetrics analyze_region(const std::vector<uint8_t>& rgb, int cw, int ch,
                             double sw, double sh, double rx, double ry, double rw, double rh) {
    double sx = static_cast<double>(cw) / std::max(1.0, sw);
    double sy = static_cast<double>(ch) / std::max(1.0, sh);

    int x0 = std::max(0, std::min(cw - 1, static_cast<int>(rx * sx)));
    int y0 = std::max(0, std::min(ch - 1, static_cast<int>(ry * sy)));
    int x1 = std::max(x0 + 1, std::min(cw, static_cast<int>(std::llround((rx + std::max(1.0, rw)) * sx))));
    int y1 = std::max(y0 + 1, std::min(ch, static_cast<int>(std::llround((ry + std::max(1.0, rh)) * sy))));

    size_t count = static_cast<size_t>(x1 - x0) * static_cast<size_t>(y1 - y0);
    if (count == 0) return RegionMetrics{};

    std::vector<double> lumas;
    std::vector<double> whites;
    lumas.reserve(count);
    whites.reserve(count);

    double luma_sum = 0.0;
    double mid_x = (x0 + x1) / 2.0;
    double left_sum = 0.0;
    size_t left_cnt = 0;
    double right_sum = 0.0;
    size_t right_cnt = 0;

    for (int y = y0; y < y1; ++y) {
        size_t row_off = static_cast<size_t>(y) * static_cast<size_t>(cw) * 3;
        for (int x = x0; x < x1; ++x) {
            size_t o = row_off + static_cast<size_t>(x) * 3;
            uint8_t r = rgb[o];
            uint8_t g = rgb[o + 1];
            uint8_t b = rgb[o + 2];
            double luma = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0;
            uint8_t w = std::min({r, g, b});
            lumas.push_back(luma);
            whites.push_back(static_cast<double>(w) / 255.0);
            luma_sum += luma;
            if (static_cast<double>(x) < mid_x) {
                left_sum += luma;
                ++left_cnt;
            } else {
                right_sum += luma;
                ++right_cnt;
            }
        }
    }

    size_t m = lumas.size();
    std::sort(lumas.begin(), lumas.end());
    std::sort(whites.begin(), whites.end());

    double med_luma = lumas[m / 2];
    double mean_luma = luma_sum / static_cast<double>(m);
    double med_white = whites[m / 2];
    double p15 = lumas[static_cast<size_t>(static_cast<double>(m) * 0.15)];
    double p85 = lumas[static_cast<size_t>(static_cast<double>(m) * 0.85)];
    double spread = p85 - p15;

    double score = 0.55 * mean_luma + 0.25 * med_luma + 0.20 * med_white;
    bool is_light = score >= 0.48;

    double left_avg = (left_cnt > 0) ? (left_sum / static_cast<double>(left_cnt)) : mean_luma;
    double right_avg = (right_cnt > 0) ? (right_sum / static_cast<double>(right_cnt)) : mean_luma;
    bool seam_split = (std::abs(left_avg - right_avg) > 0.40) &&
                      (std::min(left_avg, right_avg) < 0.34) &&
                      (std::max(left_avg, right_avg) > 0.66);
    bool extreme_split = (p15 < 0.26) && (p85 > 0.74);
    bool is_split = seam_split || extreme_split;
    bool is_busy = (!is_split) && (spread > 0.24);

    auto round3 = [](double v) { return std::round(v * 1000.0) / 1000.0; };
    RegionMetrics rm;
    rm.isLight = is_light;
    rm.score = round3(score);
    rm.luma = round3(mean_luma);
    rm.spread = round3(spread);
    rm.busy = is_busy;
    rm.split = is_split;
    return rm;
}

std::string fmt3(double v) {
    char buf[64];
    std::snprintf(buf, sizeof(buf), "%.3f", v);
    return buf;
}

} // namespace

int cmd_wallpaper_contrast(int argc, char** argv) {
    if (argc >= 1 && argv[0] && std::string_view(argv[0]) == "--cache-file") {
        std::string mon = (argc >= 2 && argv[1]) ? argv[1] : "";
        std::cout << find_awww_cache_file(mon) << "\n";
        return 0;
    }

    std::string raw;
    if (argc >= 2 && argv[0] && std::string_view(argv[0]) == "--spec" && argv[1]) {
        raw = argv[1];
    } else {
        raw.assign((std::istreambuf_iterator<char>(std::cin)), std::istreambuf_iterator<char>());
    }

    JsonVal spec;
    if (!parse_json(raw.empty() ? "{}" : raw, spec) || !spec.is_object()) {
        std::cout << "{\"ok\": false, \"error\": \"invalid json\"}\n";
        return 0;
    }

    std::string monitor = spec.get_string("monitor", "");
    double sw = std::max(100.0, spec.get_number("screenW", 1600.0));
    double sh = std::max(100.0, spec.get_number("screenH", 900.0));
    std::string override_wp = trim(spec.get_string("wallpaper", ""));

    std::error_code ec;
    std::string wp;
    if (!override_wp.empty() && fs::is_regular_file(override_wp, ec)) {
        fs::path rp = fs::canonical(override_wp, ec);
        wp = ec ? override_wp : rp.string();
    } else {
        wp = resolve_wallpaper(monitor);
    }

    if (wp.empty() || !fs::is_regular_file(wp, ec)) {
        std::cout << "{\"ok\": false, \"error\": \"no wallpaper\", \"wallpaper\": \"" << json_escape(wp) << "\"}\n";
        return 0;
    }

    int cw = 320;
    int ch = std::max(80, static_cast<int>(std::llround(static_cast<double>(cw) * sh / sw)));
    std::vector<uint8_t> rgb;
    std::string key;
    if (!load_wallpaper_rgb(wp, cw, ch, rgb, key)) {
        std::cout << "{\"ok\": false, \"error\": \"decode failed\", \"wallpaper\": \"" << json_escape(wp) << "\"}\n";
        return 0;
    }

    std::string out = "{\"ok\": true, \"wallpaper\": \"" + json_escape(wp) +
                      "\", \"wallpaperKey\": \"" + json_escape(key) + "\", \"regions\": {";
    bool first = true;
    const JsonVal* regs = spec.get("regions");
    if (regs && regs->is_array()) {
        for (const auto& reg : regs->arr) {
            if (!reg.is_object()) continue;
            std::string rid = reg.get_string("id", "");
            if (rid.empty()) continue;
            RegionMetrics rm = analyze_region(
                rgb, cw, ch, sw, sh,
                reg.get_number("x", 0.0),
                reg.get_number("y", 0.0),
                reg.get_number("w", 1.0),
                reg.get_number("h", 1.0)
            );
            if (!first) out += ", ";
            first = false;
            out += "\"" + json_escape(rid) + "\": {";
            out += "\"isLight\": " + std::string(rm.isLight ? "true" : "false") + ", ";
            out += "\"score\": " + fmt3(rm.score) + ", ";
            out += "\"luma\": " + fmt3(rm.luma) + ", ";
            out += "\"spread\": " + fmt3(rm.spread) + ", ";
            out += "\"busy\": " + std::string(rm.busy ? "true" : "false") + ", ";
            out += "\"split\": " + std::string(rm.split ? "true" : "false") + "}";
        }
    }
    out += "}}\n";
    std::cout << out;
    return 0;
}

} // namespace dshell
