#include "commands.hpp"
#include "common.hpp"
#include "sd_bus_dyn.hpp"

#include <algorithm>
#include <chrono>
#include <fstream>
#include <iostream>
#include <poll.h>
#include <string>
#include <string_view>
#include <sys/stat.h>
#include <unistd.h>
#include <vector>

namespace dshell {
namespace {

std::string uri_to_local_path(std::string_view uri, bool want_dir) {
    std::string s = trim(uri);
    if (s.rfind("file://", 0) == 0) {
        size_t after_scheme = 7;
        size_t slash = s.find('/', after_scheme);
        std::string raw_path = (slash == std::string::npos) ? s.substr(after_scheme) : s.substr(slash);
        s = url_decode(raw_path);
    }
    s = expand_home(s);
    if (s.empty()) return "";
    std::error_code ec;
    fs::path p(s);
    if (want_dir) {
        if (fs::exists(p, ec) && fs::is_directory(p, ec)) {
            return p.lexically_normal().string();
        }
    } else {
        if (fs::exists(p, ec) && fs::is_regular_file(p, ec)) {
            return p.lexically_normal().string();
        }
    }
    return "";
}

struct PortalCtx {
    const SdBusApi* api = nullptr;
    bool done = false;
    bool want_dir = true;
    std::vector<std::string> paths;
};

int on_portal_response(sd_bus_message* m, void* userdata, sd_bus_error* /*ret_error*/) {
    auto* ctx = static_cast<PortalCtx*>(userdata);
    if (!ctx || !ctx->api) return 0;
    const auto& api = *ctx->api;

    uint32_t response_code = 1;
    if (api.message_read_basic(m, 'u', &response_code) < 0) {
        ctx->done = true;
        return 1;
    }

    if (response_code == 0 && api.message_enter_container(m, 'a', "{sv}") > 0) {
        while (api.message_enter_container(m, 'e', "sv") > 0) {
            const char* key = nullptr;
            if (api.message_read_basic(m, 's', &key) >= 0 && key && std::string_view(key) == "uris") {
                if (api.message_enter_container(m, 'v', "as") > 0) {
                    if (api.message_enter_container(m, 'a', "s") > 0) {
                        const char* uri = nullptr;
                        while (api.message_read_basic(m, 's', &uri) > 0) {
                            if (uri) {
                                std::string d = uri_to_local_path(uri, ctx->want_dir);
                                if (!d.empty() && std::find(ctx->paths.begin(), ctx->paths.end(), d) == ctx->paths.end()) {
                                    ctx->paths.push_back(std::move(d));
                                }
                            }
                        }
                        api.message_exit_container(m);
                    }
                    api.message_exit_container(m);
                }
            } else {
                api.message_skip(m, "v");
            }
            api.message_exit_container(m);
        }
        api.message_exit_container(m);
    }

    ctx->done = true;
    return 1;
}

bool pick_via_portal(const std::string& title, const std::string& accept_label,
                     bool directory, bool multiple, bool image_filter,
                     const std::string& current_dir,
                     std::vector<std::string>& out_paths) {
    const auto& api = SdBusApi::instance();
    if (!api.ok) return false;

    sd_bus* bus = nullptr;
    if (api.open_user(&bus) < 0 || !bus) return false;

    const char* unique = nullptr;
    if (api.get_unique_name(bus, &unique) < 0 || !unique) {
        api.flush_close_unref(bus);
        return false;
    }

    std::string sender(unique);
    if (!sender.empty() && sender[0] == ':') sender.erase(0, 1);
    for (char& ch : sender) {
        if (ch == '.') ch = '_';
    }

    std::string token = std::string(directory ? "quickshell_folder_" : "quickshell_file_") + std::to_string(::getpid());
    std::string req_path = "/org/freedesktop/portal/desktop/request/" + sender + "/" + token;

    PortalCtx ctx;
    ctx.api = &api;
    ctx.want_dir = directory;

    sd_bus_slot* sig_slot = nullptr;
    if (api.match_signal(
            bus, &sig_slot,
            "org.freedesktop.portal.Desktop",
            req_path.c_str(),
            "org.freedesktop.portal.Request",
            "Response",
            on_portal_response,
            &ctx) < 0) {
        api.flush_close_unref(bus);
        return false;
    }

    sd_bus_message* m = nullptr;
    if (api.message_new_method_call(
            bus, &m,
            "org.freedesktop.portal.Desktop",
            "/org/freedesktop/portal/desktop",
            "org.freedesktop.portal.FileChooser",
            "OpenFile") < 0 || !m) {
        api.slot_unref(sig_slot);
        api.flush_close_unref(bus);
        return false;
    }

    api.message_append_basic(m, 's', "");
    api.message_append_basic(m, 's', title.c_str());

    auto append_sv_str = [&](const char* k, const char* v) {
        api.message_open_container(m, 'e', "sv");
        api.message_append_basic(m, 's', k);
        api.message_open_container(m, 'v', "s");
        api.message_append_basic(m, 's', v);
        api.message_close_container(m);
        api.message_close_container(m);
    };
    auto append_sv_bool = [&](const char* k, int v) {
        api.message_open_container(m, 'e', "sv");
        api.message_append_basic(m, 's', k);
        api.message_open_container(m, 'v', "b");
        api.message_append_basic(m, 'b', &v);
        api.message_close_container(m);
        api.message_close_container(m);
    };

    api.message_open_container(m, 'a', "{sv}");
    append_sv_str("handle_token", token.c_str());
    append_sv_bool("directory", directory ? 1 : 0);
    append_sv_bool("multiple", multiple ? 1 : 0);
    append_sv_bool("modal", 1);
    append_sv_str("accept_label", accept_label.c_str());

    if (!directory && image_filter) {
        // Portal FileChooser filters: a(sa(us))
        api.message_open_container(m, 'e', "sv");
        api.message_append_basic(m, 's', "filters");
        api.message_open_container(m, 'v', "a(sa(us))");
        api.message_open_container(m, 'a', "(sa(us))");
        api.message_open_container(m, 'r', "sa(us)");
        api.message_append_basic(m, 's', "Images");
        api.message_open_container(m, 'a', "(us)");
        static constexpr const char* kPatterns[] = {"*.png", "*.jpg", "*.jpeg", "*.webp", "*.bmp", "*.avif"};
        uint32_t glob_type = 0;
        for (const char* pat : kPatterns) {
            api.message_open_container(m, 'r', "us");
            api.message_append_basic(m, 'u', &glob_type);
            api.message_append_basic(m, 's', pat);
            api.message_close_container(m);
        }
        api.message_close_container(m);
        api.message_close_container(m);
        api.message_close_container(m);
        api.message_close_container(m);
        api.message_close_container(m);
    }

    std::string cur = current_dir.empty() ? "" : expand_home(current_dir);
    std::error_code ec;
    if (!cur.empty() && fs::is_directory(cur, ec)) {
        api.message_open_container(m, 'e', "sv");
        api.message_append_basic(m, 's', "current_folder");
        api.message_open_container(m, 'v', "ay");
        api.message_open_container(m, 'a', "y");
        for (unsigned char b : cur) {
            api.message_append_basic(m, 'y', &b);
        }
        unsigned char nul = 0;
        api.message_append_basic(m, 'y', &nul);
        api.message_close_container(m);
        api.message_close_container(m);
        api.message_close_container(m);
    }
    api.message_close_container(m);

    sd_bus_error err{};
    sd_bus_message* reply = nullptr;
    int r = api.call(bus, m, 10000000ULL, &err, &reply);
    api.message_unref(m);
    if (reply) api.message_unref(reply);
    api.error_free(&err);

    if (r < 0) {
        api.slot_unref(sig_slot);
        api.flush_close_unref(bus);
        return false;
    }

    auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(120);
    while (!ctx.done && std::chrono::steady_clock::now() < deadline) {
        while (api.process(bus, nullptr) > 0) {}
        if (ctx.done) break;
        int fd = api.get_fd(bus);
        int events = api.get_events(bus);
        if (fd < 0) break;
        struct pollfd pfd{};
        pfd.fd = fd;
        pfd.events = static_cast<short>(events);
        ::poll(&pfd, 1, 200);
    }

    api.slot_unref(sig_slot);
    api.flush_close_unref(bus);

    if (!ctx.done) return false;
    if (!multiple && ctx.paths.size() > 1) ctx.paths.resize(1);
    out_paths = std::move(ctx.paths);
    return true;
}

std::vector<std::string> pick_via_zenity(const std::string& title, bool directory, bool multiple, bool image_filter, const std::string& current_dir) {
    std::vector<std::string> cmd = {"zenity", "--file-selection", "--title=" + title};
    if (directory) cmd.emplace_back("--directory");
    if (!directory && image_filter) {
        cmd.emplace_back("--file-filter=Images | *.png *.jpg *.jpeg *.webp *.bmp *.avif");
    }
    if (multiple) {
        cmd.emplace_back("--multiple");
        cmd.emplace_back("--separator=\n");
    }
    std::string cur = current_dir.empty() ? "" : expand_home(current_dir);
    std::error_code ec;
    if (!cur.empty() && fs::is_directory(cur, ec)) {
        while (cur.size() > 1 && cur.back() == '/') cur.pop_back();
        cmd.emplace_back("--filename=" + cur + "/");
    }

    std::string out;
    int rc = 0;
    if (!run_capture_timeout(cmd, 120000, out, rc) || rc != 0) {
        return {};
    }

    std::vector<std::string> paths;
    size_t pos = 0;
    while (pos <= out.size()) {
        size_t nl = out.find('\n', pos);
        std::string_view line = (nl == std::string_view::npos)
            ? std::string_view(out).substr(pos)
            : std::string_view(out).substr(pos, nl - pos);
        std::string d = uri_to_local_path(line, directory);
        if (!d.empty() && std::find(paths.begin(), paths.end(), d) == paths.end()) {
            paths.push_back(std::move(d));
        }
        if (nl == std::string_view::npos) break;
        pos = nl + 1;
    }
    if (!multiple && paths.size() > 1) paths.resize(1);
    return paths;
}

} // namespace

int cmd_pick_folder(int argc, char** argv) {
    bool single = false;
    std::string title;
    std::string accept_label;
    std::string current_dir;

    for (int i = 0; i < argc; ++i) {
        std::string_view arg = argv[i] ? argv[i] : "";
        if (arg == "--single") {
            single = true;
        } else if (arg == "--title" && i + 1 < argc) {
            title = argv[++i];
        } else if (arg.rfind("--title=", 0) == 0) {
            title = std::string(arg.substr(8));
        } else if (arg == "--accept" && i + 1 < argc) {
            accept_label = argv[++i];
        } else if (arg.rfind("--accept=", 0) == 0) {
            accept_label = std::string(arg.substr(9));
        } else if (arg == "--current" && i + 1 < argc) {
            current_dir = argv[++i];
        } else if (arg.rfind("--current=", 0) == 0) {
            current_dir = std::string(arg.substr(10));
        }
    }

    bool multiple = !single;
    if (title.empty()) title = single ? "Select Folder" : "Add Folder to Desktop";
    if (accept_label.empty()) accept_label = single ? "Select" : "Add to Desktop";

    std::vector<std::string> paths;
    if (!pick_via_portal(title, accept_label, true, multiple, false, current_dir, paths)) {
        paths = pick_via_zenity(title, true, multiple, false, current_dir);
    }

    std::cout << "{\"paths\":[";
    for (size_t i = 0; i < paths.size(); ++i) {
        if (i > 0) std::cout << ',';
        std::cout << '"' << json_escape(paths[i]) << '"';
    }
    std::cout << "]}\n";
    return 0;
}

int cmd_pick_image(int argc, char** argv) {
    std::string title = "Choose Profile Picture";
    std::string accept_label = "Use Image";
    std::string current_dir = "~/Pictures";

    for (int i = 0; i < argc; ++i) {
        std::string_view arg = argv[i] ? argv[i] : "";
        if (arg == "--title" && i + 1 < argc) title = argv[++i];
        else if (arg.rfind("--title=", 0) == 0) title = std::string(arg.substr(8));
        else if (arg == "--accept" && i + 1 < argc) accept_label = argv[++i];
        else if (arg.rfind("--accept=", 0) == 0) accept_label = std::string(arg.substr(9));
        else if (arg == "--current" && i + 1 < argc) current_dir = argv[++i];
        else if (arg.rfind("--current=", 0) == 0) current_dir = std::string(arg.substr(10));
    }

    std::vector<std::string> paths;
    if (!pick_via_portal(title, accept_label, false, false, true, current_dir, paths)) {
        paths = pick_via_zenity(title, false, false, true, current_dir);
    }

    std::cout << "{\"paths\":[";
    for (size_t i = 0; i < paths.size(); ++i) {
        if (i > 0) std::cout << ',';
        std::cout << '"' << json_escape(paths[i]) << '"';
    }
    std::cout << "]}\n";
    return 0;
}

int cmd_set_avatar(int argc, char** argv) {
    std::string home = get_env_str("HOME", "");
    if (home.empty()) {
        std::cout << "{\"ok\":false,\"error\":\"HOME not set\"}\n";
        return 1;
    }

    fs::path face_path = fs::path(home) / ".face";
    fs::path sddm_dir("/var/lib/sddm-quickshell");
    fs::path sddm_face = sddm_dir / "face";
    std::error_code ec;

    if (argc >= 1 && argv[0] && std::string_view(argv[0]) == "--clear") {
        fs::remove(face_path, ec);
        ec.clear();
        fs::remove(sddm_face, ec);
        std::cout << "{\"ok\":true,\"cleared\":true}\n";
        return 0;
    }

    if (argc < 1 || !argv[0]) {
        std::cout << "{\"ok\":false,\"error\":\"Missing image path\"}\n";
        return 2;
    }

    std::string src_str = expand_home(argv[0]);
    fs::path src(src_str);
    if (!fs::exists(src, ec) || !fs::is_regular_file(src, ec)) {
        std::cout << "{\"ok\":false,\"error\":\"Image file not found\"}\n";
        return 1;
    }

    // Square center-crop & scale to 512x512 PNG so both LockScreen and SDDM render cleanly.
    std::string runtime = user_runtime_dir();
    fs::path tmp_png = fs::path(runtime) / ("qs_avatar_" + std::to_string(::getpid()) + ".png");
    std::string magick = command_exists("magick") ? "magick" : (command_exists("convert") ? "convert" : "");

    bool converted = false;
    if (!magick.empty()) {
        std::string conv_out;
        int rc = 1;
        bool ok = run_capture_timeout({
            magick, src.string(),
            "-auto-orient",
            "-resize", "512x512^",
            "-gravity", "center",
            "-extent", "512x512",
            "PNG:" + tmp_png.string()
        }, 15000, conv_out, rc, true);
        converted = (ok && rc == 0 && fs::exists(tmp_png, ec) && fs::file_size(tmp_png, ec) > 0);
    }

    fs::path read_from = converted ? tmp_png : src;
    std::ifstream ifs(read_from, std::ios::binary);
    if (!ifs) {
        if (converted) fs::remove(tmp_png, ec);
        std::cout << "{\"ok\":false,\"error\":\"Failed to read processed avatar\"}\n";
        return 1;
    }
    std::string bytes((std::istreambuf_iterator<char>(ifs)), std::istreambuf_iterator<char>());
    ifs.close();
    if (converted) fs::remove(tmp_png, ec);

    if (bytes.empty() || !atomic_write_bytes(face_path, bytes, true, 0644)) {
        std::cout << "{\"ok\":false,\"error\":\"Failed to write ~/.face\"}\n";
        return 1;
    }

    bool sddm_synced = false;
    if (fs::is_directory(sddm_dir, ec) && ::access(sddm_dir.c_str(), W_OK) == 0) {
        sddm_synced = atomic_write_bytes(sddm_face, bytes, true, 0664);
    }

    std::cout << "{\"ok\":true,\"path\":\"" << json_escape(face_path.string())
              << "\",\"sddmSynced\":" << (sddm_synced ? "true" : "false") << "}\n";
    return 0;
}

int cmd_show_in_folder(int argc, char** argv) {
    if (argc < 1 || !argv[0]) return 2;
    std::error_code ec;
    fs::path p = fs::absolute(fs::path(expand_home(argv[0])), ec);
    std::string abs_path = p.lexically_normal().string();

    // Build file:// URI preserving '/'
    std::string uri = "file://";
    size_t pos = 0;
    while (pos < abs_path.size()) {
        size_t slash = abs_path.find('/', pos);
        if (slash == pos) {
            uri.push_back('/');
            ++pos;
            continue;
        }
        std::string_view seg = (slash == std::string::npos)
            ? std::string_view(abs_path).substr(pos)
            : std::string_view(abs_path).substr(pos, slash - pos);
        uri += url_encode(seg);
        if (slash == std::string::npos) break;
        uri.push_back('/');
        pos = slash + 1;
    }

    bool shown = false;
    const auto& api = SdBusApi::instance();
    if (api.ok) {
        sd_bus* bus = nullptr;
        if (api.open_user(&bus) >= 0 && bus) {
            sd_bus_message* msg = nullptr;
            if (api.message_new_method_call(
                    bus, &msg,
                    "org.freedesktop.FileManager1",
                    "/org/freedesktop/FileManager1",
                    "org.freedesktop.FileManager1",
                    "ShowItems") >= 0 && msg) {
                const char* empty_startup = "";
                const char* uri_cstr = uri.c_str();
                if (api.message_open_container(msg, 'a', "s") >= 0 &&
                    api.message_append_basic(msg, 's', uri_cstr) >= 0 &&
                    api.message_close_container(msg) >= 0 &&
                    api.message_append_basic(msg, 's', empty_startup) >= 0) {
                    sd_bus_error err{};
                    sd_bus_message* reply = nullptr;
                    if (api.call(bus, msg, 2000000ULL, &err, &reply) >= 0) {
                        shown = true;
                    }
                    if (reply) api.message_unref(reply);
                    api.error_free(&err);
                }
                api.message_unref(msg);
            }
            api.flush_close_unref(bus);
        }
    }

    if (!shown) {
        std::string parent_dir = p.parent_path().string();
        if (parent_dir.empty()) parent_dir = "/";
        std::string out;
        int rc = 0;
        run_capture_timeout({"xdg-open", parent_dir}, 3000, out, rc, true);
    }
    return 0;
}

} // namespace dshell
