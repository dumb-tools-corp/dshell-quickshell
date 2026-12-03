#pragma once

namespace dshell {

// Core system & persistence commands (cmd_core.cpp)
int cmd_atomic_write(int argc, char** argv);
int cmd_clipboard_folders(int argc, char** argv);
int cmd_battery_limit(int argc, char** argv);
int cmd_graceful_sleep(int argc, char** argv);
int cmd_nightlight(int argc, char** argv);
int cmd_annotate_ops(int argc, char** argv);

// System & network commands (cmd_system.cpp)
int cmd_dsearch_settings(int argc, char** argv);
int cmd_fetch_stocks(int argc, char** argv);

// Media & wallpaper commands (cmd_media.cpp)
int cmd_list_wallpapers(int argc, char** argv);

} // namespace dshell
