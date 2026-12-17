#include "commands.hpp"
#include "common.hpp"
#include "json_mini.hpp"

#include <algorithm>
#include <array>
#include <cctype>
#include <cerrno>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <csignal>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <fstream>
#include <iostream>
#include <mutex>
#include <poll.h>
#include <string>
#include <string_view>
#include <sys/wait.h>
#include <thread>
#include <unistd.h>
#include <utility>
#include <vector>

namespace dshell {
namespace {

bool pipe_bytes_to_cmd(const std::vector<std::string>& argv, const void* data, size_t len) {
    if (argv.empty()) return false;
    int pipefd[2];
    if (::pipe2(pipefd, O_CLOEXEC) != 0) return false;

    pid_t pid = ::fork();
    if (pid < 0) {
        ::close(pipefd[0]);
        ::close(pipefd[1]);
        return false;
    }
    if (pid == 0) {
        ::close(pipefd[1]);
        ::dup2(pipefd[0], STDIN_FILENO);
        ::close(pipefd[0]);
        int devnull = ::open("/dev/null", O_WRONLY);
        if (devnull >= 0) {
            ::dup2(devnull, STDOUT_FILENO);
            ::dup2(devnull, STDERR_FILENO);
            if (devnull > 2) ::close(devnull);
        }
        std::vector<char*> cargs;
        cargs.reserve(argv.size() + 1);
        for (const auto& s : argv) cargs.push_back(const_cast<char*>(s.c_str()));
        cargs.push_back(nullptr);
        ::execvp(cargs[0], cargs.data());
        ::_exit(127);
    }

    ::close(pipefd[0]);
    ::signal(SIGPIPE, SIG_IGN);
    bool ok = true;
    if (data && len > 0) {
        ok = write_all(pipefd[1], static_cast<const char*>(data), len);
    }
    ::close(pipefd[1]);

    int status = 0;
    while (::waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) return false;
    }
    return ok && WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

bool pipe_chunks_to_cmd(const std::vector<std::string>& argv, const std::string& header,
                        const std::vector<std::vector<uint8_t>>& chunks) {
    if (argv.empty()) return false;
    int pipefd[2];
    if (::pipe2(pipefd, O_CLOEXEC) != 0) return false;

    pid_t pid = ::fork();
    if (pid < 0) {
        ::close(pipefd[0]);
        ::close(pipefd[1]);
        return false;
    }
    if (pid == 0) {
        ::close(pipefd[1]);
        ::dup2(pipefd[0], STDIN_FILENO);
        ::close(pipefd[0]);
        int devnull = ::open("/dev/null", O_WRONLY);
        if (devnull >= 0) {
            ::dup2(devnull, STDOUT_FILENO);
            ::dup2(devnull, STDERR_FILENO);
            if (devnull > 2) ::close(devnull);
        }
        std::vector<char*> cargs;
        cargs.reserve(argv.size() + 1);
        for (const auto& s : argv) cargs.push_back(const_cast<char*>(s.c_str()));
        cargs.push_back(nullptr);
        ::execvp(cargs[0], cargs.data());
        ::_exit(127);
    }

    ::close(pipefd[0]);
    ::signal(SIGPIPE, SIG_IGN);
    bool ok = true;
    if (!header.empty()) {
        ok = write_all(pipefd[1], header.data(), header.size());
    }
    for (const auto& ch : chunks) {
        if (!ok) break;
        if (!ch.empty()) {
            ok = write_all(pipefd[1], reinterpret_cast<const char*>(ch.data()), ch.size());
        }
    }
    ::close(pipefd[1]);

    int status = 0;
    while (::waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) return false;
    }
    return ok && WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

void copy_png_to_clipboard(const std::string& path) {
    std::ifstream ifs(path, std::ios::binary);
    if (!ifs) return;
    std::string data((std::istreambuf_iterator<char>(ifs)), std::istreambuf_iterator<char>());
    if (!data.empty()) {
        pipe_bytes_to_cmd({"wl-copy", "-t", "image/png"}, data.data(), data.size());
    }
}

bool get_image_dimensions(const std::string& path, int& out_w, int& out_h) {
    std::ifstream ifs(path, std::ios::binary);
    if (ifs) {
        unsigned char hdr[24]{};
        ifs.read(reinterpret_cast<char*>(hdr), 24);
        if (ifs.gcount() == 24 &&
            hdr[0] == 0x89 && hdr[1] == 'P' && hdr[2] == 'N' && hdr[3] == 'G' &&
            hdr[12] == 'I' && hdr[13] == 'H' && hdr[14] == 'D' && hdr[15] == 'R') {
            uint32_t w = (static_cast<uint32_t>(hdr[16]) << 24) |
                         (static_cast<uint32_t>(hdr[17]) << 16) |
                         (static_cast<uint32_t>(hdr[18]) << 8) |
                         static_cast<uint32_t>(hdr[19]);
            uint32_t h = (static_cast<uint32_t>(hdr[20]) << 24) |
                         (static_cast<uint32_t>(hdr[21]) << 16) |
                         (static_cast<uint32_t>(hdr[22]) << 8) |
                         static_cast<uint32_t>(hdr[23]);
            if (w > 0 && h > 0) {
                out_w = static_cast<int>(w);
                out_h = static_cast<int>(h);
                return true;
            }
        }
    }

    std::string out;
    int rc = 0;
    if (command_exists("magick") &&
        run_capture_timeout({"magick", "identify", "-format", "%w %h", path}, 3000, out, rc) && rc == 0) {
        int w = 0, h = 0;
        if (std::sscanf(out.c_str(), "%d %d", &w, &h) == 2 && w > 0 && h > 0) {
            out_w = w;
            out_h = h;
            return true;
        }
    }
    if (command_exists("identify") &&
        run_capture_timeout({"identify", "-format", "%w %h", path}, 3000, out, rc) && rc == 0) {
        int w = 0, h = 0;
        if (std::sscanf(out.c_str(), "%d %d", &w, &h) == 2 && w > 0 && h > 0) {
            out_w = w;
            out_h = h;
            return true;
        }
    }
    return false;
}

std::string parse_rgba_css(std::string_view hex_str, int alpha_override = -1) {
    std::string s = trim(hex_str);
    if (!s.empty() && s[0] == '#') s.erase(0, 1);
    int r = 239, g = 68, b = 68, a = 255;
    if (s.size() == 6) {
        unsigned int rv = 0, gv = 0, bv = 0;
        if (std::sscanf(s.c_str(), "%02x%02x%02x", &rv, &gv, &bv) == 3) {
            r = static_cast<int>(rv);
            g = static_cast<int>(gv);
            b = static_cast<int>(bv);
        }
    } else if (s.size() == 8) {
        unsigned int av = 255, rv = 0, gv = 0, bv = 0;
        if (std::sscanf(s.c_str(), "%02x%02x%02x%02x", &av, &rv, &gv, &bv) == 4) {
            a = static_cast<int>(av);
            r = static_cast<int>(rv);
            g = static_cast<int>(gv);
            b = static_cast<int>(bv);
        }
    }
    if (alpha_override >= 0) a = alpha_override;
    double af = std::max(0.0, std::min(1.0, static_cast<double>(a) / 255.0));
    char buf[64];
    std::snprintf(buf, sizeof(buf), "rgba(%d,%d,%d,%.3f)", r, g, b, af);
    return buf;
}

std::string find_font_path() {
    static constexpr const char* kFonts[] = {
        "/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Bold.ttf",
        "/usr/share/fonts/TTF/JetBrainsMono-Bold.ttf",
        "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/noto/NotoSans-Bold.ttf",
        "/usr/share/fonts/liberation/LiberationSans-Bold.ttf",
    };
    std::error_code ec;
    for (const char* p : kFonts) {
        if (fs::exists(p, ec)) return p;
    }
    return "";
}

int run_annotate_crop(int argc, char** argv) {
    std::string src, out_path;
    double x = 0, y = 0, w = 0, h = 0;
    double logical_w = 0, logical_h = 0;
    bool copy = false;

    for (int i = 0; i < argc; ++i) {
        std::string_view a = argv[i] ? argv[i] : "";
        if (a == "--src" && i + 1 < argc) src = argv[++i];
        else if (a == "--out" && i + 1 < argc) out_path = argv[++i];
        else if (a == "--x" && i + 1 < argc) x = std::strtod(argv[++i], nullptr);
        else if (a == "--y" && i + 1 < argc) y = std::strtod(argv[++i], nullptr);
        else if (a == "--w" && i + 1 < argc) w = std::strtod(argv[++i], nullptr);
        else if (a == "--h" && i + 1 < argc) h = std::strtod(argv[++i], nullptr);
        else if (a == "--logical-w" && i + 1 < argc) logical_w = std::strtod(argv[++i], nullptr);
        else if (a == "--logical-h" && i + 1 < argc) logical_h = std::strtod(argv[++i], nullptr);
        else if (a == "--copy") copy = true;
    }

    if (src.empty() || out_path.empty()) return 2;

    std::error_code ec;
    fs::path out_p = fs::absolute(out_path, ec);
    if (!out_p.parent_path().empty()) fs::create_directories(out_p.parent_path(), ec);

    int iw = 0, ih = 0;
    if (!get_image_dimensions(src, iw, ih)) return 1;

    double scale_x = (logical_w > 0.0) ? (static_cast<double>(iw) / logical_w) : 1.0;
    double scale_y = (logical_h > 0.0) ? (static_cast<double>(ih) / logical_h) : 1.0;

    int x1 = std::max(0, std::min(iw - 1, static_cast<int>(std::llround(x * scale_x))));
    int y1 = std::max(0, std::min(ih - 1, static_cast<int>(std::llround(y * scale_y))));
    int x2 = std::max(x1 + 1, std::min(iw, static_cast<int>(std::llround((x + w) * scale_x))));
    int y2 = std::max(y1 + 1, std::min(ih, static_cast<int>(std::llround((y + h) * scale_y))));

    int cw = x2 - x1;
    int ch = y2 - y1;
    std::string magick = command_exists("magick") ? "magick" : "convert";
    std::string geom = std::to_string(cw) + "x" + std::to_string(ch) + "+" + std::to_string(x1) + "+" + std::to_string(y1);

    if (run_sync({magick, src, "-crop", geom, "+repage", "PNG24:" + out_path}, true) != 0) {
        return 1;
    }

    if (copy) copy_png_to_clipboard(out_path);
    std::cout << "{\"path\": \"" << json_escape(out_path) << "\", \"width\": " << cw << ", \"height\": " << ch << "}\n";
    return 0;
}

int run_annotate_draw(int argc, char** argv) {
    std::string src, out_path, ops_json_path;
    bool copy = false;

    for (int i = 0; i < argc; ++i) {
        std::string_view a = argv[i] ? argv[i] : "";
        if (a == "--src" && i + 1 < argc) src = argv[++i];
        else if (a == "--out" && i + 1 < argc) out_path = argv[++i];
        else if (a == "--ops-json" && i + 1 < argc) ops_json_path = argv[++i];
        else if (a == "--copy") copy = true;
    }

    if (src.empty() || out_path.empty() || ops_json_path.empty()) return 2;

    std::error_code ec;
    fs::path out_p = fs::absolute(out_path, ec);
    if (!out_p.parent_path().empty()) fs::create_directories(out_p.parent_path(), ec);

    int iw = 0, ih = 0;
    if (!get_image_dimensions(src, iw, ih)) return 1;

    std::ifstream ifs(ops_json_path, std::ios::binary);
    if (!ifs) return 1;
    std::string raw_ops((std::istreambuf_iterator<char>(ifs)), std::istreambuf_iterator<char>());
    JsonVal ops;
    if (!parse_json(raw_ops, ops) || !ops.is_array()) return 1;

    std::string magick = command_exists("magick") ? "magick" : "convert";
    std::vector<std::string> cmd = {magick, src};
    std::string font_path = find_font_path();

    for (const auto& op : ops.arr) {
        if (!op.is_object()) continue;
        std::string tool = op.get_string("tool", "");
        double raw_w = op.get_number("width", 4.0);
        int stroke = std::max(1, static_cast<int>(std::llround(raw_w * std::max(1.0, static_cast<double>(iw) / 900.0))));
        std::string col_hex = op.get_string("color", "#ef4444");

        if (tool == "blur") {
            int x1 = std::max(0, std::min(iw, static_cast<int>(std::llround(op.get_number("x1", 0.0) * iw))));
            int y1 = std::max(0, std::min(ih, static_cast<int>(std::llround(op.get_number("y1", 0.0) * ih))));
            int x2 = std::max(0, std::min(iw, static_cast<int>(std::llround(op.get_number("x2", 0.0) * iw))));
            int y2 = std::max(0, std::min(ih, static_cast<int>(std::llround(op.get_number("y2", 0.0) * ih))));
            int lx = std::min(x1, x2), rx = std::max(x1, x2);
            int ty = std::min(y1, y2), by = std::max(y1, y2);
            int rw = rx - lx;
            int rh = by - ty;
            if (rw >= 4 && rh >= 4) {
                int pw = std::max(2, rw / 14);
                int ph = std::max(2, rh / 14);
                cmd.emplace_back("(");
                cmd.emplace_back("+clone");
                cmd.emplace_back("-crop");
                cmd.emplace_back(std::to_string(rw) + "x" + std::to_string(rh) + "+" + std::to_string(lx) + "+" + std::to_string(ty));
                cmd.emplace_back("+repage");
                cmd.emplace_back("-scale");
                cmd.emplace_back(std::to_string(pw) + "x" + std::to_string(ph) + "!");
                cmd.emplace_back("-sample");
                cmd.emplace_back(std::to_string(rw) + "x" + std::to_string(rh) + "!");
                cmd.emplace_back("-blur");
                cmd.emplace_back("0x3");
                cmd.emplace_back(")");
                cmd.emplace_back("-geometry");
                cmd.emplace_back("+" + std::to_string(lx) + "+" + std::to_string(ty));
                cmd.emplace_back("-composite");
            }
        } else if (tool == "rect") {
            double x1 = op.get_number("x1", 0.0) * iw;
            double y1 = op.get_number("y1", 0.0) * ih;
            double x2 = op.get_number("x2", 0.0) * iw;
            double y2 = op.get_number("y2", 0.0) * ih;
            double lx = std::min(x1, x2), rx = std::max(x1, x2);
            double ty = std::min(y1, y2), by = std::max(y1, y2);
            char draw_buf[128];
            std::snprintf(draw_buf, sizeof(draw_buf), "rectangle %.2f,%.2f %.2f,%.2f", lx, ty, rx, by);
            cmd.emplace_back("-fill");
            cmd.emplace_back("none");
            cmd.emplace_back("-stroke");
            cmd.emplace_back(parse_rgba_css(col_hex, 255));
            cmd.emplace_back("-strokewidth");
            cmd.emplace_back(std::to_string(stroke));
            cmd.emplace_back("-draw");
            cmd.emplace_back(draw_buf);
        } else if (tool == "arrow") {
            double x1 = op.get_number("x1", 0.0) * iw;
            double y1 = op.get_number("y1", 0.0) * ih;
            double x2 = op.get_number("x2", 0.0) * iw;
            double y2 = op.get_number("y2", 0.0) * ih;
            std::string col = parse_rgba_css(col_hex, 255);
            char line_buf[128];
            std::snprintf(line_buf, sizeof(line_buf), "line %.2f,%.2f %.2f,%.2f", x1, y1, x2, y2);
            cmd.emplace_back("-fill");
            cmd.emplace_back("none");
            cmd.emplace_back("-stroke");
            cmd.emplace_back(col);
            cmd.emplace_back("-strokewidth");
            cmd.emplace_back(std::to_string(stroke));
            cmd.emplace_back("-draw");
            cmd.emplace_back(line_buf);

            double ang = std::atan2(y2 - y1, x2 - x1);
            double head = std::max(14.0, static_cast<double>(stroke) * 4.2);
            constexpr double kPi = 3.14159265358979323846;
            double a1 = ang + kPi * 0.82;
            double a2 = ang - kPi * 0.82;
            double p1x = x2 + head * std::cos(a1);
            double p1y = y2 + head * std::sin(a1);
            double p2x = x2 + head * std::cos(a2);
            double p2y = y2 + head * std::sin(a2);
            char poly_buf[192];
            std::snprintf(poly_buf, sizeof(poly_buf), "polygon %.2f,%.2f %.2f,%.2f %.2f,%.2f",
                          x2, y2, p1x, p1y, p2x, p2y);
            cmd.emplace_back("-fill");
            cmd.emplace_back(col);
            cmd.emplace_back("-stroke");
            cmd.emplace_back("none");
            cmd.emplace_back("-draw");
            cmd.emplace_back(poly_buf);
        } else if (tool == "pen" || tool == "highlight") {
            const JsonVal* pts = op.get("points");
            if (pts && pts->is_array() && pts->arr.size() >= 2) {
                int alpha = (tool == "highlight") ? 105 : 255;
                int w = (tool == "highlight") ? (stroke * 4) : stroke;
                std::string poly = "stroke-linecap round stroke-linejoin round polyline";
                for (const auto& pt : pts->arr) {
                    if (!pt.is_array() || pt.arr.size() < 2) continue;
                    double px = pt.arr[0].num * iw;
                    double py = pt.arr[1].num * ih;
                    char pbuf[48];
                    std::snprintf(pbuf, sizeof(pbuf), " %.2f,%.2f", px, py);
                    poly += pbuf;
                }
                cmd.emplace_back("-fill");
                cmd.emplace_back("none");
                cmd.emplace_back("-stroke");
                cmd.emplace_back(parse_rgba_css(col_hex, alpha));
                cmd.emplace_back("-strokewidth");
                cmd.emplace_back(std::to_string(w));
                cmd.emplace_back("-draw");
                cmd.emplace_back(std::move(poly));
            }
        } else if (tool == "text") {
            std::string raw_txt = trim(op.get_string("text", ""));
            if (!raw_txt.empty()) {
                std::string txt;
                txt.reserve(raw_txt.size() + 4);
                if (raw_txt[0] == '@') txt.push_back('\\');
                for (char ch : raw_txt) {
                    if (ch == '%') txt += "%%";
                    else txt.push_back(ch);
                }
                int x = static_cast<int>(std::llround(op.get_number("x1", 0.0) * iw));
                int y = static_cast<int>(std::llround(op.get_number("y1", 0.0) * ih));
                int fsize = std::max(16, static_cast<int>(std::llround(static_cast<double>(stroke) * 5.2)));
                int baseline_y = y + fsize;
                std::string pos = "+" + std::to_string(x) + "+" + std::to_string(baseline_y);
                std::string col = parse_rgba_css(col_hex, 255);

                if (!font_path.empty()) {
                    cmd.emplace_back("-font");
                    cmd.emplace_back(font_path);
                }
                cmd.emplace_back("-pointsize");
                cmd.emplace_back(std::to_string(fsize));
                cmd.emplace_back("-stroke");
                cmd.emplace_back("rgba(0,0,0,0.75)");
                cmd.emplace_back("-strokewidth");
                cmd.emplace_back("3");
                cmd.emplace_back("-fill");
                cmd.emplace_back(col);
                cmd.emplace_back("-annotate");
                cmd.emplace_back(pos);
                cmd.emplace_back(txt);

                cmd.emplace_back("-stroke");
                cmd.emplace_back("none");
                cmd.emplace_back("-fill");
                cmd.emplace_back(col);
                cmd.emplace_back("-annotate");
                cmd.emplace_back(pos);
                cmd.emplace_back(txt);
            }
        }
    }

    cmd.emplace_back("-alpha");
    cmd.emplace_back("remove");
    cmd.emplace_back("-alpha");
    cmd.emplace_back("off");
    cmd.emplace_back("PNG24:" + out_path);

    if (run_sync(cmd, true) != 0) return 1;
    if (copy) copy_png_to_clipboard(out_path);

    std::cout << "{\"path\": \"" << json_escape(out_path) << "\", \"width\": " << iw << ", \"height\": " << ih << "}\n";
    return 0;
}

constexpr int kMaxCanvasHeight = 32000;
volatile std::sig_atomic_t g_scroll_stop = 0;

void on_scroll_signal(int /*sig*/) {
    g_scroll_stop = 1;
}

struct RgbFrame {
    int width = 0;
    int height = 0;
    std::vector<uint8_t> rgb;
};

bool grab_frame(const std::string& geometry, RgbFrame& out) {
    std::string data;
    int rc = 0;
    if (!run_capture_timeout({"grim", "-g", geometry, "-t", "ppm", "-"}, 2500, data, rc) || rc != 0 || data.empty()) {
        return false;
    }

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

    int w = 0, h = 0;
    if (!parse_int_safe(tokens[1], w) || !parse_int_safe(tokens[2], h) || w <= 0 || h <= 0) return false;
    size_t expected = static_cast<size_t>(w) * static_cast<size_t>(h) * 3;
    if (idx + expected > data.size()) return false;

    out.width = w;
    out.height = h;
    out.rgb.assign(
        reinterpret_cast<const uint8_t*>(data.data() + idx),
        reinterpret_cast<const uint8_t*>(data.data() + idx + expected)
    );
    return true;
}

struct LumaHalf {
    int w = 0;
    int h = 0;
    std::vector<float> data;
};

LumaHalf to_luma_half(const RgbFrame& f) {
    LumaHalf out;
    out.w = (f.width + 1) / 2;
    out.h = (f.height + 1) / 2;
    out.data.resize(static_cast<size_t>(out.w) * static_cast<size_t>(out.h));
    for (int y = 0; y < out.h; ++y) {
        int sy = y * 2;
        size_t src_row = static_cast<size_t>(sy) * static_cast<size_t>(f.width) * 3;
        size_t dst_row = static_cast<size_t>(y) * static_cast<size_t>(out.w);
        for (int x = 0; x < out.w; ++x) {
            size_t so = src_row + static_cast<size_t>(x * 2) * 3;
            out.data[dst_row + static_cast<size_t>(x)] =
                0.299f * static_cast<float>(f.rgb[so]) +
                0.587f * static_cast<float>(f.rgb[so + 1]) +
                0.114f * static_cast<float>(f.rgb[so + 2]);
        }
    }
    return out;
}

std::pair<int, int> detect_active_x_range(const LumaHalf& prev_g, const LumaHalf& curr_g) {
    int h = prev_g.h;
    int w = prev_g.w;
    int margin_l = std::max(1, static_cast<int>(w * 0.03));
    int margin_r = std::min(w, std::max(margin_l + 8, static_cast<int>(w * 0.96)));
    int y0 = static_cast<int>(h * 0.10);
    int y1 = std::max(y0 + 8, static_cast<int>(h * 0.90));
    int yspan = std::max(1, y1 - y0);

    // Measure per-column change so static sidebars, scrollbars, or edge HUDs are excluded.
    std::vector<uint8_t> active(static_cast<size_t>(w), 0);
    for (int x = margin_l; x < margin_r; ++x) {
        float sum = 0.0f;
        for (int y = y0; y < y1; ++y) {
            size_t idx = static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x);
            sum += std::fabs(prev_g.data[idx] - curr_g.data[idx]);
        }
        if ((sum / static_cast<float>(yspan)) >= 0.9f) {
            active[static_cast<size_t>(x)] = 1;
        }
    }

    // Bridge narrow static gaps (e.g., whitespace gutters between columns of text) up to 24 half-px.
    int best_l = -1, best_r = -1;
    int cur_l = -1, cur_r = -1;
    int gap = 0;
    for (int x = margin_l; x < margin_r; ++x) {
        if (active[static_cast<size_t>(x)]) {
            if (cur_l < 0) cur_l = x;
            cur_r = x + 1;
            gap = 0;
        } else if (cur_l >= 0) {
            ++gap;
            if (gap > 24) {
                if (cur_r - cur_l > best_r - best_l) {
                    best_l = cur_l;
                    best_r = cur_r;
                }
                cur_l = -1;
                cur_r = -1;
                gap = 0;
            }
        }
    }
    if (cur_l >= 0 && (cur_r - cur_l > best_r - best_l)) {
        best_l = cur_l;
        best_r = cur_r;
    }

    if (best_l >= 0 && (best_r - best_l) >= std::max(24, w / 6)) {
        return {best_l, best_r};
    }
    int fb_l = std::max(1, static_cast<int>(w * 0.06));
    int fb_r = std::min(w, std::max(fb_l + 8, static_cast<int>(w * 0.92)));
    return {fb_l, fb_r};
}

std::pair<int, int> detect_static_margins(const LumaHalf& prev_g, const LumaHalf& curr_g, int x0, int x1) {
    int h = prev_g.h;
    int w = prev_g.w;
    int span = std::max(1, x1 - x0);

    std::vector<float> row_diff(static_cast<size_t>(h), 0.0f);
    std::vector<float> row_std(static_cast<size_t>(h), 0.0f);
    for (int y = 0; y < h; ++y) {
        size_t ro = static_cast<size_t>(y) * static_cast<size_t>(w);
        float dsum = 0.0f;
        double sum = 0.0, sum_sq = 0.0;
        for (int x = x0; x < x1; ++x) {
            float pv = prev_g.data[ro + static_cast<size_t>(x)];
            float cv = curr_g.data[ro + static_cast<size_t>(x)];
            dsum += std::fabs(pv - cv);
            sum += cv;
            sum_sq += static_cast<double>(cv) * static_cast<double>(cv);
        }
        row_diff[static_cast<size_t>(y)] = dsum / static_cast<float>(span);
        double mean = sum / static_cast<double>(span);
        double var = std::max(0.0, (sum_sq / static_cast<double>(span)) - mean * mean);
        row_std[static_cast<size_t>(y)] = static_cast<float>(std::sqrt(var));
    }

    // Only classify a static top/bottom band as a sticky header/footer if it actually contains
    // textured UI elements (not blank uniform background whitespace!).
    int max_top = static_cast<int>(h * 0.22);
    int top_run = 0;
    int top_last_textured = -1;
    while (top_run < max_top && row_diff[static_cast<size_t>(top_run)] < 1.3f) {
        if (row_std[static_cast<size_t>(top_run)] >= 4.5f) top_last_textured = top_run;
        ++top_run;
    }
    int top_static = (top_last_textured >= 4) ? std::min(max_top, top_last_textured + 3) : 0;

    int max_bot = static_cast<int>(h * 0.16);
    int bot_run = 0;
    int bot_last_textured = -1;
    while (bot_run < max_bot && row_diff[static_cast<size_t>(h - 1 - bot_run)] < 1.3f) {
        if (row_std[static_cast<size_t>(h - 1 - bot_run)] >= 4.5f) bot_last_textured = bot_run;
        ++bot_run;
    }
    int bot_static = (bot_last_textured >= 4) ? std::min(max_bot, bot_last_textured + 3) : 0;
    return {top_static, bot_static};
}

struct ShiftResult {
    bool valid = false;
    int dy = 0;
    int top_px = 0;
    int bot_px = 0;
};

ShiftResult find_vertical_shift(const RgbFrame& prev_rgb, const RgbFrame& curr_rgb) {
    int h = prev_rgb.height;
    int w = prev_rgb.width;
    if (h < 40 || w < 40) return ShiftResult{};

    LumaHalf prev_g = to_luma_half(prev_rgb);
    LumaHalf curr_g = to_luma_half(curr_rgb);
    int hh = prev_g.h;
    int hw = prev_g.w;

    auto [x0, x1] = detect_active_x_range(prev_g, curr_g);
    int bw = x1 - x0;
    if (bw <= 8) return ShiftResult{};

    double diff_sum = 0.0;
    size_t diff_cnt = 0;
    for (int y = 0; y < hh; ++y) {
        size_t ro = static_cast<size_t>(y) * static_cast<size_t>(hw);
        for (int x = x0; x < x1; ++x) {
            diff_sum += std::fabs(prev_g.data[ro + static_cast<size_t>(x)] - curr_g.data[ro + static_cast<size_t>(x)]);
            ++diff_cnt;
        }
    }
    if (diff_cnt > 0 && (diff_sum / static_cast<double>(diff_cnt)) < 0.85) {
        return ShiftResult{true, 0, 0, 0};
    }

    auto [top_s, bot_s] = detect_static_margins(prev_g, curr_g, x0, x1);
    int body_h = hh - top_s - bot_s;
    if (body_h < 28) {
        top_s = 0;
        bot_s = 0;
        body_h = hh;
    }

    // Stage 1: Fast 16-bin horizontal profile matching across all downward shifts (up to 88% of viewport).
    constexpr int kBins = 16;
    std::vector<float> p_prof(static_cast<size_t>(body_h) * kBins, 0.0f);
    std::vector<float> c_prof(static_cast<size_t>(body_h) * kBins, 0.0f);
    for (int r = 0; r < body_h; ++r) {
        size_t ro = static_cast<size_t>(top_s + r) * static_cast<size_t>(hw);
        for (int b = 0; b < kBins; ++b) {
            int bx0 = x0 + (bw * b) / kBins;
            int bx1 = x0 + (bw * (b + 1)) / kBins;
            if (bx1 <= bx0) bx1 = std::min(x1, bx0 + 1);
            float ps = 0.0f, cs = 0.0f;
            for (int x = bx0; x < bx1; ++x) {
                ps += prev_g.data[ro + static_cast<size_t>(x)];
                cs += curr_g.data[ro + static_cast<size_t>(x)];
            }
            float inv = 1.0f / static_cast<float>(bx1 - bx0);
            p_prof[static_cast<size_t>(r) * kBins + b] = ps * inv;
            c_prof[static_cast<size_t>(r) * kBins + b] = cs * inv;
        }
    }

    int min_dy = 3;
    int min_ov = std::max(14, body_h / 9);
    int max_dy = body_h - min_ov;
    if (max_dy < min_dy) return ShiftResult{false, 0, top_s * 2, bot_s * 2};

    struct ShiftCand {
        int dy_half;
        double coarse_mad;
    };
    std::vector<ShiftCand> coarse_cands;
    coarse_cands.reserve(static_cast<size_t>(max_dy - min_dy + 1));

    for (int dy = min_dy; dy <= max_dy; ++dy) {
        int ov = body_h - dy;
        double mad_sum = 0.0;
        double sum_p = 0.0, sum_p2 = 0.0;
        for (int r = 0; r < ov; ++r) {
            const float* pr = &p_prof[static_cast<size_t>(dy + r) * kBins];
            const float* cr = &c_prof[static_cast<size_t>(r) * kBins];
            for (int b = 0; b < kBins; ++b) {
                float pv = pr[b];
                mad_sum += std::fabs(pv - cr[b]);
                sum_p += pv;
                sum_p2 += static_cast<double>(pv) * static_cast<double>(pv);
            }
        }
        double cnt = static_cast<double>(ov * kBins);
        double mad = mad_sum / cnt;
        double mean_p = sum_p / cnt;
        double var_p = std::max(0.0, (sum_p2 / cnt) - mean_p * mean_p);
        // Ignore completely flat regions unless they match nearly identically.
        if (var_p < 4.0 && mad > 1.5) continue;
        if (mad <= 22.0) {
            coarse_cands.push_back({dy, mad});
        }
    }

    if (coarse_cands.empty()) return ShiftResult{false, 0, top_s * 2, bot_s * 2};

    std::sort(coarse_cands.begin(), coarse_cands.end(), [](const ShiftCand& a, const ShiftCand& b) {
        return a.coarse_mad < b.coarse_mad;
    });

    // Pick up to 6 well-separated candidate shifts for exact pixel verification.
    std::vector<int> verify_dys;
    for (const auto& c : coarse_cands) {
        bool near_existing = false;
        for (int existing : verify_dys) {
            if (std::abs(existing - c.dy_half) < 4) {
                near_existing = true;
                break;
            }
        }
        if (!near_existing) {
            verify_dys.push_back(c.dy_half);
            if (verify_dys.size() >= 6) break;
        }
    }

    // Stage 2: Exact half-res pixel MAD + NCC verification across changing columns.
    bool has_best = false;
    int best_verified_dy_half = 0;
    double best_verified_score = -1e9;

    for (int dy_h : verify_dys) {
        int ov_h = body_h - dy_h;
        if (ov_h < 12) continue;
        int rstep = std::max(1, ov_h / 72);

        double mad_sum = 0.0;
        double sum_p = 0.0, sum_c = 0.0;
        size_t cnt = 0;
        for (int r = 0; r < ov_h; r += rstep) {
            size_t ro_p = static_cast<size_t>(top_s + dy_h + r) * static_cast<size_t>(hw);
            size_t ro_c = static_cast<size_t>(top_s + r) * static_cast<size_t>(hw);
            for (int x = x0; x < x1; ++x) {
                double pv = prev_g.data[ro_p + static_cast<size_t>(x)];
                double cv = curr_g.data[ro_c + static_cast<size_t>(x)];
                mad_sum += std::fabs(pv - cv);
                sum_p += pv;
                sum_c += cv;
                ++cnt;
            }
        }
        if (cnt == 0) continue;
        double mad = mad_sum / static_cast<double>(cnt);
        if (mad > 16.5) continue;

        double mp = sum_p / static_cast<double>(cnt);
        double mc = sum_c / static_cast<double>(cnt);
        double np2 = 0.0, nc2 = 0.0, dot = 0.0;
        for (int r = 0; r < ov_h; r += rstep) {
            size_t ro_p = static_cast<size_t>(top_s + dy_h + r) * static_cast<size_t>(hw);
            size_t ro_c = static_cast<size_t>(top_s + r) * static_cast<size_t>(hw);
            for (int x = x0; x < x1; ++x) {
                double dp = prev_g.data[ro_p + static_cast<size_t>(x)] - mp;
                double dc = curr_g.data[ro_c + static_cast<size_t>(x)] - mc;
                np2 += dp * dp;
                nc2 += dc * dc;
                dot += dp * dc;
            }
        }
        double denom = std::sqrt(np2 * nc2);
        double ncc = (denom > 1e-3) ? (dot / denom) : (mad < 1.5 ? 1.0 : 0.0);
        if (ncc < 0.72 && mad > 3.5) continue;

        double score = ncc - (mad / 40.0);
        if (score > best_verified_score) {
            best_verified_score = score;
            best_verified_dy_half = dy_h;
            has_best = true;
            if (mad < 1.8 && ncc > 0.96) break;
        }
    }

    if (!has_best) return ShiftResult{false, 0, top_s * 2, bot_s * 2};

    // Stage 3: Full-resolution RGB refinement within +-3 px over active columns.
    int top_px = top_s * 2;
    int bot_px = bot_s * 2;
    int fx0 = std::max(0, x0 * 2);
    int fx1 = std::min(w, std::max(fx0 + 16, x1 * 2));
    int body_px = h - top_px - bot_px;
    int base_dy = best_verified_dy_half * 2;

    int best_full_dy = base_dy;
    double best_full_err = 9999.0;

    int dy_lo = std::max(4, base_dy - 3);
    int dy_hi = std::min(body_px - 12, base_dy + 3);
    for (int dy = dy_lo; dy <= dy_hi; ++dy) {
        int ov = body_px - dy;
        int step = std::max(1, ov / 80);
        double err_sum = 0.0;
        size_t err_cnt = 0;
        for (int r = 0; r < ov; r += step) {
            size_t ro_p = static_cast<size_t>(top_px + dy + r) * static_cast<size_t>(w) * 3;
            size_t ro_c = static_cast<size_t>(top_px + r) * static_cast<size_t>(w) * 3;
            for (int x = fx0; x < fx1; ++x) {
                size_t xo = static_cast<size_t>(x) * 3;
                err_sum += std::abs(static_cast<int>(prev_rgb.rgb[ro_p + xo]) - static_cast<int>(curr_rgb.rgb[ro_c + xo]));
                err_sum += std::abs(static_cast<int>(prev_rgb.rgb[ro_p + xo + 1]) - static_cast<int>(curr_rgb.rgb[ro_c + xo + 1]));
                err_sum += std::abs(static_cast<int>(prev_rgb.rgb[ro_p + xo + 2]) - static_cast<int>(curr_rgb.rgb[ro_c + xo + 2]));
                err_cnt += 3;
            }
        }
        double err = (err_cnt > 0) ? (err_sum / static_cast<double>(err_cnt)) : 9999.0;
        if (err < best_full_err) {
            best_full_err = err;
            best_full_dy = dy;
        }
    }

    if (best_full_err > 17.0) return ShiftResult{false, 0, top_px, bot_px};
    return ShiftResult{true, best_full_dy, top_px, bot_px};
}

std::vector<uint8_t> trim_tail_rows(std::vector<std::vector<uint8_t>>& chunks, int width, int n_rows) {
    if (n_rows <= 0 || chunks.empty() || width <= 0) return {};
    size_t row_bytes = static_cast<size_t>(width) * 3;
    std::vector<std::vector<uint8_t>> taken;
    int rem = n_rows;
    while (rem > 0 && !chunks.empty()) {
        auto& last = chunks.back();
        int lh = static_cast<int>(last.size() / row_bytes);
        if (lh <= rem) {
            taken.push_back(std::move(last));
            chunks.pop_back();
            rem -= lh;
        } else {
            size_t keep_bytes = static_cast<size_t>(lh - rem) * row_bytes;
            std::vector<uint8_t> tail(last.begin() + static_cast<ptrdiff_t>(keep_bytes), last.end());
            last.resize(keep_bytes);
            taken.push_back(std::move(tail));
            rem = 0;
        }
    }
    std::reverse(taken.begin(), taken.end());
    if (taken.size() == 1) return std::move(taken[0]);
    std::vector<uint8_t> flat;
    for (const auto& t : taken) flat.insert(flat.end(), t.begin(), t.end());
    return flat;
}

std::vector<uint8_t> peek_tail_rows(const std::vector<std::vector<uint8_t>>& chunks, int width, int n_rows) {
    if (n_rows <= 0 || chunks.empty() || width <= 0) return {};
    size_t row_bytes = static_cast<size_t>(width) * 3;
    std::vector<const uint8_t*> ptrs;
    std::vector<size_t> sizes;
    int rem = n_rows;
    for (auto it = chunks.rbegin(); it != chunks.rend() && rem > 0; ++it) {
        int lh = static_cast<int>(it->size() / row_bytes);
        if (lh <= rem) {
            ptrs.push_back(it->data());
            sizes.push_back(it->size());
            rem -= lh;
        } else {
            size_t take_bytes = static_cast<size_t>(rem) * row_bytes;
            ptrs.push_back(it->data() + (it->size() - take_bytes));
            sizes.push_back(take_bytes);
            rem = 0;
        }
    }
    std::vector<uint8_t> flat;
    for (size_t i = ptrs.size(); i > 0; --i) {
        flat.insert(flat.end(), ptrs[i - 1], ptrs[i - 1] + sizes[i - 1]);
    }
    return flat;
}

struct AsyncPreviewWriter {
    std::string preview_path;
    std::mutex mu;
    std::condition_variable cv;
    std::vector<uint8_t> pending_strip;
    int pending_width = 0;
    int pending_rows = 0;
    bool has_job = false;
    bool stop = false;
    std::thread worker;

    explicit AsyncPreviewWriter(std::string path) : preview_path(std::move(path)) {
        if (!preview_path.empty()) {
            worker = std::thread([this]() { run(); });
        }
    }

    ~AsyncPreviewWriter() {
        shutdown();
    }

    void submit(const std::vector<std::vector<uint8_t>>& chunks, int total_height, int width) {
        if (preview_path.empty() || chunks.empty() || total_height <= 0 || width <= 0) return;
        constexpr int max_w = 240;
        constexpr int max_h = 480;
        double ratio = std::min(1.0, static_cast<double>(max_w) / static_cast<double>(width));
        int src_rows = std::min(total_height, static_cast<int>(std::ceil(static_cast<double>(max_h) / std::max(1e-6, ratio))) + 2);
        auto strip = peek_tail_rows(chunks, width, src_rows);
        int actual_rows = static_cast<int>(strip.size() / (static_cast<size_t>(width) * 3));
        if (actual_rows <= 0) return;
        {
            std::lock_guard<std::mutex> lk(mu);
            pending_strip = std::move(strip);
            pending_width = width;
            pending_rows = actual_rows;
            has_job = true;
        }
        cv.notify_one();
    }

    void shutdown() {
        if (!worker.joinable()) return;
        {
            std::lock_guard<std::mutex> lk(mu);
            stop = true;
        }
        cv.notify_one();
        worker.join();
    }

    void run() {
        std::string magick = command_exists("magick") ? "magick" : (command_exists("convert") ? "convert" : "");
        if (magick.empty()) return;
        while (true) {
            std::vector<uint8_t> strip;
            int width = 0, actual_rows = 0;
            {
                std::unique_lock<std::mutex> lk(mu);
                cv.wait(lk, [this]() { return stop || has_job; });
                if (stop) break;
                strip = std::move(pending_strip);
                width = pending_width;
                actual_rows = pending_rows;
                has_job = false;
            }
            constexpr int max_w = 240;
            constexpr int max_h = 480;
            double ratio = std::min(1.0, static_cast<double>(max_w) / static_cast<double>(width));
            std::string header = "P6\n" + std::to_string(width) + " " + std::to_string(actual_rows) + "\n255\n";
            std::string tmp = preview_path + ".tmp.png";
            std::vector<std::string> cmd = {magick, "ppm:-"};
            int out_h = actual_rows;
            if (width > max_w) {
                out_h = std::max(1, static_cast<int>(std::llround(static_cast<double>(actual_rows) * ratio)));
                cmd.emplace_back("-resize");
                cmd.emplace_back(std::to_string(max_w) + "x" + std::to_string(out_h) + "!");
            }
            if (out_h > max_h) {
                int top_off = out_h - max_h;
                int out_w = std::min(width, max_w);
                cmd.emplace_back("-crop");
                cmd.emplace_back(std::to_string(out_w) + "x" + std::to_string(max_h) + "+0+" + std::to_string(top_off));
                cmd.emplace_back("+repage");
            }
            cmd.emplace_back("-quality");
            cmd.emplace_back("10");
            cmd.emplace_back("PNG:" + tmp);

            std::string payload = header;
            payload.append(reinterpret_cast<const char*>(strip.data()), strip.size());
            if (pipe_bytes_to_cmd(cmd, payload.data(), payload.size())) {
                std::error_code ec;
                fs::rename(tmp, preview_path, ec);
            }
        }
    }
};

bool save_canvas_png(const std::vector<std::vector<uint8_t>>& chunks, int width, int total_height, const std::string& out_path) {
    std::string header = "P6\n" + std::to_string(width) + " " + std::to_string(total_height) + "\n255\n";
    std::string magick = command_exists("magick") ? "magick" : (command_exists("convert") ? "convert" : "");
    if (!magick.empty()) {
        return pipe_chunks_to_cmd({magick, "ppm:-", "PNG24:" + out_path}, header, chunks);
    }
    if (command_exists("ffmpeg")) {
        std::string dim = std::to_string(width) + "x" + std::to_string(total_height);
        return pipe_chunks_to_cmd(
            {"ffmpeg", "-y", "-v", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", dim, "-i", "pipe:0", out_path},
            "", chunks
        );
    }
    return false;
}

void emit_json_line(const std::string& json) {
    std::cout << json << "\n" << std::flush;
}

} // namespace

int cmd_annotate_image(int argc, char** argv) {
    if (argc < 1 || !argv[0]) return 2;
    std::string_view sub = argv[0];
    if (sub == "crop") return run_annotate_crop(argc - 1, argv + 1);
    if (sub == "annotate") return run_annotate_draw(argc - 1, argv + 1);
    return 2;
}

int cmd_scroll_capture(int argc, char** argv) {
    std::string geometry, out_path, preview_path;
    double interval = 0.16;

    for (int i = 0; i < argc; ++i) {
        std::string_view a = argv[i] ? argv[i] : "";
        if (a == "--geometry" && i + 1 < argc) geometry = argv[++i];
        else if (a == "--out" && i + 1 < argc) out_path = argv[++i];
        else if (a == "--preview" && i + 1 < argc) preview_path = argv[++i];
        else if (a == "--interval" && i + 1 < argc) interval = std::strtod(argv[++i], nullptr);
    }

    if (geometry.empty() || out_path.empty()) return 2;

    std::error_code ec;
    fs::path out_p = fs::absolute(out_path, ec);
    if (!out_p.parent_path().empty()) fs::create_directories(out_p.parent_path(), ec);

    g_scroll_stop = 0;
    std::signal(SIGTERM, on_scroll_signal);
    std::signal(SIGINT, on_scroll_signal);

    RgbFrame first;
    if (!grab_frame(geometry, first)) {
        emit_json_line("{\"type\":\"error\",\"message\":\"Failed to capture initial frame\"}");
        return 1;
    }

    int last_sticky_bot_px = 0;
    std::vector<std::vector<uint8_t>> body_chunks;
    body_chunks.push_back(first.rgb);
    int canvas_width = first.width;
    int total_height = first.height;
    size_t row_bytes = static_cast<size_t>(canvas_width) * 3;

    RgbFrame last_frame = std::move(first);
    int frames = 1;
    int no_overlap_streak = 0;
    bool cancel_requested = false;

    AsyncPreviewWriter preview_writer(preview_path);
    preview_writer.submit(body_chunks, total_height, canvas_width);
    emit_json_line(
        "{\"type\":\"progress\",\"frames\":" + std::to_string(frames) +
        ",\"width\":" + std::to_string(canvas_width) +
        ",\"height\":" + std::to_string(total_height) +
        ",\"delta\":0,\"status\":\"ready\",\"preview\":\"" + json_escape(preview_path) + "\"}"
    );

    auto last_capture = std::chrono::steady_clock::now();
    auto last_preview = last_capture;
    std::string stdin_buf;

    while (!g_scroll_stop && !cancel_requested) {
        struct pollfd pfd{};
        pfd.fd = STDIN_FILENO;
        pfd.events = POLLIN;
        int pr = ::poll(&pfd, 1, 25);
        bool force_snap = false;

        if (pr > 0 && (pfd.revents & (POLLIN | POLLHUP | POLLERR))) {
            char tmp[256];
            ssize_t n = ::read(STDIN_FILENO, tmp, sizeof(tmp));
            if (n < 0) {
                if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) continue;
                g_scroll_stop = 1;
                break;
            }
            if (n == 0) {
                g_scroll_stop = 1;
                break;
            }
            stdin_buf.append(tmp, static_cast<size_t>(n));
            size_t nl = 0;
            while ((nl = stdin_buf.find('\n')) != std::string::npos) {
                std::string cmd = trim(std::string_view(stdin_buf.data(), nl));
                stdin_buf.erase(0, nl + 1);
                for (char& c : cmd) c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));
                if (cmd == "DONE") {
                    g_scroll_stop = 1;
                    break;
                } else if (cmd == "CANCEL") {
                    cancel_requested = true;
                    break;
                } else if (cmd == "SNAP") {
                    force_snap = true;
                }
            }
            if (g_scroll_stop || cancel_requested) break;
        }

        auto now = std::chrono::steady_clock::now();
        double elapsed = std::chrono::duration<double>(now - last_capture).count();
        if (!force_snap && elapsed < interval) continue;
        last_capture = now;

        RgbFrame curr;
        if (!grab_frame(geometry, curr) || curr.width != last_frame.width || curr.height != last_frame.height) {
            continue;
        }

        ShiftResult sr = find_vertical_shift(last_frame, curr);
        if (sr.valid && sr.dy == 0) continue;

        bool forced_append = false;
        if (!sr.valid) {
            if (force_snap) {
                // Allow explicit Snap button to append cleanly even if user jumped past overlap.
                forced_append = true;
                sr.dy = std::max(1, curr.height - sr.top_px - sr.bot_px);
                sr.valid = true;
            } else {
                ++no_overlap_streak;
                if (no_overlap_streak >= 2) {
                    emit_json_line(
                        "{\"type\":\"status\",\"status\":\"too_fast\",\"message\":\"Scroll slightly slower (or click Snap)\","
                        "\"frames\":" + std::to_string(frames) +
                        ",\"width\":" + std::to_string(canvas_width) +
                        ",\"height\":" + std::to_string(total_height) + "}"
                    );
                }
                continue;
            }
        }

        no_overlap_streak = 0;
        int dy = sr.dy;
        int h = curr.height;
        int sticky_bot_px = std::min(sr.bot_px, h / 5);

        bool strip_footer = (!forced_append && last_sticky_bot_px > 0 && sticky_bot_px > 0 && total_height > last_sticky_bot_px + dy);
        int base_height = strip_footer ? (total_height - last_sticky_bot_px) : total_height;
        int slice_start = forced_append
            ? std::min(h - 1, sr.top_px)
            : (strip_footer ? (h - sticky_bot_px - dy) : (h - dy));
        slice_start = std::max(0, std::min(h - 1, slice_start));
        int slice_rows = h - slice_start;
        if (slice_rows <= 0) continue;

        if (base_height + slice_rows > kMaxCanvasHeight) {
            emit_json_line(
                "{\"type\":\"status\",\"status\":\"limit\",\"message\":\"Max height reached\","
                "\"frames\":" + std::to_string(frames) +
                ",\"width\":" + std::to_string(canvas_width) +
                ",\"height\":" + std::to_string(total_height) + "}"
            );
            g_scroll_stop = 1;
            break;
        }

        if (strip_footer) {
            trim_tail_rows(body_chunks, canvas_width, last_sticky_bot_px);
            total_height -= last_sticky_bot_px;
        }

        int seam = std::min({4, total_height, slice_rows});
        if (!forced_append && seam >= 2 && sticky_bot_px == 0 && (h - dy - seam) >= 0) {
            auto tail = trim_tail_rows(body_chunks, canvas_width, seam);
            size_t ref_off = static_cast<size_t>(h - dy - seam) * row_bytes;
            if (tail.size() == static_cast<size_t>(seam) * row_bytes && ref_off + tail.size() <= curr.rgb.size()) {
                std::vector<uint8_t> blended(tail.size());
                for (int r = 0; r < seam; ++r) {
                    float alpha = 0.2f + (0.6f * static_cast<float>(r) / static_cast<float>(seam - 1));
                    size_t ro = static_cast<size_t>(r) * row_bytes;
                    for (size_t b = 0; b < row_bytes; ++b) {
                        float tv = static_cast<float>(tail[ro + b]);
                        float rv = static_cast<float>(curr.rgb[ref_off + ro + b]);
                        blended[ro + b] = static_cast<uint8_t>(tv * (1.0f - alpha) + rv * alpha);
                    }
                }
                body_chunks.push_back(std::move(blended));
            } else {
                body_chunks.push_back(std::move(tail));
            }
        }

        size_t s_off = static_cast<size_t>(slice_start) * row_bytes;
        size_t s_bytes = static_cast<size_t>(slice_rows) * row_bytes;
        std::vector<uint8_t> new_slice(curr.rgb.begin() + static_cast<ptrdiff_t>(s_off),
                                       curr.rgb.begin() + static_cast<ptrdiff_t>(s_off + s_bytes));
        body_chunks.push_back(std::move(new_slice));
        total_height += slice_rows;
        last_sticky_bot_px = sticky_bot_px;
        last_frame = std::move(curr);
        ++frames;

        auto pnow = std::chrono::steady_clock::now();
        if (std::chrono::duration<double>(pnow - last_preview).count() >= 0.30) {
            preview_writer.submit(body_chunks, total_height, canvas_width);
            last_preview = pnow;
        }
        emit_json_line(
            "{\"type\":\"progress\",\"frames\":" + std::to_string(frames) +
            ",\"width\":" + std::to_string(canvas_width) +
            ",\"height\":" + std::to_string(total_height) +
            ",\"delta\":" + std::to_string(dy) +
            ",\"status\":\"ok\",\"preview\":\"" + json_escape(preview_path) + "\"}"
        );
    }

    preview_writer.shutdown();

    if (cancel_requested) {
        emit_json_line("{\"type\":\"cancelled\"}");
        return 0;
    }

    if (!save_canvas_png(body_chunks, canvas_width, total_height, out_path)) {
        emit_json_line("{\"type\":\"error\",\"message\":\"Failed to encode output PNG\"}");
        return 1;
    }

    copy_png_to_clipboard(out_path);
    emit_json_line(
        "{\"type\":\"done\",\"path\":\"" + json_escape(out_path) +
        "\",\"width\":" + std::to_string(canvas_width) +
        ",\"height\":" + std::to_string(total_height) +
        ",\"frames\":" + std::to_string(frames) + "}"
    );
    return 0;
}

// capture-prep [runtime_dir]: query Hyprland monitors & clients + grab per-monitor freeze PNGs in parallel
int cmd_capture_prep(int argc, char** argv) {
    std::string runtime = (argc >= 1 && argv[0] && *argv[0]) ? std::string(argv[0]) : user_runtime_dir();

    std::string mons_raw, clients_raw;
    int rc_m = 0, rc_c = 0;
    if (!run_capture_timeout({"hyprctl", "monitors", "-j"}, 5000, mons_raw, rc_m) || rc_m != 0) return 1;
    if (!run_capture_timeout({"hyprctl", "clients", "-j"}, 5000, clients_raw, rc_c) || rc_c != 0) clients_raw = "[]";

    JsonVal mons_v, clients_v;
    if (!parse_json(mons_raw, mons_v) || !mons_v.is_array() || mons_v.arr.empty()) return 1;
    if (!parse_json(clients_raw, clients_v) || !clients_v.is_array()) clients_v = JsonVal{};

    struct WinInfo {
        double x = 0, y = 0, w = 0, h = 0;
        std::string title, cls;
        bool floating = false;
    };
    struct MonOut {
        std::string name;
        double x = 0, y = 0, w = 0, h = 0, scale = 1.0;
        std::string freeze_path;
        std::vector<WinInfo> wins;
    };

    std::string focused_name;
    std::vector<MonOut> monitors;
    monitors.reserve(mons_v.arr.size());

    for (const auto& m : mons_v.arr) {
        if (!m.is_object()) continue;
        std::string mon_name = m.get_string("name", "");
        if (mon_name.empty()) continue;
        if (focused_name.empty() || m.get_bool("focused", false)) {
            if (m.get_bool("focused", false)) focused_name = mon_name;
            else if (focused_name.empty()) focused_name = mon_name;
        }
        std::string safe_name;
        safe_name.reserve(mon_name.size());
        for (unsigned char ch : mon_name) {
            if (std::isalnum(ch) || ch == '.' || ch == '_' || ch == '-') safe_name.push_back(static_cast<char>(ch));
            else safe_name.push_back('_');
        }
        std::string freeze_path = (fs::path(runtime) / ("qs_capture_freeze_" + safe_name + ".png")).string();
        double scale = m.get_number("scale", 1.0);
        if (scale <= 0.0) scale = 1.0;
        int transform = static_cast<int>(m.get_number("transform", 0));
        double pw = m.get_number("width", 1920.0);
        double ph = m.get_number("height", 1080.0);
        if (transform == 1 || transform == 3 || transform == 5 || transform == 7) std::swap(pw, ph);
        double lw = pw / scale;
        double lh = ph / scale;
        double mx = m.get_number("x", 0.0);
        double my = m.get_number("y", 0.0);
        int ws_id = -999999;
        if (const JsonVal* aw = m.get("activeWorkspace"); aw && aw->is_object()) {
            ws_id = static_cast<int>(aw->get_number("id", -999999));
        }

        MonOut mo{mon_name, mx, my, lw, lh, scale, freeze_path, {}};
        if (clients_v.is_array()) {
            for (const auto& c : clients_v.arr) {
                if (!c.is_object()) continue;
                if (!c.get_bool("mapped", false) || c.get_bool("hidden", false)) continue;
                int cws = -999998;
                if (const JsonVal* wv = c.get("workspace"); wv && wv->is_object()) {
                    cws = static_cast<int>(wv->get_number("id", -999998));
                }
                if (cws != ws_id) continue;
                const JsonVal* at = c.get("at");
                const JsonVal* sz = c.get("size");
                if (!at || !at->is_array() || at->arr.size() < 2) continue;
                if (!sz || !sz->is_array() || sz->arr.size() < 2) continue;
                double sw = sz->arr[0].is_number() ? sz->arr[0].num : 0.0;
                double sh = sz->arr[1].is_number() ? sz->arr[1].num : 0.0;
                if (sw < 10.0 || sh < 10.0) continue;
                double ax = at->arr[0].is_number() ? at->arr[0].num : 0.0;
                double ay = at->arr[1].is_number() ? at->arr[1].num : 0.0;
                std::string title = c.get_string("title", "");
                std::string cls = c.get_string("class", "");
                if (title.empty()) title = cls.empty() ? "Window" : cls;
                mo.wins.push_back(WinInfo{ax - mx, ay - my, sw, sh, title, cls, c.get_bool("floating", false)});
            }
        }
        std::stable_sort(mo.wins.begin(), mo.wins.end(), [](const WinInfo& a, const WinInfo& b) {
            return (a.floating ? 0 : 1) < (b.floating ? 0 : 1);
        });
        monitors.push_back(std::move(mo));
    }

    if (monitors.empty()) return 1;

    // Grab freeze frames (in parallel when multi-monitor)
    std::vector<bool> ok_flags(monitors.size(), false);
    if (monitors.size() == 1) {
        std::string g_out;
        int g_rc = 0;
        ok_flags[0] = run_capture_timeout({"grim", "-o", monitors[0].name, monitors[0].freeze_path}, 5000, g_out, g_rc, true) && g_rc == 0;
    } else {
        std::vector<std::thread> threads;
        threads.reserve(monitors.size());
        for (size_t i = 0; i < monitors.size(); ++i) {
            threads.emplace_back([&, i]() {
                std::string g_out;
                int g_rc = 0;
                ok_flags[i] = run_capture_timeout({"grim", "-o", monitors[i].name, monitors[i].freeze_path}, 5000, g_out, g_rc, true) && g_rc == 0;
            });
        }
        for (auto& t : threads) t.join();
    }
    for (bool ok : ok_flags) {
        if (!ok) return 1;
    }

    std::cout << "{\"focused\":\"" << json_escape(focused_name) << "\",\"monitors\":{";
    for (size_t i = 0; i < monitors.size(); ++i) {
        if (i > 0) std::cout << ",";
        const auto& m = monitors[i];
        std::cout << "\"" << json_escape(m.name) << "\":{"
                  << "\"name\":\"" << json_escape(m.name) << "\","
                  << "\"x\":" << m.x << ",\"y\":" << m.y
                  << ",\"w\":" << m.w << ",\"h\":" << m.h
                  << ",\"scale\":" << m.scale
                  << ",\"freezePath\":\"" << json_escape(m.freeze_path) << "\","
                  << "\"windows\":[";
        for (size_t j = 0; j < m.wins.size(); ++j) {
            if (j > 0) std::cout << ",";
            const auto& w = m.wins[j];
            std::cout << "{\"x\":" << w.x << ",\"y\":" << w.y
                      << ",\"w\":" << w.w << ",\"h\":" << w.h
                      << ",\"title\":\"" << json_escape(w.title) << "\","
                      << "\"class\":\"" << json_escape(w.cls) << "\","
                      << "\"floating\":" << (w.floating ? "true" : "false") << "}";
        }
        std::cout << "]}";
    }
    std::cout << "},\"freezePaths\":[";
    for (size_t i = 0; i < monitors.size(); ++i) {
        if (i > 0) std::cout << ",";
        std::cout << "\"" << json_escape(monitors[i].freeze_path) << "\"";
    }
    std::cout << "]}\n";
    return 0;
}

// sample-color <image_path> <nx> <ny>: sample exact RGB pixel from freeze PNG without Python/Pillow
int cmd_sample_color(int argc, char** argv) {
    if (argc < 3 || !argv[0] || !argv[1] || !argv[2]) return 2;
    std::string path = argv[0];
    double nx = std::clamp(std::atof(argv[1]), 0.0, 0.999999);
    double ny = std::clamp(std::atof(argv[2]), 0.0, 0.999999);

    int w = 0, h = 0;
    if (!get_image_dimensions(path, w, h) || w <= 0 || h <= 0) return 1;
    int px = std::clamp(static_cast<int>(nx * w), 0, w - 1);
    int py = std::clamp(static_cast<int>(ny * h), 0, h - 1);
    std::string crop = "1x1+" + std::to_string(px) + "+" + std::to_string(py);

    std::string tool = command_exists("magick") ? "magick" : (command_exists("convert") ? "convert" : "");
    if (tool.empty()) return 1;

    std::string rgb;
    int rc = 0;
    if (!run_capture_timeout({tool, path, "-crop", crop, "+repage", "-depth", "8", "RGB:-"}, 5000, rgb, rc, false, 64) ||
        rc != 0 || rgb.size() < 3) {
        return 1;
    }
    int r = static_cast<unsigned char>(rgb[0]);
    int g = static_cast<unsigned char>(rgb[1]);
    int b = static_cast<unsigned char>(rgb[2]);
    std::cout << "{\"r\":" << r << ",\"g\":" << g << ",\"b\":" << b << "}\n";
    return 0;
}

} // namespace dshell
