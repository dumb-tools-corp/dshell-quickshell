#include "commands.hpp"
#include "common.hpp"
#include "sd_bus_dyn.hpp"

#include <cctype>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iostream>
#include <random>
#include <string>
#include <string_view>
#include <thread>
#include <unistd.h>
#include <utility>
#include <vector>

namespace dshell {
namespace {

constexpr const char* kApVirtualIf = "ap0";
constexpr const char* kConName = "dshell-hotspot";
constexpr const char* kHostapdConName = "dshell-hotspot-ap0";
constexpr const char* kHostapdRunDir = "/run/dshell-hotspot";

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
    bool hardwareApSta = false;
    bool sameChannelOnly = false;
    std::string wifiIf;
    std::string driver;
    int staChannel = 0;
    std::string staBand;
};

std::string detect_wifi_driver(const std::string& wifi_if) {
    if (wifi_if.empty()) return "";
    std::error_code ec;
    fs::path p = fs::path("/sys/class/net") / wifi_if / "device" / "driver";
    fs::path target = fs::read_symlink(p, ec);
    if (ec || target.empty()) return "";
    return target.filename().string();
}

void eval_combo(const std::string& text, bool& ap_sta_supported, bool& nm_concurrent_supported, int& max_channels_for_ap_sta) {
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
        int limit = 0;
        if (num_end > num_start) (void)parse_int_safe(std::string_view(text).substr(num_start, num_end - num_start), limit);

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
    bool can_two_managed = false;
    for (const auto& mg : managed_groups) {
        if (mg.limit >= 2) can_two_managed = true;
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
            int tot_lim = 0;
            if (ne > ns && parse_int_safe(std::string_view(text).substr(ns, ne - ns), tot_lim) && tot_lim < 2) {
                can_both = false;
            }
        }
    }

    if (can_both) {
        ap_sta_supported = true;
        // NetworkManager hands every managed 802.11 virtual interface to wpa_supplicant
        // in station (managed) mode before activating AP mode, which requires >= 2 managed slots.
        if (can_two_managed) nm_concurrent_supported = true;
        int ch_lim = 1;
        size_t ch_pos = text.find("#channels");
        if (ch_pos != std::string::npos) {
            size_t le = text.find("<=", ch_pos + 9);
            if (le != std::string::npos) {
                size_t ns = le + 2;
                while (ns < text.size() && std::isspace(static_cast<unsigned char>(text[ns]))) ++ns;
                size_t ne = ns;
                while (ne < text.size() && std::isdigit(static_cast<unsigned char>(text[ne]))) ++ne;
                int parsed_ch = 1;
                if (ne > ns && parse_int_safe(std::string_view(text).substr(ns, ne - ns), parsed_ch)) ch_lim = parsed_ch;
            }
        }
        if (ch_lim > max_channels_for_ap_sta) max_channels_for_ap_sta = ch_lim;
    }
}

HotspotCaps query_capabilities(const std::string& wifi_if) {
    HotspotCaps caps;
    caps.wifiIf = wifi_if;
    caps.driver = detect_wifi_driver(wifi_if);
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
                    double freq = 0.0;
                    if (std::sscanf(line.c_str(), "channel %d (%lf MHz)", &ch, &freq) == 2 && ch > 0) {
                        caps.staChannel = ch;
                        caps.staBand = (freq >= 4900.0 || ch > 14) ? "a" : "bg";
                    }
                }
            }
        }
        // Fallback to nmcli active Wi-Fi entry if iw briefly omitted channel during a roam
        if (caps.staChannel <= 0) {
            std::string nm_out;
            int nm_rc = 0;
            if (run_capture_timeout({"nmcli", "-t", "-f", "IN-USE,CHAN,FREQ", "device", "wifi", "list", "ifname", wifi_if}, 3000, nm_out, nm_rc) && nm_rc == 0) {
                for (const auto& line : split_lines(nm_out)) {
                    if (line.rfind("*:", 0) == 0) {
                        size_t c2 = line.find(':', 2);
                        if (c2 != std::string::npos) {
                            int ch = std::atoi(line.substr(2, c2 - 2).c_str());
                            if (ch > 0) {
                                caps.staChannel = ch;
                                caps.staBand = (ch > 14) ? "a" : "bg";
                                break;
                            }
                        }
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
    bool nm_concurrent = false;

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
            eval_combo(current_combo, caps.hardwareApSta, nm_concurrent, max_channels_for_ap_sta);
            current_combo.clear();
            in_combos = false;
            continue;
        }
        if (!stripped.empty() && stripped[0] == '*') {
            eval_combo(current_combo, caps.hardwareApSta, nm_concurrent, max_channels_for_ap_sta);
            current_combo = trim(std::string_view(stripped).substr(1));
        } else {
            if (!current_combo.empty()) current_combo += ' ';
            current_combo += stripped;
        }
    }
    if (in_combos && !current_combo.empty()) {
        eval_combo(current_combo, caps.hardwareApSta, nm_concurrent, max_channels_for_ap_sta);
    }

    bool hostapd_concurrent = caps.hardwareApSta && command_exists("hostapd") && command_exists("dnsmasq");
    caps.apStaSupported = hostapd_concurrent || (caps.hardwareApSta && nm_concurrent && caps.driver != "iwlwifi");
    caps.sameChannelOnly = (caps.hardwareApSta && max_channels_for_ap_sta <= 1);
    return caps;
}

bool ip_link_exists(const std::string& ifname);
std::string generate_random_pass(size_t len = 12);
std::string first_line_of(std::string_view sv);

std::string derive_ap_mac(const std::string& wifi_if) {
    std::string mac = trim(read_file_trimmed(fs::path("/sys/class/net") / wifi_if / "address"));
    unsigned int b[6] = {0};
    if (std::sscanf(mac.c_str(), "%x:%x:%x:%x:%x:%x", &b[0], &b[1], &b[2], &b[3], &b[4], &b[5]) == 6) {
        b[0] = (b[0] | 0x02u) & 0xFEu; // locally administered unicast
        b[5] = (b[5] ^ 0x01u) & 0xFFu; // distinct from STA MAC
        char buf[32];
        std::snprintf(buf, sizeof(buf), "%02x:%02x:%02x:%02x:%02x:%02x", b[0], b[1], b[2], b[3], b[4], b[5]);
        return buf;
    }
    return "02:dc:5a:00:00:01";
}

std::string get_active_wifi_conn(const std::string& wifi_if) {
    std::string out;
    int rc = 0;
    if (!run_capture_timeout({"nmcli", "-t", "-f", "NAME,TYPE,DEVICE", "connection", "show", "--active"}, 3000, out, rc) || rc != 0) {
        return "";
    }
    for (const auto& line : split_lines(out)) {
        size_t c2 = line.rfind(':');
        if (c2 == std::string::npos || c2 == 0) continue;
        std::string dev = line.substr(c2 + 1);
        if (dev != wifi_if) continue;
        size_t c1 = line.rfind(':', c2 - 1);
        if (c1 == std::string::npos) continue;
        std::string typ = line.substr(c1 + 1, c2 - c1 - 1);
        if (typ != "802-11-wireless") continue;
        std::string raw_name = line.substr(0, c1);
        std::string unescaped;
        for (size_t i = 0; i < raw_name.size(); ++i) {
            if (raw_name[i] == '\\' && i + 1 < raw_name.size() && raw_name[i + 1] == ':') {
                unescaped.push_back(':');
                ++i;
            } else {
                unescaped.push_back(raw_name[i]);
            }
        }
        return unescaped;
    }
    return "";
}

std::string sanitize_single_line(std::string_view raw) {
    std::string out;
    out.reserve(raw.size());
    for (unsigned char c : raw) {
        if (c < 0x20 || c == 0x7f) continue;
        out.push_back(static_cast<char>(c));
    }
    return trim(out);
}

void restore_saved_sta_band() {
    std::string runtime = user_runtime_dir();
    fs::path p = fs::path(runtime) / "dshell-hotspot-prev-band";
    std::error_code ec;
    if (!fs::exists(p, ec)) return;
    std::string raw = read_file_trimmed(p);
    auto lines = split_lines(raw);
    fs::remove(p, ec);
    if (lines.empty() || trim(lines[0]).empty()) return;
    std::string conn = trim(lines[0]);
    std::string prev_band = (lines.size() > 1) ? trim(lines[1]) : "";
    run_sync({"nmcli", "connection", "modify", "id", conn, "802-11-wireless.band", prev_band}, true);
}

bool start_hostapd_concurrent(const std::string& ssid_in, const std::string& pass_in,
                              const std::string& wifi_if, HotspotCaps caps) {
    std::string ssid = sanitize_single_line(ssid_in);
    if (ssid.empty()) ssid = "Quickshell-AP";
    if (ssid.size() > 32) ssid.resize(32);
    std::string pw = pass_in.empty() ? generate_random_pass(12) : sanitize_single_line(pass_in);
    if (pw.size() < 8 || pw.size() > 63) {
        std::cerr << "WPA2 passphrase must be 8 to 63 printable ASCII characters\n";
        return false;
    }

    // Retry channel detection briefly in case upstream Wi-Fi is mid-roam (e.g. weak signal)
    for (int attempt = 0; attempt < 8 && (caps.staChannel <= 0 || caps.staBand.empty()); ++attempt) {
        std::this_thread::sleep_for(std::chrono::milliseconds(250));
        caps = query_capabilities(wifi_if);
    }
    if (caps.staChannel <= 0 || caps.staBand.empty()) {
        std::cerr << "Could not detect active Wi-Fi channel on " << wifi_if << " for concurrent hotspot\n";
        return false;
    }

    // Intel iwlwifi forbids AP beacons on 5 GHz no-IR channels (36..144).
    // Automatically switch dual-band upstream Wi-Fi (e.g. STARLINK) to 2.4 GHz so AP+STA works seamlessly,
    // and restore its original band preference when the hotspot stops!
    if (caps.driver == "iwlwifi" && caps.staBand == "a" && caps.staChannel >= 36 && caps.staChannel <= 144) {
        std::string active_conn = get_active_wifi_conn(wifi_if);
        if (!active_conn.empty()) {
            std::string prev_band;
            int brc = 0;
            run_capture_timeout({"nmcli", "-g", "802-11-wireless.band", "connection", "show", "id", active_conn}, 3000, prev_band, brc);
            prev_band = trim(prev_band);

            std::string runtime = user_runtime_dir();
            fs::path prev_band_path = fs::path(runtime) / "dshell-hotspot-prev-band";
            atomic_write_bytes(prev_band_path, active_conn + "\n" + prev_band + "\n", true, 0600);

            run_sync({"nmcli", "connection", "modify", "id", active_conn, "802-11-wireless.band", "bg"}, true);
            std::string up_out;
            int up_rc = 0;
            run_capture_timeout({"nmcli", "connection", "up", "id", active_conn}, 15000, up_out, up_rc, true);

            if (up_rc == 0) {
                for (int i = 0; i < 10; ++i) {
                    caps = query_capabilities(wifi_if);
                    if (caps.staBand == "bg" && caps.staChannel >= 1 && caps.staChannel <= 13) break;
                    std::this_thread::sleep_for(std::chrono::milliseconds(250));
                }
            }

            if (caps.staBand != "bg" || caps.staChannel <= 0) {
                // Upstream network has no 2.4 GHz radio; restore original band and reconnect
                restore_saved_sta_band();
                run_sync({"nmcli", "connection", "up", "id", active_conn}, true);
                std::cerr << "Wi-Fi '" << active_conn << "' is 5 GHz-only (Intel no-IR channel " << caps.staChannel
                          << "); concurrent hotspot requires a 2.4 GHz upstream Wi-Fi.\n";
                return false;
            }
        } else {
            std::cerr << "Connected Wi-Fi is on 5 GHz channel " << caps.staChannel
                      << " (Intel no-IR). Reconnect Wi-Fi on 2.4 GHz or turn off 'Keep current Wi-Fi'.\n";
            return false;
        }
    }

    std::string hw_mode = (caps.staBand == "a") ? "a" : "g";
    std::string ap_mac = derive_ap_mac(wifi_if);
    std::string runtime = user_runtime_dir();
    fs::path staging_conf = fs::path(runtime) / ("dshell-hostapd-" + std::to_string(::getpid()) + ".conf");
    fs::path creds_file = fs::path(runtime) / "dshell-hotspot-creds";

    // Build hostapd.conf safely in a 0600 staging file (keeps passphrase out of argv & journal logs).
    std::string conf;
    conf += "interface=" + std::string(kApVirtualIf) + "\n";
    conf += "driver=nl80211\n";
    conf += "ssid=" + ssid + "\n";
    conf += "hw_mode=" + hw_mode + "\n";
    conf += "channel=" + std::to_string(caps.staChannel) + "\n";
    conf += "ieee80211n=1\n";
    conf += "wmm_enabled=1\n";
    conf += "auth_algs=1\n";
    conf += "ignore_broadcast_ssid=0\n";
    conf += "wpa=2\n";
    conf += "wpa_passphrase=" + pw + "\n";
    conf += "wpa_key_mgmt=WPA-PSK\n";
    conf += "rsn_pairwise=CCMP\n";

    if (!atomic_write_bytes(staging_conf, conf, true, 0600)) {
        std::cerr << "Failed to write temporary hostapd configuration\n";
        return false;
    }
    // Store credentials in user-private XDG_RUNTIME_DIR so wifi-qr can show QR code without root.
    atomic_write_bytes(creds_file, ssid + "\nWPA\n" + pw + "\n", true, 0600);

    static constexpr const char* kStartScript = R"SH(
set -u
WIFI_IF="$1"
AP_IF="$2"
AP_MAC="$3"
STAGING_CONF="$4"
SSID="$5"
RUN_DIR="/run/dshell-hotspot"

cleanup_rules() {
    for tbl in filter nat; do
        for chain in INPUT FORWARD POSTROUTING; do
            iptables -t "$tbl" -L "$chain" --line-numbers -n 2>/dev/null | awk '/dshell-hotspot/{print $1}' | sort -rn | while IFS= read -r num; do
                [ -n "$num" ] && iptables -t "$tbl" -D "$chain" "$num" >/dev/null 2>&1 || true
            done
        done
    done
}

cleanup_prior() {
    [ -f "$RUN_DIR/dnsmasq.pid" ] && kill "$(cat "$RUN_DIR/dnsmasq.pid" 2>/dev/null)" >/dev/null 2>&1 || true
    [ -f "$RUN_DIR/hostapd.pid" ] && kill "$(cat "$RUN_DIR/hostapd.pid" 2>/dev/null)" >/dev/null 2>&1 || true
    cleanup_rules
    iw dev "$AP_IF" del >/dev/null 2>&1 || true
    rm -rf "$RUN_DIR"
}

rollback() {
    cleanup_prior
    rm -f "$STAGING_CONF"
}

# Clean any prior concurrent hotspot instance first (keeping $STAGING_CONF intact!)
cleanup_prior

mkdir -p "$RUN_DIR"
chmod 755 "$RUN_DIR"
mv -f "$STAGING_CONF" "$RUN_DIR/hostapd.conf"
chown root:root "$RUN_DIR/hostapd.conf"
chmod 600 "$RUN_DIR/hostapd.conf"

if ! iw dev "$WIFI_IF" interface add "$AP_IF" type __ap 2>"$RUN_DIR/err.log"; then
    err=$(head -n 1 "$RUN_DIR/err.log" 2>/dev/null)
    rollback
    echo "Failed to create virtual AP $AP_IF: ${err:-driver rejected}" >&2
    exit 1
fi

ip link set dev "$AP_IF" address "$AP_MAC" >/dev/null 2>&1 || true
nmcli dev set "$AP_IF" managed no >/dev/null 2>&1 || true
ip addr flush dev "$AP_IF" >/dev/null 2>&1 || true
ip addr add 10.42.99.1/24 dev "$AP_IF"
ip link set dev "$AP_IF" up

if ! hostapd -B -P "$RUN_DIR/hostapd.pid" -f "$RUN_DIR/hostapd.log" "$RUN_DIR/hostapd.conf" >/dev/null 2>"$RUN_DIR/err.log"; then
    err=$(grep -m1 -iE 'failed|error|invalid|disabled|could not|unable' "$RUN_DIR/hostapd.log" "$RUN_DIR/err.log" 2>/dev/null | head -n 1)
    [ -z "$err" ] && err=$(tail -n 1 "$RUN_DIR/hostapd.log" 2>/dev/null)
    rollback
    echo "hostapd failed: ${err:-could not start AP}" >&2
    exit 1
fi

sleep 0.4
HPID=$(cat "$RUN_DIR/hostapd.pid" 2>/dev/null || echo "")
if [ -z "$HPID" ] || ! kill -0 "$HPID" 2>/dev/null; then
    err=$(grep -m1 -iE 'failed|error|invalid|disabled|could not|unable' "$RUN_DIR/hostapd.log" 2>/dev/null | head -n 1)
    rollback
    echo "hostapd exited early: ${err:-channel or driver rejected AP}" >&2
    exit 1
fi

if ! dnsmasq --conf-file=/dev/null \
    --interface="$AP_IF" --bind-interfaces \
    --except-interface=lo \
    --listen-address=10.42.99.1 \
    --dhcp-range=10.42.99.10,10.42.99.200,255.255.255.0,12h \
    --dhcp-option=option:router,10.42.99.1 \
    --dhcp-option=option:dns-server,1.1.1.1,8.8.8.8 \
    --dhcp-leasefile="$RUN_DIR/dnsmasq.leases" \
    --pid-file="$RUN_DIR/dnsmasq.pid" \
    --no-resolv --no-hosts --port=0 2>"$RUN_DIR/err.log"; then
    err=$(head -n 1 "$RUN_DIR/err.log" 2>/dev/null)
    rollback
    echo "dnsmasq failed: ${err:-could not start DHCP}" >&2
    exit 1
fi

sysctl -w net.ipv4.ip_forward=1 >/dev/null 2>&1 || true
iptables -I INPUT 1 -i "$AP_IF" -p udp --dport 67:68 -j ACCEPT -m comment --comment dshell-hotspot
iptables -I FORWARD 1 -i "$AP_IF" -o "$WIFI_IF" -j ACCEPT -m comment --comment dshell-hotspot
iptables -I FORWARD 1 -i "$WIFI_IF" -o "$AP_IF" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT -m comment --comment dshell-hotspot
iptables -t nat -A POSTROUTING -s 10.42.99.0/24 -o "$WIFI_IF" -j MASQUERADE -m comment --comment dshell-hotspot

printf 'dshell-hotspot-ap0\t%s\t%s\n' "$SSID" "$AP_IF" > "$RUN_DIR/state.tab"
chmod 644 "$RUN_DIR/state.tab"
exit 0
)SH";

    std::string pk_err;
    int pk_rc = 0;
    run_capture_timeout(
        {"pkexec", "sh", "-c", kStartScript, "_", wifi_if, kApVirtualIf, ap_mac, staging_conf.string(), ssid},
        60000, pk_err, pk_rc, true
    );
    std::error_code ec;
    fs::remove(staging_conf, ec);

    if (pk_rc != 0) {
        fs::remove(creds_file, ec);
        restore_saved_sta_band();
        if (pk_rc == 126 || pk_rc == 127 ||
            pk_err.find("dismissed") != std::string::npos ||
            pk_err.find("cancelled") != std::string::npos ||
            pk_err.find("Not authorized") != std::string::npos) {
            std::cerr << "Concurrent hotspot cancelled by user\n";
        } else {
            std::string fl = first_line_of(pk_err);
            std::cerr << (fl.empty() ? "Failed to start concurrent hotspot" : fl) << "\n";
        }
        return false;
    }
    return true;
}

bool stop_hostapd_concurrent() {
    std::error_code ec;
    bool has_run = fs::exists(kHostapdRunDir, ec);
    bool has_ap0 = ip_link_exists(kApVirtualIf);
    std::string runtime = user_runtime_dir();
    fs::remove(fs::path(runtime) / "dshell-hotspot-creds", ec);
    if (!has_run && !has_ap0) return true;

    static constexpr const char* kStopScript = R"SH(
AP_IF="$1"
RUN_DIR="/run/dshell-hotspot"
[ -f "$RUN_DIR/dnsmasq.pid" ] && kill "$(cat "$RUN_DIR/dnsmasq.pid" 2>/dev/null)" >/dev/null 2>&1 || true
[ -f "$RUN_DIR/hostapd.pid" ] && kill "$(cat "$RUN_DIR/hostapd.pid" 2>/dev/null)" >/dev/null 2>&1 || true
for tbl in filter nat; do
    for chain in INPUT FORWARD POSTROUTING; do
        iptables -t "$tbl" -L "$chain" --line-numbers -n 2>/dev/null | awk '/dshell-hotspot/{print $1}' | sort -rn | while IFS= read -r num; do
            [ -n "$num" ] && iptables -t "$tbl" -D "$chain" "$num" >/dev/null 2>&1 || true
        done
    done
done
iw dev "$AP_IF" del >/dev/null 2>&1 || true
rm -rf "$RUN_DIR"
exit 0
)SH";

    std::string err;
    int rc = 0;
    run_capture_timeout({"pkexec", "sh", "-c", kStopScript, "_", kApVirtualIf}, 60000, err, rc, true);
    if (rc != 0) {
        std::string fl = first_line_of(err);
        std::cerr << "Failed to stop virtual AP hotspot: " << (fl.empty() ? "permission denied" : fl) << "\n";
        return false;
    }
    restore_saved_sta_band();
    return true;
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

std::string generate_random_pass(size_t len) {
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
              << ",\"hardwareApSta\":" << (caps.hardwareApSta ? "true" : "false")
              << ",\"sameChannelOnly\":" << (caps.sameChannelOnly ? "true" : "false")
              << ",\"wifiIf\":\"" << json_escape(caps.wifiIf) << "\""
              << ",\"driver\":\"" << json_escape(caps.driver) << "\""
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
    if (!command_exists("dnsmasq")) {
        std::cerr << "Hotspot requires dnsmasq (install with: sudo pacman -S dnsmasq)\n";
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

    if (sta_connected && req_mode == "concurrent" && caps.apStaSupported) {
        // Prefer native hostapd + dnsmasq + NAT on unmanaged ap0 (works on Intel iwlwifi & bypasses UFW cleanly).
        if (command_exists("hostapd") && command_exists("dnsmasq")) {
            return start_hostapd_concurrent(ssid, pass, wifi_if, caps) ? 0 : 1;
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

        // Perform virtual AP creation, NM handoff, and automatic rollback inside a SINGLE
        // privileged invocation so Polkit never prompts the user more than once.
        if (!ip_link_exists(kApVirtualIf)) {
            static constexpr const char* kSetupScript =
                "set -e; "
                "iw dev \"$1\" interface add \"$2\" type __ap; "
                "nmcli dev set \"$2\" managed yes >/dev/null 2>&1 || true; "
                "i=0; "
                "while [ $i -lt 25 ]; do "
                "  st=$(nmcli -t -f DEVICE,STATE dev 2>/dev/null | awk -F: -v d=\"$2\" '$1==d{print $2; exit}'); "
                "  if [ \"$st\" = \"disconnected\" ] || [ \"$st\" = \"connected\" ]; then exit 0; fi; "
                "  sleep 0.2; i=$((i+1)); "
                "done; "
                "iw dev \"$2\" del >/dev/null 2>&1 || true; "
                "echo \"NetworkManager failed to initialize virtual AP $2 (state: ${st:-missing})\" >&2; "
                "exit 42";

            std::string setup_err;
            int setup_rc = 0;
            if (run_capture_timeout({"sh", "-c", kSetupScript, "_", wifi_if, kApVirtualIf}, 8000, setup_err, setup_rc, true) && setup_rc == 0) {
                created_ap0 = true;
            } else if (setup_rc == 42) {
                std::string fl = first_line_of(setup_err);
                std::cerr << (fl.empty() ? "Failed to initialize virtual AP interface" : fl) << "\n";
                return 1;
            } else {
                std::string pk_err;
                int pk_rc = 0;
                run_capture_timeout(
                    {"pkexec", "sh", "-c", kSetupScript, "_", wifi_if, kApVirtualIf},
                    60000, pk_err, pk_rc, true
                );
                if (pk_rc != 0) {
                    if (pk_rc == 126 || pk_rc == 127 ||
                        pk_err.find("dismissed") != std::string::npos ||
                        pk_err.find("cancelled") != std::string::npos ||
                        pk_err.find("Not authorized") != std::string::npos) {
                        std::cerr << "Virtual AP creation cancelled by user\n";
                    } else {
                        std::string fl = first_line_of(pk_err);
                        std::cerr << (fl.empty() ? "Failed to create virtual AP interface" : fl) << "\n";
                    }
                    return 1;
                }
                created_ap0 = true;
            }
        } else {
            run_sync({"nmcli", "dev", "set", kApVirtualIf, "managed", "yes"}, true);
            bool ready = false;
            std::string st;
            for (int i = 0; i < 20; ++i) {
                st = get_nm_dev_state(kApVirtualIf);
                if (st == "disconnected" || st == "connected") {
                    ready = true;
                    break;
                }
                std::this_thread::sleep_for(std::chrono::milliseconds(200));
            }
            if (!ready) {
                std::cerr << "NetworkManager failed to initialize virtual AP interface " << kApVirtualIf
                          << " (state: " << (st.empty() ? "missing" : st) << ")\n";
                return 1;
            }
        }
    } else {
        // Exclusive mode on primary Wi-Fi adapter (works via NetworkManager without pkexec).
        // If a concurrent hostapd session is currently running, tear it down cleanly first.
        std::error_code ec;
        if (fs::exists(kHostapdRunDir, ec) || ip_link_exists(kApVirtualIf)) {
            if (!stop_hostapd_concurrent()) return 1;
        }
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
    run_capture_timeout({"nmcli", "connection", "up", "uuid", con_uuid}, 20000, up_err, up_rc, true);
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
    std::error_code ec;
    if (target == kHostapdConName || fs::exists(kHostapdRunDir, ec)) {
        if (!stop_hostapd_concurrent()) return 1;
        if (target == kHostapdConName) return 0;
    }
    if (!target.empty()) {
        run_sync({"nmcli", "connection", "down", "id", target}, true);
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
                if (run_capture_timeout({"nmcli", "-g", "802-11-wireless.mode", "connection", "show", "id", unescaped}, 3000, mode_out, m_rc) &&
                    m_rc == 0 && trim(mode_out) == "ap") {
                    run_sync({"nmcli", "connection", "down", "id", unescaped}, true);
                }
            }
        }
    }

    if (ip_link_exists(kApVirtualIf)) {
        if (run_sync({"iw", "dev", kApVirtualIf, "del"}, true) != 0) {
            std::string del_err;
            int del_rc = 0;
            run_capture_timeout({"pkexec", "iw", "dev", kApVirtualIf, "del"}, 60000, del_err, del_rc, true);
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
    std::cerr << "Usage: dshell-ctl hotspot-ctl {capabilities|start|stop}\n";
    return 2;
}

} // namespace dshell
