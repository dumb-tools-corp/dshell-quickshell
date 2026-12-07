#include "commands.hpp"
#include "common.hpp"
#include "json_mini.hpp"

#include <algorithm>
#include <cctype>
#include <cerrno>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <ctime>
#include <sys/stat.h>
#include <fstream>
#include <iostream>
#include <set>
#include <sstream>
#include <string>
#include <string_view>
#include <sys/file.h>
#include <unistd.h>
#include <vector>

namespace dshell {

// 1. atomic-write <target_path> [mode_octal]
int cmd_atomic_write(int argc, char** argv) {
    if (argc < 1 || trim(argv[0]).empty()) {
        std::cerr << "usage: dshell-ctl atomic-write <target_path> [mode_octal]\n";
        return 2;
    }

    bool has_explicit_mode = false;
    unsigned int mode = 0644;
    if (argc >= 2 && !trim(argv[1]).empty()) {
        std::string mstr = trim(argv[1]);
        char* endp = nullptr;
        errno = 0;
        unsigned long parsed = std::strtoul(mstr.c_str(), &endp, 8);
        if (errno != 0 || !endp || *endp != '\0') {
            std::cerr << "invalid mode: " << argv[1] << "\n";
            return 2;
        }
        mode = static_cast<unsigned int>(parsed & 07777);
        has_explicit_mode = true;
    }

    std::string payload;
    char buf[8192];
    while (true) {
        ssize_t n = ::read(STDIN_FILENO, buf, sizeof(buf));
        if (n > 0) payload.append(buf, static_cast<size_t>(n));
        else if (n == 0) break;
        else if (errno == EINTR) continue;
        else {
            std::cerr << "atomic-write: stdin read error: " << std::strerror(errno) << "\n";
            return 1;
        }
    }

    if (!atomic_write_bytes(fs::path(expand_home(argv[0])), payload, has_explicit_mode, mode)) {
        std::cerr << "atomic-write: failed writing " << argv[0] << "\n";
        return 1;
    }
    return 0;
}

// 2. clipboard-folders [--parse <arg>...]
namespace {
struct ClipItem { std::string path; bool is_file; };

std::vector<ClipItem> parse_clip_candidates(const std::string& raw) {
    std::vector<ClipItem> out;
    std::set<std::string> seen;
    std::istringstream iss(raw);
    std::string line;
    while (std::getline(iss, line)) {
        std::string s = trim(line);
        while (!s.empty() && (s.front() == '"' || s.front() == '\'')) s.erase(s.begin());
        while (!s.empty() && (s.back() == '"' || s.back() == '\'')) s.pop_back();
        if (s.empty() || s[0] == '#' || s == "copy" || s == "cut") continue;

        if (s.rfind("file://", 0) == 0) {
            std::string rest = s.substr(7);
            size_t slash = rest.find('/');
            if (slash == std::string::npos) continue;
            s = url_decode(rest.substr(slash));
        } else if (!(s[0] == '/' || s == "~" || (s.size() >= 2 && s[0] == '~' && s[1] == '/'))) {
            continue;
        }

        s = expand_home(s);
        std::error_code ec;
        if (!s.empty() && fs::exists(s, ec) && !ec) {
            std::string norm = fs::path(s).lexically_normal().string();
            while (norm.size() > 1 && norm.back() == '/') norm.pop_back();
            if (seen.insert(norm).second) {
                bool is_dir = fs::is_directory(norm, ec);
                out.push_back({norm, !is_dir});
            }
        }
    }
    return out;
}
} // namespace

int cmd_clipboard_folders(int argc, char** argv) {
    std::vector<ClipItem> items;
    if (argc >= 1 && std::string_view(argv[0]) == "--parse") {
        std::string raw;
        for (int i = 1; i < argc; ++i) {
            if (i > 1) raw.push_back('\n');
            raw += argv[i];
        }
        items = parse_clip_candidates(raw);
    } else {
        const char* mimes[] = {
            "x-special/gnome-copied-files",
            "text/uri-list",
            "text/plain;charset=utf-8",
            "text/plain"
        };
        for (const char* mime : mimes) {
            std::string out;
            int code = -1;
            if (run_capture_timeout({"wl-paste", "--no-newline", "--type", mime}, 1500, out, code) && code == 0) {
                if (!trim(out).empty()) {
                    items = parse_clip_candidates(out);
                    if (!items.empty()) break;
                }
            }
        }
    }

    std::cout << "{\"paths\":[";
    for (size_t i = 0; i < items.size(); ++i) {
        if (i) std::cout << ",";
        std::cout << "\"" << json_escape(items[i].path) << "\"";
    }
    std::cout << "],\"items\":[";
    for (size_t i = 0; i < items.size(); ++i) {
        if (i) std::cout << ",";
        std::cout << "{\"path\":\"" << json_escape(items[i].path)
                  << "\",\"isFile\":" << (items[i].is_file ? "true" : "false") << "}";
    }
    std::cout << "]}\n";
    return 0;
}

// 3. battery-limit [get|on|off|1|0|true|false]
namespace {
bool write_sysfs_val(const std::string& path, const std::string& val) {
    if (::access(path.c_str(), W_OK) == 0) {
        std::ofstream out(path);
        if (out) {
            out << val << "\n";
            out.flush();
            return static_cast<bool>(out);
        }
    }
    return run_sync({"pkexec", "/bin/sh", "-c", "printf \"%s\\n\" \"$1\" > \"$2\"", "_", val, path}) == 0;
}

std::string find_battery_threshold() {
    std::string fallback;
    std::error_code ec;
    const fs::path base("/sys/class/power_supply");
    if (!fs::exists(base, ec)) return "";
    for (const auto& entry : fs::directory_iterator(base, ec)) {
        if (!entry.is_directory(ec)) continue;
        if (read_file_trimmed(entry.path() / "type") != "Battery") continue;
        fs::path thresh = entry.path() / "charge_control_end_threshold";
        if (!fs::exists(thresh, ec)) continue;
        std::string scope = to_lower(read_file_trimmed(entry.path() / "scope"));
        if (scope.empty()) scope = "system";
        if (scope != "device") return thresh.string();
        if (fallback.empty()) fallback = thresh.string();
    }
    return fallback;
}
} // namespace

int cmd_battery_limit(int argc, char** argv) {
    std::string action = (argc >= 1) ? std::string(argv[0]) : "get";
    const std::string acer_path = "/sys/bus/wmi/drivers/acer-wmi-battery/health_mode";
    std::error_code ec;

    if (fs::exists(acer_path, ec)) {
        if (action == "get") { std::cout << read_file_trimmed(acer_path) << "\n"; return 0; }
        if (action == "on" || action == "1" || action == "true") {
            if (!write_sysfs_val(acer_path, "1")) return 1;
            std::string actual = read_file_trimmed(acer_path);
            std::cout << actual << "\n";
            return (actual == "1") ? 0 : 1;
        }
        if (action == "off" || action == "0" || action == "false") {
            if (!write_sysfs_val(acer_path, "0")) return 1;
            std::string actual = read_file_trimmed(acer_path);
            std::cout << actual << "\n";
            return (actual == "0") ? 0 : 1;
        }
        std::cerr << "Usage: dshell-ctl battery-limit {get|on|off}\n";
        return 2;
    }

    std::string thresh = find_battery_threshold();
    if (!thresh.empty() && fs::exists(thresh, ec)) {
        auto parse_num = [](const std::string& s, int& out) -> bool {
            if (s.empty()) return false;
            for (char c : s) if (!std::isdigit(static_cast<unsigned char>(c))) return false;
            out = std::atoi(s.c_str());
            return true;
        };
        if (action == "get") {
            int v = 100;
            bool ok = parse_num(read_file_trimmed(thresh), v);
            std::cout << ((ok && v <= 85) ? "1\n" : "0\n");
            return 0;
        }
        if (action == "on" || action == "1" || action == "true") {
            if (!write_sysfs_val(thresh, "80")) return 1;
            int v = 100;
            bool ok = parse_num(read_file_trimmed(thresh), v) && v <= 85;
            std::cout << (ok ? "1\n" : "0\n");
            return ok ? 0 : 1;
        }
        if (action == "off" || action == "0" || action == "false") {
            if (!write_sysfs_val(thresh, "100")) return 1;
            int v = 0;
            bool ok = parse_num(read_file_trimmed(thresh), v) && v >= 95;
            std::cout << (ok ? "0\n" : "1\n");
            return ok ? 0 : 1;
        }
        std::cerr << "Usage: dshell-ctl battery-limit {get|on|off}\n";
        return 2;
    }

    std::cerr << "unsupported\n";
    return 1;
}

// 4. graceful-sleep [--dry-run] [--force]
namespace {
bool is_discharging() {
    bool saw_battery = false;
    std::error_code ec;
    const fs::path base("/sys/class/power_supply");
    if (!fs::exists(base, ec)) return false;
    for (const auto& entry : fs::directory_iterator(base, ec)) {
        if (!entry.is_directory(ec)) continue;
        if (read_file_trimmed(entry.path() / "type") == "Battery") {
            saw_battery = true;
            std::string st = read_file_trimmed(entry.path() / "status");
            if (st == "Discharging") return true;
            if (st == "Charging" || st == "Full") return false;
        }
    }
    if (!saw_battery) return false;
    for (const auto& entry : fs::directory_iterator(base, ec)) {
        if (!entry.is_directory(ec)) continue;
        if (read_file_trimmed(entry.path() / "type") == "Mains") {
            if (read_file_trimmed(entry.path() / "online") == "1") return false;
        }
    }
    return true;
}
} // namespace

int cmd_graceful_sleep(int argc, char** argv) {
    bool dry_run = false, force = false;
    for (int i = 0; i < argc; ++i) {
        std::string_view a(argv[i]);
        if (a == "--dry-run") dry_run = true;
        else if (a == "--force") force = true;
    }
    std::string lock_path = user_runtime_dir() + "/quickshell-battery-sleep.lock";
    int lock_fd = ::open(lock_path.c_str(), O_CREAT | O_WRONLY | O_CLOEXEC, 0600);
    if (lock_fd < 0) return 1;
    if (::flock(lock_fd, LOCK_EX | LOCK_NB) != 0) {
        ::close(lock_fd);
        return 0;
    }
    if (!force && !is_discharging()) { if (lock_fd >= 0) ::close(lock_fd); return 0; }
    if (dry_run) {
        std::cout << "Dry run: would sync disk buffers and run systemctl suspend (keeping all apps open).\n";
        if (lock_fd >= 0) ::close(lock_fd);
        return 0;
    }
    ::sync();
    if (!force && !is_discharging()) { if (lock_fd >= 0) ::close(lock_fd); return 0; }
    int rc = run_sync({"systemctl", "suspend"});
    if (lock_fd >= 0) ::close(lock_fd);
    return rc;
}

// 5. nightlight <on <kelvin> | off | shader-path <kelvin>>
namespace {
constexpr const char* kShader2700 =
    "#version 300 es\nprecision mediump float;\nin vec2 v_texcoord;\nuniform sampler2D tex;\nout vec4 fragColor;\n\n"
    "void main() {\n    vec4 c = texture(tex, v_texcoord);\n    c.rgb *= vec3(1.0, 0.72, 0.46);\n    fragColor = c;\n}\n";
constexpr const char* kShader3400 =
    "#version 300 es\nprecision mediump float;\nin vec2 v_texcoord;\nuniform sampler2D tex;\nout vec4 fragColor;\n\n"
    "void main() {\n    vec4 c = texture(tex, v_texcoord);\n    c.rgb *= vec3(1.0, 0.82, 0.62);\n    fragColor = c;\n}\n";
constexpr const char* kShader4200 =
    "#version 300 es\nprecision mediump float;\nin vec2 v_texcoord;\nuniform sampler2D tex;\nout vec4 fragColor;\n\n"
    "void main() {\n    vec4 c = texture(tex, v_texcoord);\n    c.rgb *= vec3(1.0, 0.90, 0.78);\n    fragColor = c;\n}\n";

int parse_kelvin(std::string_view raw) {
    std::string s = trim(raw);
    if (!s.empty() && (s.back() == 'k' || s.back() == 'K')) s.pop_back();
    if (s.empty()) return 3400;
    for (char c : s) if (!std::isdigit(static_cast<unsigned char>(c))) return 3400;
    return std::clamp(std::atoi(s.c_str()), 2000, 6500);
}

std::string materialize_nightlight_shader(int k) {
    const char* tag = "3400k";
    const char* src = kShader3400;
    if (k >= 3800) { tag = "4200k"; src = kShader4200; }
    else if (k <= 3000) { tag = "2700k"; src = kShader2700; }
    std::string out_path = user_runtime_dir() + "/dshell-nightlight-" + tag + ".glsl";
    std::error_code ec;
    if (!fs::exists(out_path, ec)) {
        atomic_write_bytes(out_path, src, true, 0644);
    }
    return out_path;
}

std::string escape_lua(std::string_view s) {
    std::string out;
    out.reserve(s.size() + 8);
    for (char c : s) {
        if (c == '\\' || c == '\'' || c == '"') out.push_back('\\');
        if (c == '\r') { out += "\\r"; continue; }
        if (c == '\n') { out += "\\n"; continue; }
        out.push_back(c);
    }
    return out;
}
} // namespace

int cmd_nightlight(int argc, char** argv) {
    if (argc < 1) {
        std::cerr << "usage: dshell-ctl nightlight <on <kelvin> | off | shader-path <kelvin>>\n";
        return 2;
    }
    std::string_view mode(argv[0]);
    const std::string clear_lua = "hl.config({ decoration = { screen_shader = '' } })";

    if (mode == "shader-path") {
        std::cout << materialize_nightlight_shader((argc >= 2) ? parse_kelvin(argv[1]) : 3400) << "\n";
        return 0;
    }
    if (mode == "off") {
        (void)run_sync({"pkill", "-x", "hyprsunset"}, true);
        (void)run_sync({"hyprctl", "eval", clear_lua}, true);
        return 0;
    }
    if (mode == "on") {
        int k = (argc >= 2) ? parse_kelvin(argv[1]) : 3400;
        if (command_exists("hyprsunset")) {
            (void)run_sync({"pkill", "-x", "hyprsunset"}, true);
            for (int i = 0; i < 6; ++i) {
                if (run_sync({"pgrep", "-x", "hyprsunset"}, true) != 0) break;
                ::usleep(50000);
            }
            (void)run_sync({"hyprctl", "eval", clear_lua}, true);
            std::string kstr = std::to_string(k);
            int devnull = ::open("/dev/null", O_RDWR);
            if (devnull >= 0) {
                ::dup2(devnull, STDOUT_FILENO);
                ::dup2(devnull, STDERR_FILENO);
                if (devnull > 2) ::close(devnull);
            }
            ::execlp("hyprsunset", "hyprsunset", "-t", kstr.c_str(), nullptr);
            return 127;
        }
        std::string shader = materialize_nightlight_shader(k);
        std::string set_lua = "hl.config({ decoration = { screen_shader = '" + escape_lua(shader) + "' } })";
        (void)run_sync({"hyprctl", "eval", set_lua}, true);
        return 0;
    }
    std::cerr << "usage: dshell-ctl nightlight <on <kelvin> | off | shader-path <kelvin>>\n";
    return 2;
}

// 6. annotate-ops <ops_json> <editor_path>
int cmd_annotate_ops(int argc, char** argv) {
    if (argc < 2) {
        std::cerr << "usage: dshell-ctl annotate-ops <ops_json> <editor_path>\n";
        return 2;
    }
    std::string ops_json = argv[0];
    std::string editor_path = argv[1];
    std::string tmpl = user_runtime_dir() + "/qs_annotate_ops_XXXXXX";
    std::vector<char> tmpl_buf(tmpl.begin(), tmpl.end());
    tmpl_buf.push_back('\0');
    int fd = ::mkstemp(tmpl_buf.data());
    if (fd < 0) return 1;
    std::string ops_file(tmpl_buf.data());
    bool ok = write_all(fd, ops_json.data(), ops_json.size());
    ::close(fd);
    if (!ok) { ::unlink(ops_file.c_str()); return 1; }

    std::vector<std::string> args = {
        "annotate", "--src", editor_path, "--out", editor_path, "--ops-json", ops_file, "--copy"
    };
    std::vector<char*> cargv;
    cargv.reserve(args.size());
    for (auto& s : args) cargv.push_back(s.data());
    int rc = cmd_annotate_image(static_cast<int>(cargv.size()), cargv.data());
    ::unlink(ops_file.c_str());
    return rc;
}

// 7. tail-jsonl <path> <offset> [max_chunk_bytes]
int cmd_tail_jsonl(int argc, char** argv) {
    if (argc < 2) {
        std::cerr << "usage: dshell-ctl tail-jsonl <path> <offset> [max_chunk_bytes]\n";
        return 2;
    }
    fs::path path = expand_home(argv[0]);
    long long off = std::strtoll(argv[1], nullptr, 10);
    size_t max_chunk = 65536;
    if (argc >= 3) {
        int mc = 0;
        if (parse_int_safe(argv[2], mc) && mc > 0) {
            max_chunk = static_cast<size_t>(std::clamp(mc, 1024, 1048576));
        }
    }

    std::error_code ec;
    if (!fs::is_regular_file(path, ec)) {
        std::cout << "META 0 0\n";
        return 0;
    }
    long long size = static_cast<long long>(fs::file_size(path, ec));
    if (ec) {
        std::cout << "META 0 0\n";
        return 0;
    }

    std::ifstream ifs(path, std::ios::binary);
    if (!ifs) {
        std::cout << "META 0 0\n";
        return 0;
    }

    if (off < 0) {
        long long start = std::max(0LL, size - 16384LL);
        ifs.seekg(start, std::ios::beg);
        std::string chunk(static_cast<size_t>(size - start), '\0');
        ifs.read(chunk.data(), static_cast<std::streamsize>(chunk.size()));
        chunk.resize(static_cast<size_t>(ifs.gcount()));
        long long last_id = 0;
        size_t end = chunk.size();
        while (end > 0) {
            size_t nl = chunk.rfind('\n', end - 1);
            size_t start_pos = (nl == std::string::npos) ? 0 : nl + 1;
            std::string line = trim(std::string_view(chunk.data() + start_pos, end - start_pos));
            if (!line.empty()) {
                JsonVal v;
                if (parse_json(line, v) && v.is_object()) {
                    last_id = static_cast<long long>(v.get_number("id", 0));
                    break;
                }
            }
            if (nl == std::string::npos) break;
            end = nl;
        }
        std::cout << "INIT " << size << " " << last_id << "\n";
        return 0;
    }

    if (size < off) {
        off = std::max(0LL, size - static_cast<long long>(max_chunk));
    } else if (size - off > static_cast<long long>(max_chunk)) {
        off = size - static_cast<long long>(max_chunk);
    }
    if (size == off) {
        std::cout << "META " << size << " 0\n";
        return 0;
    }

    ifs.seekg(off, std::ios::beg);
    std::string raw(max_chunk, '\0');
    ifs.read(raw.data(), static_cast<std::streamsize>(raw.size()));
    std::streamsize got = ifs.gcount();
    raw.resize(static_cast<size_t>(std::max<std::streamsize>(0, got)));
    long long new_off = off + static_cast<long long>(raw.size());

    std::cout << "META " << new_off << " 1\n";
    size_t pos = 0;
    while (pos < raw.size()) {
        size_t nl = raw.find('\n', pos);
        std::string_view sv = (nl == std::string::npos)
            ? std::string_view(raw.data() + pos, raw.size() - pos)
            : std::string_view(raw.data() + pos, nl - pos);
        std::string s = trim(sv);
        if (!s.empty()) std::cout << s << "\n";
        if (nl == std::string::npos) break;
        pos = nl + 1;
    }
    return 0;
}

// 8. folder-peek <dir> [limit]
int cmd_folder_peek(int argc, char** argv) {
    if (argc < 1 || !argv[0]) {
        std::cout << "{\"ok\":false,\"total\":0,\"items\":[]}\n";
        return 0;
    }
    fs::path dir = expand_home(argv[0]);
    int limit = 8;
    if (argc >= 2 && argv[1]) {
        int parsed = 8;
        if (parse_int_safe(argv[1], parsed)) limit = std::clamp(parsed, 1, 64);
    }

    std::error_code ec;
    if (!fs::is_directory(dir, ec)) {
        std::cout << "{\"ok\":false,\"total\":0,\"items\":[]}\n";
        return 0;
    }

    struct Entry {
        long long mtime = 0;
        std::string name;
        std::string path;
        bool is_dir = false;
        long long size = 0;
    };
    std::vector<Entry> rows;
    for (const auto& ent : fs::directory_iterator(dir, ec)) {
        if (ec) break;
        std::string name = ent.path().filename().string();
        if (name.empty() || name[0] == '.') continue;
        std::string full = ent.path().string();
        struct stat st {};
        if (::lstat(full.c_str(), &st) != 0) continue;
        bool is_dir = S_ISDIR(st.st_mode);
        if (S_ISLNK(st.st_mode)) {
            struct stat tgt {};
            if (::stat(full.c_str(), &tgt) == 0 && S_ISDIR(tgt.st_mode)) is_dir = true;
        }
        rows.push_back(Entry{static_cast<long long>(st.st_mtime), std::move(name), std::move(full), is_dir, static_cast<long long>(st.st_size)});
    }

    size_t total = rows.size();
    std::sort(rows.begin(), rows.end(), [](const Entry& a, const Entry& b) { return a.mtime > b.mtime; });
    if (rows.size() > static_cast<size_t>(limit)) rows.resize(static_cast<size_t>(limit));

    auto fmt_sz = [](long long n) -> std::string {
        static constexpr const char* kU[] = {"B", "KB", "MB", "GB", "TB"};
        double v = static_cast<double>(std::max(0LL, n));
        for (int i = 0; i < 5; ++i) {
            if (v < 1024.0 || i == 4) {
                char buf[32];
                if (i == 0) std::snprintf(buf, sizeof(buf), "%.0f%s", v, kU[i]);
                else std::snprintf(buf, sizeof(buf), "%.1f%s", v, kU[i]);
                return buf;
            }
            v /= 1024.0;
        }
        return "0B";
    };
    long long now_s = static_cast<long long>(std::time(nullptr));
    auto fmt_age = [now_s](long long mt) -> std::string {
        long long d = std::max(0LL, now_s - mt);
        if (d < 60) return "now";
        if (d < 3600) return std::to_string(d / 60) + "m";
        if (d < 86400) return std::to_string(d / 3600) + "h";
        if (d < 86400 * 30) return std::to_string(d / 86400) + "d";
        return std::to_string(d / (86400 * 30)) + "mo";
    };

    std::cout << "{\"ok\":true,\"total\":" << total << ",\"items\":[";
    for (size_t i = 0; i < rows.size(); ++i) {
        if (i > 0) std::cout << ",";
        const auto& r = rows[i];
        std::string meta = (r.is_dir ? "Folder" : fmt_sz(r.size)) + " · " + fmt_age(r.mtime);
        std::cout << "{\"name\":\"" << json_escape(r.name)
                  << "\",\"path\":\"" << json_escape(r.path)
                  << "\",\"isDir\":" << (r.is_dir ? "true" : "false")
                  << ",\"meta\":\"" << json_escape(meta) << "\"}";
    }
    std::cout << "]}\n";
    return 0;
}

} // namespace dshell
