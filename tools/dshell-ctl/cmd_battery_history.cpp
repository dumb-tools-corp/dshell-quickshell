#include "commands.hpp"
#include "common.hpp"
#include "json_mini.hpp"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <ctime>
#include <iostream>
#include <string>
#include <string_view>
#include <unistd.h>
#include <utility>
#include <vector>

namespace dshell {
namespace {

long long read_ll(const fs::path& p, long long def = 0) {
    bool ok = false;
    std::string s = read_file_trimmed(p, &ok);
    if (!ok || s.empty()) return def;
    char* endp = nullptr;
    long long v = std::strtoll(s.c_str(), &endp, 10);
    return (endp && endp != s.c_str()) ? v : def;
}

fs::path find_battery_sysfs() {
    std::error_code ec;
    fs::path base("/sys/class/power_supply");
    if (!fs::exists(base, ec) || !fs::is_directory(base, ec)) return {};
    std::vector<fs::path> bats;
    for (const auto& ent : fs::directory_iterator(base, ec)) {
        std::string name = ent.path().filename().string();
        if (name.rfind("BAT", 0) == 0) bats.push_back(ent.path());
    }
    if (bats.empty()) return {};
    std::sort(bats.begin(), bats.end());
    return bats.front();
}

struct LimitBackend {
    bool supported = false;
    std::string kind = "none";
    std::string path;
    bool enabled = false;
    int limit = 80;
    bool writable = false;
    bool calibrationSupported = false;
};

LimitBackend find_limit_backend(const fs::path& bat) {
    LimitBackend res;
    std::error_code ec;
    fs::path acer("/sys/bus/wmi/drivers/acer-wmi-battery/health_mode");
    if (fs::exists(acer, ec)) {
        std::string val = read_file_trimmed(acer);
        res.supported = true;
        res.kind = "acer";
        res.path = acer.string();
        res.enabled = (val == "1");
        res.limit = 80;
        res.writable = (::access(res.path.c_str(), W_OK) == 0);
        res.calibrationSupported = fs::exists("/sys/bus/wmi/drivers/acer-wmi-battery/calibration_mode", ec);
        return res;
    }
    if (!bat.empty()) {
        fs::path thresh = bat / "charge_control_end_threshold";
        if (fs::exists(thresh, ec)) {
            int v = static_cast<int>(read_ll(thresh, 100));
            res.supported = true;
            res.kind = "threshold";
            res.path = thresh.string();
            res.enabled = (v > 0 && v <= 85);
            res.limit = (v > 0 && v <= 100) ? v : 80;
            res.writable = (::access(res.path.c_str(), W_OK) == 0);
            return res;
        }
    }
    return res;
}

struct SysfsStats {
    bool present = false;
    double energyFullWh = 0.0;
    double energyDesignWh = 0.0;
    int healthPercent = 100;
    long long cycleCount = 0;
    double powerWatts = 0.0;
    int capacity = 0;
    std::string status = "Unknown";
};

double round1(double v) { return std::round(v * 10.0) / 10.0; }

SysfsStats read_sysfs_stats(const fs::path& bat) {
    SysfsStats st;
    if (bat.empty()) return st;

    long long v_design = read_ll(bat / "voltage_min_design", 0);
    long long v_now = read_ll(bat / "voltage_now", 0);
    if (v_now == 0) v_now = v_design;

    long long e_full = read_ll(bat / "energy_full", 0);
    long long e_design = read_ll(bat / "energy_full_design", 0);
    double full_wh = 0.0;
    double design_wh = 0.0;

    if (e_full > 0) {
        full_wh = static_cast<double>(e_full) / 1e6;
        design_wh = (e_design > 0) ? (static_cast<double>(e_design) / 1e6) : full_wh;
    } else {
        long long c_full = read_ll(bat / "charge_full", 0);
        long long c_design = read_ll(bat / "charge_full_design", 0);
        long long v_ref = v_design ? v_design : (v_now ? v_now : 11400000LL);
        full_wh = (c_full > 0) ? (static_cast<double>(c_full) * static_cast<double>(v_ref) / 1e12) : 0.0;
        design_wh = (c_design > 0) ? (static_cast<double>(c_design) * static_cast<double>(v_ref) / 1e12) : full_wh;
    }

    int health = 100;
    if (design_wh > 0.1 && full_wh > 0.1) {
        int h = static_cast<int>(std::llround((full_wh / design_wh) * 100.0));
        health = std::max(1, std::min(100, h));
    }

    long long p_now = read_ll(bat / "power_now", 0);
    double watts = 0.0;
    if (p_now > 0) {
        watts = static_cast<double>(p_now) / 1e6;
    } else {
        long long cur_now = std::llabs(read_ll(bat / "current_now", 0));
        long long v_use = v_now ? v_now : v_design;
        watts = (cur_now > 0) ? (static_cast<double>(cur_now) * static_cast<double>(v_use) / 1e12) : 0.0;
    }

    bool ok_st = false;
    std::string status_str = read_file_trimmed(bat / "status", &ok_st);
    if (!ok_st || status_str.empty()) status_str = "Unknown";

    st.present = true;
    st.energyFullWh = round1(full_wh);
    st.energyDesignWh = round1(design_wh);
    st.healthPercent = health;
    st.cycleCount = read_ll(bat / "cycle_count", 0);
    st.powerWatts = round1(watts);
    st.capacity = static_cast<int>(read_ll(bat / "capacity", 0));
    st.status = std::move(status_str);
    return st;
}

std::string find_upower_battery_path() {
    std::string out;
    int rc = 0;
    if (run_capture_timeout({"upower", "-e"}, 3000, out, rc) && rc == 0) {
        size_t pos = 0;
        while (pos < out.size()) {
            size_t nl = out.find('\n', pos);
            std::string_view line = (nl == std::string_view::npos)
                ? std::string_view(out).substr(pos)
                : std::string_view(out).substr(pos, nl - pos);
            std::string t = trim(line);
            if (t.find("battery_") != std::string::npos) return t;
            if (nl == std::string_view::npos) break;
            pos = nl + 1;
        }
    }
    return "/org/freedesktop/UPower/devices/battery_BAT1";
}

struct HistoryPoint {
    long long ts = 0;
    double pct = 0.0;
    int state = 0;
};

std::vector<HistoryPoint> fetch_upower_history(const std::string& obj_path) {
    std::vector<HistoryPoint> pts;
    std::string out;
    int rc = 0;
    if (!run_capture_timeout(
            {"gdbus", "call", "--system",
             "--dest", "org.freedesktop.UPower",
             "--object-path", obj_path,
             "--method", "org.freedesktop.UPower.Device.GetHistory",
             "charge", "90000", "2000"},
            3000, out, rc) || rc != 0) {
        return pts;
    }

    size_t i = 0;
    while (i < out.size()) {
        size_t lp = out.find('(', i);
        if (lp == std::string::npos) break;
        size_t rp = out.find(')', lp + 1);
        if (rp == std::string::npos) break;
        std::string_view tup(out.data() + lp + 1, rp - (lp + 1));
        i = rp + 1;

        size_t c1 = tup.find(',');
        if (c1 == std::string_view::npos) continue;
        size_t c2 = tup.find(',', c1 + 1);
        if (c2 == std::string_view::npos) continue;

        auto parse_uint_field = [](std::string_view f, long long& val) -> bool {
            std::string s = trim(f);
            if (s.rfind("uint32 ", 0) == 0) s = trim(s.substr(7));
            if (s.empty() || !std::isdigit(static_cast<unsigned char>(s[0]))) return false;
            char* endp = nullptr;
            val = std::strtoll(s.c_str(), &endp, 10);
            return endp != s.c_str();
        };

        long long ts = 0, st = 0;
        if (!parse_uint_field(tup.substr(0, c1), ts)) continue;
        if (!parse_uint_field(tup.substr(c2 + 1), st)) continue;

        std::string mid = trim(tup.substr(c1 + 1, c2 - (c1 + 1)));
        if (mid.empty()) continue;
        char* endp = nullptr;
        double val = std::strtod(mid.c_str(), &endp);
        if (!endp || endp == mid.c_str()) continue;

        pts.push_back(HistoryPoint{ts, val, static_cast<int>(st)});
    }

    std::sort(pts.begin(), pts.end(), [](const HistoryPoint& a, const HistoryPoint& b) {
        return a.ts < b.ts;
    });
    return pts;
}

using Interval = std::pair<double, double>;

std::vector<Interval> fetch_sleep_intervals(double window_start, double now_ts) {
    std::vector<Interval> intervals;
    std::string since_arg = "@" + std::to_string(static_cast<long long>(window_start - 7200.0));
    std::string out;
    int rc = 0;
    if (!run_capture_timeout(
            {"journalctl", "--since", since_arg, "-u", "systemd-suspend.service", "-o", "short-unix", "--no-pager"},
            3000, out, rc) || rc != 0) {
        return intervals;
    }

    bool has_start = false;
    double sleep_start = 0.0;
    size_t pos = 0;
    while (pos < out.size()) {
        size_t nl = out.find('\n', pos);
        std::string_view line = (nl == std::string_view::npos)
            ? std::string_view(out).substr(pos)
            : std::string_view(out).substr(pos, nl - pos);
        pos = (nl == std::string_view::npos) ? out.size() : nl + 1;

        if (line.rfind("-- Boot ", 0) == 0) {
            has_start = false;
            continue;
        }
        size_t sp = line.find_first_of(" \t");
        if (sp == std::string_view::npos || sp == 0) continue;
        std::string ts_str(line.substr(0, sp));
        char* endp = nullptr;
        double ts = std::strtod(ts_str.c_str(), &endp);
        if (!endp || endp != ts_str.c_str() + ts_str.size() || ts > now_ts + 60.0) continue;

        if (line.find("Performing sleep operation") != std::string_view::npos ||
            line.find("Starting System Suspend") != std::string_view::npos) {
            if (!has_start) { has_start = true; sleep_start = ts; }
        } else if (line.find("System returned from sleep") != std::string_view::npos ||
                   line.find("Finished System Suspend") != std::string_view::npos) {
            if (has_start && ts > sleep_start) {
                double a = std::max(window_start, sleep_start);
                double b = std::min(now_ts, ts);
                if (b > a) intervals.emplace_back(a, b);
            }
            has_start = false;
        }
    }
    return intervals;
}

std::vector<Interval> fetch_boot_spans(double window_start, double now_ts) {
    std::vector<Interval> spans;
    std::string out;
    int rc = 0;
    if (!run_capture_timeout({"journalctl", "--list-boots", "-o", "json"}, 3000, out, rc) || rc != 0) {
        return spans;
    }
    JsonVal root;
    if (!parse_json(out, root) || !root.is_array()) return spans;

    for (const auto& b : root.arr) {
        if (!b.is_object()) continue;
        double first_us = b.get_number("first_entry", 0.0);
        double last_us = b.get_number("last_entry", 0.0);
        if (first_us <= 0.0 || last_us <= 0.0) continue;
        double s = first_us / 1e6;
        double e = last_us / 1e6;
        int idx = static_cast<int>(std::llround(b.get_number("index", -1.0)));
        if (idx == 0) e = std::max(e, now_ts);
        if (e < window_start || s > now_ts + 60.0) continue;
        double a = std::max(window_start, s);
        double z = std::min(now_ts, e);
        if (z > a) spans.emplace_back(a, z);
    }
    std::sort(spans.begin(), spans.end());
    return spans;
}

std::vector<Interval> merge_intervals(std::vector<Interval> spans) {
    std::vector<Interval> clean;
    for (const auto& iv : spans) {
        if (iv.second > iv.first) clean.push_back(iv);
    }
    std::sort(clean.begin(), clean.end());
    std::vector<Interval> merged;
    for (const auto& iv : clean) {
        if (!merged.empty() && iv.first <= merged.back().second) {
            merged.back().second = std::max(merged.back().second, iv.second);
        } else {
            merged.push_back(iv);
        }
    }
    return merged;
}

std::vector<Interval> subtract_intervals(std::vector<Interval> base_spans, const std::vector<Interval>& sub_spans) {
    for (const auto& sub : sub_spans) {
        double sa = sub.first, sb = sub.second;
        std::vector<Interval> nxt;
        for (const auto& iv : base_spans) {
            double a = iv.first, b = iv.second;
            if (sb <= a || sa >= b) {
                nxt.emplace_back(a, b);
            } else {
                if (a < sa) nxt.emplace_back(a, sa);
                if (sb < b) nxt.emplace_back(sb, b);
            }
        }
        base_spans = std::move(nxt);
    }
    return base_spans;
}

struct HourBar {
    std::string hour;
    long long level = 0;
    bool active = false;
    bool charging = false;
    bool plugged = false;
    bool hasData = false;
};

struct Summary24h {
    std::vector<HourBar> bars;
    int screenOnSeconds = 0;
    long long usedPercent = 0;
};

Summary24h build_24h_summary(const std::vector<HistoryPoint>& pts, int current_pct, const std::string& current_status) {
    long long now_ts = static_cast<long long>(std::time(nullptr));
    long long cur_hour_start = now_ts - (now_ts % 3600);
    long long first_hour_start = cur_hour_start - 23 * 3600;
    long long window_start = now_ts - 86400;

    std::vector<HistoryPoint> valid_pts;
    valid_pts.reserve(pts.size());
    for (const auto& p : pts) {
        if (!(p.pct == 0.0 && p.state == 0) && p.ts <= now_ts + 60) valid_pts.push_back(p);
    }

    double used_pct = 0.0;
    bool has_prev = false;
    long long prev_ts = 0;
    double prev_pct = 0.0;
    int prev_st = 0;

    for (const auto& p : valid_pts) {
        if (p.ts < window_start) {
            has_prev = true; prev_ts = p.ts; prev_pct = p.pct; prev_st = p.state;
            continue;
        }
        if (has_prev && p.state == 2 && prev_st == 2 && p.pct < prev_pct) {
            double dt_min = std::max(0.5, static_cast<double>(p.ts - prev_ts) / 60.0);
            double drop = prev_pct - p.pct;
            if (drop <= std::max(4.0, dt_min * 3.0)) used_pct += drop;
        }
        has_prev = true; prev_ts = p.ts; prev_pct = p.pct; prev_st = p.state;
    }

    if (has_prev && current_status == "Discharging" && prev_st == 2 && static_cast<double>(current_pct) < prev_pct) {
        double drop = prev_pct - static_cast<double>(current_pct);
        if (drop <= 15.0) used_pct += drop;
    }

    auto boot_spans = merge_intervals(fetch_boot_spans(static_cast<double>(window_start), static_cast<double>(now_ts)));
    auto sleep_spans = merge_intervals(fetch_sleep_intervals(static_cast<double>(window_start), static_cast<double>(now_ts)));

    std::vector<Interval> awake_spans;
    if (!boot_spans.empty()) {
        awake_spans = subtract_intervals(boot_spans, sleep_spans);
    } else {
        std::vector<Interval> inactive = sleep_spans;
        for (size_t i = 0; i + 1 < valid_pts.size(); ++i) {
            long long t0 = valid_pts[i].ts, t1 = valid_pts[i + 1].ts;
            if (t1 - t0 >= 2700) {
                inactive.emplace_back(static_cast<double>(std::max(window_start, t0)),
                                      static_cast<double>(std::min(now_ts, t1)));
            }
        }
        awake_spans = subtract_intervals(
            {Interval{static_cast<double>(window_start), static_cast<double>(now_ts)}},
            merge_intervals(std::move(inactive))
        );
    }

    double awake_sum = 0.0;
    for (const auto& iv : awake_spans) awake_sum += (iv.second - iv.first);
    int screen_on_secs = std::max(0, std::min(86400, static_cast<int>(std::llround(awake_sum))));

    auto awake_overlap = [&](double s, double e) -> double {
        double ov = 0.0;
        for (const auto& iv : awake_spans) {
            double lo = std::max(s, iv.first);
            double hi = std::min(e, iv.second);
            if (hi > lo) ov += (hi - lo);
        }
        return ov;
    };

    bool has_last_known = false;
    double last_known_pct = 0.0;
    int last_known_state = 0;
    for (const auto& p : valid_pts) {
        if (p.ts < first_hour_start) {
            has_last_known = true; last_known_pct = p.pct; last_known_state = p.state;
        } else {
            break;
        }
    }

    Summary24h sum;
    sum.screenOnSeconds = screen_on_secs;
    sum.usedPercent = std::llround(used_pct);
    sum.bars.reserve(24);

    for (int idx = 0; idx < 24; ++idx) {
        long long b_start = first_hour_start + static_cast<long long>(idx) * 3600;
        long long b_end = std::min(now_ts, b_start + 3600);
        long long span = std::max(1LL, b_end - b_start);

        std::vector<HistoryPoint> in_bucket;
        for (const auto& p : valid_pts) {
            if (p.ts >= b_start && p.ts < b_start + 3600) in_bucket.push_back(p);
        }

        double level = 0.0;
        bool charging = false, plugged = false, has_data = false;

        if (!in_bucket.empty()) {
            std::vector<double> sorted_p;
            sorted_p.reserve(in_bucket.size());
            for (const auto& p : in_bucket) {
                sorted_p.push_back(p.pct);
                if (p.state == 1) charging = true;
                if (p.state == 1 || p.state == 4 || p.state == 5) plugged = true;
            }
            std::sort(sorted_p.begin(), sorted_p.end());
            level = sorted_p[sorted_p.size() / 2];
            has_last_known = true;
            last_known_pct = in_bucket.back().pct;
            last_known_state = in_bucket.back().state;
            has_data = true;
        } else if (idx == 23) {
            level = static_cast<double>(current_pct);
            charging = (current_status == "Charging");
            plugged = (current_status == "Charging" || current_status == "Full" || current_status == "Not charging");
            has_data = true;
        } else {
            level = has_last_known ? last_known_pct : 0.0;
            charging = (last_known_state == 1);
            plugged = (last_known_state == 1 || last_known_state == 4 || last_known_state == 5);
            has_data = has_last_known;
        }

        if (idx == 23 && current_status == "Charging") charging = true;

        double aw = awake_overlap(static_cast<double>(b_start), static_cast<double>(b_end));
        bool active = (idx < 23) ? ((aw / static_cast<double>(span)) >= 0.25) : true;

        std::time_t tt = static_cast<std::time_t>(b_start);
        std::tm tm_local{};
        ::localtime_r(&tt, &tm_local);
        char hbuf[16];
        std::strftime(hbuf, sizeof(hbuf), "%H:00", &tm_local);

        double clamped = std::max(0.0, std::min(100.0, level));
        sum.bars.push_back(HourBar{std::string(hbuf), std::llround(clamped), active, charging, plugged, has_data});
    }

    return sum;
}

std::string fmt_num1(double v) {
    char buf[64];
    std::snprintf(buf, sizeof(buf), "%.1f", v);
    return buf;
}

} // namespace

int cmd_battery_history(int /*argc*/, char** /*argv*/) {
    fs::path bat = find_battery_sysfs();
    SysfsStats sysfs = read_sysfs_stats(bat);
    LimitBackend limit = find_limit_backend(bat);
    std::string obj_path = find_upower_battery_path();
    auto pts = fetch_upower_history(obj_path);
    Summary24h summary = build_24h_summary(pts, sysfs.capacity, sysfs.status);

    // Detect likely embedded controller (EC) fuel-gauge calibration drift:
    // when charge limiting is used/supported and the battery never hits 100%,
    // the EC conservatively under-reports energy_full / charge_full even at low cycles.
    bool calibration_suspected = false;
    if (sysfs.present && sysfs.energyDesignWh > 0.1 && sysfs.healthPercent < 95) {
        if (limit.enabled) {
            calibration_suspected = true;
        } else if (limit.supported && sysfs.cycleCount > 0 && sysfs.cycleCount <= 120 && sysfs.healthPercent <= 92) {
            calibration_suspected = true;
        }
    }

    std::string out;
    out.reserve(4096);
    out += "{\"sysfs\":{";
    out += "\"present\":" + std::string(sysfs.present ? "true" : "false") + ",";
    out += "\"energyFullWh\":" + fmt_num1(sysfs.energyFullWh) + ",";
    out += "\"energyDesignWh\":" + fmt_num1(sysfs.energyDesignWh) + ",";
    out += "\"healthPercent\":" + std::to_string(sysfs.healthPercent) + ",";
    out += "\"calibrationSuspected\":" + std::string(calibration_suspected ? "true" : "false") + ",";
    out += "\"cycleCount\":" + std::to_string(sysfs.cycleCount) + ",";
    out += "\"powerWatts\":" + fmt_num1(sysfs.powerWatts) + ",";
    out += "\"capacity\":" + std::to_string(sysfs.capacity) + ",";
    out += "\"status\":\"" + json_escape(sysfs.status) + "\"";
    out += "},\"limit\":{";
    out += "\"supported\":" + std::string(limit.supported ? "true" : "false") + ",";
    out += "\"kind\":\"" + json_escape(limit.kind) + "\",";
    out += "\"path\":\"" + json_escape(limit.path) + "\",";
    out += "\"enabled\":" + std::string(limit.enabled ? "true" : "false") + ",";
    out += "\"limit\":" + std::to_string(limit.limit) + ",";
    out += "\"writable\":" + std::string(limit.writable ? "true" : "false") + ",";
    out += "\"calibrationSupported\":" + std::string(limit.calibrationSupported ? "true" : "false");
    out += "},\"history\":[";

    for (size_t i = 0; i < summary.bars.size(); ++i) {
        if (i > 0) out += ',';
        const auto& b = summary.bars[i];
        out += "{\"hour\":\"" + json_escape(b.hour) + "\",";
        out += "\"level\":" + std::to_string(b.level) + ",";
        out += "\"active\":" + std::string(b.active ? "true" : "false") + ",";
        out += "\"charging\":" + std::string(b.charging ? "true" : "false") + ",";
        out += "\"plugged\":" + std::string(b.plugged ? "true" : "false") + ",";
        out += "\"hasData\":" + std::string(b.hasData ? "true" : "false") + "}";
    }

    out += "],\"screenOnSeconds\":" + std::to_string(summary.screenOnSeconds);
    out += ",\"usedPercent\":" + std::to_string(summary.usedPercent) + "}\n";

    std::cout << out;
    return 0;
}

} // namespace dshell
