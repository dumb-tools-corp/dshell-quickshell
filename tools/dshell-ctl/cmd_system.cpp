#include "commands.hpp"
#include "common.hpp"
#include "json_mini.hpp"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <mutex>
#include <regex>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

namespace dshell {

// ============================================================================
// dsearch-settings [get | set <dotted.key> <value>]
// ============================================================================
namespace {

size_t scan_toml_value_end(const std::string& body, size_t start) {
    const size_t n = body.size();
    size_t i = start;
    while (i < n && (body[i] == ' ' || body[i] == '\t')) ++i;
    if (i >= n) return i;

    char ch = body[i];
    if (i + 3 <= n && (body.compare(i, 3, "\"\"\"") == 0 || body.compare(i, 3, "'''") == 0)) {
        std::string delim = body.substr(i, 3);
        i += 3;
        while (i < n) {
            if (delim == "\"\"\"" && body[i] == '\\') { i += 2; continue; }
            if (i + 3 <= n && body.compare(i, 3, delim) == 0) return i + 3;
            ++i;
        }
        return n;
    }
    if (ch == '"' || ch == '\'') {
        ++i;
        while (i < n && body[i] != '\n') {
            if (ch == '"' && body[i] == '\\') { i += 2; continue; }
            if (body[i] == ch) return i + 1;
            ++i;
        }
        return i;
    }
    if (ch == '[') {
        int depth = 0;
        char in_quote = 0;
        while (i < n) {
            char c = body[i];
            if (in_quote) {
                if (in_quote == '"' && c == '\\') { i += 2; continue; }
                if (c == in_quote) in_quote = 0;
                ++i;
                continue;
            }
            if (c == '"' || c == '\'') in_quote = c;
            else if (c == '#') {
                size_t nl = body.find('\n', i);
                i = (nl == std::string::npos) ? n : nl;
                continue;
            } else if (c == '[') ++depth;
            else if (c == ']') {
                if (--depth == 0) return i + 1;
            }
            ++i;
        }
        return n;
    }
    while (i < n && body[i] != '\r' && body[i] != '\n' && body[i] != '#') ++i;
    while (i > start && (body[i - 1] == ' ' || body[i - 1] == '\t')) --i;
    return i;
}

fs::path dsearch_config_path() {
    std::string xdg_cfg = get_env_str("XDG_CONFIG_HOME");
    return xdg_cfg.empty()
        ? fs::path(expand_home("~/.config/dsearch/config.toml"))
        : (fs::path(xdg_cfg) / "dsearch" / "config.toml");
}

std::string format_json_scalar_toml(const JsonVal& v) {
    if (v.is_bool()) return v.b ? "true" : "false";
    if (v.is_number()) {
        char buf[64];
        if (std::floor(v.num) == v.num && std::abs(v.num) < 1e15) {
            std::snprintf(buf, sizeof(buf), "%.0f", v.num);
        } else {
            std::snprintf(buf, sizeof(buf), "%.6f", v.num);
            std::string s(buf);
            while (s.size() > 1 && s.back() == '0' && s[s.size() - 2] != '.') s.pop_back();
            return s;
        }
        return buf;
    }
    if (v.is_string()) return "\"" + json_escape(v.str) + "\"";
    return "\"\"";
}

std::string format_json_toml(const JsonVal& v) {
    if (v.is_array()) {
        if (v.arr.empty()) return "[]";
        std::string out = "[\n";
        for (const auto& item : v.arr) {
            out += "    " + format_json_scalar_toml(item) + ",\n";
        }
        out += "]";
        return out;
    }
    return format_json_scalar_toml(v);
}

bool update_toml_key(const std::string& section, const std::string& key, const std::string& raw_toml_value) {
    fs::path cfg_path = dsearch_config_path();
    std::error_code ec;
    fs::create_directories(cfg_path.parent_path(), ec);
    if (!fs::exists(cfg_path, ec) && get_env_str("XDG_CONFIG_HOME").empty()) {
        (void)run_sync({"dsearch", "config", "init"}, true);
    }

    std::string text;
    if (fs::exists(cfg_path, ec)) {
        std::ifstream in(cfg_path);
        std::ostringstream ss;
        ss << in.rdbuf();
        text = ss.str();
    }

    auto escape_regex = [](const std::string& s) {
        std::string out;
        for (char c : s) {
            if (std::string(".^$|()[]{}*+?\\").find(c) != std::string::npos) out.push_back('\\');
            out.push_back(c);
        }
        return out;
    };

    std::regex sec_re("(^|\\n)\\[" + escape_regex(section) + "\\]([ \\t]*#[^\\n]*)?[ \\t]*(?=\\n|$)");
    std::smatch sm;
    if (!std::regex_search(text, sm, sec_re)) {
        if (!text.empty() && text.back() != '\n') text.push_back('\n');
        text += "\n[" + section + "]\n" + key + " = " + raw_toml_value + "\n";
    } else {
        size_t sec_start = static_cast<size_t>(sm.position() + sm.length());
        std::string tail = text.substr(sec_start);
        std::regex next_sec_re("\\n\\[[^\\]]+\\]([ \\t]*#[^\\n]*)?[ \\t]*(?=\\n|$)");
        std::smatch nsm;
        size_t sec_end = std::regex_search(tail, nsm, next_sec_re)
            ? (sec_start + static_cast<size_t>(nsm.position()))
            : text.size();
        std::string body = text.substr(sec_start, sec_end - sec_start);

        std::regex key_re("(^|\\n)([ \\t]*" + escape_regex(key) + "[ \\t]*=[ \\t]*)");
        std::smatch km;
        std::string new_body;
        if (std::regex_search(body, km, key_re)) {
            size_t line_start = static_cast<size_t>(km.position()) + (km[1].length());
            size_t val_start = static_cast<size_t>(km.position() + km.length());
            size_t val_end = scan_toml_value_end(body, val_start);
            new_body = body.substr(0, line_start) + key + " = " + raw_toml_value + body.substr(val_end);
        } else {
            std::string prefix = (body.empty() || body.back() == '\n') ? "" : "\n";
            new_body = body + prefix + key + " = " + raw_toml_value + "\n";
        }
        text = text.substr(0, sec_start) + new_body + text.substr(sec_end);
    }

    return atomic_write_bytes(cfg_path, text);
}

void print_dsearch_effective() {
    if (!command_exists("dsearch")) {
        std::cout << "{\"error\":\"dsearch binary not found\"}\n";
        return;
    }
    std::string out;
    int code = -1;
    if (!run_capture_timeout({"dsearch", "config", "show"}, 10000, out, code)) {
        std::cout << "{\"error\":\"dsearch config show timed out\"}\n";
        return;
    }
    if (code != 0 || trim(out).empty()) {
        std::cout << "{\"error\":\"dsearch config show failed\"}\n";
        return;
    }
    bool include_hidden = false;
    int default_limit = 20;
    int scan_max_depth = 6;
    std::vector<std::string> excluded_extensions;
    bool embeddings_enabled = false;
    bool images_ocr = true;
    bool images_captions = false;
    bool pdf_enabled = true;
    bool pause_on_battery = true;

    JsonVal root;
    if (parse_json(out, root) && root.is_object()) {
        const JsonVal* settings = root.get("settings");
        const JsonVal* search = (settings && settings->is_object()) ? settings->get("search") : nullptr;
        const JsonVal* indexing = (settings && settings->is_object()) ? settings->get("indexing") : nullptr;
        const JsonVal* images = (indexing && indexing->is_object()) ? indexing->get("images") : nullptr;
        const JsonVal* pdf = (indexing && indexing->is_object()) ? indexing->get("pdf") : nullptr;
        const JsonVal* resources = (settings && settings->is_object()) ? settings->get("resources") : nullptr;

        auto obj_bool = [](const JsonVal* o, const char* k, bool def) -> bool {
            return (o && o->is_object()) ? o->get_bool(k, def) : def;
        };
        auto obj_int = [](const JsonVal* o, const char* k, int def) -> int {
            return (o && o->is_object()) ? static_cast<int>(o->get_number(k, def)) : def;
        };

        include_hidden = obj_bool(search, "include_hidden", include_hidden);
        default_limit = obj_int(search, "default_limit", default_limit);
        scan_max_depth = obj_int(search, "scan_max_depth", scan_max_depth);
        embeddings_enabled = obj_bool(indexing, "embeddings_enabled", embeddings_enabled);
        images_ocr = obj_bool(images, "ocr", images_ocr);
        images_captions = obj_bool(images, "captions", images_captions);
        pdf_enabled = obj_bool(pdf, "enabled", pdf_enabled);
        pause_on_battery = obj_bool(resources, "pause_on_battery", pause_on_battery);
        if (search && search->is_object()) {
            if (const JsonVal* ex = search->get("excluded_extensions"); ex && ex->is_array()) {
                for (const auto& item : ex->arr) {
                    if (item.is_string()) excluded_extensions.push_back(item.str);
                }
            }
        }
    } else {
        // Parse TOML output from `dsearch config show`
        std::string section;
        std::istringstream iss(out);
        std::string line;
        while (std::getline(iss, line)) {
            std::string t = trim(line);
            if (t.empty() || t[0] == '#') continue;
            if (t.front() == '[' && t.back() == ']') {
                section = trim(t.substr(1, t.size() - 2));
                continue;
            }
            size_t eq = t.find('=');
            if (eq == std::string::npos) continue;
            std::string k = trim(t.substr(0, eq));
            std::string v = trim(t.substr(eq + 1));
            std::string full = section.empty() ? k : (section + "." + k);
            if (!v.empty() && v.front() == '[') {
                std::string body = v;
                while (body.find(']') == std::string::npos && std::getline(iss, line)) {
                    body += " " + trim(line);
                }
                if (full == "search.excluded_extensions") {
                    size_t pos = 0;
                    while ((pos = body.find('"', pos)) != std::string::npos) {
                        size_t end = body.find('"', pos + 1);
                        if (end == std::string::npos) break;
                        excluded_extensions.push_back(body.substr(pos + 1, end - pos - 1));
                        pos = end + 1;
                    }
                }
                continue;
            }
            auto as_bool = [&](bool& dst) {
                if (v == "true") dst = true;
                else if (v == "false") dst = false;
            };
            auto as_int = [&](int& dst) {
                int parsed = 0;
                if (parse_int_safe(v, parsed)) dst = parsed;
            };
            if (full == "search.include_hidden") as_bool(include_hidden);
            else if (full == "search.default_limit") as_int(default_limit);
            else if (full == "search.scan_max_depth") as_int(scan_max_depth);
            else if (full == "indexing.embeddings_enabled") as_bool(embeddings_enabled);
            else if (full == "indexing.images.ocr") as_bool(images_ocr);
            else if (full == "indexing.images.captions") as_bool(images_captions);
            else if (full == "indexing.pdf.enabled") as_bool(pdf_enabled);
            else if (full == "resources.pause_on_battery") as_bool(pause_on_battery);
        }
    }

    std::string excl_arr = "[";
    for (size_t i = 0; i < excluded_extensions.size(); ++i) {
        if (i > 0) excl_arr += ",";
        excl_arr += "\"" + json_escape(excluded_extensions[i]) + "\"";
    }
    excl_arr += "]";

    std::cout << "{"
              << "\"include_hidden\":" << (include_hidden ? "true" : "false") << ","
              << "\"default_limit\":" << default_limit << ","
              << "\"scan_max_depth\":" << scan_max_depth << ","
              << "\"excluded_extensions\":" << excl_arr << ","
              << "\"embeddings_enabled\":" << (embeddings_enabled ? "true" : "false") << ","
              << "\"images_ocr\":" << (images_ocr ? "true" : "false") << ","
              << "\"images_captions\":" << (images_captions ? "true" : "false") << ","
              << "\"pdf_enabled\":" << (pdf_enabled ? "true" : "false") << ","
              << "\"pause_on_battery\":" << (pause_on_battery ? "true" : "false")
              << "}\n";
}

} // namespace

int cmd_dsearch_settings(int argc, char** argv) {
    if (argc < 1 || std::string_view(argv[0]) == "get") {
        print_dsearch_effective();
        return 0;
    }
    if (std::string_view(argv[0]) == "toml-set" && argc >= 3) {
        std::string dotted = argv[1];
        size_t dot = dotted.rfind('.');
        if (dot == std::string::npos || dot == 0 || dot + 1 >= dotted.size()) {
            std::cerr << "Invalid dotted key: " << dotted << "\n";
            return 1;
        }
        JsonVal jv;
        JsonParser jp(argv[2]);
        if (!jp.parse(jv)) {
            std::cerr << "Invalid JSON value\n";
            return 1;
        }
        std::string sec = dotted.substr(0, dot);
        std::string key = dotted.substr(dot + 1);
        if (!update_toml_key(sec, key, format_json_toml(jv))) {
            std::cerr << "Failed to write " << dsearch_config_path() << "\n";
            return 1;
        }
        std::cout << "{\"ok\":true}\n";
        return 0;
    }
    if (std::string_view(argv[0]) == "set" && argc >= 3) {
        std::string dotted = argv[1];
        std::string val = argv[2];

        if (dotted == "search.excluded_extensions") {
            std::vector<std::string> clean;
            std::string cur;
            for (char c : val) {
                if (c == '[' || c == ']' || c == '"' || c == '\'' || c == ',' || std::isspace(static_cast<unsigned char>(c))) {
                    if (!cur.empty()) {
                        while (!cur.empty() && cur.front() == '.') cur.erase(cur.begin());
                        cur = to_lower(cur);
                        if (!cur.empty() && std::find(clean.begin(), clean.end(), cur) == clean.end()) clean.push_back(cur);
                        cur.clear();
                    }
                } else {
                    cur.push_back(c);
                }
            }
            if (!cur.empty()) {
                while (!cur.empty() && cur.front() == '.') cur.erase(cur.begin());
                cur = to_lower(cur);
                if (!cur.empty() && std::find(clean.begin(), clean.end(), cur) == clean.end()) clean.push_back(cur);
            }
            std::string arr = "[]";
            if (!clean.empty()) {
                arr = "[\n";
                for (const auto& e : clean) arr += "    \"" + json_escape(e) + "\",\n";
                arr += "]";
            }
            update_toml_key("search", "excluded_extensions", arr);
            print_dsearch_effective();
            return 0;
        }

        std::string set_out;
        int rc = -1;
        if (!run_capture_timeout({"dsearch", "config", "set", dotted, val}, 10000, set_out, rc, true)) rc = 1;
        if (rc != 0) {
            size_t dot = dotted.rfind('.');
            if (dot != std::string::npos) {
                std::string sec = dotted.substr(0, dot);
                std::string key = dotted.substr(dot + 1);
                std::string low = to_lower(val);
                std::string toml_v;
                bool is_int = !val.empty() && std::all_of(val.begin() + (val[0] == '-' ? 1 : 0), val.end(),
                    [](unsigned char c) { return std::isdigit(c); });
                if (low == "true" || low == "false") toml_v = low;
                else if (is_int) toml_v = val;
                else toml_v = "\"" + json_escape(val) + "\"";
                update_toml_key(sec, key, toml_v);
            }
        }
        print_dsearch_effective();
        return 0;
    }
    return 1;
}

// ============================================================================
// fetch-stocks <SYM1> [SYM2 ...]
// ============================================================================
namespace {

struct StockRow {
    bool ok = false;
    std::string symbol, name, currency;
    double price = 0.0, change = 0.0, pct = 0.0;
    std::vector<double> spark;
};

double round2(double v) { return std::round(v * 100.0) / 100.0; }

StockRow fetch_one_stock(const std::string& sym) {
    StockRow row;
    std::string payload;
    const char* hosts[] = {"query1.finance.yahoo.com", "query2.finance.yahoo.com"};
    for (const char* host : hosts) {
        std::string url = std::string("https://") + host + "/v8/finance/chart/" + url_encode(sym) + "?range=5d&interval=1d";
        std::string out;
        int code = -1;
        if (run_capture_timeout({"curl", "-fsSL", "--max-time", "6", "-A", "Mozilla/5.0", url}, 7000, out, code) && code == 0 && !out.empty()) {
            payload = std::move(out);
            break;
        }
    }
    if (payload.empty()) return row;

    auto find_num = [&](const std::string& key, double& out_val) -> bool {
        std::regex re("\"" + key + "\"\\s*:\\s*(-?\\d+(?:\\.\\d+)?)");
        std::smatch m;
        if (std::regex_search(payload, m, re)) {
            out_val = std::strtod(m[1].str().c_str(), nullptr);
            return true;
        }
        return false;
    };
    auto find_str = [&](const std::string& key, const std::string& def) -> std::string {
        std::regex re("\"" + key + "\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)\"");
        std::smatch m;
        return std::regex_search(payload, m, re) ? m[1].str() : def;
    };

    double price = 0.0;
    if (!find_num("regularMarketPrice", price)) return row;
    double prev = price;
    if (!find_num("chartPreviousClose", prev)) (void)find_num("previousClose", prev);

    row.ok = true;
    row.symbol = find_str("symbol", sym);
    row.name = find_str("shortName", find_str("longName", sym));
    row.currency = find_str("currency", "USD");
    row.price = round2(price);
    row.change = round2(price - prev);
    row.pct = round2(prev > 0.0 ? ((price - prev) / prev * 100.0) : 0.0);

    std::regex close_re("\"close\"\\s*:\\s*\\[([^\\]]*)\\]");
    std::smatch cm;
    if (std::regex_search(payload, cm, close_re)) {
        std::string arr = cm[1].str();
        std::regex num_re("-?\\d+(?:\\.\\d+)?");
        for (std::sregex_iterator it(arr.begin(), arr.end(), num_re), end; it != end; ++it) {
            row.spark.push_back(round2(std::strtod(it->str().c_str(), nullptr)));
        }
    }
    if (row.spark.empty() || row.spark.back() != row.price) row.spark.push_back(row.price);
    if (row.spark.size() > 8) row.spark.erase(row.spark.begin(), row.spark.end() - 8);
    return row;
}

} // namespace

int cmd_fetch_stocks(int argc, char** argv) {
    std::vector<std::string> symbols;
    for (int i = 0; i < argc; ++i) {
        std::istringstream iss(argv[i]);
        std::string part;
        while (std::getline(iss, part, ',')) {
            std::string s = trim(part);
            for (char& c : s) c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));
            if (!s.empty() && std::find(symbols.begin(), symbols.end(), s) == symbols.end()) {
                symbols.push_back(s);
            }
        }
    }
    if (symbols.size() > 8) symbols.resize(8);
    if (symbols.empty()) {
        std::cout << "{\"ok\":false,\"rows\":[]}\n";
        return 0;
    }

    std::vector<StockRow> results(symbols.size());
    std::vector<std::thread> threads;
    for (size_t i = 0; i < symbols.size(); ++i) {
        threads.emplace_back([&, i]() { results[i] = fetch_one_stock(symbols[i]); });
    }
    for (auto& t : threads) t.join();

    std::vector<StockRow> rows;
    for (auto& r : results) if (r.ok) rows.push_back(std::move(r));

    std::cout << "{\"ok\":" << (rows.empty() ? "false" : "true") << ",\"rows\":[";
    for (size_t i = 0; i < rows.size(); ++i) {
        const auto& r = rows[i];
        if (i) std::cout << ",";
        char nbuf[128];
        std::snprintf(nbuf, sizeof(nbuf), "%.2f", r.price);
        std::string p_str(nbuf);
        std::snprintf(nbuf, sizeof(nbuf), "%.2f", r.change);
        std::string c_str(nbuf);
        std::snprintf(nbuf, sizeof(nbuf), "%.2f", r.pct);
        std::string pct_str(nbuf);
        std::cout << "{\"symbol\":\"" << json_escape(r.symbol) << "\","
                  << "\"name\":\"" << json_escape(r.name) << "\","
                  << "\"currency\":\"" << json_escape(r.currency) << "\","
                  << "\"price\":" << p_str << ","
                  << "\"change\":" << c_str << ","
                  << "\"pct\":" << pct_str << ",\"spark\":[";
        for (size_t j = 0; j < r.spark.size(); ++j) {
            if (j) std::cout << ",";
            std::snprintf(nbuf, sizeof(nbuf), "%.2f", r.spark[j]);
            std::cout << nbuf;
        }
        std::cout << "]}";
    }
    std::cout << "]}\n";
    return 0;
}

} // namespace dshell
