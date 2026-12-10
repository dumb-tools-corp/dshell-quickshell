#include "commands.hpp"

#include <iostream>
#include <string_view>

int main(int argc, char** argv) {
    using namespace dshell;

    // Allow argv[0] multi-call symlink dispatch (e.g. ~/.local/bin/dtheme-host -> dshell-ctl)
    if (argc >= 1 && argv[0]) {
        std::string_view prog(argv[0]);
        size_t slash = prog.rfind('/');
        if (slash != std::string_view::npos) prog.remove_prefix(slash + 1);
        if (prog == "dtheme-host") {
            return cmd_dtheme_host(argc - 1, argv + 1);
        }
    }

    if (argc < 2) {
        std::cerr << "usage: dshell-ctl <subcommand> [args...]\n";
        return 2;
    }

    std::string_view sub(argv[1]);
    int sub_argc = argc - 2;
    char** sub_argv = argv + 2;

    // Core system & persistence commands
    if (sub == "atomic-write")       return cmd_atomic_write(sub_argc, sub_argv);
    if (sub == "clipboard-folders")  return cmd_clipboard_folders(sub_argc, sub_argv);
    if (sub == "battery-limit")      return cmd_battery_limit(sub_argc, sub_argv);
    if (sub == "graceful-sleep")     return cmd_graceful_sleep(sub_argc, sub_argv);
    if (sub == "nightlight")         return cmd_nightlight(sub_argc, sub_argv);
    if (sub == "annotate-ops")       return cmd_annotate_ops(sub_argc, sub_argv);
    if (sub == "tail-jsonl")         return cmd_tail_jsonl(sub_argc, sub_argv);
    if (sub == "folder-peek")        return cmd_folder_peek(sub_argc, sub_argv);

    // System, network & hardware commands
    if (sub == "dsearch-settings")   return cmd_dsearch_settings(sub_argc, sub_argv);
    if (sub == "fetch-stocks")       return cmd_fetch_stocks(sub_argc, sub_argv);
    if (sub == "battery-history")    return cmd_battery_history(sub_argc, sub_argv);
    if (sub == "wifi-qr")            return cmd_wifi_qr(sub_argc, sub_argv);
    if (sub == "hotspot-ctl")        return cmd_hotspot_ctl(sub_argc, sub_argv);

    // Media, capture & document preview commands
    if (sub == "list-wallpapers")    return cmd_list_wallpapers(sub_argc, sub_argv);
    if (sub == "wallpaper-contrast") return cmd_wallpaper_contrast(sub_argc, sub_argv);
    if (sub == "annotate-image")     return cmd_annotate_image(sub_argc, sub_argv);
    if (sub == "scroll-capture")     return cmd_scroll_capture(sub_argc, sub_argv);
    if (sub == "capture-prep")       return cmd_capture_prep(sub_argc, sub_argv);
    if (sub == "sample-color")       return cmd_sample_color(sub_argc, sub_argv);
    if (sub == "doc-preview")        return cmd_doc_preview(sub_argc, sub_argv);

    // Desktop portal & D-Bus daemons
    if (sub == "pick-folder")        return cmd_pick_folder(sub_argc, sub_argv);
    if (sub == "pick-image")         return cmd_pick_image(sub_argc, sub_argv);
    if (sub == "set-avatar")         return cmd_set_avatar(sub_argc, sub_argv);
    if (sub == "show-in-folder")     return cmd_show_in_folder(sub_argc, sub_argv);
    if (sub == "bluez-agent")        return cmd_bluez_agent(sub_argc, sub_argv);
    if (sub == "screensaver-bridge") return cmd_screensaver_bridge(sub_argc, sub_argv);
    if (sub == "automount")          return cmd_automount(sub_argc, sub_argv);
    if (sub == "dtheme-host")        return cmd_dtheme_host(sub_argc, sub_argv);
    if (sub == "nm-monitor")         return cmd_nm_monitor(sub_argc, sub_argv);
    if (sub == "nm-connect")         return cmd_nm_connect(sub_argc, sub_argv);

    // Widget platform registry & SQLite persistence
    if (sub == "widget")             return cmd_widget(sub_argc, sub_argv);

    std::cerr << "dshell-ctl: unknown subcommand '" << sub << "'\n";
    return 2;
}
