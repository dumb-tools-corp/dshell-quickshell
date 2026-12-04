#include "commands.hpp"
#include "common.hpp"
#include "sd_bus_dyn.hpp"

#include <cctype>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <random>
#include <string>
#include <string_view>
#include <thread>
#include <utility>
#include <vector>

namespace dshell {
namespace {

constexpr const char* kApVirtualIf = "ap0";
constexpr const char* kConName = "dshell-hotspot";

std::vector<std::string> split_lines(std::string_view text) {
    std::vector<std::string> lines;
    size_t start = 0;
    while (start <= text.size()) {
        size_t pos = text.find('\n', start);
        if (pos == std::string::npos) {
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

std::string detect_wifi_if() {
    std::string requested = trim(get_env_str("HS_IFNAME"));
    if (!requested.empty() && requested != kApVirtualIf) {
        return requested;
    }

    std::string out;
    int rc = 0;
    if (run_capture_timeout({"nmcli", "-t", "-f", "DEVICE,TYPE,STATE", "dev"}, 3000, out, rc) && rc == 0) {
        std::string first_wifi;
        for (const auto& line : split_lines(out)) {
            size_t c1 = line.find(':');
            if (c1 == std::string::npos) continue;
            size_t c2 = line.find(':', c1 + 1);
            if (c2 == std::string::npos) continue;
            std::string dev = line.substr(0, c1);
            std::string type = line.substr(c1 + 1, c2 - (c1 + 1));
            std::string state = line.substr(c2 + 1);
            if (type == "wifi" && dev != kApVirtualIf) {
                if (state == "connected") return dev;
                if (first_wifi.empty()) first_wifi = dev;
            }
        }
        if (!first_wifi.empty()) return first_wifi;
    }

    if (run_capture_timeout({"iw", "dev"}, 3000, out, rc) && rc == 0) {
        std::string cur;
        for (const auto& raw : split_lines(out)) {
            std::string line = trim(raw);
            if (line.rfind("Interface ", 0) == 0) {
                cur = trim(std::string_view(line).substr(10));
            } else if (line == "type managed" && !cur.empty() && cur != kApVirtualIf) {
                return cur;
            }
        }
    }
    return "";
}

struct HotspotCaps {
    bool apStaSupported = false;
    bool sameChannelOnly = false;
    std::string wifiIf;
    int staChannel = 0;
    std::string staBand;
};

void eval_combo(const std::string& text, bool& ap_sta_supported, int& max_channels_for_ap_sta) {
    if (text.empty()) return;

    struct GroupInfo {
        size_t idx;
        int limit;
    };
    std::vector<GroupInfo> managed_groups;
    std::vector<GroupInfo> ap_groups;

    size_t pos = 0;
    size_t group_idx = 0;
    while (pos < text.size()) {
        size_t hb = text.find("#{", pos);
        if (hb == std::string::npos) break;
        size_t cb = text.find('}', hb + 2);
        if (cb == std::string::npos) break;
        std::string_view members_sv(text.data() + hb + 2, cb - (hb + 2));

        size_t le = text.find("<=", cb + 1);
        if (le == std::string::npos) break;
        size_t num_start = le + 2;
        while (num_start < text.size() && std::isspace(static_cast<unsigned char>(text[num_start]))) ++num_start;
        size_t num_end = num_start;
        while (num_end < text.size() && std::isdigit(static_cast<unsigned char>(text[num_end]))) ++num_end;
        int limit = (num_end > num_start) ? std::stoi(text.substr(num_start, num_end - num_start)) : 0;

        bool has_managed = false;
        bool has_ap = false;
        size_t mpos = 0;
        while (mpos <= members_sv.size()) {
            size_t comma = members_sv.find(',', mpos);
            std::string_view tok = (comma == std::string_view::npos)
                ? members_sv.substr(mpos)
                : members_sv.substr(mpos, comma - mpos);
            std::string m = trim(tok);
            if (m == "managed") has_managed = true;
            if (m == "AP") has_ap = true;
            if (comma == std::string_view::npos) break;
            mpos = comma + 1;
        }

        if (has_managed && limit >= 1) managed_groups.push_back({group_idx, limit});
        if (has_ap && limit >= 1) ap_groups.push_back({group_idx, limit});
        ++group_idx;
        pos = num_end;
    }

    bool can_both = false;
    for (const auto& mg : managed_groups) {
        for (const auto& ag : ap_groups) {
            if (mg.idx != ag.idx || mg.limit >= 2) {
                can_both = true;
            }
        }
    }

    size_t tot_pos = text.find("total");
    if (tot_pos != std::string::npos) {
        size_t le = text.find("<=", tot_pos + 5);
        if (le != std::string::npos) {
            size_t ns = le + 2;
            while (ns < text.size() && std::isspace(static_cast<unsigned char>(text[ns]))) ++ns;
            size_t ne = ns;
            while (ne < text.size() && std::isdigit(static_cast<unsigned char>(text[ne]))) ++ne;
            if (ne > ns && std::stoi(text.substr(ns, ne - ns)) < 2) {
                can_both = false;
            }
        }
    }

    if (can_both) {
        ap_sta_supported = true;
        int ch_lim = 1;
        size_t ch_pos = text.find("#channels");
        if (ch_pos != std::string::npos) {
            size_t le = text.find("<=", ch_pos + 9);
            if (le != std::string::npos) {
                size_t ns = le + 2;
                while (ns < text.size() && std::isspace(static_cast<unsigned char>(text[ns]))) ++ns;
                size_t ne = ns;
                while (ne < text.size() && std::isdigit(static_cast<unsigned char>(text[ne]))) ++ne;
                if (ne > ns) ch_lim = std::stoi(text.substr(ns, ne - ns));
            }
        }
        if (ch_lim > max_channels_for_ap_sta) max_channels_for_ap_sta = ch_lim;
    }
}

HotspotCaps query_capabilities(const std::string& wifi_if) {
    HotspotCaps caps;
    caps.wifiIf = wifi_if;
    std::string wiphy;

    if (!wifi_if.empty()) {
        std::string info;
        int rc = 0;
        if (run_capture_timeout({"iw", "dev", wifi_if, "info"}, 5000, info, rc) && rc == 0) {
            for (const auto& raw : split_lines(info)) {
                std::string line = trim(raw);
                if (line.rfind("wiphy ", 0) == 0) {
                    wiphy = trim(std::string_view(line).substr(6));
                } else if (line.rfind("channel ", 0) == 0) {
                    int ch = 0;
                    int freq = 0;
                    if (std::sscanf(line.c_str(), "channel %d (%d MHz)", &ch, &freq) == 2) {
                        caps.staChannel = ch;
                        caps.staBand = (freq >= 4900 || ch > 14) ? "a" : "bg";
                    }
                }
            }
        }
    }

    std::string iw_out;
    int rc = 0;
    bool got_iw = false;
    if (!wiphy.empty()) {
        got_iw = run_capture_timeout({"iw", "phy", "phy" + wiphy, "info"}, 5000, iw_out, rc) && rc == 0;
    }
    if (!got_iw) {
        got_iw = run_capture_timeout({"iw", "list"}, 5000, iw_out, rc) && rc == 0;
    }
    if (!got_iw) iw_out.clear();

    bool in_combos = false;
    size_t combo_indent = 0;
    std::string current_combo;
    int max_channels_for_ap_sta = 0;

    for (const auto& raw_line : split_lines(iw_out)) {
        std::string stripped = trim(raw_line);
        if (stripped == "valid interface combinations:") {
            in_combos = true;
            combo_indent = raw_line.find_first_not_of("\t ");
            if (combo_indent == std::string::npos) combo_indent = 0;
            current_combo.clear();
            continue;
        }
        if (!in_combos || stripped.empty()) continue;
        size_t indent = raw_line.find_first_not_of("\t ");
        if (indent == std::string::npos) indent = 0;
        if (indent <= combo_indent) {
            eval_combo(current_combo, caps.apStaSupported, max_channels_for_ap_sta);
            current_combo.clear();
            in_combos = false;
            continue;
        }
        if (!stripped.empty() && stripped[0] == '*') {
            eval_combo(current_combo, caps.apStaSupported, max_channels_for_ap_sta);
            current_combo = trim(std::string_view(stripped).substr(1));
        } else {
            if (!current_combo.empty()) current_combo += ' ';
            current_combo += stripped;
        }
    }
    if (in_combos && !current_combo.empty()) {
        eval_combo(current_combo, caps.apStaSupported, max_channels_for_ap_sta);
    }

    caps.sameChannelOnly = (caps.apStaSupported && max_channels_for_ap_sta <= 1);
    return caps;
}

bool ip_link_exists(const std::string& ifname) {
    return run_sync({"ip", "link", "show", "dev", ifname}, true) == 0;
}

void cleanup_ap0() {
    if (ip_link_exists(kApVirtualIf)) {
        if (run_sync({"iw", "dev", kApVirtualIf, "del"}, true) != 0) {
            run_sync({"pkexec", "iw", "dev", kApVirtualIf, "del"}, true);
        }
    }
}

std::string get_nm_dev_state(const std::string& dev_name) {
    std::string out;
    int rc = 0;
    if (!run_capture_timeout({"nmcli", "-t", "-f", "DEVICE,STATE", "dev"}, 3000, out, rc) || rc != 0) {
        return "";
    }
    for (const auto& line : split_lines(out)) {
        size_t c = line.find(':');
        if (c == std::string::npos) continue;
        if (line.substr(0, c) == dev_name) {
            return line.substr(c + 1);
        }
    }
    return "";
}

std::string generate_uuid_v4() {
    std::random_device rd;
    uint32_t r[4] = {rd(), rd(), rd(), rd()};
    uint8_t b[16];
    std::memcpy(b, r, 16);
    b[6] = static_cast<uint8_t>((b[6] & 0x0Fu) | 0x40u);
    b[8] = static_cast<uint8_t>((b[8] & 0x3Fu) | 0x80u);
    char buf[40];
    std::snprintf(buf, sizeof(buf),
                  "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
                  b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                  b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]);
    return buf;
}

std::string generate_random_pass(size_t len = 12) {
    static constexpr char kAlpha[] = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
    std::random_device rd;
    std::uniform_int_distribution<size_t> dist(0, sizeof(kAlpha) - 2);
    std::string out;
    out.reserve(len);
    for (size_t i = 0; i < len; ++i) out.push_back(kAlpha[dist(rd)]);
    return out;
}

bool create_ap_profile_dbus(const std::string& ssid_in, const std::string& pass_in,
                            const std::string& ap_ifname, const std::string& ap_band,
                            int ap_channel, std::string& out_uuid) {
    std::string ssid = trim(ssid_in);
    if (ssid.empty()) ssid = "Quickshell-AP";
    std::string pw = pass_in;

    if (ap_ifname.empty()) {
        std::cerr << "Missing Wi-Fi interface for hotspot\n";
        return false;
    }
    if (!pw.empty() && pw.size() < 8) {
        std::cerr << "Hotspot password must be at least 8 characters\n";
        return false;
    }
    if (pw.empty()) {
        pw = generate_random_pass(12);
    }

    std::string existing;
    int rc = 0;
    if (run_capture_timeout({"nmcli", "-t", "-f", "NAME,UUID", "connection", "show"}, 3000, existing, rc) && rc == 0) {
        for (const auto& line : split_lines(existing)) {
            size_t c = line.rfind(':');
            if (c == std::string::npos) continue;
            std::string name = line.substr(0, c);
            std::string uuid = line.substr(c + 1);
            if (name == kConName && !uuid.empty()) {
                run_sync({"nmcli", "connection", "delete", "uuid", uuid}, true);
            }
        }
    }

    const auto& api = SdBusApi::instance();
    if (!api.ok) {
        std::cerr << "Failed to create hotspot profile: libsystemd D-Bus unavailable\n";
        return false;
    }

    sd_bus* bus = nullptr;
    if (api.open_system(&bus) < 0 || !bus) {
        std::cerr << "Failed to create hotspot profile: system D-Bus connection failed\n";
        return false;
    }

    std::string con_uuid = generate_uuid_v4();
    sd_bus_message* m = nullptr;
    int r = api.message_new_method_call(
        bus, &m,
        "org.freedesktop.NetworkManager",
        "/org/freedesktop/NetworkManager/Settings",
        "org.freedesktop.NetworkManager.Settings",
        "AddConnection"
    );
    if (r < 0 || !m) {
        api.flush_close_unref(bus);
        std::cerr << "Failed to create hotspot profile: D-Bus allocation error\n";
        return false;
    }

    auto append_sv_string = [&](const char* key, const char* val) {
        api.message_open_container(m, 'e', "sv");
        api.message_append_basic(m, 's', key);
        api.message_open_container(m, 'v', "s");
        api.message_append_basic(m, 's', val);
        api.message_close_container(m);
        api.message_close_container(m);
    };
    auto append_sv_bool = [&](const char* key, int val) {
        api.message_open_container(m, 'e', "sv");
        api.message_append_basic(m, 's', key);
        api.message_open_container(m, 'v', "b");
        api.message_append_basic(m, 'b', &val);
        api.message_close_container(m);
        api.message_close_container(m);
    };
    auto append_sv_u32 = [&](const char* key, uint32_t val) {
        api.message_open_container(m, 'e', "sv");
        api.message_append_basic(m, 's', key);
        api.message_open_container(m, 'v', "u");
        api.message_append_basic(m, 'u', &val);
        api.message_close_container(m);
        api.message_close_container(m);
    };
    auto append_sv_str_array1 = [&](const char* key, const char* item) {
        api.message_open_container(m, 'e', "sv");
        api.message_append_basic(m, 's', key);
        api.message_open_container(m, 'v', "as");
        api.message_open_container(m, 'a', "s");
        api.message_append_basic(m, 's', item);
        api.message_close_container(m);
        api.message_close_container(m);
        api.message_close_container(m);
    };

    api.message_open_container(m, 'a', "{sa{sv}}");

    api.message_open_container(m, 'e', "sa{sv}");
    api.message_append_basic(m, 's', "connection");
    api.message_open_container(m, 'a', "{sv}");
    append_sv_string("id", kConName);
    append_sv_string("uuid", con_uuid.c_str());
    append_sv_string("type", "802-11-wireless");
    append_sv_string("interface-name", ap_ifname.c_str());
    append_sv_bool("autoconnect", 0);
    api.message_close_container(m);
    api.message_close_container(m);

    api.message_open_container(m, 'e', "sa{sv}");
    api.message_append_basic(m, 's', "802-11-wireless");
    api.message_open_container(m, 'a', "{sv}");
    api.message_open_container(m, 'e', "sv");
    api.message_append_basic(m, 's', "ssid");
    api.message_open_container(m, 'v', "ay");
    api.message_open_container(m, 'a', "y");
    for (unsigned char b : ssid) {
        api.message_append_basic(m, 'y', &b);
    }
    api.message_close_container(m);
    api.message_close_container(m);
    api.message_close_container(m);
    append_sv_string("mode", "ap");
    if (ap_band == "bg" || ap_band == "a") {
        append_sv_string("band", ap_band.c_str());
        if (ap_channel > 0) {
            append_sv_u32("channel", static_cast<uint32_t>(ap_channel));
        }
    }
    api.message_close_container(m);
    api.message_close_container(m);

    api.message_open_container(m, 'e', "sa{sv}");
    api.message_append_basic(m, 's', "802-11-wireless-security");
    api.message_open_container(m, 'a', "{sv}");
    append_sv_string("key-mgmt", "wpa-psk");
    append_sv_string("psk", pw.c_str());
    append_sv_str_array1("proto", "rsn");
    append_sv_str_array1("pairwise", "ccmp");
    append_sv_str_array1("group", "ccmp");
    api.message_close_container(m);
    api.message_close_container(m);

    api.message_open_container(m, 'e', "sa{sv}");
    api.message_append_basic(m, 's', "ipv4");
    api.message_open_container(m, 'a', "{sv}");
    append_sv_string("method", "shared");
    api.message_close_container(m);
    api.message_close_container(m);

    api.message_open_container(m, 'e', "sa{sv}");
    api.message_append_basic(m, 's', "ipv6");
    api.message_open_container(m, 'a', "{sv}");
    append_sv_string("method", "disabled");
    api.message_close_container(m);
    api.message_close_container(m);

    api.message_close_container(m);

    sd_bus_error err{};
    sd_bus_message* reply = nullptr;
    r = api.call(bus, m, 5000000ULL, &err, &reply);
    api.message_unref(m);
    if (reply) api.message_unref(reply);
    if (r < 0) {
        std::string msg = err.message ? err.message : "D-Bus AddConnection failed";
        api.error_free(&err);
        api.flush_close_unref(bus);
        std::cerr << "Failed to create hotspot profile: " << msg << "\n";
        return false;
    }
    api.error_free(&err);
    api.flush_close_unref(bus);

    out_uuid = std::move(con_uuid);
    return true;
}

std::string first_line_of(std::string_view sv) {
    size_t nl = sv.find('\n');
    std::string_view fl = (nl == std::string_view::npos) ? sv : sv.substr(0, nl);
    return trim(fl);
}

int do_capabilities() {
    std::string wifi_if = detect_wifi_if();
    HotspotCaps caps = query_capabilities(wifi_if);
    std::cout << "{\"apStaSupported\":" << (caps.apStaSupported ? "true" : "false")
              << ",\"sameChannelOnly\":" << (caps.sameChannelOnly ? "true" : "false")
              << ",\"wifiIf\":\"" << json_escape(caps.wifiIf) << "\""
              << ",\"staChannel\":" << caps.staChannel
              << ",\"staBand\":\"" << json_escape(caps.staBand) << "\"}\n";
    return 0;
}

int do_start() {
    std::string ssid = get_env_str("HS_SSID", "Quickshell-AP");
    std::string pass = get_env_str("HS_PASS", "");
    std::string req_band = get_env_str("HS_BAND", "");
    std::string req_mode = get_env_str("HS_MODE", "concurrent");
    std::string wifi_if = detect_wifi_if();

    if (wifi_if.empty()) {
        std::cerr << "No Wi-Fi adapter found for hotspot\n";
        return 1;
    }
    if (!pass.empty() && pass.size() < 8) {
        std::cerr << "Hotspot password must be at least 8 characters\n";
        return 1;
    }

    HotspotCaps caps = query_capabilities(wifi_if);
    std::string sta_state = get_nm_dev_state(wifi_if);
    bool sta_connected = (sta_state == "connected" || caps.staChannel > 0);

    std::string ap_ifname = wifi_if;
    std::string ap_band = req_band;
    int ap_channel = 0;
    bool created_ap0 = false;

    if (sta_connected && req_mode == "concurrent") {
        if (!caps.apStaSupported) {
            std::cerr << "Wi-Fi adapter (" << wifi_if << ") does not support concurrent AP+STA mode\n";
            return 1;
        }
        if (caps.sameChannelOnly) {
            if (caps.staChannel <= 0 || caps.staBand.empty()) {
                std::cerr << "Could not detect active Wi-Fi channel on " << wifi_if << " for same-channel virtual AP\n";
                return 1;
            }
            ap_band = caps.staBand;
            ap_channel = caps.staChannel;
        } else {
            if (ap_band.empty() && !caps.staBand.empty()) {
                ap_band = caps.staBand;
            }
        }

        ap_ifname = kApVirtualIf;

        if (!ip_link_exists(kApVirtualIf)) {
            if (run_sync({"iw", "dev", wifi_if, "interface", "add", kApVirtualIf, "type", "__ap"}, true) == 0 &&
                run_sync({"ip", "link", "set", kApVirtualIf, "up"}, true) == 0) {
                created_ap0 = true;
            } else {
                std::string pk_err;
                int pk_rc = 0;
                run_capture_timeout(
                    {"pkexec", "sh", "-c",
                     "iw dev \"$1\" interface add \"$2\" type __ap && ip link set \"$2\" up",
                     "_", wifi_if, kApVirtualIf},
                    15000, pk_err, pk_rc
                );
                if (pk_rc != 0) {
                    cleanup_ap0();
                    if (pk_err.find("dismissed") != std::string::npos ||
                        pk_err.find("cancelled") != std::string::npos ||
                        pk_err.find("Not authorized") != std::string::npos) {
                        std::cerr << "Virtual AP creation cancelled by user\n";
                    } else {
                        std::string fl = first_line_of(pk_err);
                        std::cerr << "Failed to create virtual AP interface: "
                                  << (fl.empty() ? "driver rejected virtual AP" : fl) << "\n";
                    }
                    return 1;
                }
                created_ap0 = true;
            }
        } else {
            if (run_sync({"ip", "link", "set", kApVirtualIf, "up"}, true) != 0) {
                run_sync({"pkexec", "ip", "link", "set", kApVirtualIf, "up"}, true);
            }
        }

        run_sync({"nmcli", "dev", "set", kApVirtualIf, "managed", "yes"}, true);
        bool ready = false;
        std::string st;
        for (int i = 0; i < 25; ++i) {
            st = get_nm_dev_state(kApVirtualIf);
            if (st == "disconnected" || st == "connected") {
                ready = true;
                break;
            }
            std::this_thread::sleep_for(std::chrono::milliseconds(200));
        }
        if (!ready) {
            if (created_ap0) cleanup_ap0();
            std::cerr << "NetworkManager did not initialize virtual AP interface " << kApVirtualIf
                      << " (state: " << (st.empty() ? "missing" : st) << ")\n";
            return 1;
        }
    } else {
        ap_ifname = wifi_if;
        ap_band = req_band;
        ap_channel = 0;
    }

    std::string con_uuid;
    if (!create_ap_profile_dbus(ssid, pass, ap_ifname, ap_band, ap_channel, con_uuid)) {
        if (created_ap0) cleanup_ap0();
        return 1;
    }

    std::string up_err;
    int up_rc = 0;
    run_capture_timeout({"nmcli", "connection", "up", "uuid", con_uuid}, 15000, up_err, up_rc);
    if (up_rc != 0) {
        run_sync({"nmcli", "connection", "delete", "uuid", con_uuid}, true);
        if (created_ap0) cleanup_ap0();
        std::string fl = first_line_of(up_err);
        if (ap_ifname == kApVirtualIf && ap_band == "a" && ap_channel >= 52 && ap_channel <= 144) {
            std::cerr << "Hotspot failed on 5 GHz DFS channel " << ap_channel
                      << " (try 2.4 GHz or exclusive mode): " << fl << "\n";
        } else {
            std::cerr << "Hotspot activation failed: " << (fl.empty() ? "unknown error" : fl) << "\n";
        }
        return 1;
    }

    return 0;
}

int do_stop() {
    std::string target = get_env_str("HS_CONN", "");
    if (!target.empty()) {
        run_sync({"nmcli", "connection", "down", target}, true);
    }

    std::string active_out;
    int rc = 0;
    if (run_capture_timeout({"nmcli", "-t", "-f", "NAME,TYPE", "connection", "show", "--active"}, 3000, active_out, rc) && rc == 0) {
        static constexpr std::string_view kSuffix = ":802-11-wireless";
        for (const auto& line : split_lines(active_out)) {
            if (line.size() > kSuffix.size() &&
                line.compare(line.size() - kSuffix.size(), kSuffix.size(), kSuffix) == 0) {
                std::string raw_name = line.substr(0, line.size() - kSuffix.size());
                std::string unescaped;
                for (size_t i = 0; i < raw_name.size(); ++i) {
                    if (raw_name[i] == '\\' && i + 1 < raw_name.size() && raw_name[i + 1] == ':') {
                        unescaped.push_back(':');
                        ++i;
                    } else {
                        unescaped.push_back(raw_name[i]);
                    }
                }
                std::string mode_out;
                int m_rc = 0;
                if (run_capture_timeout({"nmcli", "-g", "802-11-wireless.mode", "connection", "show", unescaped}, 3000, mode_out, m_rc) &&
                    m_rc == 0 && trim(mode_out) == "ap") {
                    run_sync({"nmcli", "connection", "down", unescaped}, true);
                }
            }
        }
    }

    if (ip_link_exists(kApVirtualIf)) {
        if (run_sync({"iw", "dev", kApVirtualIf, "del"}, true) != 0) {
            std::string del_err;
            int del_rc = 0;
            run_capture_timeout({"pkexec", "iw", "dev", kApVirtualIf, "del"}, 15000, del_err, del_rc);
            if (del_rc != 0) {
                std::string fl = first_line_of(del_err);
                std::cerr << "Hotspot stopped, but failed to remove " << kApVirtualIf
                          << ": " << (fl.empty() ? "permission denied" : fl) << "\n";
                return 1;
            }
        }
    }

    return 0;
}

} // namespace

int cmd_hotspot_ctl(int argc, char** argv) {
    std::string action = (argc >= 1 && argv[0]) ? argv[0] : "";
    if (action == "capabilities") return do_capabilities();
    if (action == "start") return do_start();
    if (action == "stop") return do_stop();
    std::cerr << "Usage: hotspot_ctl.sh {capabilities|start|stop}\n";
    return 2;
}

} // namespace dshell
