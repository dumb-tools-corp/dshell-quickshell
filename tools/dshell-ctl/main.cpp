#include "commands.hpp"
#include "common.hpp"

#include <iostream>
#include <string_view>

int main(int argc, char** argv) {
    if (argc < 2) {
        std::cerr << "usage: dshell-ctl <subcommand> [args...]\n";
        return 2;
    }

    std::string_view sub(argv[1]);
    int sub_argc = argc - 2;
    char** sub_argv = argv + 2;

    using namespace dshell;

    // Native C++20 subcommands
    if (sub == "atomic-write")       return cmd_atomic_write(sub_argc, sub_argv);
    if (sub == "clipboard-folders")  return cmd_clipboard_folders(sub_argc, sub_argv);
    if (sub == "battery-limit")      return cmd_battery_limit(sub_argc, sub_argv);
    if (sub == "graceful-sleep")     return cmd_graceful_sleep(sub_argc, sub_argv);
    if (sub == "nightlight")         return cmd_nightlight(sub_argc, sub_argv);
    if (sub == "annotate-ops")       return cmd_annotate_ops(sub_argc, sub_argv);
    if (sub == "dsearch-settings")   return cmd_dsearch_settings(sub_argc, sub_argv);
    if (sub == "fetch-stocks")       return cmd_fetch_stocks(sub_argc, sub_argv);
    if (sub == "list-wallpapers")    return cmd_list_wallpapers(sub_argc, sub_argv);

    // Remaining specialized backends (D-Bus/GLib daemons, Pillow/NumPy compositors, NM/iw)
    if (sub == "battery-history")    return exec_bridge("python3", "battery_history.py", sub_argc, sub_argv);
    if (sub == "bluez-agent")        return exec_bridge("python3", "bluez_agent.py", sub_argc, sub_argv);
    if (sub == "screensaver-bridge") return exec_bridge("python3", "screensaver_bridge.py", sub_argc, sub_argv);
    if (sub == "pick-folder")        return exec_bridge("python3", "pick_folder.py", sub_argc, sub_argv);
    if (sub == "doc-preview")        return exec_bridge("python3", "doc_preview.py", sub_argc, sub_argv);
    if (sub == "hotspot-ctl")        return exec_bridge("/bin/bash", "hotspot_ctl.sh", sub_argc, sub_argv);
    if (sub == "scroll-capture")     return exec_bridge("python3", "scroll_capture.py", sub_argc, sub_argv);
    if (sub == "annotate-image")     return exec_bridge("python3", "annotate_image.py", sub_argc, sub_argv);
    if (sub == "wallpaper-contrast") return exec_bridge("python3", "wallpaper_contrast.py", sub_argc, sub_argv);
    if (sub == "wifi-qr")            return exec_bridge("python3", "wifi_qr.py", sub_argc, sub_argv);

    std::cerr << "dshell-ctl: unknown subcommand '" << sub << "'\n";
    return 2;
}
