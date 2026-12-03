#include "commands.hpp"
#include "common.hpp"

#include <algorithm>
#include <cctype>
#include <cerrno>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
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
    std::string lock_path = get_env_str("XDG_RUNTIME_DIR", "/tmp") + "/quickshell-battery-sleep.lock";
    int lock_fd = ::open(lock_path.c_str(), O_CREAT | O_WRONLY, 0600);
    if (lock_fd >= 0 && ::flock(lock_fd, LOCK_EX | LOCK_NB) != 0) {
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
    std::string out_path = get_env_str("XDG_RUNTIME_DIR", "/tmp") + "/dshell-nightlight-" + tag + ".glsl";
    std::error_code ec;
    if (!fs::exists(out_path, ec)) {
        std::ofstream out(out_path, std::ios::binary | std::ios::trunc);
        if (out) out << src;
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
                ::close(devnull);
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
    std::string tmpl = get_env_str("XDG_RUNTIME_DIR", "/tmp") + "/qs_annotate_ops_XXXXXX";
    std::vector<char> tmpl_buf(tmpl.begin(), tmpl.end());
    tmpl_buf.push_back('\0');
    int fd = ::mkstemp(tmpl_buf.data());
    if (fd < 0) return 1;
    std::string ops_file(tmpl_buf.data());
    bool ok = write_all(fd, ops_json.data(), ops_json.size());
    ::close(fd);
    if (!ok) { ::unlink(ops_file.c_str()); return 1; }

    std::string script = resolve_scripts_dir() + "/annotate_image.py";
    int rc = run_sync({"python3", script, "annotate", "--src", editor_path, "--out", editor_path, "--ops-json", ops_file, "--copy"});
    ::unlink(ops_file.c_str());
    if (rc == 0) std::cout << "OK\n";
    return rc;
}

} // namespace dshell
