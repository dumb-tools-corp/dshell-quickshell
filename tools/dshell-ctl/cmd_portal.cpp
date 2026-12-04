#include "commands.hpp"
#include "common.hpp"
#include "sd_bus_dyn.hpp"

#include <algorithm>
#include <chrono>
#include <iostream>
#include <poll.h>
#include <string>
#include <string_view>
#include <unistd.h>
#include <vector>

namespace dshell {
namespace {

std::string uri_to_dir(std::string_view uri) {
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
    if (fs::exists(p, ec) && fs::is_directory(p, ec)) {
        return p.lexically_normal().string();
    }
    return "";
}

struct PortalCtx {
    const SdBusApi* api = nullptr;
    bool done = false;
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
                                std::string d = uri_to_dir(uri);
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
                     bool multiple, const std::string& current_dir,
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

    std::string token = "quickshell_folder_" + std::to_string(::getpid());
    std::string req_path = "/org/freedesktop/portal/desktop/request/" + sender + "/" + token;

    PortalCtx ctx;
    ctx.api = &api;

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
    append_sv_bool("directory", 1);
    append_sv_bool("multiple", multiple ? 1 : 0);
    append_sv_bool("modal", 1);
    append_sv_str("accept_label", accept_label.c_str());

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

std::vector<std::string> pick_via_zenity(const std::string& title, bool multiple, const std::string& current_dir) {
    std::vector<std::string> cmd = {"zenity", "--file-selection", "--directory", "--title=" + title};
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
        std::string d = uri_to_dir(line);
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
    if (!pick_via_portal(title, accept_label, multiple, current_dir, paths)) {
        paths = pick_via_zenity(title, multiple, current_dir);
    }

    std::cout << "{\"paths\":[";
    for (size_t i = 0; i < paths.size(); ++i) {
        if (i > 0) std::cout << ',';
        std::cout << '"' << json_escape(paths[i]) << '"';
    }
    std::cout << "]}\n";
    return 0;
}

} // namespace dshell
