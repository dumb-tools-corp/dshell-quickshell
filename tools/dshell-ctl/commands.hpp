#pragma once

namespace dshell {

// Core system & persistence commands (cmd_core.cpp)
int cmd_atomic_write(int argc, char** argv);
int cmd_clipboard_folders(int argc, char** argv);
int cmd_battery_limit(int argc, char** argv);
int cmd_graceful_sleep(int argc, char** argv);
int cmd_nightlight(int argc, char** argv);
int cmd_annotate_ops(int argc, char** argv);
int cmd_tail_jsonl(int argc, char** argv);
int cmd_folder_peek(int argc, char** argv);

// System & network commands (cmd_system.cpp, cmd_battery_history.cpp, cmd_wifi_qr.cpp)
int cmd_dsearch_settings(int argc, char** argv);
int cmd_fetch_stocks(int argc, char** argv);
int cmd_battery_history(int argc, char** argv);
int cmd_wifi_qr(int argc, char** argv);

// Media, capture & document preview commands (cmd_media.cpp, cmd_wallpaper_contrast.cpp, cmd_capture.cpp, cmd_doc_preview.cpp)
int cmd_list_wallpapers(int argc, char** argv);
int cmd_wallpaper_contrast(int argc, char** argv);
int cmd_annotate_image(int argc, char** argv);
int cmd_scroll_capture(int argc, char** argv);
int cmd_capture_prep(int argc, char** argv);
int cmd_sample_color(int argc, char** argv);
int cmd_doc_preview(int argc, char** argv);

// Desktop portal & D-Bus daemons (cmd_portal.cpp, cmd_daemons.cpp)
int cmd_pick_folder(int argc, char** argv);
int cmd_pick_image(int argc, char** argv);
int cmd_set_avatar(int argc, char** argv);
int cmd_show_in_folder(int argc, char** argv);
int cmd_bluez_agent(int argc, char** argv);
int cmd_screensaver_bridge(int argc, char** argv);
int cmd_automount(int argc, char** argv);
int cmd_dtheme_host(int argc, char** argv);
int cmd_nm_monitor(int argc, char** argv);
int cmd_nm_connect(int argc, char** argv);
int cmd_hotspot_ctl(int argc, char** argv);

// Widget platform registry & SQLite persistence (cmd_widgets.cpp)
int cmd_widget(int argc, char** argv);

} // namespace dshell
