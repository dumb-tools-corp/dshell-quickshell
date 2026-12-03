#include "commands.hpp"
#include "common.hpp"

#include <algorithm>
#include <chrono>
#include <iostream>
#include <random>
#include <set>
#include <string>
#include <vector>

namespace dshell {

// list-wallpapers <dir> [random]
int cmd_list_wallpapers(int argc, char** argv) {
    if (argc < 1) {
        std::cout << "[]\n";
        return 0;
    }
    fs::path dir = expand_home(argv[0]);
    bool random_mode = (argc >= 2 && std::string_view(argv[1]) == "random");

    static const std::set<std::string> kExts = {
        ".png", ".jpg", ".jpeg", ".bmp", ".gif", ".webp", ".avif", ".qoi"
    };

    struct WallEntry {
        std::string path;
        std::string name;
        long long mtime = 0;
    };

    std::vector<WallEntry> entries;
    std::error_code ec;
    if (fs::exists(dir, ec) && fs::is_directory(dir, ec)) {
        for (auto it = fs::recursive_directory_iterator(dir, fs::directory_options::skip_permission_denied, ec);
             it != fs::recursive_directory_iterator(); it.increment(ec)) {
            if (ec) { ec.clear(); continue; }
            if (!it->is_regular_file(ec)) continue;
            fs::path p = it->path();
            std::string ext = to_lower(p.extension().string());
            if (kExts.find(ext) == kExts.end()) continue;
            auto ftime = it->last_write_time(ec);
            long long mt = ec ? 0 : std::chrono::duration_cast<std::chrono::seconds>(ftime.time_since_epoch()).count();
            entries.push_back({p.string(), p.filename().string(), mt});
        }
    }

    if (random_mode) {
        if (entries.empty()) return 0;
        std::random_device rd;
        std::mt19937_64 gen(rd());
        std::uniform_int_distribution<size_t> dist(0, entries.size() - 1);
        std::cout << entries[dist(gen)].path << "\n";
        return 0;
    }

    std::sort(entries.begin(), entries.end(), [](const WallEntry& a, const WallEntry& b) {
        if (a.mtime != b.mtime) return a.mtime > b.mtime;
        return a.name < b.name;
    });

    std::cout << "[";
    for (size_t i = 0; i < entries.size(); ++i) {
        if (i) std::cout << ",";
        std::cout << "{\"path\":\"" << json_escape(entries[i].path)
                  << "\",\"name\":\"" << json_escape(entries[i].name)
                  << "\",\"thumb\":\"file://" << json_escape(entries[i].path) << "\"}";
    }
    std::cout << "]\n";
    return 0;
}

} // namespace dshell
