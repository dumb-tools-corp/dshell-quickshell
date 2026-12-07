#include "commands.hpp"
#include "common.hpp"

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <iostream>
#include <random>
#include <set>
#include <string>
#include <string_view>
#include <unistd.h>
#include <sys/stat.h>
#include <thread>
#include <vector>

namespace dshell {
namespace {

std::string cache_key_hex(std::string_view input) {
    uint64_t h1 = 14695981039346656037ULL;
    uint64_t h2 = 1099511628211ULL;
    for (unsigned char c : input) {
        h1 ^= c;
        h1 *= 1099511628211ULL;
        h2 = (h2 ^ c) * 14695981039346656037ULL + 0x9e3779b97f4a7c15ULL;
    }
    char buf[32];
    std::snprintf(buf, sizeof(buf), "%016llx%04x",
                  static_cast<unsigned long long>(h1),
                  static_cast<unsigned int>(h2 & 0xFFFFu));
    return buf;
}

fs::path wall_thumb_dir() {
    std::string xdg = get_env_str("XDG_CACHE_HOME");
    fs::path d = xdg.empty()
        ? fs::path(expand_home("~/.cache/dshell/wall-thumbs"))
        : (fs::path(xdg) / "dshell" / "wall-thumbs");
    std::error_code ec;
    fs::create_directories(d, ec);
    return d;
}

struct WallItem {
    std::string path;
    std::string name;
    std::string thumb;
    long long mtime = 0;
    bool needs_gen = false;
};

bool generate_thumb(const std::string& src, const std::string& dst, const std::string& tool) {
    std::string tmp = dst + ".tmp." + std::to_string(::getpid()) + ".jpg";
    std::string out;
    int rc = 1;
    if (tool == "magick" || tool == "convert") {
        if (!run_capture_timeout({
            tool, src + "[0]",
            "-auto-orient",
            "-thumbnail", "320x180^",
            "-gravity", "center",
            "-extent", "320x180",
            "-strip",
            "-quality", "82",
            "JPG:" + tmp
        }, 15000, out, rc, true)) rc = 1;
    } else if (tool == "ffmpeg") {
        if (!run_capture_timeout({
            "ffmpeg", "-y", "-v", "error",
            "-i", src,
            "-frames:v", "1",
            "-vf", "scale=320:180:force_original_aspect_ratio=increase,crop=320:180",
            "-q:v", "4",
            tmp
        }, 15000, out, rc, true)) rc = 1;
    }
    std::error_code ec;
    if (rc == 0 && fs::is_regular_file(tmp, ec) && fs::file_size(tmp, ec) > 0) {
        fs::rename(tmp, dst, ec);
        return !ec;
    }
    fs::remove(tmp, ec);
    return false;
}

} // namespace

// list-wallpapers <dir> [random]
int cmd_list_wallpapers(int argc, char** argv) {
    if (argc < 1) {
        std::cout << "[]\n";
        return 0;
    }

    fs::path dir = expand_home(argv[0]);
    bool random_mode = (argc >= 2 && std::string_view(argv[1]) == "random");

    static const std::set<std::string> kExts = {
        ".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".avif"
    };

    std::error_code ec;
    if (!fs::exists(dir, ec) || !fs::is_directory(dir, ec)) {
        std::cout << (random_mode ? "" : "[]\n");
        return 0;
    }

    std::vector<WallItem> items;
    fs::path cache_dir = random_mode ? fs::path{} : wall_thumb_dir();

    for (const auto& ent : fs::recursive_directory_iterator(dir, fs::directory_options::skip_permission_denied, ec)) {
        if (!ent.is_regular_file(ec)) continue;
        std::string ext = to_lower(ent.path().extension().string());
        if (!kExts.count(ext)) continue;

        WallItem item;
        item.path = ent.path().string();
        item.name = ent.path().filename().string();

        struct stat st{};
        if (::stat(item.path.c_str(), &st) == 0) {
            item.mtime = static_cast<long long>(st.st_mtim.tv_sec);
            if (!random_mode) {
                long long mtime_ns = static_cast<long long>(st.st_mtim.tv_sec) * 1000000000LL +
                                     static_cast<long long>(st.st_mtim.tv_nsec);
                std::string key = cache_key_hex(item.path + "|" + std::to_string(st.st_size) + "|" + std::to_string(mtime_ns));
                fs::path thumb_p = cache_dir / (key + ".jpg");
                item.thumb = thumb_p.string();
                item.needs_gen = !(fs::is_regular_file(thumb_p, ec) && fs::file_size(thumb_p, ec) > 0);
            }
        } else {
            item.thumb = item.path;
        }
        items.push_back(std::move(item));
    }

    if (items.empty()) {
        std::cout << (random_mode ? "" : "[]\n");
        return 0;
    }

    if (random_mode) {
        std::mt19937 rng(static_cast<unsigned int>(
            std::chrono::steady_clock::now().time_since_epoch().count()));
        std::uniform_int_distribution<size_t> dist(0, items.size() - 1);
        std::cout << items[dist(rng)].path << "\n";
        return 0;
    }

    std::sort(items.begin(), items.end(), [](const WallItem& a, const WallItem& b) {
        if (a.mtime != b.mtime) return a.mtime > b.mtime;
        return a.name < b.name;
    });

    std::vector<size_t> missing;
    for (size_t i = 0; i < items.size(); ++i) {
        if (items[i].needs_gen) missing.push_back(i);
    }

    if (!missing.empty()) {
        std::string tool = command_exists("magick") ? "magick"
                         : (command_exists("convert") ? "convert"
                         : (command_exists("ffmpeg") ? "ffmpeg" : ""));
        if (!tool.empty()) {
            std::atomic<size_t> next_idx{0};
            size_t n_threads = std::min<size_t>(4, missing.size());
            std::vector<std::thread> workers;
            workers.reserve(n_threads);
            for (size_t t = 0; t < n_threads; ++t) {
                workers.emplace_back([&]() {
                    while (true) {
                        size_t k = next_idx.fetch_add(1);
                        if (k >= missing.size()) break;
                        auto& it = items[missing[k]];
                        if (!generate_thumb(it.path, it.thumb, tool)) {
                            it.thumb = it.path;
                        }
                    }
                });
            }
            for (auto& w : workers) w.join();
        } else {
            for (size_t idx : missing) items[idx].thumb = items[idx].path;
        }
    }

    std::string out = "[";
    out.reserve(items.size() * 180);
    for (size_t i = 0; i < items.size(); ++i) {
        if (i > 0) out += ',';
        out += "{\"path\":\"" + json_escape(items[i].path) +
               "\",\"name\":\"" + json_escape(items[i].name) +
               "\",\"thumb\":\"file://" + json_escape(items[i].thumb) + "\"}";
    }
    out += "]\n";
    std::cout << out;
    return 0;
}

} // namespace dshell
