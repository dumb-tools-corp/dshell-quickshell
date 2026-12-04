#include "commands.hpp"
#include "common.hpp"
#include "json_mini.hpp"

#include <algorithm>
#include <array>
#include <cctype>
#include <chrono>
#include <cmath>
#include <csignal>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <fstream>
#include <iostream>
#include <poll.h>
#include <string>
#include <string_view>
#include <sys/wait.h>
#include <unistd.h>
#include <utility>
#include <vector>

namespace dshell {
namespace {

bool pipe_bytes_to_cmd(const std::vector<std::string>& argv, const void* data, size_t len) {
    if (argv.empty()) return false;
    int pipefd[2];
    if (::pipe(pipefd) != 0) return false;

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
    ::waitpid(pid, &status, 0);
    return ok && WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

bool pipe_chunks_to_cmd(const std::vector<std::string>& argv, const std::string& header,
                        const std::vector<std::vector<uint8_t>>& chunks) {
    if (argv.empty()) return false;
    int pipefd[2];
    if (::pipe(pipefd) != 0) return false;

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
    ::waitpid(pid, &status, 0);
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
                cmd.emplace_back("-region");
                cmd.emplace_back(std::to_string(rw) + "x" + std::to_string(rh) + "+" + std::to_string(lx) + "+" + std::to_string(ty));
                cmd.emplace_back("-scale");
                cmd.emplace_back(std::to_string(pw) + "x" + std::to_string(ph) + "!");
                cmd.emplace_back("-sample");
                cmd.emplace_back(std::to_string(rw) + "x" + std::to_string(rh) + "!");
                cmd.emplace_back("-blur");
                cmd.emplace_back("0x3");
                cmd.emplace_back("+region");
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
                std::string poly = "polyline";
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
                cmd.emplace_back("-strokelinecap");
                cmd.emplace_back("round");
                cmd.emplace_back("-strokelinejoin");
                cmd.emplace_back("round");
                cmd.emplace_back("-draw");
                cmd.emplace_back(std::move(poly));
            }
        } else if (tool == "text") {
            std::string txt = trim(op.get_string("text", ""));
            if (!txt.empty()) {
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

    int w = std::stoi(std::string(tokens[1]));
    int h = std::stoi(std::string(tokens[2]));
    if (w <= 0 || h <= 0) return false;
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

std::pair<int, int> detect_static_margins(const LumaHalf& prev_g, const LumaHalf& curr_g) {
    int h = prev_g.h;
    int w = prev_g.w;
    int x0 = std::max(1, static_cast<int>(w * 0.08));
    int x1 = std::min(w, std::max(x0 + 4, static_cast<int>(w * 0.90)));
    int span = std::max(1, x1 - x0);

    std::vector<float> row_diff(static_cast<size_t>(h), 0.0f);
    for (int y = 0; y < h; ++y) {
        size_t ro = static_cast<size_t>(y) * static_cast<size_t>(w);
        float sum = 0.0f;
        for (int x = x0; x < x1; ++x) {
            sum += std::fabs(prev_g.data[ro + static_cast<size_t>(x)] - curr_g.data[ro + static_cast<size_t>(x)]);
        }
        row_diff[static_cast<size_t>(y)] = sum / static_cast<float>(span);
    }

    int max_top = static_cast<int>(h * 0.30);
    int top_static = 0;
    while (top_static < max_top && row_diff[static_cast<size_t>(top_static)] < 1.2f) ++top_static;

    int max_bot = static_cast<int>(h * 0.25);
    int bot_static = 0;
    while (bot_static < max_bot && row_diff[static_cast<size_t>(h - 1 - bot_static)] < 1.2f) ++bot_static;

    top_static = (top_static > 6) ? std::min(max_top, top_static + 3) : 0;
    bot_static = (bot_static > 6) ? std::min(max_bot, bot_static + 3) : 0;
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

    int x0 = std::max(1, static_cast<int>(hw * 0.08));
    int x1 = std::min(hw, std::max(x0 + 8, static_cast<int>(hw * 0.90)));
    int bw = x1 - x0;
    if (bw <= 0) return ShiftResult{};

    double diff_sum = 0.0;
    size_t diff_cnt = 0;
    for (int y = 0; y < hh; ++y) {
        size_t ro = static_cast<size_t>(y) * static_cast<size_t>(hw);
        for (int x = x0; x < x1; ++x) {
            diff_sum += std::fabs(prev_g.data[ro + static_cast<size_t>(x)] - curr_g.data[ro + static_cast<size_t>(x)]);
            ++diff_cnt;
        }
    }
    if (diff_cnt > 0 && (diff_sum / static_cast<double>(diff_cnt)) < 1.3) {
        return ShiftResult{true, 0, 0, 0};
    }

    auto [top_s, bot_s] = detect_static_margins(prev_g, curr_g);
    int body_h = hh - top_s - bot_s;
    if (body_h < 24) {
        top_s = 0;
        bot_s = 0;
        body_h = hh;
    }

    int band_h = std::max(14, std::min(36, body_h / 5));
    struct BandCand {
        int by;
        double var;
    };
    std::vector<BandCand> candidates;
    for (double frac : {0.78, 0.66, 0.54, 0.42}) {
        int by = static_cast<int>(body_h * frac);
        if (by + band_h > body_h) by = body_h - band_h;
        if (by < 4) continue;

        double sum = 0.0, sum_sq = 0.0, vdiff_sum = 0.0;
        size_t cnt = static_cast<size_t>(band_h) * static_cast<size_t>(bw);
        size_t vdiff_cnt = 0;
        for (int r = 0; r < band_h; ++r) {
            size_t ro = static_cast<size_t>(top_s + by + r) * static_cast<size_t>(hw);
            size_t ro_next = static_cast<size_t>(top_s + by + r + 1) * static_cast<size_t>(hw);
            for (int x = x0; x < x1; ++x) {
                double val = prev_g.data[ro + static_cast<size_t>(x)];
                sum += val;
                sum_sq += val * val;
                if (r + 1 < band_h) {
                    vdiff_sum += std::fabs(prev_g.data[ro_next + static_cast<size_t>(x)] - val);
                    ++vdiff_cnt;
                }
            }
        }
        double mean = sum / static_cast<double>(cnt);
        double variance = std::max(0.0, (sum_sq / static_cast<double>(cnt)) - mean * mean);
        double std_dev = std::sqrt(variance);
        double vdiff_mean = (vdiff_cnt > 0) ? (vdiff_sum / static_cast<double>(vdiff_cnt)) : 0.0;
        double score_var = std_dev + 0.5 * vdiff_mean;
        if (score_var >= 1.5) candidates.push_back({by, score_var});
    }

    if (candidates.empty()) return ShiftResult{false, 0, top_s * 2, bot_s * 2};

    bool has_best = false;
    int best_verified_dy_half = 0;
    double best_verified_mad = 999.0;

    for (const auto& cand_band : candidates) {
        int band_y = cand_band.by;
        size_t tpl_sz = static_cast<size_t>(band_h) * static_cast<size_t>(bw);
        std::vector<double> tpl(tpl_sz);
        double tpl_sum = 0.0;
        for (int r = 0; r < band_h; ++r) {
            size_t ro = static_cast<size_t>(top_s + band_y + r) * static_cast<size_t>(hw);
            for (int c = 0; c < bw; ++c) {
                double v = prev_g.data[ro + static_cast<size_t>(x0 + c)];
                tpl[static_cast<size_t>(r) * static_cast<size_t>(bw) + static_cast<size_t>(c)] = v;
                tpl_sum += v;
            }
        }
        double tpl_mean = tpl_sum / static_cast<double>(tpl_sz);
        double tpl_norm_sq = 0.0;
        for (double& v : tpl) {
            v -= tpl_mean;
            tpl_norm_sq += v * v;
        }
        double tpl_norm = std::sqrt(tpl_norm_sq);
        if (tpl_norm < 1e-3) continue;

        int max_y = band_y - 3;
        if (max_y < 0) continue;

        double best_score = -1.0;
        double best_mad = 999.0;
        int best_dy_half = -1;

        for (int y_c = 0; y_c <= max_y; ++y_c) {
            double mad_sum = 0.0, c_sum = 0.0;
            for (int r = 0; r < band_h; ++r) {
                size_t ro_c = static_cast<size_t>(top_s + y_c + r) * static_cast<size_t>(hw);
                size_t ro_p = static_cast<size_t>(top_s + band_y + r) * static_cast<size_t>(hw);
                for (int c = 0; c < bw; ++c) {
                    double cv = curr_g.data[ro_c + static_cast<size_t>(x0 + c)];
                    double pv = prev_g.data[ro_p + static_cast<size_t>(x0 + c)];
                    mad_sum += std::fabs(cv - pv);
                    c_sum += cv;
                }
            }
            double mad = mad_sum / static_cast<double>(tpl_sz);
            if (mad > 24.0) continue;

            double c_mean = c_sum / static_cast<double>(tpl_sz);
            double c_norm_sq = 0.0, dot = 0.0;
            for (int r = 0; r < band_h; ++r) {
                size_t ro_c = static_cast<size_t>(top_s + y_c + r) * static_cast<size_t>(hw);
                size_t ro_t = static_cast<size_t>(r) * static_cast<size_t>(bw);
                for (int c = 0; c < bw; ++c) {
                    double czm = curr_g.data[ro_c + static_cast<size_t>(x0 + c)] - c_mean;
                    c_norm_sq += czm * czm;
                    dot += tpl[ro_t + static_cast<size_t>(c)] * czm;
                }
            }
            double denom = tpl_norm * std::sqrt(c_norm_sq);
            double ncc = (denom > 1e-3) ? (dot / denom) : 0.0;
            double score = ncc - (mad / 120.0);
            if (score > best_score) {
                best_score = score;
                best_mad = mad;
                best_dy_half = band_y - y_c;
            }
        }

        if (best_dy_half < 0 || best_score < 0.78 || best_mad > 15.0) continue;

        int ov_h = body_h - best_dy_half;
        if (ov_h < 12) continue;

        double full_mad_sum = 0.0;
        size_t full_cnt = static_cast<size_t>(ov_h) * static_cast<size_t>(bw);
        for (int r = 0; r < ov_h; ++r) {
            size_t ro_p = static_cast<size_t>(top_s + best_dy_half + r) * static_cast<size_t>(hw);
            size_t ro_c = static_cast<size_t>(top_s + r) * static_cast<size_t>(hw);
            for (int c = 0; c < bw; ++c) {
                full_mad_sum += std::fabs(
                    prev_g.data[ro_p + static_cast<size_t>(x0 + c)] -
                    curr_g.data[ro_c + static_cast<size_t>(x0 + c)]
                );
            }
        }
        double full_mad = full_mad_sum / static_cast<double>(full_cnt);
        if (full_mad <= 14.5 && full_mad < best_verified_mad) {
            best_verified_mad = full_mad;
            best_verified_dy_half = best_dy_half;
            has_best = true;
            if (full_mad < 2.5) break;
        }
    }

    if (!has_best) return ShiftResult{false, 0, top_s * 2, bot_s * 2};

    int top_px = top_s * 2;
    int bot_px = bot_s * 2;
    int fx0 = std::max(2, static_cast<int>(w * 0.08));
    int fx1 = std::min(w, std::max(fx0 + 16, static_cast<int>(w * 0.90)));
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

    if (best_full_err > 15.0) return ShiftResult{false, 0, top_px, bot_px};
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

void write_preview_png(const std::vector<std::vector<uint8_t>>& chunks, int total_height, int width, const std::string& preview_path) {
    if (preview_path.empty() || chunks.empty() || total_height <= 0 || width <= 0) return;
    constexpr int max_w = 240;
    constexpr int max_h = 480;
    double ratio = std::min(1.0, static_cast<double>(max_w) / static_cast<double>(width));
    int src_rows = std::min(total_height, static_cast<int>(std::ceil(static_cast<double>(max_h) / std::max(1e-6, ratio))) + 2);
    auto strip = peek_tail_rows(chunks, width, src_rows);
    int actual_rows = static_cast<int>(strip.size() / (static_cast<size_t>(width) * 3));
    if (actual_rows <= 0) return;

    std::string header = "P6\n" + std::to_string(width) + " " + std::to_string(actual_rows) + "\n255\n";
    std::string tmp = preview_path + ".tmp.png";
    std::string magick = command_exists("magick") ? "magick" : (command_exists("convert") ? "convert" : "");
    if (!magick.empty()) {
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

    int sticky_bot_px = 0;
    std::vector<std::vector<uint8_t>> body_chunks;
    body_chunks.push_back(first.rgb);
    int canvas_width = first.width;
    int total_height = first.height;
    size_t row_bytes = static_cast<size_t>(canvas_width) * 3;

    RgbFrame last_frame = std::move(first);
    int frames = 1;
    int no_overlap_streak = 0;
    bool cancel_requested = false;

    write_preview_png(body_chunks, total_height, canvas_width, preview_path);
    emit_json_line(
        "{\"type\":\"progress\",\"frames\":" + std::to_string(frames) +
        ",\"width\":" + std::to_string(canvas_width) +
        ",\"height\":" + std::to_string(total_height) +
        ",\"delta\":0,\"status\":\"ready\",\"preview\":\"" + json_escape(preview_path) + "\"}"
    );

    auto last_capture = std::chrono::steady_clock::now();
    std::string stdin_buf;

    while (!g_scroll_stop && !cancel_requested) {
        struct pollfd pfd{};
        pfd.fd = STDIN_FILENO;
        pfd.events = POLLIN;
        int pr = ::poll(&pfd, 1, 40);
        bool force_snap = false;

        if (pr > 0 && (pfd.revents & (POLLIN | POLLHUP | POLLERR))) {
            char tmp[256];
            ssize_t n = ::read(STDIN_FILENO, tmp, sizeof(tmp));
            if (n <= 0) {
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
        if (!sr.valid) {
            ++no_overlap_streak;
            if (no_overlap_streak >= 2) {
                emit_json_line(
                    "{\"type\":\"status\",\"status\":\"too_fast\",\"message\":\"Scroll slightly slower for overlap\","
                    "\"frames\":" + std::to_string(frames) +
                    ",\"width\":" + std::to_string(canvas_width) +
                    ",\"height\":" + std::to_string(total_height) + "}"
                );
            }
            continue;
        }

        no_overlap_streak = 0;
        int dy = sr.dy;
        int h = curr.height;
        if (sr.bot_px > sticky_bot_px) sticky_bot_px = sr.bot_px;

        bool strip_footer = (sticky_bot_px > 0 && total_height > sticky_bot_px + dy);
        int base_height = strip_footer ? (total_height - sticky_bot_px) : total_height;
        int slice_start = strip_footer ? (h - sticky_bot_px - dy) : (h - dy);
        int slice_rows = h - slice_start;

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
            trim_tail_rows(body_chunks, canvas_width, sticky_bot_px);
            total_height -= sticky_bot_px;
        }

        int seam = std::min({4, total_height, slice_rows});
        if (seam >= 2 && sticky_bot_px == 0) {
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
        last_frame = std::move(curr);
        ++frames;

        write_preview_png(body_chunks, total_height, canvas_width, preview_path);
        emit_json_line(
            "{\"type\":\"progress\",\"frames\":" + std::to_string(frames) +
            ",\"width\":" + std::to_string(canvas_width) +
            ",\"height\":" + std::to_string(total_height) +
            ",\"delta\":" + std::to_string(dy) +
            ",\"status\":\"ok\",\"preview\":\"" + json_escape(preview_path) + "\"}"
        );
    }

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

} // namespace dshell
