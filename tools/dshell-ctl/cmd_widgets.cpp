#include "commands.hpp"
#include "common.hpp"
#include "json_mini.hpp"

#include <sqlite3.h>

#include <algorithm>
#include <array>
#include <cctype>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <filesystem>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <map>
#include <regex>
#include <set>
#include <sstream>
#include <string>
#include <string_view>
#include <sys/statvfs.h>
#include <vector>

namespace dshell {
namespace {

namespace fs = std::filesystem;

// ---------------------------------------------------------------------------
// Minimal self-contained SHA-256 (zero external crypto dependencies)
// ---------------------------------------------------------------------------
class Sha256 {
public:
    Sha256() { reset(); }

    void reset() {
        h_ = {0x6a09e667u, 0xbb67ae85u, 0x3c6ef372u, 0xa54ff53au,
              0x510e527fu, 0x9b05688cu, 0x1f83d9abu, 0x5be0cd19u};
        total_bits_ = 0;
        buf_len_ = 0;
    }

    void update(const uint8_t* data, size_t len) {
        for (size_t i = 0; i < len; ++i) {
            buf_[buf_len_++] = data[i];
            if (buf_len_ == 64) {
                compress(buf_.data());
                total_bits_ += 512;
                buf_len_ = 0;
            }
        }
    }

    void update(std::string_view sv) {
        update(reinterpret_cast<const uint8_t*>(sv.data()), sv.size());
    }

    std::string hex_digest() {
        uint64_t final_bits = total_bits_ + static_cast<uint64_t>(buf_len_) * 8u;
        buf_[buf_len_++] = 0x80u;
        if (buf_len_ > 56) {
            while (buf_len_ < 64) buf_[buf_len_++] = 0;
            compress(buf_.data());
            buf_len_ = 0;
        }
        while (buf_len_ < 56) buf_[buf_len_++] = 0;
        for (int i = 7; i >= 0; --i) {
            buf_[buf_len_++] = static_cast<uint8_t>((final_bits >> (i * 8)) & 0xFFu);
        }
        compress(buf_.data());

        char out[65];
        for (int i = 0; i < 8; ++i) {
            std::snprintf(out + i * 8, 9, "%08x", h_[static_cast<size_t>(i)]);
        }
        out[64] = '\0';
        return std::string(out);
    }

private:
    static inline uint32_t rotr(uint32_t x, uint32_t n) { return (x >> n) | (x << (32u - n)); }

    void compress(const uint8_t block[64]) {
        static constexpr uint32_t k[64] = {
            0x428a2f98u, 0x71374491u, 0xb5c0fbcfu, 0xe9b5dba5u, 0x3956c25bu, 0x59f111f1u, 0x923f82a4u, 0xab1c5ed5u,
            0xd807aa98u, 0x12835b01u, 0x243185beu, 0x550c7dc3u, 0x72be5d74u, 0x80deb1feu, 0x9bdc06a7u, 0xc19bf174u,
            0xe49b69c1u, 0xefbe4786u, 0x0fc19dc6u, 0x240ca1ccu, 0x2de92c6fu, 0x4a7484aau, 0x5cb0a9dcu, 0x76f988dau,
            0x983e5152u, 0xa831c66du, 0xb00327c8u, 0xbf597fc7u, 0xc6e00bf3u, 0xd5a79147u, 0x06ca6351u, 0x14292967u,
            0x27b70a85u, 0x2e1b2138u, 0x4d2c6dfcu, 0x53380d13u, 0x650a7354u, 0x766a0abbu, 0x81c2c92eu, 0x92722c85u,
            0xa2bfe8a1u, 0xa81a664bu, 0xc24b8b70u, 0xc76c51a3u, 0xd192e819u, 0xd6990624u, 0xf40e3585u, 0x106aa070u,
            0x19a4c116u, 0x1e376c08u, 0x2748774cu, 0x34b0bcb5u, 0x391c0cb3u, 0x4ed8aa4au, 0x5b9cca4fu, 0x682e6ff3u,
            0x748f82eeu, 0x78a5636fu, 0x84c87814u, 0x8cc70208u, 0x90befffa,  0xa4506cebu, 0xbef9a3f7u, 0xc67178f2u
        };

        uint32_t w[64];
        for (int i = 0; i < 16; ++i) {
            w[i] = (static_cast<uint32_t>(block[i * 4]) << 24) |
                   (static_cast<uint32_t>(block[i * 4 + 1]) << 16) |
                   (static_cast<uint32_t>(block[i * 4 + 2]) << 8) |
                   (static_cast<uint32_t>(block[i * 4 + 3]));
        }
        for (int i = 16; i < 64; ++i) {
            uint32_t s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
            uint32_t s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
            w[i] = w[i - 16] + s0 + w[i - 7] + s1;
        }

        uint32_t a = h_[0], b = h_[1], c = h_[2], d = h_[3];
        uint32_t e = h_[4], f = h_[5], g = h_[6], hh = h_[7];

        for (int i = 0; i < 64; ++i) {
            uint32_t S1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
            uint32_t ch = (e & f) ^ ((~e) & g);
            uint32_t t1 = hh + S1 + ch + k[i] + w[i];
            uint32_t S0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
            uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
            uint32_t t2 = S0 + maj;

            hh = g; g = f; f = e; e = d + t1;
            d = c; c = b; b = a; a = t1 + t2;
        }

        h_[0] += a; h_[1] += b; h_[2] += c; h_[3] += d;
        h_[4] += e; h_[5] += f; h_[6] += g; h_[7] += hh;
    }

    std::array<uint32_t, 8> h_{};
    std::array<uint8_t, 64> buf_{};
    uint64_t total_bits_ = 0;
    size_t buf_len_ = 0;
};

std::string sha256_str(std::string_view sv) {
    Sha256 h;
    h.update(sv);
    return h.hex_digest();
}

// ---------------------------------------------------------------------------
// JSON serializer for JsonVal
// ---------------------------------------------------------------------------
std::string json_stringify(const JsonVal& v) {
    switch (v.type) {
        case JsonVal::Type::Null: return "null";
        case JsonVal::Type::Bool: return v.b ? "true" : "false";
        case JsonVal::Type::Number: {
            char buf[64];
            if (std::floor(v.num) == v.num && std::abs(v.num) < 1e15) {
                std::snprintf(buf, sizeof(buf), "%.0f", v.num);
            } else {
                std::snprintf(buf, sizeof(buf), "%g", v.num);
            }
            return buf;
        }
        case JsonVal::Type::String:
            return "\"" + json_escape(v.str) + "\"";
        case JsonVal::Type::Array: {
            std::string out = "[";
            for (size_t i = 0; i < v.arr.size(); ++i) {
                if (i > 0) out.push_back(',');
                out += json_stringify(v.arr[i]);
            }
            out.push_back(']');
            return out;
        }
        case JsonVal::Type::Object: {
            std::string out = "{";
            bool first = true;
            for (const auto& [k, val] : v.obj) {
                if (!first) out.push_back(',');
                first = false;
                out += "\"" + json_escape(k) + "\":" + json_stringify(val);
            }
            out.push_back('}');
            return out;
        }
    }
    return "null";
}

std::string json_str_array(const std::vector<std::string>& arr) {
    std::string out = "[";
    for (size_t i = 0; i < arr.size(); ++i) {
        if (i > 0) out.push_back(',');
        out += "\"" + json_escape(arr[i]) + "\"";
    }
    out.push_back(']');
    return out;
}

// ---------------------------------------------------------------------------
// Paths & file utilities
// ---------------------------------------------------------------------------
fs::path widget_data_root() {
    std::string xdg = trim(get_env_str("XDG_DATA_HOME"));
    if (!xdg.empty()) return fs::path(xdg) / "quickshell";
    return fs::path(get_env_str("HOME", "/tmp")) / ".local" / "share" / "quickshell";
}

fs::path widget_db_path() {
    std::string override_db = trim(get_env_str("DSHELL_WIDGET_DB"));
    if (!override_db.empty()) return fs::path(override_db);
    return widget_data_root() / "widgets.db";
}

fs::path default_widgets_dir() {
    return widget_data_root() / "widgets";
}

fs::path default_builtin_widgets_dir() {
    std::string xdg = trim(get_env_str("XDG_CONFIG_HOME"));
    fs::path cfg = xdg.empty() ? (fs::path(get_env_str("HOME", "/tmp")) / ".config") : fs::path(xdg);
    return cfg / "quickshell" / "widgets" / "builtin";
}

bool read_file_raw(const fs::path& p, std::string& out) {
    std::ifstream in(p, std::ios::binary);
    if (!in) return false;
    std::ostringstream ss;
    ss << in.rdbuf();
    out = ss.str();
    return true;
}

bool is_valid_widget_id(const std::string& id) {
    if (id.empty() || id.size() > 64) return false;
    unsigned char first = static_cast<unsigned char>(id[0]);
    if (!std::isalnum(first)) return false;
    for (unsigned char c : id) {
        if (!(std::isalnum(c) || c == '-' || c == '_')) return false;
    }
    return true;
}

bool is_valid_perm_id(const std::string& p) {
    if (p.empty() || p.size() > 64) return false;
    for (unsigned char c : p) {
        if (!(std::isalnum(c) || c == '_' || c == '.' || c == '-')) return false;
    }
    return true;
}

// Resolve a manifest-relative filename strictly inside `pkg_root` (no path traversal).
bool resolve_pkg_file(const fs::path& pkg_root, const std::string& rel, fs::path& out_path) {
    std::string r = trim(rel);
    if (r.empty()) return false;
    if (r[0] == '/' || r.find("..") != std::string::npos) return false;
    std::error_code ec;
    fs::path canon_root = fs::weakly_canonical(pkg_root, ec);
    if (ec) return false;
    fs::path candidate = fs::weakly_canonical(canon_root / r, ec);
    if (ec) return false;
    std::string root_s = canon_root.string();
    std::string cand_s = candidate.string();
    if (root_s.empty() || cand_s.rfind(root_s, 0) != 0) return false;
    if (cand_s.size() > root_s.size() && cand_s[root_s.size()] != '/') return false;
    if (!fs::is_regular_file(candidate, ec)) return false;
    out_path = candidate;
    return true;
}

std::vector<std::string> split_csv(const std::string& raw) {
    std::vector<std::string> out;
    size_t start = 0;
    while (start <= raw.size()) {
        size_t pos = raw.find(',', start);
        std::string tok = trim(pos == std::string::npos ? raw.substr(start) : raw.substr(start, pos - start));
        if (!tok.empty()) out.push_back(tok);
        if (pos == std::string::npos) break;
        start = pos + 1;
    }
    return out;
}

int64_t now_epoch() {
    return static_cast<int64_t>(std::time(nullptr));
}

// ---------------------------------------------------------------------------
// Static QML Audit (comment-stripped pattern scan)
// ---------------------------------------------------------------------------
std::string strip_qml_comments(const std::string& src) {
    std::string out;
    out.reserve(src.size());
    bool in_str = false;
    char quote = 0;
    bool in_line_comment = false;
    bool in_block_comment = false;
    for (size_t i = 0; i < src.size(); ++i) {
        char c = src[i];
        char next = (i + 1 < src.size()) ? src[i + 1] : '\0';
        if (in_line_comment) {
            if (c == '\n') {
                in_line_comment = false;
                out.push_back('\n');
            }
            continue;
        }
        if (in_block_comment) {
            if (c == '*' && next == '/') {
                in_block_comment = false;
                ++i;
            }
            continue;
        }
        if (in_str) {
            out.push_back(c);
            if (c == '\\' && i + 1 < src.size()) {
                out.push_back(src[++i]);
            } else if (c == quote) {
                in_str = false;
            }
            continue;
        }
        if (c == '"' || c == '\'') {
            in_str = true;
            quote = c;
            out.push_back(c);
            continue;
        }
        if (c == '/' && next == '/') {
            in_line_comment = true;
            ++i;
            continue;
        }
        if (c == '/' && next == '*') {
            in_block_comment = true;
            ++i;
            continue;
        }
        out.push_back(c);
    }
    return out;
}

std::vector<std::string> audit_qml_sources(const std::vector<std::string>& sources) {
    std::set<std::string> flags;
    static const std::regex re_io(R"(import\s+Quickshell\.Io\b)");
    static const std::regex re_proc(R"(\bProcess\s*\{)");
    static const std::regex re_fileview(R"(\bFileView\s*\{)");
    static const std::regex re_exec(R"(\bexecDetached\s*\()");
    static const std::regex re_openurl(R"(Qt\.openUrlExternally\s*\()");

    for (const auto& raw : sources) {
        std::string clean = strip_qml_comments(raw);
        if (std::regex_search(clean, re_io)) flags.insert("quickshell_io");
        if (std::regex_search(clean, re_proc)) flags.insert("direct_process");
        if (std::regex_search(clean, re_fileview)) flags.insert("direct_fileview");
        if (std::regex_search(clean, re_exec)) flags.insert("exec_detached");
        if (std::regex_search(clean, re_openurl)) flags.insert("open_url_externally");
    }
    return std::vector<std::string>(flags.begin(), flags.end());
}

// ---------------------------------------------------------------------------
// SQLite RAII wrappers
// ---------------------------------------------------------------------------
class SqliteDb {
public:
    SqliteDb() = default;
    ~SqliteDb() { close(); }
    SqliteDb(const SqliteDb&) = delete;
    SqliteDb& operator=(const SqliteDb&) = delete;

    bool open(const fs::path& path, std::string& err) {
        std::error_code ec;
        if (!path.parent_path().empty()) {
            fs::create_directories(path.parent_path(), ec);
        }
        if (sqlite3_open(path.c_str(), &db_) != SQLITE_OK) {
            err = db_ ? sqlite3_errmsg(db_) : "Failed to open SQLite database";
            close();
            return false;
        }
        sqlite3_busy_timeout(db_, 3000);
        if (!exec("PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA foreign_keys=ON;", err)) {
            close();
            return false;
        }
        static constexpr const char* kSchemaSql = R"SQL(
CREATE TABLE IF NOT EXISTS widgets (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    category TEXT NOT NULL DEFAULT 'Utilities',
    icon TEXT NOT NULL DEFAULT '󰕮',
    version TEXT NOT NULL DEFAULT '1.0.0',
    source TEXT NOT NULL DEFAULT 'user',
    path TEXT NOT NULL,
    entry_qml TEXT NOT NULL DEFAULT 'Widget.qml',
    settings_qml TEXT NOT NULL DEFAULT '',
    setup_hook TEXT NOT NULL DEFAULT '',
    geometry_json TEXT NOT NULL DEFAULT '{}',
    schema_json TEXT NOT NULL DEFAULT '[]',
    manifest_sha256 TEXT NOT NULL DEFAULT '',
    qml_sha256 TEXT NOT NULL DEFAULT '',
    audit_flags_json TEXT NOT NULL DEFAULT '[]',
    status TEXT NOT NULL DEFAULT 'pending',
    installed_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS widget_permissions (
    widget_id TEXT NOT NULL REFERENCES widgets(id) ON DELETE CASCADE,
    permission TEXT NOT NULL,
    scope TEXT NOT NULL DEFAULT '[]',
    reason TEXT NOT NULL DEFAULT '',
    state TEXT NOT NULL DEFAULT 'pending',
    updated_at INTEGER NOT NULL,
    PRIMARY KEY (widget_id, permission)
);

CREATE TABLE IF NOT EXISTS widget_kv (
    widget_id TEXT NOT NULL REFERENCES widgets(id) ON DELETE CASCADE,
    namespace TEXT NOT NULL,
    key TEXT NOT NULL,
    value_json TEXT NOT NULL,
    updated_at INTEGER NOT NULL,
    PRIMARY KEY (widget_id, namespace, key)
);
)SQL";
        if (!exec(kSchemaSql, err)) {
            close();
            return false;
        }
        return true;
    }

    bool open_readonly(const fs::path& path, std::string& err) {
        std::error_code ec;
        if (!fs::is_regular_file(path, ec)) {
            return open(path, err);
        }
        if (sqlite3_open_v2(path.c_str(), &db_, SQLITE_OPEN_READONLY, nullptr) != SQLITE_OK) {
            err = db_ ? sqlite3_errmsg(db_) : "Failed to open SQLite database read-only";
            close();
            return false;
        }
        sqlite3_busy_timeout(db_, 3000);
        return true;
    }

    bool exec(const char* sql, std::string& err) {
        char* msg = nullptr;
        int rc = sqlite3_exec(db_, sql, nullptr, nullptr, &msg);
        if (rc != SQLITE_OK) {
            err = msg ? msg : sqlite3_errmsg(db_);
            if (msg) sqlite3_free(msg);
            return false;
        }
        return true;
    }

    sqlite3* raw() const { return db_; }

    void close() {
        if (db_) {
            sqlite3_close(db_);
            db_ = nullptr;
        }
    }

private:
    sqlite3* db_ = nullptr;
};

class Stmt {
public:
    Stmt() = default;
    ~Stmt() { reset_handle(); }
    Stmt(const Stmt&) = delete;
    Stmt& operator=(const Stmt&) = delete;

    bool prepare(sqlite3* db, const char* sql, std::string& err) {
        reset_handle();
        if (sqlite3_prepare_v2(db, sql, -1, &st_, nullptr) != SQLITE_OK) {
            err = sqlite3_errmsg(db);
            return false;
        }
        return true;
    }

    void bind_text(int idx, const std::string& s) {
        sqlite3_bind_text(st_, idx, s.c_str(), static_cast<int>(s.size()), SQLITE_TRANSIENT);
    }

    void bind_int64(int idx, int64_t v) {
        sqlite3_bind_int64(st_, idx, v);
    }

    int step() { return sqlite3_step(st_); }
    void reset() { sqlite3_reset(st_); sqlite3_clear_bindings(st_); }

    std::string col_text(int idx) const {
        const unsigned char* p = sqlite3_column_text(st_, idx);
        return p ? std::string(reinterpret_cast<const char*>(p)) : "";
    }

    int64_t col_int64(int idx) const { return sqlite3_column_int64(st_, idx); }
    sqlite3_stmt* raw() const { return st_; }

private:
    void reset_handle() {
        if (st_) {
            sqlite3_finalize(st_);
            st_ = nullptr;
        }
    }
    sqlite3_stmt* st_ = nullptr;
};

// ---------------------------------------------------------------------------
// Data models
// ---------------------------------------------------------------------------
struct PermSpec {
    std::string id;
    std::string scope_json = "[]";
    std::string reason;
    std::string state = "pending";
};

struct WidgetRecord {
    std::string id;
    std::string name;
    std::string description;
    std::string category = "Utilities";
    std::string icon = "󰕮";
    std::string version = "1.0.0";
    std::string source = "user";
    std::string path;
    std::string entry_qml = "Widget.qml";
    std::string settings_qml;
    std::string setup_hook;
    std::string geometry_json = "{}";
    std::string schema_json = "[]";
    std::string manifest_sha256;
    std::string qml_sha256;
    std::string audit_flags_json = "[]";
    std::string status = "pending";
    int64_t installed_at = 0;
    int64_t updated_at = 0;
    std::vector<PermSpec> permissions;
};

void notify_quickshell_reload(bool enabled) {
    if (!enabled) return;
    std::string out;
    int rc = 0;
    run_capture_timeout({"quickshell", "ipc", "call", "widgets", "reloadRegistry"}, 1200, out, rc);
}

void notify_quickshell_review(bool enabled, const std::string& id) {
    if (!enabled || id.empty()) return;
    std::string out;
    int rc = 0;
    run_capture_timeout({"quickshell", "ipc", "call", "widgets", "review", id}, 1200, out, rc);
}

std::string serialize_widget_json(const WidgetRecord& w) {
    std::string entry_abs = (fs::path(w.path) / w.entry_qml).string();
    std::string settings_abs = w.settings_qml.empty() ? "" : (fs::path(w.path) / w.settings_qml).string();

    std::ostringstream os;
    os << "{"
       << "\"id\":\"" << json_escape(w.id) << "\","
       << "\"name\":\"" << json_escape(w.name) << "\","
       << "\"description\":\"" << json_escape(w.description) << "\","
       << "\"category\":\"" << json_escape(w.category) << "\","
       << "\"icon\":\"" << json_escape(w.icon) << "\","
       << "\"version\":\"" << json_escape(w.version) << "\","
       << "\"source\":\"" << json_escape(w.source) << "\","
       << "\"path\":\"" << json_escape(w.path) << "\","
       << "\"entry\":\"" << json_escape(w.entry_qml) << "\","
       << "\"entryPath\":\"" << json_escape(entry_abs) << "\","
       << "\"sourceUrl\":\"file://" << json_escape(entry_abs) << "\","
       << "\"settingsView\":\"" << json_escape(w.settings_qml) << "\","
       << "\"settingsUrl\":\"" << (settings_abs.empty() ? "" : ("file://" + json_escape(settings_abs))) << "\","
       << "\"setupHook\":\"" << json_escape(w.setup_hook) << "\","
       << "\"geometry\":" << (w.geometry_json.empty() ? "{}" : w.geometry_json) << ","
       << "\"settingsSchema\":" << (w.schema_json.empty() ? "[]" : w.schema_json) << ","
       << "\"manifestSha256\":\"" << json_escape(w.manifest_sha256) << "\","
       << "\"qmlSha256\":\"" << json_escape(w.qml_sha256) << "\","
       << "\"auditFlags\":" << (w.audit_flags_json.empty() ? "[]" : w.audit_flags_json) << ","
       << "\"status\":\"" << json_escape(w.status) << "\","
       << "\"installedAt\":" << w.installed_at << ","
       << "\"updatedAt\":" << w.updated_at << ","
       << "\"permissions\":[";
    for (size_t i = 0; i < w.permissions.size(); ++i) {
        if (i > 0) os << ",";
        const auto& p = w.permissions[i];
        os << "{"
           << "\"id\":\"" << json_escape(p.id) << "\","
           << "\"scope\":" << (p.scope_json.empty() ? "[]" : p.scope_json) << ","
           << "\"reason\":\"" << json_escape(p.reason) << "\","
           << "\"state\":\"" << json_escape(p.state) << "\""
           << "}";
    }
    os << "]}";
    return os.str();
}

bool load_widget_permissions(SqliteDb& db, const std::string& id, std::vector<PermSpec>& out, std::string& err) {
    out.clear();
    Stmt st;
    if (!st.prepare(db.raw(),
                    "SELECT permission, scope, reason, state FROM widget_permissions WHERE widget_id = ? ORDER BY permission ASC;",
                    err)) {
        return false;
    }
    st.bind_text(1, id);
    while (st.step() == SQLITE_ROW) {
        PermSpec p;
        p.id = st.col_text(0);
        p.scope_json = st.col_text(1);
        p.reason = st.col_text(2);
        p.state = st.col_text(3);
        out.push_back(std::move(p));
    }
    return true;
}

bool load_widget_by_id(SqliteDb& db, const std::string& id, WidgetRecord& out, bool& found, std::string& err) {
    found = false;
    Stmt st;
    if (!st.prepare(db.raw(),
                    "SELECT id, name, description, category, icon, version, source, path, entry_qml, settings_qml, "
                    "setup_hook, geometry_json, schema_json, manifest_sha256, qml_sha256, audit_flags_json, "
                    "status, installed_at, updated_at FROM widgets WHERE id = ?;",
                    err)) {
        return false;
    }
    st.bind_text(1, id);
    if (st.step() == SQLITE_ROW) {
        found = true;
        out.id = st.col_text(0);
        out.name = st.col_text(1);
        out.description = st.col_text(2);
        out.category = st.col_text(3);
        out.icon = st.col_text(4);
        out.version = st.col_text(5);
        out.source = st.col_text(6);
        out.path = st.col_text(7);
        out.entry_qml = st.col_text(8);
        out.settings_qml = st.col_text(9);
        out.setup_hook = st.col_text(10);
        out.geometry_json = st.col_text(11);
        out.schema_json = st.col_text(12);
        out.manifest_sha256 = st.col_text(13);
        out.qml_sha256 = st.col_text(14);
        out.audit_flags_json = st.col_text(15);
        out.status = st.col_text(16);
        out.installed_at = st.col_int64(17);
        out.updated_at = st.col_int64(18);
        if (!load_widget_permissions(db, id, out.permissions, err)) return false;
    }
    return true;
}

bool load_all_widgets(SqliteDb& db, bool include_disabled, std::vector<WidgetRecord>& out, std::string& err) {
    out.clear();
    const char* sql = include_disabled
        ? "SELECT id, name, description, category, icon, version, source, path, entry_qml, settings_qml, "
          "setup_hook, geometry_json, schema_json, manifest_sha256, qml_sha256, audit_flags_json, "
          "status, installed_at, updated_at FROM widgets ORDER BY name COLLATE NOCASE ASC;"
        : "SELECT id, name, description, category, icon, version, source, path, entry_qml, settings_qml, "
          "setup_hook, geometry_json, schema_json, manifest_sha256, qml_sha256, audit_flags_json, "
          "status, installed_at, updated_at FROM widgets WHERE status != 'disabled' ORDER BY name COLLATE NOCASE ASC;";
    Stmt st;
    if (!st.prepare(db.raw(), sql, err)) return false;
    while (st.step() == SQLITE_ROW) {
        WidgetRecord w;
        w.id = st.col_text(0);
        w.name = st.col_text(1);
        w.description = st.col_text(2);
        w.category = st.col_text(3);
        w.icon = st.col_text(4);
        w.version = st.col_text(5);
        w.source = st.col_text(6);
        w.path = st.col_text(7);
        w.entry_qml = st.col_text(8);
        w.settings_qml = st.col_text(9);
        w.setup_hook = st.col_text(10);
        w.geometry_json = st.col_text(11);
        w.schema_json = st.col_text(12);
        w.manifest_sha256 = st.col_text(13);
        w.qml_sha256 = st.col_text(14);
        w.audit_flags_json = st.col_text(15);
        w.status = st.col_text(16);
        w.installed_at = st.col_int64(17);
        w.updated_at = st.col_int64(18);
        if (!load_widget_permissions(db, w.id, w.permissions, err)) return false;
        out.push_back(std::move(w));
    }
    return true;
}

// ---------------------------------------------------------------------------
// Register / upsert a package directory from manifest.json
// ---------------------------------------------------------------------------
bool register_package(SqliteDb& db, const fs::path& dir_in, WidgetRecord& out_rec, bool& changed, std::string& err, bool is_builtin = false) {
    changed = false;
    std::error_code ec;
    fs::path pkg_dir = fs::weakly_canonical(dir_in, ec);
    if (ec || !fs::is_directory(pkg_dir, ec)) {
        err = "Widget directory does not exist: " + dir_in.string();
        return false;
    }

    fs::path manifest_path = pkg_dir / "manifest.json";
    std::string manifest_raw;
    if (!read_file_raw(manifest_path, manifest_raw)) {
        err = "Missing manifest.json in " + pkg_dir.string();
        return false;
    }

    JsonVal root;
    if (!parse_json(manifest_raw, root) || !root.is_object()) {
        err = "Invalid JSON in " + manifest_path.string();
        return false;
    }

    std::string id = to_lower(trim(root.get_string("id")));
    if (!is_valid_widget_id(id)) {
        err = "Invalid or missing widget 'id' (must match [a-z0-9][a-z0-9_-]{0,63})";
        return false;
    }
    std::string name = trim(root.get_string("name"));
    if (name.empty()) {
        err = "Missing required widget 'name' in manifest.json";
        return false;
    }
    std::string desc = trim(root.get_string("description", root.get_string("desc")));
    std::string category = trim(root.get_string("category", "Utilities"));
    if (category.empty()) category = "Utilities";
    std::string icon = trim(root.get_string("icon", "󰕮"));
    if (icon.empty()) icon = "󰕮";
    std::string version = trim(root.get_string("version", "1.0.0"));
    if (version.empty()) version = "1.0.0";

    std::string entry = trim(root.get_string("entry", "Widget.qml"));
    fs::path entry_abs;
    if (!resolve_pkg_file(pkg_dir, entry, entry_abs)) {
        err = "Invalid or missing entry QML file: " + entry;
        return false;
    }

    std::string settings_view = trim(root.get_string("settingsView", ""));
    fs::path settings_abs;
    if (!settings_view.empty() && !resolve_pkg_file(pkg_dir, settings_view, settings_abs)) {
        err = "Invalid or missing settingsView QML file: " + settings_view;
        return false;
    }

    std::string setup_hook = trim(root.get_string("setupHook", ""));
    fs::path setup_abs;
    if (!setup_hook.empty() && !resolve_pkg_file(pkg_dir, setup_hook, setup_abs)) {
        err = "Invalid or missing setupHook file: " + setup_hook;
        return false;
    }

    // Read all package QML/JS/script files for deterministic SHA-256 hashing & QML static audit
    std::string entry_src;
    if (!read_file_raw(entry_abs, entry_src)) {
        err = "Failed to read entry QML: " + entry_abs.string();
        return false;
    }
    std::vector<fs::path> pkg_files;
    {
        std::error_code ec;
        for (const auto& ent : fs::recursive_directory_iterator(pkg_dir, ec)) {
            if (ec) break;
            if (!ent.is_regular_file(ec)) continue;
            std::string ext = to_lower(ent.path().extension().string());
            if (ext == ".qml" || ext == ".js" || ext == ".mjs" || ext == ".sh") {
                pkg_files.push_back(ent.path());
            }
        }
        if (!setup_abs.empty() && std::find(pkg_files.begin(), pkg_files.end(), setup_abs) == pkg_files.end()) {
            pkg_files.push_back(setup_abs);
        }
        std::sort(pkg_files.begin(), pkg_files.end());
    }
    std::vector<std::string> qml_sources;
    Sha256 qml_hasher;
    for (const auto& fpath : pkg_files) {
        std::string content;
        if (!read_file_raw(fpath, content)) continue;
        std::error_code rec;
        fs::path rel = fs::relative(fpath, pkg_dir, rec);
        std::string rel_str = rec ? fpath.filename().string() : rel.generic_string();
        qml_hasher.update("\n--FILE:" + rel_str + "--\n");
        qml_hasher.update(content);
        std::string ext = to_lower(fpath.extension().string());
        if (ext == ".qml" || ext == ".js" || ext == ".mjs") {
            qml_sources.push_back(std::move(content));
        }
    }
    if (qml_sources.empty()) qml_sources.push_back(entry_src);
    std::string manifest_hash = sha256_str(manifest_raw);
    std::string qml_hash = qml_hasher.hex_digest();
    std::vector<std::string> audit_flags = audit_qml_sources(qml_sources);
    std::string audit_json = json_str_array(audit_flags);

    // Geometry JSON (normalized with clean defaults)
    int cw = 280, ch = 160, ew = 380, eh = 280, gx = 350, gy = 200;
    if (const auto* g = root.get("geometry"); g && g->is_object()) {
        cw = std::clamp(static_cast<int>(g->get_number("cw", cw)), 180, 900);
        ch = std::clamp(static_cast<int>(g->get_number("ch", ch)), 100, 760);
        ew = std::clamp(static_cast<int>(g->get_number("ew", ew)), cw, 1000);
        eh = std::clamp(static_cast<int>(g->get_number("eh", eh)), ch, 840);
        gx = std::clamp(static_cast<int>(g->get_number("x", gx)), 0, 3840);
        gy = std::clamp(static_cast<int>(g->get_number("y", gy)), 0, 2160);
    }
    char geom_buf[160];
    std::snprintf(geom_buf, sizeof(geom_buf), "{\"cw\":%d,\"ch\":%d,\"ew\":%d,\"eh\":%d,\"x\":%d,\"y\":%d}",
                  cw, ch, ew, eh, gx, gy);
    std::string geom_json(geom_buf);

    // Settings schema JSON
    std::string schema_json = "[]";
    if (const auto* sc = root.get("settingsSchema"); sc && sc->is_array()) {
        schema_json = json_stringify(*sc);
    }

    // Parse requested permissions
    std::map<std::string, PermSpec> req_perms;
    if (const auto* pa = root.get("permissions"); pa && pa->is_array()) {
        for (const auto& item : pa->arr) {
            PermSpec ps;
            if (item.is_string()) {
                ps.id = to_lower(trim(item.str));
            } else if (item.is_object()) {
                ps.id = to_lower(trim(item.get_string("id")));
                ps.reason = trim(item.get_string("reason"));
                if (const auto* sc = item.get("scope")) {
                    if (sc->is_array()) ps.scope_json = json_stringify(*sc);
                    else if (sc->is_string() && !trim(sc->str).empty()) {
                        ps.scope_json = json_str_array({trim(sc->str)});
                    }
                }
            }
            if (is_valid_perm_id(ps.id)) {
                req_perms[ps.id] = std::move(ps);
            }
        }
    }

    // Automatically attach setup permission if setupHook is declared
    if (!setup_hook.empty() && req_perms.find("setup") == req_perms.end()) {
        PermSpec ps;
        ps.id = "setup";
        ps.scope_json = json_str_array({setup_hook});
        ps.reason = "Run one-time post-approval setup hook (" + setup_hook + ")";
        req_perms[ps.id] = std::move(ps);
    }

    // Automatically flag privileged QML APIs found by static audit
    std::vector<std::string> priv_flags;
    for (const auto& f : audit_flags) {
        if (f == "quickshell_io" || f == "direct_process" || f == "direct_fileview" || f == "exec_detached") {
            priv_flags.push_back(f);
        }
    }
    if (!priv_flags.empty()) {
        PermSpec ps;
        ps.id = "unrestricted_qml";
        ps.scope_json = json_str_array(priv_flags);
        ps.reason = "Widget QML directly uses privileged Quickshell I/O or process APIs";
        req_perms[ps.id] = std::move(ps);
    }

    // Inspect existing DB state for this widget
    WidgetRecord existing;
    bool had_existing = false;
    if (!load_widget_by_id(db, id, existing, had_existing, err)) return false;

    std::map<std::string, PermSpec> old_perms;
    for (const auto& p : existing.permissions) old_perms[p.id] = p;

    bool perms_escalated = false;
    for (auto& [pid, ps] : req_perms) {
        auto it = old_perms.find(pid);
        if (it == old_perms.end()) {
            if (is_builtin && pid != "unrestricted_qml") {
                ps.state = "granted";
            } else {
                ps.state = "pending";
                if (had_existing) perms_escalated = true;
            }
        } else if (it->second.scope_json != ps.scope_json) {
            if (is_builtin && pid != "unrestricted_qml") {
                ps.state = it->second.state == "denied" ? "denied" : "granted";
            } else {
                ps.state = "pending";
                if (had_existing) perms_escalated = true;
            }
        } else {
            ps.state = it->second.state;
        }
    }

    bool content_changed = !had_existing ||
                           existing.source != (is_builtin ? "builtin" : "user") ||
                           existing.manifest_sha256 != manifest_hash ||
                           existing.qml_sha256 != qml_hash ||
                           existing.path != pkg_dir.string() ||
                           existing.audit_flags_json != audit_json;

    std::string next_status = is_builtin ? "approved" : "pending";
    if (had_existing) {
        if (is_builtin) {
            next_status = (existing.status == "disabled") ? "disabled" : "approved";
        } else if (existing.status == "approved") {
            if (perms_escalated || (existing.qml_sha256 != qml_hash && !priv_flags.empty())) {
                next_status = "needs_review";
            } else {
                next_status = "approved";
            }
        } else {
            next_status = existing.status;
        }
    }

    if (!content_changed && !perms_escalated && had_existing && existing.permissions.size() == req_perms.size()) {
        out_rec = existing;
        changed = false;
        return true;
    }

    int64_t ts = now_epoch();
    int64_t inst_ts = had_existing ? existing.installed_at : ts;

    if (!db.exec("BEGIN IMMEDIATE;", err)) return false;

    auto rollback = [&]() {
        std::string ignore;
        db.exec("ROLLBACK;", ignore);
    };

    {
        Stmt st;
        if (!st.prepare(db.raw(),
                        "INSERT INTO widgets (id, name, description, category, icon, version, source, path, "
                        "entry_qml, settings_qml, setup_hook, geometry_json, schema_json, manifest_sha256, "
                        "qml_sha256, audit_flags_json, status, installed_at, updated_at) "
                        "VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) "
                        "ON CONFLICT(id) DO UPDATE SET "
                        "name=excluded.name, description=excluded.description, category=excluded.category, "
                        "icon=excluded.icon, version=excluded.version, path=excluded.path, "
                        "entry_qml=excluded.entry_qml, settings_qml=excluded.settings_qml, "
                        "setup_hook=excluded.setup_hook, geometry_json=excluded.geometry_json, "
                        "schema_json=excluded.schema_json, manifest_sha256=excluded.manifest_sha256, "
                        "qml_sha256=excluded.qml_sha256, audit_flags_json=excluded.audit_flags_json, "
                        "status=excluded.status, updated_at=excluded.updated_at;",
                        err)) {
            rollback();
            return false;
        }
        st.bind_text(1, id);
        st.bind_text(2, name);
        st.bind_text(3, desc);
        st.bind_text(4, category);
        st.bind_text(5, icon);
        st.bind_text(6, version);
        st.bind_text(7, is_builtin ? "builtin" : "user");
        st.bind_text(8, pkg_dir.string());
        st.bind_text(9, entry);
        st.bind_text(10, settings_view);
        st.bind_text(11, setup_hook);
        st.bind_text(12, geom_json);
        st.bind_text(13, schema_json);
        st.bind_text(14, manifest_hash);
        st.bind_text(15, qml_hash);
        st.bind_text(16, audit_json);
        st.bind_text(17, next_status);
        st.bind_int64(18, inst_ts);
        st.bind_int64(19, ts);
        if (st.step() != SQLITE_DONE) {
            err = sqlite3_errmsg(db.raw());
            rollback();
            return false;
        }
    }

    // Replace widget_permissions cleanly while preserving previously decided states for unchanged perms
    {
        Stmt del;
        if (!del.prepare(db.raw(), "DELETE FROM widget_permissions WHERE widget_id = ?;", err)) {
            rollback();
            return false;
        }
        del.bind_text(1, id);
        if (del.step() != SQLITE_DONE) {
            err = sqlite3_errmsg(db.raw());
            rollback();
            return false;
        }

        Stmt ins;
        if (!ins.prepare(db.raw(),
                         "INSERT INTO widget_permissions (widget_id, permission, scope, reason, state, updated_at) "
                         "VALUES (?,?,?,?,?,?);",
                         err)) {
            rollback();
            return false;
        }
        for (const auto& [pid, ps] : req_perms) {
            ins.reset();
            ins.bind_text(1, id);
            ins.bind_text(2, ps.id);
            ins.bind_text(3, ps.scope_json);
            ins.bind_text(4, ps.reason);
            ins.bind_text(5, ps.state);
            ins.bind_int64(6, ts);
            if (ins.step() != SQLITE_DONE) {
                err = sqlite3_errmsg(db.raw());
                rollback();
                return false;
            }
        }
    }

    if (!db.exec("COMMIT;", err)) {
        rollback();
        return false;
    }

    bool ok_found = false;
    if (!load_widget_by_id(db, id, out_rec, ok_found, err)) return false;
    changed = true;
    return true;
}

// ---------------------------------------------------------------------------
// Subcommand handlers
// ---------------------------------------------------------------------------
int sub_register(int argc, char** argv) {
    bool do_notify = true;
    std::string dir_arg;
    for (int i = 0; i < argc; ++i) {
        std::string a = argv[i];
        if (a == "--no-notify") do_notify = false;
        else if (dir_arg.empty()) dir_arg = a;
    }
    if (dir_arg.empty()) {
        std::cerr << "usage: dshell-ctl widget register <dir> [--no-notify]\n";
        return 2;
    }

    SqliteDb db;
    std::string err;
    if (!db.open(widget_db_path(), err)) {
        std::cerr << err << "\n";
        return 1;
    }

    WidgetRecord rec;
    bool changed = false;
    if (!register_package(db, fs::path(dir_arg), rec, changed, err)) {
        std::cout << "{\"ok\":false,\"error\":\"" << json_escape(err) << "\"}\n";
        return 1;
    }

    if (changed) notify_quickshell_reload(do_notify);
    if (rec.status == "pending" || rec.status == "needs_review") {
        notify_quickshell_review(do_notify, rec.id);
    }
    std::cout << "{\"ok\":true,\"changed\":" << (changed ? "true" : "false")
              << ",\"widget\":" << serialize_widget_json(rec) << "}\n";
    return 0;
}

int sub_scan(int argc, char** argv) {
    bool do_notify = true;
    fs::path scan_dir = default_widgets_dir();
    for (int i = 0; i < argc; ++i) {
        std::string a = argv[i];
        if (a == "--no-notify") do_notify = false;
        else scan_dir = fs::path(a);
    }

    SqliteDb db;
    std::string err;
    if (!db.open(widget_db_path(), err)) {
        std::cerr << err << "\n";
        return 1;
    }

    std::error_code ec;
    fs::create_directories(scan_dir, ec);

    std::vector<WidgetRecord> scanned;
    std::vector<std::string> errors;
    int changed_count = 0;

    if (fs::is_directory(scan_dir, ec)) {
        for (const auto& entry : fs::directory_iterator(scan_dir, ec)) {
            if (!entry.is_directory(ec)) continue;
            if (!fs::is_regular_file(entry.path() / "manifest.json", ec)) continue;
            WidgetRecord rec;
            bool ch = false;
            std::string reg_err;
            if (register_package(db, entry.path(), rec, ch, reg_err)) {
                if (ch) ++changed_count;
                scanned.push_back(std::move(rec));
            } else {
                errors.push_back(entry.path().filename().string() + ": " + reg_err);
            }
        }
    }

    if (changed_count > 0) notify_quickshell_reload(do_notify);

    std::cout << "{\"ok\":true,\"dir\":\"" << json_escape(scan_dir.string())
              << "\",\"found\":" << scanned.size()
              << ",\"changed\":" << changed_count
              << ",\"errors\":" << json_str_array(errors) << ",\"widgets\":[";
    for (size_t i = 0; i < scanned.size(); ++i) {
        if (i > 0) std::cout << ",";
        std::cout << serialize_widget_json(scanned[i]);
    }
    std::cout << "]}\n";
    return 0;
}

int sub_list(int argc, char** argv) {
    bool include_disabled = false;
    for (int i = 0; i < argc; ++i) {
        if (std::string_view(argv[i]) == "--all") include_disabled = true;
    }

    SqliteDb db;
    std::string err;
    if (!db.open(widget_db_path(), err)) {
        std::cerr << err << "\n";
        return 1;
    }

    std::vector<WidgetRecord> all;
    if (!load_all_widgets(db, include_disabled, all, err)) {
        std::cerr << err << "\n";
        return 1;
    }

    std::cout << "{\"ok\":true,\"db\":\"" << json_escape(widget_db_path().string())
              << "\",\"widgetsDir\":\"" << json_escape(default_widgets_dir().string())
              << "\",\"widgets\":[";
    for (size_t i = 0; i < all.size(); ++i) {
        if (i > 0) std::cout << ",";
        std::cout << serialize_widget_json(all[i]);
    }
    std::cout << "]}\n";
    return 0;
}

int sub_get(int argc, char** argv) {
    if (argc < 1) {
        std::cerr << "usage: dshell-ctl widget get <id>\n";
        return 2;
    }
    SqliteDb db;
    std::string err;
    if (!db.open(widget_db_path(), err)) {
        std::cerr << err << "\n";
        return 1;
    }
    WidgetRecord rec;
    bool found = false;
    if (!load_widget_by_id(db, to_lower(trim(argv[0])), rec, found, err)) {
        std::cerr << err << "\n";
        return 1;
    }
    if (!found) {
        std::cout << "{\"ok\":false,\"error\":\"Widget not found\"}\n";
        return 1;
    }
    std::cout << "{\"ok\":true,\"widget\":" << serialize_widget_json(rec) << "}\n";
    return 0;
}

int sub_approve(int argc, char** argv) {
    if (argc < 1) {
        std::cerr << "usage: dshell-ctl widget approve <id> [--grant p1,p2] [--deny p3] [--all] [--no-notify]\n";
        return 2;
    }
    std::string id = to_lower(trim(argv[0]));
    std::set<std::string> grants;
    std::set<std::string> denies;
    bool grant_all = false;
    bool do_notify = true;
    for (int i = 1; i < argc; ++i) {
        std::string a = argv[i];
        if (a == "--all") grant_all = true;
        else if (a == "--no-notify") do_notify = false;
        else if (a == "--grant" && i + 1 < argc) {
            for (const auto& p : split_csv(argv[++i])) grants.insert(to_lower(p));
        } else if (a == "--deny" && i + 1 < argc) {
            for (const auto& p : split_csv(argv[++i])) denies.insert(to_lower(p));
        }
    }

    SqliteDb db;
    std::string err;
    if (!db.open(widget_db_path(), err)) {
        std::cerr << err << "\n";
        return 1;
    }

    WidgetRecord rec;
    bool found = false;
    if (!load_widget_by_id(db, id, rec, found, err)) {
        std::cerr << err << "\n";
        return 1;
    }
    if (!found) {
        std::cout << "{\"ok\":false,\"error\":\"Widget not found\"}\n";
        return 1;
    }

    int64_t ts = now_epoch();
    if (!db.exec("BEGIN IMMEDIATE;", err)) {
        std::cerr << err << "\n";
        return 1;
    }
    auto rollback = [&]() {
        std::string ignore;
        db.exec("ROLLBACK;", ignore);
    };

    bool setup_granted = false;
    {
        Stmt up;
        if (!up.prepare(db.raw(),
                        "UPDATE widget_permissions SET state = ?, updated_at = ? WHERE widget_id = ? AND permission = ?;",
                        err)) {
            rollback();
            std::cerr << err << "\n";
            return 1;
        }
        for (const auto& p : rec.permissions) {
            std::string next_state = p.state;
            if (denies.count(p.id)) next_state = "denied";
            else if (grant_all || grants.count(p.id)) next_state = "granted";
            else if (next_state == "pending") next_state = "denied";

            if (p.id == "setup" && next_state == "granted") setup_granted = true;

            up.reset();
            up.bind_text(1, next_state);
            up.bind_int64(2, ts);
            up.bind_text(3, id);
            up.bind_text(4, p.id);
            if (up.step() != SQLITE_DONE) {
                err = sqlite3_errmsg(db.raw());
                rollback();
                std::cerr << err << "\n";
                return 1;
            }
        }
    }

    {
        Stmt ws;
        if (!ws.prepare(db.raw(), "UPDATE widgets SET status = 'approved', updated_at = ? WHERE id = ?;", err)) {
            rollback();
            std::cerr << err << "\n";
            return 1;
        }
        ws.bind_int64(1, ts);
        ws.bind_text(2, id);
        if (ws.step() != SQLITE_DONE) {
            err = sqlite3_errmsg(db.raw());
            rollback();
            std::cerr << err << "\n";
            return 1;
        }
    }

    if (!db.exec("COMMIT;", err)) {
        rollback();
        std::cerr << err << "\n";
        return 1;
    }

    // Run optional post-approval setupHook strictly AFTER approval & explicit `setup` permission grant
    std::string hook_status = "skipped";
    if (setup_granted && !rec.setup_hook.empty()) {
        fs::path hook_abs;
        if (resolve_pkg_file(fs::path(rec.path), rec.setup_hook, hook_abs)) {
            std::string hook_out;
            int hook_rc = 0;
            if (run_capture_timeout({"sh", hook_abs.string(), rec.id, rec.path}, 15000, hook_out, hook_rc, true) && hook_rc == 0) {
                hook_status = "ok";
            } else {
                hook_status = "failed";
            }
        }
    }

    load_widget_by_id(db, id, rec, found, err);
    notify_quickshell_reload(do_notify);
    std::cout << "{\"ok\":true,\"setupHook\":\"" << hook_status
              << "\",\"widget\":" << serialize_widget_json(rec) << "}\n";
    return 0;
}

int sub_set_perm(int argc, char** argv) {
    if (argc < 3) {
        std::cerr << "usage: dshell-ctl widget set-perm <id> <permission> <granted|denied|pending> [--no-notify]\n";
        return 2;
    }
    std::string id = to_lower(trim(argv[0]));
    std::string perm = to_lower(trim(argv[1]));
    std::string state = to_lower(trim(argv[2]));
    bool do_notify = true;
    for (int i = 3; i < argc; ++i) {
        if (std::string_view(argv[i]) == "--no-notify") do_notify = false;
    }
    if (state != "granted" && state != "denied" && state != "pending") {
        std::cerr << "Invalid state (expected granted, denied, or pending)\n";
        return 2;
    }

    SqliteDb db;
    std::string err;
    if (!db.open(widget_db_path(), err)) {
        std::cerr << err << "\n";
        return 1;
    }

    Stmt st;
    if (!st.prepare(db.raw(),
                    "UPDATE widget_permissions SET state = ?, updated_at = ? WHERE widget_id = ? AND permission = ?;",
                    err)) {
        std::cerr << err << "\n";
        return 1;
    }
    st.bind_text(1, state);
    st.bind_int64(2, now_epoch());
    st.bind_text(3, id);
    st.bind_text(4, perm);
    if (st.step() != SQLITE_DONE) {
        std::cerr << sqlite3_errmsg(db.raw()) << "\n";
        return 1;
    }
    if (sqlite3_changes(db.raw()) == 0) {
        std::cout << "{\"ok\":false,\"error\":\"Widget or permission not found\"}\n";
        return 1;
    }

    WidgetRecord rec;
    bool found = false;
    load_widget_by_id(db, id, rec, found, err);
    notify_quickshell_reload(do_notify);
    std::cout << "{\"ok\":true,\"widget\":" << serialize_widget_json(rec) << "}\n";
    return 0;
}

int sub_set_status(int argc, char** argv) {
    if (argc < 2) {
        std::cerr << "usage: dshell-ctl widget set-status <id> <approved|disabled|pending|needs_review> [--no-notify]\n";
        return 2;
    }
    std::string id = to_lower(trim(argv[0]));
    std::string status = to_lower(trim(argv[1]));
    bool do_notify = true;
    for (int i = 2; i < argc; ++i) {
        if (std::string_view(argv[i]) == "--no-notify") do_notify = false;
    }
    if (status != "approved" && status != "disabled" && status != "pending" && status != "needs_review") {
        std::cerr << "Invalid status\n";
        return 2;
    }

    SqliteDb db;
    std::string err;
    if (!db.open(widget_db_path(), err)) {
        std::cerr << err << "\n";
        return 1;
    }
    Stmt st;
    if (!st.prepare(db.raw(), "UPDATE widgets SET status = ?, updated_at = ? WHERE id = ?;", err)) {
        std::cerr << err << "\n";
        return 1;
    }
    st.bind_text(1, status);
    st.bind_int64(2, now_epoch());
    st.bind_text(3, id);
    if (st.step() != SQLITE_DONE) {
        std::cerr << sqlite3_errmsg(db.raw()) << "\n";
        return 1;
    }
    if (sqlite3_changes(db.raw()) == 0) {
        std::cout << "{\"ok\":false,\"error\":\"Widget not found\"}\n";
        return 1;
    }

    WidgetRecord rec;
    bool found = false;
    load_widget_by_id(db, id, rec, found, err);
    notify_quickshell_reload(do_notify);
    std::cout << "{\"ok\":true,\"widget\":" << serialize_widget_json(rec) << "}\n";
    return 0;
}

int sub_remove(int argc, char** argv) {
    if (argc < 1) {
        std::cerr << "usage: dshell-ctl widget remove <id> [--purge] [--no-notify]\n";
        return 2;
    }
    std::string id = to_lower(trim(argv[0]));
    bool purge = false;
    bool do_notify = true;
    for (int i = 1; i < argc; ++i) {
        std::string_view a(argv[i]);
        if (a == "--purge") purge = true;
        else if (a == "--no-notify") do_notify = false;
    }

    SqliteDb db;
    std::string err;
    if (!db.open(widget_db_path(), err)) {
        std::cerr << err << "\n";
        return 1;
    }

    WidgetRecord rec;
    bool found = false;
    if (!load_widget_by_id(db, id, rec, found, err)) {
        std::cerr << err << "\n";
        return 1;
    }
    if (!found) {
        std::cout << "{\"ok\":false,\"error\":\"Widget not found\"}\n";
        return 1;
    }

    Stmt del;
    if (!del.prepare(db.raw(), "DELETE FROM widgets WHERE id = ?;", err)) {
        std::cerr << err << "\n";
        return 1;
    }
    del.bind_text(1, id);
    if (del.step() != SQLITE_DONE) {
        std::cerr << sqlite3_errmsg(db.raw()) << "\n";
        return 1;
    }

    // Only purge directory if it lives strictly under default_widgets_dir()
    bool purged = false;
    if (purge && !rec.path.empty()) {
        std::error_code ec;
        fs::path root_w = fs::weakly_canonical(default_widgets_dir(), ec);
        fs::path target = fs::weakly_canonical(fs::path(rec.path), ec);
        std::string rs = root_w.string();
        std::string ts = target.string();
        if (!rs.empty() && ts.size() > rs.size() + 1 && ts.rfind(rs + "/", 0) == 0) {
            fs::remove_all(target, ec);
            purged = !ec;
        }
    }

    notify_quickshell_reload(do_notify);
    std::cout << "{\"ok\":true,\"id\":\"" << json_escape(id)
              << "\",\"purged\":" << (purged ? "true" : "false") << "}\n";
    return 0;
}

int sub_kv_get(int argc, char** argv) {
    if (argc < 2) {
        std::cerr << "usage: dshell-ctl widget kv-get <id> <settings|data> [key]\n";
        return 2;
    }
    std::string id = to_lower(trim(argv[0]));
    std::string ns = to_lower(trim(argv[1]));
    if (ns != "settings" && ns != "data") {
        std::cerr << "Invalid namespace (expected settings or data)\n";
        return 2;
    }

    SqliteDb db;
    std::string err;
    if (!db.open(widget_db_path(), err)) {
        std::cerr << err << "\n";
        return 1;
    }

    if (argc >= 3) {
        std::string key = trim(argv[2]);
        Stmt st;
        if (!st.prepare(db.raw(),
                        "SELECT value_json FROM widget_kv WHERE widget_id = ? AND namespace = ? AND key = ?;",
                        err)) {
            std::cerr << err << "\n";
            return 1;
        }
        st.bind_text(1, id);
        st.bind_text(2, ns);
        st.bind_text(3, key);
        if (st.step() == SQLITE_ROW) {
            std::cout << "{\"ok\":true,\"found\":true,\"value\":" << st.col_text(0) << "}\n";
        } else {
            std::cout << "{\"ok\":true,\"found\":false,\"value\":null}\n";
        }
        return 0;
    }

    Stmt st;
    if (!st.prepare(db.raw(),
                    "SELECT key, value_json FROM widget_kv WHERE widget_id = ? AND namespace = ? ORDER BY key ASC;",
                    err)) {
        std::cerr << err << "\n";
        return 1;
    }
    st.bind_text(1, id);
    st.bind_text(2, ns);
    std::cout << "{\"ok\":true,\"values\":{";
    bool first = true;
    while (st.step() == SQLITE_ROW) {
        if (!first) std::cout << ",";
        first = false;
        std::cout << "\"" << json_escape(st.col_text(0)) << "\":" << st.col_text(1);
    }
    std::cout << "}}\n";
    return 0;
}

int sub_kv_set(int argc, char** argv) {
    if (argc < 4) {
        std::cerr << "usage: dshell-ctl widget kv-set <id> <settings|data> <key> <value-json>\n";
        return 2;
    }
    std::string id = to_lower(trim(argv[0]));
    std::string ns = to_lower(trim(argv[1]));
    std::string key = trim(argv[2]);
    std::string raw_val = argv[3];
    if (ns != "settings" && ns != "data") {
        std::cerr << "Invalid namespace (expected settings or data)\n";
        return 2;
    }
    if (key.empty()) {
        std::cerr << "Key must not be empty\n";
        return 2;
    }

    JsonVal parsed;
    if (!parse_json(raw_val, parsed)) {
        // Convenience: treat bare non-JSON text as a JSON string
        parsed.type = JsonVal::Type::String;
        parsed.str = raw_val;
    }
    std::string norm_val = json_stringify(parsed);

    SqliteDb db;
    std::string err;
    if (!db.open(widget_db_path(), err)) {
        std::cerr << err << "\n";
        return 1;
    }

    Stmt st;
    if (!st.prepare(db.raw(),
                    "INSERT INTO widget_kv (widget_id, namespace, key, value_json, updated_at) "
                    "VALUES (?,?,?,?,?) "
                    "ON CONFLICT(widget_id, namespace, key) DO UPDATE SET "
                    "value_json=excluded.value_json, updated_at=excluded.updated_at "
                    "WHERE widget_kv.value_json IS NOT excluded.value_json;",
                    err)) {
        std::cerr << err << "\n";
        return 1;
    }
    st.bind_text(1, id);
    st.bind_text(2, ns);
    st.bind_text(3, key);
        st.bind_text(4, norm_val);
    st.bind_int64(5, now_epoch());
    if (st.step() != SQLITE_DONE) {
        std::cerr << sqlite3_errmsg(db.raw()) << "\n";
        return 1;
    }
    std::cout << "{\"ok\":true}\n";
    return 0;
}

int sub_sync_builtins(int argc, char** argv) {
    bool do_notify = true;
    fs::path scan_dir = default_builtin_widgets_dir();
    for (int i = 0; i < argc; ++i) {
        std::string a = argv[i];
        if (a == "--no-notify") do_notify = false;
        else scan_dir = fs::path(a);
    }

    SqliteDb db;
    std::string err;
    if (!db.open(widget_db_path(), err)) {
        std::cerr << err << "\n";
        return 1;
    }

    std::error_code ec;
    std::vector<WidgetRecord> synced;
    std::vector<std::string> errors;
    int changed_count = 0;

    if (fs::is_directory(scan_dir, ec)) {
        for (const auto& entry : fs::directory_iterator(scan_dir, ec)) {
            if (!entry.is_directory(ec)) continue;
            if (!fs::is_regular_file(entry.path() / "manifest.json", ec)) continue;
            WidgetRecord rec;
            bool ch = false;
            std::string reg_err;
            if (register_package(db, entry.path(), rec, ch, reg_err, true)) {
                if (ch) ++changed_count;
                synced.push_back(std::move(rec));
            } else {
                errors.push_back(entry.path().filename().string() + ": " + reg_err);
            }
        }
    }

    if (changed_count > 0) notify_quickshell_reload(do_notify);

    std::cout << "{\"ok\":true,\"dir\":\"" << json_escape(scan_dir.string())
              << "\",\"found\":" << synced.size()
              << ",\"changed\":" << changed_count
              << ",\"errors\":" << json_str_array(errors) << "}\n";
    return 0;
}

int sub_migrate_legacy(int argc, char** argv) {
    (void)argc;
    (void)argv;
    SqliteDb db;
    std::string err;
    if (!db.open(widget_db_path(), err)) {
        std::cerr << err << "\n";
        return 1;
    }

    std::string xdg = trim(get_env_str("XDG_CONFIG_HOME"));
    fs::path cfg_dir = xdg.empty() ? (fs::path(get_env_str("HOME", "/tmp")) / ".config") : fs::path(xdg);
    fs::path settings_path = cfg_dir / "quickshell" / "settings.json";

    int migrated = 0;
    std::string raw;
    if (read_file_raw(settings_path, raw)) {
        JsonVal root;
        if (parse_json(raw, root) && root.is_object()) {
            int64_t ts = now_epoch();
            Stmt ins;
            if (ins.prepare(db.raw(),
                            "INSERT OR IGNORE INTO widget_kv (widget_id, namespace, key, value_json, updated_at) "
                            "VALUES (?,?,?,?,?);",
                            err)) {
                auto seed = [&](const std::string& wid, const std::string& ns, const std::string& k, const std::string& vjson) {
                    // Only migrate if widget exists in SQLite (foreign key)
                    WidgetRecord tmp;
                    bool exists = false;
                    std::string e2;
                    if (!load_widget_by_id(db, wid, tmp, exists, e2) || !exists) return;
                    ins.reset();
                    ins.bind_text(1, wid);
                    ins.bind_text(2, ns);
                    ins.bind_text(3, k);
                    ins.bind_text(4, vjson);
                    ins.bind_int64(5, ts);
                    if (ins.step() == SQLITE_DONE && sqlite3_changes(db.raw()) > 0) ++migrated;
                };

                // Weather legacy settings
                if (const auto* wc = root.get("desktopWeatherCity"); wc && wc->is_string()) {
                    seed("weather", "settings", "city", json_stringify(*wc));
                }
                if (const auto* wu = root.get("desktopWeatherUnits"); wu && wu->is_string()) {
                    seed("weather", "settings", "units", json_stringify(*wu));
                }

                // Generic desktopWidgetData (<wid>_cfg -> settings, other known keys -> data/settings)
                if (const auto* dwd = root.get("desktopWidgetData"); dwd && dwd->is_object()) {
                    static const std::map<std::string, std::pair<std::string, std::pair<std::string, std::string>>> kLegacyMap = {
                        {"habits_names", {"habits", {"settings", "names"}}},
                        {"countdown",    {"countdown", {"settings", "countdown"}}},
                        {"git_repo",     {"git", {"settings", "repo"}}},
                        {"water_goal",   {"water", {"settings", "goal"}}},
                        {"notes_text",   {"notes", {"data", "text"}}},
                        {"todos",        {"todo", {"data", "items"}}},
                        {"sticky_text",  {"sticky", {"data", "text"}}},
                        {"kanban",       {"kanban", {"data", "board"}}},
                        {"matrix",       {"eisenhower", {"data", "matrix"}}},
                        {"bookmarks",    {"bookmarks", {"data", "items"}}},
                        {"quicklaunch",  {"quicklaunch", {"data", "items"}}},
                        {"pixelpad_grid",{"pixelpad", {"data", "grid"}}},
                        {"flashcards",   {"flashcards", {"data", "cards"}}},
                        {"reading_page", {"reading", {"data", "state"}}},
                        {"tally_val",    {"tally", {"data", "val"}}},
                    };
                    for (const auto& [k, v] : dwd->obj) {
                        if (k.size() > 4 && k.compare(k.size() - 4, 4, "_cfg") == 0 && v.is_object()) {
                            std::string wid = to_lower(k.substr(0, k.size() - 4));
                            for (const auto& [fk, fv] : v.obj) {
                                seed(wid, "settings", fk, json_stringify(fv));
                            }
                        } else if (auto it = kLegacyMap.find(k); it != kLegacyMap.end()) {
                            seed(it->second.first, it->second.second.first, it->second.second.second, json_stringify(v));
                        } else {
                            size_t us = k.find('_');
                            if (us != std::string::npos && us > 0) {
                                std::string wid = to_lower(k.substr(0, us));
                                std::string subk = k.substr(us + 1);
                                seed(wid, "data", subk, json_stringify(v));
                            }
                        }
                    }
                }
            }
        }
    }

    // Also seed runtime widget data from ~/.local/state/quickshell/widget-data.json
    fs::path state_path = fs::path(get_env_str("HOME", "/tmp")) / ".local" / "state" / "quickshell" / "widget-data.json";
    std::string state_raw;
    if (read_file_raw(state_path, state_raw)) {
        JsonVal sroot;
        if (parse_json(state_raw, sroot) && sroot.is_object()) {
            int64_t ts = now_epoch();
            Stmt ins;
            if (ins.prepare(db.raw(),
                            "INSERT OR IGNORE INTO widget_kv (widget_id, namespace, key, value_json, updated_at) "
                            "VALUES (?,?,?,?,?);",
                            err)) {
                for (const auto& [k, v] : sroot.obj) {
                    if (k == "notifications" || k == "focusModes" || k == "focusTimer" || k.rfind("cache_", 0) == 0) continue;
                    std::string wid = to_lower(k);
                    std::string subk = "state";
                    size_t us = wid.find('_');
                    if (us != std::string::npos && us > 0) {
                        subk = wid.substr(us + 1);
                        wid = wid.substr(0, us);
                    }
                    WidgetRecord tmp;
                    bool exists = false;
                    std::string e2;
                    if (!load_widget_by_id(db, wid, tmp, exists, e2) || !exists) continue;
                    ins.reset();
                    ins.bind_text(1, wid);
                    ins.bind_text(2, "data");
                    ins.bind_text(3, subk);
                    ins.bind_text(4, json_stringify(v));
                    ins.bind_int64(5, ts);
                    if (ins.step() == SQLITE_DONE && sqlite3_changes(db.raw()) > 0) ++migrated;
                }
            }
        }
    }

    std::cout << "{\"ok\":true,\"migrated\":" << migrated << "}\n";
    return 0;
}

double read_cpu_temp_c() {
    auto try_read_temp = [](const fs::path& p) -> double {
        std::string s = read_file_trimmed(p);
        if (s.empty()) return -1.0;
        double v = std::atof(s.c_str());
        if (v <= 0.0) return -1.0;
        return (v > 1000.0) ? (v / 1000.0) : v;
    };

    std::error_code ec;
    fs::path hwmon_root("/sys/class/hwmon");
    if (fs::is_directory(hwmon_root, ec)) {
        for (const auto& d : fs::directory_iterator(hwmon_root, ec)) {
            std::string name = read_file_trimmed(d.path() / "name");
            if (name == "coretemp" || name == "k10temp" || name == "zenpower" ||
                name == "zenergy" || name == "cpu_thermal" || name == "soc_thermal" || name == "cputemp") {
                for (const auto& f : fs::directory_iterator(d.path(), ec)) {
                    std::string fn = f.path().filename().string();
                    if (fn.size() > 6 && fn.rfind("temp", 0) == 0 && fn.compare(fn.size() - 6, 6, "_label") == 0) {
                        std::string lbl = read_file_trimmed(f.path());
                        if (lbl == "Package id 0" || lbl == "Tctl" || lbl == "Tdie" ||
                            lbl.find("Package") != std::string::npos || lbl.find("CPU") != std::string::npos) {
                            fs::path tf = d.path() / (fn.substr(0, fn.size() - 6) + "_input");
                            double t = try_read_temp(tf);
                            if (t > 0.0) return t;
                        }
                    }
                }
                double t1 = try_read_temp(d.path() / "temp1_input");
                if (t1 > 0.0) return t1;
            }
        }
    }

    fs::path therm_root("/sys/class/thermal");
    if (fs::is_directory(therm_root, ec)) {
        for (const auto& z : fs::directory_iterator(therm_root, ec)) {
            std::string typ = read_file_trimmed(z.path() / "type");
            if (typ == "x86_pkg_temp" || typ == "TCPU" || typ == "TCPU_PCI" ||
                typ == "cpu-thermal" || typ == "cpu_thermal" || typ == "coretemp" || typ == "k10temp") {
                double t = try_read_temp(z.path() / "temp");
                if (t > 0.0) return t;
            }
        }
    }
    return -1.0;
}

const PermSpec* find_perm(const WidgetRecord& rec, const std::string& perm_id);

int sub_sys_stats(int argc, char** argv) {
    if (argc < 1) {
        std::cerr << "usage: dshell-ctl widget sys-stats <id> [--procs]\n";
        return 2;
    }
    std::string id = to_lower(trim(argv[0]));
    bool include_procs = false;
    for (int i = 1; i < argc; ++i) {
        if (std::string_view(argv[i]) == "--procs") include_procs = true;
    }

    SqliteDb db;
    std::string err;
    if (!db.open_readonly(widget_db_path(), err)) {
        std::cout << "{\"ok\":false,\"error\":\"" << json_escape(err) << "\"}\n";
        return 1;
    }

    WidgetRecord rec;
    bool found = false;
    if (!load_widget_by_id(db, id, rec, found, err) || !found) {
        std::cout << "{\"ok\":false,\"denied\":true,\"error\":\"Widget not registered\"}\n";
        return 1;
    }
    if (rec.status != "approved") {
        std::cout << "{\"ok\":false,\"denied\":true,\"permission\":\"system.cpu\",\"error\":\"Widget is not approved\"}\n";
        return 1;
    }
    const PermSpec* cpu_perm = find_perm(rec, "system.cpu");
    if (!cpu_perm || cpu_perm->state != "granted") {
        std::cout << "{\"ok\":false,\"denied\":true,\"permission\":\"system.cpu\",\"error\":\"Permission 'system.cpu' is not granted\"}\n";
        return 1;
    }

    // 1. /proc/stat CPU jiffies (total + per-core)
    struct CpuSample { std::string key; uint64_t total = 0; uint64_t idle = 0; };
    std::vector<CpuSample> cpus;
    {
        std::ifstream f("/proc/stat");
        std::string line;
        while (std::getline(f, line)) {
            if (line.rfind("cpu", 0) != 0) break;
            std::istringstream ss(line);
            CpuSample cs;
            ss >> cs.key;
            uint64_t vals[10] = {0};
            int cnt = 0;
            while (cnt < 10 && (ss >> vals[cnt])) {
                cs.total += vals[cnt];
                ++cnt;
            }
            if (cnt >= 4) {
                cs.idle = vals[3] + (cnt >= 5 ? vals[4] : 0);
                cpus.push_back(std::move(cs));
            }
        }
    }

    // 2. /proc/meminfo
    uint64_t mem_total_kb = 0, mem_avail_kb = 0;
    {
        std::ifstream f("/proc/meminfo");
        std::string line;
        while (std::getline(f, line)) {
            if (line.rfind("MemTotal:", 0) == 0) mem_total_kb = std::strtoull(line.c_str() + 9, nullptr, 10);
            else if (line.rfind("MemAvailable:", 0) == 0) mem_avail_kb = std::strtoull(line.c_str() + 13, nullptr, 10);
            if (mem_total_kb > 0 && mem_avail_kb > 0) break;
        }
    }

    // 3. Disk / via statvfs
    uint64_t disk_total = 0, disk_used = 0;
    struct statvfs stv{};
    if (::statvfs("/", &stv) == 0 && stv.f_blocks > 0) {
        uint64_t fr = static_cast<uint64_t>(stv.f_frsize > 0 ? stv.f_frsize : stv.f_bsize);
        disk_total = static_cast<uint64_t>(stv.f_blocks) * fr;
        uint64_t disk_free = static_cast<uint64_t>(stv.f_bfree) * fr;
        disk_used = (disk_total >= disk_free) ? (disk_total - disk_free) : 0;
    }

    // 4. Loadavg & uptime & temp
    std::string load_text;
    {
        std::ifstream f("/proc/loadavg");
        std::string l1, l2, l3;
        if (f >> l1 >> l2 >> l3) load_text = l1 + " " + l2 + " " + l3;
    }
    double uptime_sec = 0.0;
    {
        std::ifstream f("/proc/uptime");
        f >> uptime_sec;
    }
    double temp_c = read_cpu_temp_c();

    // 5. Optional top processes
    struct ProcInfo { std::string name; std::string cpu; std::string mem; };
    std::vector<ProcInfo> procs;
    if (include_procs) {
        std::string ps_out;
        int ps_rc = 0;
        if (run_capture_timeout({"ps", "-eo", "comm,%cpu,%mem", "--no-headers", "--sort=-%cpu"}, 2500, ps_out, ps_rc) && ps_rc == 0) {
            std::istringstream ss(ps_out);
            std::string line;
            while (std::getline(ss, line) && procs.size() < 4) {
                std::string t = trim(line);
                if (t.empty()) continue;
                size_t sp2 = t.find_last_of(" \t");
                if (sp2 == std::string::npos) continue;
                std::string mem_s = t.substr(sp2 + 1);
                std::string left = trim(t.substr(0, sp2));
                size_t sp1 = left.find_last_of(" \t");
                if (sp1 == std::string::npos) continue;
                std::string cpu_s = left.substr(sp1 + 1);
                std::string name_s = trim(left.substr(0, sp1));
                if (!name_s.empty()) procs.push_back({name_s, cpu_s, mem_s});
            }
        }
    }

    std::cout << "{\"ok\":true,\"cpus\":[";
    for (size_t i = 0; i < cpus.size(); ++i) {
        if (i > 0) std::cout << ",";
        std::cout << "{\"key\":\"" << json_escape(cpus[i].key)
                  << "\",\"total\":" << cpus[i].total
                  << ",\"idle\":" << cpus[i].idle << "}";
    }
    std::cout << "],\"memTotalKb\":" << mem_total_kb
              << ",\"memAvailKb\":" << mem_avail_kb
              << ",\"diskTotalBytes\":" << disk_total
              << ",\"diskUsedBytes\":" << disk_used
              << ",\"load\":\"" << json_escape(load_text) << "\""
              << ",\"uptimeSec\":" << static_cast<int64_t>(uptime_sec)
              << ",\"tempC\":" << temp_c
              << ",\"procs\":[";
    for (size_t i = 0; i < procs.size(); ++i) {
        if (i > 0) std::cout << ",";
        std::cout << "{\"name\":\"" << json_escape(procs[i].name)
                  << "\",\"cpu\":\"" << json_escape(procs[i].cpu)
                  << "\",\"mem\":\"" << json_escape(procs[i].mem) << "\"}";
    }
    std::cout << "]}\n";
    return 0;
}

int sub_kv_clear(int argc, char** argv) {
    if (argc < 1) {
        std::cerr << "usage: dshell-ctl widget kv-clear <id> [settings|data]\n";
        return 2;
    }
    std::string id = to_lower(trim(argv[0]));
    std::string ns = (argc >= 2) ? to_lower(trim(argv[1])) : "";
    if (!ns.empty() && ns != "settings" && ns != "data") {
        std::cerr << "Invalid namespace (expected settings or data)\n";
        return 2;
    }

    SqliteDb db;
    std::string err;
    if (!db.open(widget_db_path(), err)) {
        std::cerr << err << "\n";
        return 1;
    }

    Stmt st;
    if (ns.empty()) {
        if (!st.prepare(db.raw(), "DELETE FROM widget_kv WHERE widget_id = ?;", err)) {
            std::cerr << err << "\n";
            return 1;
        }
        st.bind_text(1, id);
    } else {
        if (!st.prepare(db.raw(), "DELETE FROM widget_kv WHERE widget_id = ? AND namespace = ?;", err)) {
            std::cerr << err << "\n";
            return 1;
        }
        st.bind_text(1, id);
        st.bind_text(2, ns);
    }
    if (st.step() != SQLITE_DONE) {
        std::cerr << sqlite3_errmsg(db.raw()) << "\n";
        return 1;
    }
    std::cout << "{\"ok\":true,\"deleted\":" << sqlite3_changes(db.raw()) << "}\n";
    return 0;
}

int sub_kv_dump(int argc, char** argv) {
    (void)argc;
    (void)argv;
    SqliteDb db;
    std::string err;
    if (!db.open_readonly(widget_db_path(), err)) {
        std::cerr << err << "\n";
        return 1;
    }

    Stmt st;
    if (!st.prepare(db.raw(),
                    "SELECT widget_id, namespace, key, value_json FROM widget_kv "
                    "ORDER BY widget_id ASC, namespace ASC, key ASC;",
                    err)) {
        std::cerr << err << "\n";
        return 1;
    }

    // Group by widget_id -> namespace -> key -> value_json
    std::map<std::string, std::map<std::string, std::vector<std::pair<std::string, std::string>>>> grouped;
    while (st.step() == SQLITE_ROW) {
        grouped[st.col_text(0)][st.col_text(1)].emplace_back(st.col_text(2), st.col_text(3));
    }

    std::cout << "{\"ok\":true,\"widgets\":{";
    bool first_w = true;
    for (const auto& [wid, ns_map] : grouped) {
        if (!first_w) std::cout << ",";
        first_w = false;
        std::cout << "\"" << json_escape(wid) << "\":{";
        bool first_n = true;
        for (const auto& [ns, kvs] : ns_map) {
            if (!first_n) std::cout << ",";
            first_n = false;
            std::cout << "\"" << json_escape(ns) << "\":{";
            for (size_t i = 0; i < kvs.size(); ++i) {
                if (i > 0) std::cout << ",";
                std::cout << "\"" << json_escape(kvs[i].first) << "\":" << kvs[i].second;
            }
            std::cout << "}";
        }
        std::cout << "}";
    }
    std::cout << "}}\n";
    return 0;
}

bool extract_http_host(const std::string& url, std::string& out_host) {
    out_host.clear();
    std::string u = trim(url);
    size_t pos = 0;
    if (u.rfind("https://", 0) == 0) pos = 8;
    else if (u.rfind("http://", 0) == 0) pos = 7;
    else return false;

    for (unsigned char c : u) {
        if (c < 0x20 || c == 0x7f || std::isspace(c)) return false;
    }

    size_t end = u.find_first_of("/?#", pos);
    std::string auth = (end == std::string::npos) ? u.substr(pos) : u.substr(pos, end - pos);
    if (auth.empty()) return false;
    size_t at = auth.rfind('@');
    if (at != std::string::npos) auth = auth.substr(at + 1);
    if (auth.empty()) return false;

    std::string host;
    if (auth.front() == '[') {
        size_t rb = auth.find(']');
        if (rb == std::string::npos || rb <= 1) return false;
        host = auth.substr(1, rb - 1);
    } else {
        size_t colon = auth.find(':');
        host = (colon == std::string::npos) ? auth : auth.substr(0, colon);
    }
    host = to_lower(trim(host));
    if (host.empty()) return false;
    out_host = host;
    return true;
}

bool host_matches_scope(const std::string& host, const std::vector<std::string>& scopes) {
    if (scopes.empty()) return false;
    for (const auto& raw_s : scopes) {
        std::string s = to_lower(trim(raw_s));
        if (s.empty()) continue;
        if (s == "*") return true;
        if (s.rfind("*.", 0) == 0 && s.size() > 2) {
            std::string suffix = s.substr(2);
            if (host == suffix) return true;
            if (host.size() > suffix.size() + 1 &&
                host[host.size() - suffix.size() - 1] == '.' &&
                host.compare(host.size() - suffix.size(), suffix.size(), suffix) == 0) {
                return true;
            }
        } else if (host == s) {
            return true;
        }
    }
    return false;
}

std::vector<std::string> parse_scope_array(const std::string& scope_json) {
    std::vector<std::string> out;
    JsonVal v;
    if (parse_json(scope_json, v) && v.is_array()) {
        for (const auto& el : v.arr) {
            if (el.is_string() && !trim(el.str).empty()) out.push_back(trim(el.str));
        }
    }
    return out;
}

const PermSpec* find_perm(const WidgetRecord& rec, const std::string& perm_id) {
    for (const auto& p : rec.permissions) {
        if (p.id == perm_id) return &p;
    }
    return nullptr;
}

int sub_net(int argc, char** argv) {
    if (argc < 2) {
        std::cerr << "usage: dshell-ctl widget net <id> <url> [--method GET|POST] [--body <data>] [--header <K: V>] [--timeout <ms>]\n";
        return 2;
    }
    std::string id = to_lower(trim(argv[0]));
    std::string url = trim(argv[1]);
    std::string method = "GET";
    std::string body;
    std::vector<std::string> headers;
    int timeout_ms = 10000;

    for (int i = 2; i < argc; ++i) {
        std::string a = argv[i];
        if (a == "--method" && i + 1 < argc) method = to_lower(trim(argv[++i]));
        else if (a == "--body" && i + 1 < argc) body = argv[++i];
        else if (a == "--header" && i + 1 < argc) headers.push_back(argv[++i]);
        else if (a == "--timeout" && i + 1 < argc) timeout_ms = std::clamp(std::atoi(argv[++i]), 1000, 30000);
    }
    if (method != "get" && method != "post" && method != "head") method = "get";
    for (char& c : method) c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));

    SqliteDb db;
    std::string err;
    if (!db.open_readonly(widget_db_path(), err)) {
        std::cout << "{\"ok\":false,\"error\":\"" << json_escape(err) << "\"}\n";
        return 1;
    }

    WidgetRecord rec;
    bool found = false;
    if (!load_widget_by_id(db, id, rec, found, err) || !found) {
        std::cout << "{\"ok\":false,\"denied\":true,\"error\":\"Widget not registered\"}\n";
        return 1;
    }
    if (rec.status != "approved") {
        std::cout << "{\"ok\":false,\"denied\":true,\"permission\":\"network\",\"error\":\"Widget is not approved\"}\n";
        return 1;
    }
    const PermSpec* net_perm = find_perm(rec, "network");
    if (!net_perm || net_perm->state != "granted") {
        std::cout << "{\"ok\":false,\"denied\":true,\"permission\":\"network\",\"error\":\"Permission 'network' is not granted\"}\n";
        return 1;
    }

    std::string host;
    if (!extract_http_host(url, host)) {
        std::cout << "{\"ok\":false,\"error\":\"Invalid HTTP(S) URL\"}\n";
        return 1;
    }
    auto scopes = parse_scope_array(net_perm->scope_json);
    if (!host_matches_scope(host, scopes)) {
        std::cout << "{\"ok\":false,\"denied\":true,\"permission\":\"network\",\"error\":\"Host '"
                  << json_escape(host) << "' is outside granted network scope\"}\n";
        return 1;
    }

    if (!command_exists("curl")) {
        std::cout << "{\"ok\":false,\"error\":\"curl is not installed\"}\n";
        return 1;
    }

    static constexpr const char* kMarker = "\n__DSHELL_HTTP_STATUS__:";
    int sec = std::max(1, (timeout_ms + 999) / 1000);
    std::vector<std::string> cmd = {
        "curl", "-sS",
        "--max-redirs", "0",
        "--proto", "=http,https",
        "--max-time", std::to_string(sec),
        "--max-filesize", "2097152",
        "-X", method,
        "-w", std::string(kMarker) + "%{http_code}"
    };
    for (const auto& h : headers) {
        cmd.push_back("-H");
        cmd.push_back(h);
    }
    if (!body.empty() && method == "POST") {
        cmd.push_back("--data-raw");
        cmd.push_back(body);
    }
    cmd.push_back("--");
    cmd.push_back(url);

    std::string out;
    int rc = 0;
    if (!run_capture_timeout(cmd, timeout_ms + 2000, out, rc, false, 2u * 1024u * 1024u)) {
        std::cout << "{\"ok\":false,\"error\":\"Network request timed out\"}\n";
        return 1;
    }

    int http_status = 0;
    std::string resp_body = out;
    size_t mpos = out.rfind(kMarker);
    if (mpos != std::string::npos) {
        http_status = std::atoi(out.substr(mpos + std::strlen(kMarker)).c_str());
        resp_body = out.substr(0, mpos);
    }
    if (resp_body.size() > 524288) {
        resp_body.resize(524288);
    }

    bool ok = (rc == 0 && http_status >= 200 && http_status < 400);
    std::cout << "{\"ok\":" << (ok ? "true" : "false")
              << ",\"status\":" << http_status
              << ",\"body\":\"" << json_escape(resp_body) << "\"}\n";
    return ok ? 0 : 1;
}

int sub_exec(int argc, char** argv) {
    if (argc < 2) {
        std::cerr << "usage: dshell-ctl widget exec <id> <script> [args...]\n";
        return 2;
    }
    std::string id = to_lower(trim(argv[0]));
    std::string script = trim(argv[1]);

    SqliteDb db;
    std::string err;
    if (!db.open_readonly(widget_db_path(), err)) {
        std::cout << "{\"ok\":false,\"error\":\"" << json_escape(err) << "\"}\n";
        return 1;
    }

    WidgetRecord rec;
    bool found = false;
    if (!load_widget_by_id(db, id, rec, found, err) || !found) {
        std::cout << "{\"ok\":false,\"denied\":true,\"error\":\"Widget not registered\"}\n";
        return 1;
    }
    if (rec.status != "approved") {
        std::cout << "{\"ok\":false,\"denied\":true,\"permission\":\"exec\",\"error\":\"Widget is not approved\"}\n";
        return 1;
    }
    const PermSpec* exec_perm = find_perm(rec, "exec");
    if (!exec_perm || exec_perm->state != "granted") {
        std::cout << "{\"ok\":false,\"denied\":true,\"permission\":\"exec\",\"error\":\"Permission 'exec' is not granted\"}\n";
        return 1;
    }

    auto scopes = parse_scope_array(exec_perm->scope_json);
    if (!scopes.empty()) {
        bool allowed = false;
        for (const auto& s : scopes) {
            if (s == "*" || s == script) { allowed = true; break; }
        }
        if (!allowed) {
            std::cout << "{\"ok\":false,\"denied\":true,\"permission\":\"exec\",\"error\":\"Script '"
                      << json_escape(script) << "' is outside granted exec scope\"}\n";
            return 1;
        }
    }

    fs::path script_abs;
    if (!resolve_pkg_file(fs::path(rec.path), script, script_abs)) {
        std::cout << "{\"ok\":false,\"error\":\"Script not found inside widget package\"}\n";
        return 1;
    }

    const PermSpec* net_perm = find_perm(rec, "network");
    bool allow_net = (net_perm && net_perm->state == "granted");
    bool sandboxed = false;
    std::vector<std::string> cmd;

    if (command_exists("bwrap")) {
        sandboxed = true;
        cmd = {
            "bwrap",
            "--die-with-parent",
            "--new-session",
            "--unshare-pid",
            "--ro-bind", "/usr", "/usr",
            "--ro-bind", "/etc", "/etc",
            "--symlink", "usr/bin", "/bin",
            "--symlink", "usr/bin", "/sbin",
            "--symlink", "usr/lib", "/lib",
            "--symlink", "usr/lib", "/lib64",
            "--proc", "/proc",
            "--dev", "/dev",
            "--tmpfs", "/tmp",
            "--ro-bind", rec.path, rec.path,
            "--chdir", rec.path,
            "--clearenv",
            "--setenv", "PATH", "/usr/bin:/bin",
            "--setenv", "HOME", "/tmp",
            "--setenv", "WIDGET_ID", rec.id,
            "--setenv", "WIDGET_DIR", rec.path
        };
        if (!allow_net) {
            cmd.push_back("--unshare-net");
        }
        cmd.push_back("--");
        cmd.push_back("/usr/bin/sh");
        cmd.push_back(script_abs.string());
    } else {
        std::cout << "{\"ok\":false,\"denied\":true,\"sandboxed\":false,\"error\":\"bubblewrap (bwrap) is required for sandboxed widget exec\"}\n";
        return 1;
    }
    for (int i = 2; i < argc; ++i) {
        cmd.push_back(argv[i]);
    }

    std::string out;
    int rc = 0;
    if (!run_capture_timeout(cmd, 15000, out, rc, true, 512u * 1024u)) {
        std::cout << "{\"ok\":false,\"sandboxed\":" << (sandboxed ? "true" : "false")
                  << ",\"error\":\"Helper script timed out\"}\n";
        return 1;
    }
    if (out.size() > 262144) out.resize(262144);

    std::cout << "{\"ok\":" << (rc == 0 ? "true" : "false")
              << ",\"exitCode\":" << rc
              << ",\"sandboxed\":" << (sandboxed ? "true" : "false")
              << ",\"output\":\"" << json_escape(out) << "\"}\n";
    return rc == 0 ? 0 : 1;
}

int sub_host_exec(int argc, char** argv) {
    if (argc < 2) {
        std::cerr << "usage: dshell-ctl widget host-exec <id> <script> [args...]\n";
        return 2;
    }
    std::string id = to_lower(trim(argv[0]));
    std::string script = trim(argv[1]);

    SqliteDb db;
    std::string err;
    if (!db.open_readonly(widget_db_path(), err)) {
        std::cout << "{\"ok\":false,\"error\":\"" << json_escape(err) << "\"}\n";
        return 1;
    }

    WidgetRecord rec;
    bool found = false;
    if (!load_widget_by_id(db, id, rec, found, err) || !found) {
        std::cout << "{\"ok\":false,\"denied\":true,\"error\":\"Widget not registered\"}\n";
        return 1;
    }
    if (rec.status != "approved") {
        std::cout << "{\"ok\":false,\"denied\":true,\"permission\":\"host_exec\",\"error\":\"Widget is not approved\"}\n";
        return 1;
    }
    const PermSpec* hexec_perm = find_perm(rec, "host_exec");
    if (!hexec_perm || hexec_perm->state != "granted") {
        std::cout << "{\"ok\":false,\"denied\":true,\"permission\":\"host_exec\",\"error\":\"Permission 'host_exec' is not granted\"}\n";
        return 1;
    }

    auto scopes = parse_scope_array(hexec_perm->scope_json);
    if (!scopes.empty()) {
        bool allowed = false;
        for (const auto& s : scopes) {
            if (s == "*" || s == script) { allowed = true; break; }
        }
        if (!allowed) {
            std::cout << "{\"ok\":false,\"denied\":true,\"permission\":\"host_exec\",\"error\":\"Script '"
                      << json_escape(script) << "' is outside granted host_exec scope\"}\n";
            return 1;
        }
    }

    fs::path script_abs;
    if (!resolve_pkg_file(fs::path(rec.path), script, script_abs)) {
        std::cout << "{\"ok\":false,\"error\":\"Script not found inside widget package\"}\n";
        return 1;
    }

    std::vector<std::string> cmd = {"/usr/bin/sh", script_abs.string()};
    for (int i = 2; i < argc; ++i) cmd.push_back(argv[i]);

    std::string out;
    int rc = 0;
    if (!run_capture_timeout(cmd, 15000, out, rc, true)) {
        std::cout << "{\"ok\":false,\"error\":\"Host helper script timed out\"}\n";
        return 1;
    }
    if (out.size() > 262144) out.resize(262144);

    std::cout << "{\"ok\":" << (rc == 0 ? "true" : "false")
              << ",\"exitCode\":" << rc
              << ",\"output\":\"" << json_escape(out) << "\"}\n";
    return rc == 0 ? 0 : 1;
}

} // namespace

int cmd_widget(int argc, char** argv) {
    if (argc < 1) {
        std::cerr << "usage: dshell-ctl widget <register|scan|sync-builtins|migrate-legacy|list|get|approve|set-perm|set-status|remove|kv-get|kv-set|kv-clear|kv-dump|net|exec|host-exec|sys-stats> [args...]\n";
        return 2;
    }
    std::string_view action(argv[0]);
    int sub_argc = argc - 1;
    char** sub_argv = argv + 1;

    if (action == "register")       return sub_register(sub_argc, sub_argv);
    if (action == "scan")           return sub_scan(sub_argc, sub_argv);
    if (action == "sync-builtins")  return sub_sync_builtins(sub_argc, sub_argv);
    if (action == "migrate-legacy") return sub_migrate_legacy(sub_argc, sub_argv);
    if (action == "list")           return sub_list(sub_argc, sub_argv);
    if (action == "get")            return sub_get(sub_argc, sub_argv);
    if (action == "approve")        return sub_approve(sub_argc, sub_argv);
    if (action == "set-perm")       return sub_set_perm(sub_argc, sub_argv);
    if (action == "set-status")     return sub_set_status(sub_argc, sub_argv);
    if (action == "remove")         return sub_remove(sub_argc, sub_argv);
    if (action == "kv-get")         return sub_kv_get(sub_argc, sub_argv);
    if (action == "kv-set")         return sub_kv_set(sub_argc, sub_argv);
    if (action == "kv-clear")       return sub_kv_clear(sub_argc, sub_argv);
    if (action == "kv-dump")        return sub_kv_dump(sub_argc, sub_argv);
    if (action == "net")            return sub_net(sub_argc, sub_argv);
    if (action == "exec")           return sub_exec(sub_argc, sub_argv);
    if (action == "host-exec")      return sub_host_exec(sub_argc, sub_argv);
    if (action == "sys-stats")      return sub_sys_stats(sub_argc, sub_argv);

    std::cerr << "dshell-ctl widget: unknown action '" << action << "'\n";
    return 2;
}

} // namespace dshell
