#include "common.hpp"

#include <algorithm>
#include <cctype>
#include <cerrno>
#include <charconv>
#include <chrono>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <fstream>
#include <iostream>
#include <poll.h>
#include <sstream>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

namespace dshell {

std::string get_env_str(const char* name, const std::string& fallback) {
    const char* v = std::getenv(name);
    return (v && *v) ? std::string(v) : fallback;
}

std::string user_runtime_dir() {
    std::string dir = get_env_str("XDG_RUNTIME_DIR");
    if (!dir.empty()) return dir;
    std::string run_user = "/run/user/" + std::to_string(::getuid());
    struct stat st {};
    if (::stat(run_user.c_str(), &st) == 0 && S_ISDIR(st.st_mode) && st.st_uid == ::getuid()) {
        return run_user;
    }
    std::string fallback = "/tmp/dshell-runtime-" + std::to_string(::getuid());
    ::mkdir(fallback.c_str(), 0700);
    (void)::chmod(fallback.c_str(), 0700);
    return fallback;
}

bool parse_int_safe(std::string_view sv, int& out) {
    while (!sv.empty() && std::isspace(static_cast<unsigned char>(sv.front()))) sv.remove_prefix(1);
    while (!sv.empty() && std::isspace(static_cast<unsigned char>(sv.back()))) sv.remove_suffix(1);
    if (sv.empty()) return false;
    int val = 0;
    auto [ptr, ec] = std::from_chars(sv.data(), sv.data() + sv.size(), val);
    if (ec != std::errc{} || ptr != sv.data() + sv.size()) return false;
    out = val;
    return true;
}

std::string expand_home(const std::string& path) {
    if (path == "~") return get_env_str("HOME", "/tmp");
    if (path.size() >= 2 && path[0] == '~' && path[1] == '/') {
        return get_env_str("HOME", "/tmp") + path.substr(1);
    }
    return path;
}

std::string trim(std::string_view sv) {
    size_t start = 0;
    while (start < sv.size() && std::isspace(static_cast<unsigned char>(sv[start]))) ++start;
    size_t end = sv.size();
    while (end > start && std::isspace(static_cast<unsigned char>(sv[end - 1]))) --end;
    return std::string(sv.substr(start, end - start));
}

std::string to_lower(std::string s) {
    for (char& c : s) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    return s;
}

std::string json_escape(std::string_view s) {
    std::string out;
    out.reserve(s.size() + 8);
    for (unsigned char c : s) {
        switch (c) {
            case '"':  out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\b': out += "\\b"; break;
            case '\f': out += "\\f"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (c < 0x20) {
                    char buf[8];
                    std::snprintf(buf, sizeof(buf), "\\u%04x", c);
                    out += buf;
                } else {
                    out.push_back(static_cast<char>(c));
                }
        }
    }
    return out;
}

std::string url_encode(std::string_view s) {
    std::string out;
    out.reserve(s.size() + 8);
    for (unsigned char c : s) {
        if (std::isalnum(c) || c == '-' || c == '_' || c == '.' || c == '~') {
            out.push_back(static_cast<char>(c));
        } else {
            char buf[4];
            std::snprintf(buf, sizeof(buf), "%%%02X", c);
            out += buf;
        }
    }
    return out;
}

std::string url_decode(std::string_view s) {
    std::string out;
    out.reserve(s.size());
    auto hex_val = [](char c) -> int {
        if (c >= '0' && c <= '9') return c - '0';
        if (c >= 'a' && c <= 'f') return c - 'a' + 10;
        if (c >= 'A' && c <= 'F') return c - 'A' + 10;
        return -1;
    };
    for (size_t i = 0; i < s.size(); ++i) {
        if (s[i] == '%' && i + 2 < s.size()) {
            int hi = hex_val(s[i + 1]);
            int lo = hex_val(s[i + 2]);
            if (hi >= 0 && lo >= 0) {
                out.push_back(static_cast<char>((hi << 4) | lo));
                i += 2;
                continue;
            }
        }
        out.push_back(s[i]);
    }
    return out;
}

std::string read_file_trimmed(const fs::path& p, bool* ok) {
    std::ifstream in(p);
    if (!in) {
        if (ok) *ok = false;
        return "";
    }
    std::ostringstream ss;
    ss << in.rdbuf();
    if (ok) *ok = true;
    return trim(ss.str());
}

bool write_all(int fd, const char* data, size_t len) {
    size_t written = 0;
    while (written < len) {
        ssize_t n = ::write(fd, data + written, len - written);
        if (n < 0) {
            if (errno == EINTR) continue;
            return false;
        }
        written += static_cast<size_t>(n);
    }
    return true;
}

bool atomic_write_bytes(const fs::path& target_in, const std::string& payload, bool has_explicit_mode, unsigned int explicit_mode) {
    fs::path target = fs::absolute(target_in);
    fs::path parent = target.parent_path();
    if (parent.empty()) parent = ".";

    std::error_code ec;
    fs::create_directories(parent, ec);
    if (ec) return false;

    mode_t mode = static_cast<mode_t>(explicit_mode & 07777);
    struct stat st {};
    const bool target_exists = (::stat(target.c_str(), &st) == 0);
    if (!has_explicit_mode) {
        if (target_exists) {
            mode = st.st_mode & 07777;
        } else {
            mode = 0644;
        }
    }

    // Skip temp-file creation, write, fsync, and rename when existing target is already identical.
    constexpr size_t kMaxCompareBytes = 4 * 1024 * 1024;
    if (target_exists && S_ISREG(st.st_mode) &&
        static_cast<uint64_t>(st.st_size) == payload.size() &&
        payload.size() <= kMaxCompareBytes &&
        (!has_explicit_mode || (st.st_mode & 07777) == mode)) {
        std::ifstream existing(target, std::ios::binary);
        if (existing) {
            std::string cur(payload.size(), '\0');
            if (payload.empty() || existing.read(cur.data(), static_cast<std::streamsize>(payload.size()))) {
                if (cur == payload) return true;
            }
        }
    }

    std::string base = target.filename().string();
    if (base.empty()) base = "file";
    std::string tmpl = (parent / ("." + base + ".XXXXXX")).string();
    std::vector<char> tmpl_buf(tmpl.begin(), tmpl.end());
    tmpl_buf.push_back('\0');

    int fd = ::mkstemp(tmpl_buf.data());
    if (fd < 0) return false;
    std::string tmp_path(tmpl_buf.data());

    auto cleanup = [&]() {
        if (fd >= 0) ::close(fd);
        ::unlink(tmp_path.c_str());
    };

    (void)::fchmod(fd, mode);
    if (!write_all(fd, payload.data(), payload.size())) { cleanup(); return false; }
    if (::fsync(fd) != 0) { cleanup(); return false; }
    if (::close(fd) != 0) { fd = -1; cleanup(); return false; }
    fd = -1;
    if (::rename(tmp_path.c_str(), target.c_str()) != 0) { cleanup(); return false; }
    return true;
}

bool command_exists(const std::string& bin) {
    if (bin.find('/') != std::string::npos) {
        return ::access(bin.c_str(), X_OK) == 0;
    }
    std::string path_env = get_env_str("PATH", "/usr/local/bin:/usr/bin:/bin");
    size_t start = 0;
    while (start <= path_env.size()) {
        size_t pos = path_env.find(':', start);
        std::string dir = (pos == std::string::npos) ? path_env.substr(start) : path_env.substr(start, pos - start);
        if (!dir.empty()) {
            std::string cand = dir + "/" + bin;
            if (::access(cand.c_str(), X_OK) == 0) return true;
        }
        if (pos == std::string::npos) break;
        start = pos + 1;
    }
    return false;
}

int run_sync(const std::vector<std::string>& argv, bool silence_output) {
    if (argv.empty()) return -1;
    pid_t pid = ::fork();
    if (pid < 0) return -1;
    if (pid == 0) {
        if (silence_output) {
            int devnull = ::open("/dev/null", O_RDWR);
            if (devnull >= 0) {
                ::dup2(devnull, STDOUT_FILENO);
                ::dup2(devnull, STDERR_FILENO);
                if (devnull > 2) ::close(devnull);
            }
        }
        std::vector<char*> cargs;
        cargs.reserve(argv.size() + 1);
        for (const auto& a : argv) cargs.push_back(const_cast<char*>(a.c_str()));
        cargs.push_back(nullptr);
        ::execvp(cargs[0], cargs.data());
        _exit(127);
    }
    int status = 0;
    while (::waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) return -1;
    }
    return WIFEXITED(status) ? WEXITSTATUS(status) : 1;
}

bool run_capture_timeout(const std::vector<std::string>& argv, int timeout_ms, std::string& out_stdout, int& exit_code, bool merge_stderr, size_t max_bytes) {
    if (argv.empty()) { exit_code = -1; return false; }
    int pipefd[2];
    if (::pipe2(pipefd, O_CLOEXEC) != 0) return false;

    pid_t pid = ::fork();
    if (pid < 0) {
        ::close(pipefd[0]);
        ::close(pipefd[1]);
        return false;
    }
    if (pid == 0) {
        (void)::setpgid(0, 0);
        ::close(pipefd[0]);
        ::dup2(pipefd[1], STDOUT_FILENO);
        if (merge_stderr) {
            ::dup2(pipefd[1], STDERR_FILENO);
        } else {
            int devnull = ::open("/dev/null", O_WRONLY);
            if (devnull >= 0) {
                ::dup2(devnull, STDERR_FILENO);
                if (devnull > 2) ::close(devnull);
            }
        }
        if (pipefd[1] > 2) ::close(pipefd[1]);
        std::vector<char*> cargs;
        cargs.reserve(argv.size() + 1);
        for (const auto& a : argv) cargs.push_back(const_cast<char*>(a.c_str()));
        cargs.push_back(nullptr);
        ::execvp(cargs[0], cargs.data());
        _exit(127);
    }

    (void)::setpgid(pid, pid);
    ::close(pipefd[1]);
    int flags = ::fcntl(pipefd[0], F_GETFL, 0);
    if (flags >= 0) ::fcntl(pipefd[0], F_SETFL, flags | O_NONBLOCK);

    auto deadline = std::chrono::steady_clock::now() + std::chrono::milliseconds(std::max(1, timeout_ms));
    out_stdout.clear();
    char buf[4096];
    bool timed_out = false;

    while (true) {
        auto now = std::chrono::steady_clock::now();
        int rem = static_cast<int>(std::chrono::duration_cast<std::chrono::milliseconds>(deadline - now).count());
        if (rem <= 0) { timed_out = true; break; }
        struct pollfd pfd { pipefd[0], POLLIN, 0 };
        int pr = ::poll(&pfd, 1, rem);
        if (pr < 0) {
            if (errno == EINTR) continue;
            break;
        }
        if (pr == 0) { timed_out = true; break; }
        if (pfd.revents & (POLLIN | POLLHUP)) {
            ssize_t n = ::read(pipefd[0], buf, sizeof(buf));
            if (n > 0) {
                if (out_stdout.size() < max_bytes) {
                    size_t take = std::min(static_cast<size_t>(n), max_bytes - out_stdout.size());
                    out_stdout.append(buf, take);
                }
            } else if (n == 0) {
                break;
            } else if (errno != EAGAIN && errno != EINTR) {
                break;
            }
        } else if (pfd.revents & (POLLERR | POLLNVAL)) {
            break;
        }
    }
    ::close(pipefd[0]);

    int status = 0;
    bool reaped = false;
    if (!timed_out) {
        while (true) {
            pid_t r = ::waitpid(pid, &status, WNOHANG);
            if (r == pid) { reaped = true; break; }
            if (r < 0) {
                if (errno == EINTR) continue;
                reaped = true;
                break;
            }
            if (std::chrono::steady_clock::now() >= deadline) {
                timed_out = true;
                break;
            }
            ::usleep(10000);
        }
    }

    if (timed_out) {
        ::kill(-pid, SIGKILL);
        ::kill(pid, SIGKILL);
    }
    if (!reaped) {
        while (::waitpid(pid, &status, 0) < 0) {
            if (errno != EINTR) break;
        }
    }
    if (timed_out) { exit_code = -1; return false; }
    exit_code = WIFEXITED(status) ? WEXITSTATUS(status) : 1;
    return true;
}

} // namespace dshell
