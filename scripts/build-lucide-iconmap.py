#!/usr/bin/env python3
"""Generate IconMap.js backed exclusively by verified Lucide v1.96.0 codepoints.

Reads:
  - data/lucide-codepoints.json (canonical Lucide kebab-case -> integer codepoint)
  - Existing IconMap.js. The current schema exposes MATERIAL_ALIAS, PUA_TO_LUCIDE
    and BAR_NERD_BY_NAME; all three are parsed and preserved losslessly. The older
    BY_NAME / BY_PUA schema is still understood as a fallback.
  - Raw Nerd Font PUA glyphs scanned from modules/, services/, launcher/, popups/,
    overlays/, widgets/ and the root layout/activity helpers; the build fails if any
    discovered glyph is missing from PUA_TO_LUCIDE.
  - Two extra PUA glyphs discovered in the repo: 0xf0553 (usb), 0xf06d6 (type).

Writes:
  - IconMap.js with:
      LUCIDE_BY_NAME   - all Lucide kebab-case names -> Unicode char
      MATERIAL_ALIAS   - all Material snake_case keys -> verified Lucide kebab-case name
      PUA_TO_LUCIDE    - all legacy JetBrains Nerd Font PUA codepoints -> verified Lucide name
      BAR_NERD_BY_NAME - canonical Lucide bar keys (plus legacy aliases) -> Nerd PUA glyph
      resolveLucide(), hasLucide(), resolveBarNerd(), resolve(), resolveNerd(), isMappedIcon()

The generator is idempotent: running it twice on the same IconMap.js produces
byte-identical output.
"""

import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LUCIDE_JSON = os.path.join(ROOT, "data", "lucide-codepoints.json")
ICONMAP_PATH = os.path.join(ROOT, "IconMap.js")

# Complete, semantically matched Material snake_case -> Lucide kebab-case map.
# Every target value is strictly asserted to exist in data/lucide-codepoints.json.
MATERIAL_TO_LUCIDE = {
    "ac_unit": "snowflake",
    "access_time": "clock",
    "account_circle": "circle-user",
    "add": "plus",
    "add_box": "square-plus",
    "air": "wind",
    "album": "disc-album",
    "align_horizontal_left": "align-start-horizontal",
    "align_vertical_top": "align-start-vertical",
    "apps": "layout-grid",
    "archive": "archive",
    "arrow_back": "arrow-left",
    "arrow_downward": "arrow-down",
    "arrow_forward": "arrow-right",
    "arrow_upward": "arrow-up",
    "article": "file-text",
    "auto_awesome": "sparkles",
    "badge": "id-card",
    "balance": "scale",
    "battery_0_bar": "battery",
    "battery_1_bar": "battery-low",
    "battery_2_bar": "battery-low",
    "battery_3_bar": "battery-medium",
    "battery_4_bar": "battery-medium",
    "battery_5_bar": "battery-full",
    "battery_6_bar": "battery-full",
    "battery_alert": "battery-warning",
    "battery_charging_20": "battery-charging",
    "battery_charging_30": "battery-charging",
    "battery_charging_50": "battery-charging",
    "battery_charging_60": "battery-charging",
    "battery_charging_80": "battery-charging",
    "battery_charging_90": "battery-charging",
    "battery_charging_full": "battery-charging",
    "battery_full": "battery-full",
    "bedtime": "moon",
    "bluetooth": "bluetooth",
    "bluetooth_connected": "bluetooth-connected",
    "bluetooth_disabled": "bluetooth-off",
    "bluetooth_searching": "bluetooth-searching",
    "blur_on": "sparkles",
    "bolt": "zap",
    "bookmark_add": "bookmark-plus",
    "brightness_high": "sun",
    "brightness_low": "sun-dim",
    "brightness_medium": "sun-medium",
    "broken_image": "image-off",
    "calculate": "calculator",
    "calendar_month": "calendar",
    "calendar_today": "calendar-check",
    "cancel": "circle-x",
    "captive_portal": "globe",
    "casino": "dices",
    "cell_tower": "radio-tower",
    "check": "check",
    "check_box": "square-check",
    "check_box_outline_blank": "square",
    "checklist": "list-checks",
    "chevron_left": "chevron-left",
    "chevron_right": "chevron-right",
    "circle": "circle",
    "close": "x",
    "cloud": "cloud",
    "code": "code",
    "coffee": "coffee",
    "colorize": "pipette",
    "commit": "git-commit-horizontal",
    "content_copy": "copy",
    "content_paste": "clipboard-paste",
    "contrast": "contrast",
    "crop": "crop",
    "crop_free": "scan",
    "crop_square": "square",
    "dark_mode": "moon",
    "dashboard": "layout-dashboard",
    "data_object": "braces",
    "database": "database",
    "delete": "trash-2",
    "description": "file-text",
    "desktop_windows": "monitor",
    "developer_board": "circuit-board",
    "devices": "monitor-smartphone",
    "dns": "server",
    "dock_to_bottom": "panel-bottom",
    "document_scanner": "scan-text",
    "download": "download",
    "drag_indicator": "grip-vertical",
    "draw": "pen-tool",
    "eco": "leaf",
    "edit": "pencil",
    "edit_note": "square-pen",
    "eject": "eject",
    "electrical_services": "plug",
    "error": "circle-alert",
    "event": "calendar-days",
    "expand_less": "chevron-up",
    "expand_more": "chevron-down",
    "favorite": "heart",
    "filter_alt": "filter",
    "flight": "plane",
    "foggy": "cloud-fog",
    "folder": "folder",
    "folder_open": "folder-open",
    "folder_zip": "folder-archive",
    "format_quote": "quote",
    "fullscreen": "maximize-2",
    "fullscreen_exit": "minimize-2",
    "gif_box": "film",
    "grid_view": "grid-2x2",
    "hard_drive": "hard-drive",
    "headphones": "headphones",
    "home": "house",
    "hourglass_empty": "hourglass",
    "hourglass_top": "hourglass",
    "hub": "network",
    "humidity_percentage": "droplets",
    "image": "image",
    "info": "info",
    "key": "key",
    "keyboard": "keyboard",
    "keyboard_alt": "keyboard",
    "keyboard_capslock": "arrow-big-up-dash",
    "keyboard_double_arrow_up": "chevrons-up",
    "lan": "network",
    "language": "globe",
    "laptop": "laptop",
    "layers": "layers",
    "layers_clear": "layers",
    "library_music": "list-music",
    "light_mode": "sun",
    "link": "link",
    "link_off": "unlink",
    "list": "list",
    "local_cafe": "coffee",
    "location_on": "map-pin",
    "lock": "lock",
    "logout": "log-out",
    "manage_search": "file-search",
    "memory": "cpu",
    "menu_book": "book-open",
    "mic": "mic",
    "mic_off": "mic-off",
    "monitor": "monitor",
    "mood": "smile",
    "more_horiz": "ellipsis",
    "more_vert": "ellipsis-vertical",
    "mouse": "mouse",
    "movie": "film",
    "music_note": "music",
    "newspaper": "newspaper",
    "north_east": "arrow-up-right",
    "notifications": "bell",
    "notifications_active": "bell-ring",
    "notifications_none": "bell",
    "notifications_off": "bell-off",
    "opacity": "droplet",
    "open_in_new": "external-link",
    "palette": "palette",
    "partly_cloudy_day": "cloud-sun",
    "pause": "pause",
    "pause_circle": "circle-pause",
    "person": "user",
    "photo_camera": "camera",
    "photo_library": "images",
    "picture_as_pdf": "file-text",
    "pin": "pin",
    "play_arrow": "play",
    "power": "power",
    "power_settings_new": "power",
    "public": "globe",
    "push_pin": "pin",
    "qr_code": "qr-code",
    "qr_code_2": "qr-code",
    "radio_button_checked": "circle-dot",
    "radio_button_unchecked": "circle",
    "rainy": "cloud-rain",
    "refresh": "refresh-cw",
    "remove": "minus",
    "restart_alt": "rotate-ccw",
    "router": "router",
    "save": "save",
    "schedule": "clock",
    "screenshot_monitor": "monitor",
    "search": "search",
    "sentiment_dissatisfied": "frown",
    "sentiment_neutral": "meh",
    "sentiment_very_dissatisfied": "angry",
    "sentiment_very_satisfied": "laugh",
    "settings": "settings",
    "shield": "shield",
    "shuffle": "shuffle",
    "skip_next": "skip-forward",
    "skip_previous": "skip-back",
    "slideshow": "presentation",
    "smart_display": "tv",
    "smartphone": "smartphone",
    "snooze": "alarm-clock-off",
    "spa": "leaf",
    "speaker": "speaker",
    "speed": "gauge",
    "sports_esports": "gamepad-2",
    "star": "star",
    "sticky_note_2": "sticky-note",
    "style": "paintbrush",
    "swap_horiz": "arrow-left-right",
    "swap_vert": "arrow-up-down",
    "sync": "refresh-cw",
    "table_chart": "table",
    "terminal": "terminal",
    "text_fields": "type",
    "thermostat": "thermometer",
    "thunderstorm": "cloud-lightning",
    "timer": "timer",
    "touch_app": "hand",
    "touchpad_mouse": "touchpad",
    "touchpad_mouse_off": "touchpad-off",
    "track_changes": "activity",
    "translate": "languages",
    "tune": "sliders-horizontal",
    "tv": "tv",
    "undo": "undo-2",
    "update": "refresh-cw",
    "usb": "usb",
    "vertical_align_bottom": "arrow-down-to-line",
    "vertical_align_top": "arrow-up-to-line",
    "videocam": "video",
    "view_carousel": "gallery-horizontal",
    "view_kanban": "kanban",
    "view_quilt": "layout-dashboard",
    "visibility": "eye",
    "visibility_off": "eye-off",
    "volume_down": "volume-1",
    "volume_mute": "volume",
    "volume_off": "volume-x",
    "volume_up": "volume-2",
    "vpn_key": "key-round",
    "wallpaper": "image",
    "warning": "triangle-alert",
    "water_drop": "droplet",
    "waves": "waves",
    "wb_sunny": "sun",
    "wb_twilight": "sunset",
    "widgets": "layout-grid",
    "wifi": "wifi",
    "wifi_1_bar": "wifi-low",
    "wifi_2_bar": "wifi-high",
    "wifi_find": "wifi-pen",
    "wifi_off": "wifi-off",
    "wifi_tethering": "radio",
    "window": "app-window",
}

# Fallback aliases for any older Lucide name variations
FALLBACK_CANDIDATES = {
    "eject": "step-forward",
    "filter": "funnel",
    "touchpad": "square-mouse-pointer",
    "touchpad-off": "mouse-pointer-ban",
    "disc-album": "disc",
    "id-card": "badge",
    "radio-tower": "radio",
    "circle-user": "user",
    "circle-pause": "pause",
    "circle-alert": "alert-circle",
    "circle-x": "x-circle",
    "triangle-alert": "alert-triangle",
    "arrow-big-up-dash": "arrow-big-up",
    "panel-bottom": "layout-panel-top",
}

EXTRA_PUA = {
    0xF0553: "usb",
    0xF06D6: "type",
}

# ---------------------------------------------------------------------------
# Top-bar Nerd Font glyph table (Theme.barIcon / resolveBarNerd).
#
# Values are the EXACT JetBrainsMono Nerd Font Propo PUA codepoints currently
# rendered by the bar modules/services. Legacy Material/snake_case aliases are
# preserved so Wave 3 callers keep working; the added canonical Lucide
# kebab-case keys are what Wave 3A/3B migrate the modules onto. Every new key
# is asserted to exist in data/lucide-codepoints.json.
# ---------------------------------------------------------------------------
BAR_NERD_BY_NAME: dict[str, int] = {
    # ---- Legacy aliases (kept verbatim; some are not Lucide names) ----
    "expand_more": 0xF0140,            # md-chevron_down (AppMenu)
    "usb": 0xF0553,                    # md-usb (Drives)
    "update": 0xF06B0,                 # md-update (Updates / Activity)
    "notifications": 0xF009A,          # md-bell
    "notifications_active": 0xF116B,   # md-bell_badge / bell-ring
    "notifications_off": 0xF009B,      # md-bell_off
    "view_quilt": 0xF0570,             # md-view_grid (dwindle layout)
    "dashboard": 0xF0640,              # md-collage (master layout)
    "view_carousel": 0xF0574,          # md-view_quilt (scrolling layout)
    "window": 0xF05AF,                 # md-window_maximize (floating layout)
    "battery-charging": 0xF0084,       # md-battery_charging
    "battery-full": 0xF0079,           # md-battery
    "battery-medium": 0xF007F,         # md-battery_60
    "battery-low": 0xF007A,            # md-battery_10
    "plug": 0xF1E6,                    # fa-plug (AC power)
    "speaker": 0xF028,                 # fa-volume_up (legacy speaker key)
    "earbuds": 0xF02CB,                # md-headphones (legacy earbuds key)
    "volume-x": 0xEEE8,                # fa-volume_xmark (muted)
    "palette": 0xF03D8,                # md-palette (Appearance)
    "settings": 0xF0493,               # md-cog (Control Center)
    "shield": 0xF0483,                 # md-security (Privacy)
    "menu": 0xF035C,                   # md-menu (AppMenu catalog)
    "keyboard": 0xF030C,               # md-keyboard (OSK / layout)

    # ---- Battery (canonical Lucide keys) ----
    "battery": 0xF0079,                # md-battery
    "battery-warning": 0xF0083,        # md-battery_alert

    # ---- Audio / volume / mic ----
    "volume": 0xF026,                  # fa-volume_off (~0 output)
    "volume-1": 0xF027,                # fa-volume_low
    "volume-2": 0xF028,                # fa-volume_up
    "mic": 0xF036C,                    # md-microphone (Dictation / Activity)
    "mic-off": 0xF036D,                # md-microphone_off
    "headphones": 0xF02CB,             # md-headphones

    # ---- Wi-Fi / network ----
    "wifi": 0xF0928,                   # md-wifi_strength_4 (strong/default)
    "wifi-high": 0xF0928,              # md-wifi_strength_4
    "wifi-low": 0xF0922,               # md-wifi_strength_2 (lowest bar bucket)
    "wifi-zero": 0xF092F,              # md-wifi_strength_outline (disconnected)
    "wifi-off": 0xF05AA,               # md-wifi_off (radio disabled)
    "globe": 0xF059F,                  # md-web (captive portal / web)
    "ethernet-port": 0xF0200,          # md-ethernet (wired)
    "network": 0xF0200,                # md-ethernet (wired network alias)
    "cable": 0xF0200,                  # md-ethernet (cable/wired alias)
    "router": 0xF0002,                 # md-access_point_network (hotspot / AP)

    # ---- Bluetooth ----
    "bluetooth": 0xF0294,              # fa-bluetooth_b (powered, no device)
    "bluetooth-connected": 0xF00B1,    # md-bluetooth_connect
    "bluetooth-off": 0xF00B2,          # md-bluetooth_off
    "bluetooth-searching": 0xF00B0,    # md-bluetooth_audio (active/searching rune)

    # ---- Activity pill / focus / recording / capture ----
    "activity": 0xF044A,               # md-record (activity catalog glyph)
    "circle": 0xF044A,                 # md-record (idle record dot)
    "circle-dot": 0xF044B,             # md-record_rec (active recording)
    "video": 0xF044B,                  # recording pill (record rune)
    "pause": 0xF03E4,                  # md-pause (recording paused)
    "camera": 0xF0100,                 # md-camera (camera-in-use)
    "screen-share": 0xF1483,           # md-monitor_share
    "monitor": 0xF0379,                # md-monitor
    "presentation": 0xF0428,           # md-presentation (Focus presentation)
    "timer": 0xF051F,                  # md-timer_sand (Focus / timer)
    "hourglass": 0xF051F,              # md-timer_sand
    "coffee": 0xF0176,                 # md-coffee (Caffeine active)
    "moon": 0xF0594,                   # md-weather_night (Night focus)
    "check": 0xF00C,                   # fa-check (selected layout)

    # ---- Notifications / updates / health ----
    "bell": 0xF009A,                   # md-bell
    "bell-ring": 0xF116B,              # md-bell_badge
    "bell-off": 0xF009B,               # md-bell_off
    "refresh-cw": 0xF06B0,             # md-update
    "triangle-alert": 0xF0026,         # md-alert (Shell Health)
    "circle-alert": 0xF0159,           # md-close_circle (error issue glyph)

    # ---- Eye / privacy ----
    "eye": 0xF0208,                    # md-eye
    "eye-off": 0xF0209,                # md-eye_off

    # ---- Drives / hardware / clock ----
    "hard-drive": 0xF02CA,             # md-harddisk
    "clock": 0xF0954,                  # md-clock (bar clock catalog)
    "music": 0xF0388,                  # md-music_note_2 (Mpris catalog)

    # ---- Layouts (canonical aliases share the exact legacy glyphs) ----
    "layout-grid": 0xF0570,            # == view_quilt (dwindle)
    "layout-dashboard": 0xF0640,       # == dashboard (master)
    "gallery-horizontal": 0xF0574,     # == view_carousel (scrolling)
    "app-window": 0xF05AF,             # == window (floating)

    # ---- Chevrons ----
    "chevron-down": 0xF0140,           # == expand_more
    "chevron-up": 0xF0143,             # md-chevron_up
    "chevron-right": 0xF0142,          # md-chevron_right
}

# The pre-expansion table keys: these are allowed to be non-Lucide legacy names.
BAR_LEGACY_KEYS = {
    "expand_more", "usb", "update", "notifications", "notifications_active",
    "notifications_off", "view_quilt", "dashboard", "view_carousel", "window",
    "battery-charging", "battery-full", "battery-medium", "battery-low",
    "plug", "speaker", "earbuds", "volume-x", "palette", "settings", "shield",
    "menu", "keyboard",
}

# Directories/files scanned for raw Nerd Font PUA glyphs that must be covered
# by PUA_TO_LUCIDE (mirrors the Wave 1 audit scope).
PUA_SCAN_PATHS = [
    "modules", "services", "launcher", "popups", "overlays", "widgets",
    "ActivityStateHelper.js", "BarLayoutConfig.js", "DesktopLayoutConfig.js",
]
PUA_FILE_EXTS = (".qml", ".js")


def is_pua_codepoint(cp: int) -> bool:
    return (0xE000 <= cp <= 0xF8FF) or (0xF0000 <= cp <= 0xFFFFD) or (0x100000 <= cp <= 0x10FFFD)


def scan_repo_pua() -> set[int]:
    """Return every distinct raw PUA codepoint used in the audited paths."""
    found: set[int] = set()
    for rel in PUA_SCAN_PATHS:
        path = os.path.join(ROOT, rel)
        files: list[str] = []
        if os.path.isfile(path):
            files = [path]
        elif os.path.isdir(path):
            for dirpath, _dirnames, filenames in os.walk(path):
                for name in filenames:
                    if name.endswith(PUA_FILE_EXTS):
                        files.append(os.path.join(dirpath, name))
        for fpath in files:
            try:
                with open(fpath, "r", encoding="utf-8") as f:
                    text = f.read()
            except OSError:
                continue
            for ch in text:
                cp = ord(ch)
                if is_pua_codepoint(cp):
                    found.add(cp)
    return found


def extract_block(text: str, var_name: str) -> str | None:
    m = re.search(r"var\s+" + re.escape(var_name) + r"\s*=\s*\{(.*?)\n\};", text, re.S)
    return m.group(1) if m else None


def parse_string_map(block: str | None) -> dict[str, str]:
    if not block:
        return {}
    return {k: v for k, v in re.findall(r'"((?:[^"\\]|\\.)*)"\s*:\s*"((?:[^"\\]|\\.)*)"', block)}


def parse_pua_map(block: str | None) -> dict[int, str]:
    if not block:
        return {}
    return {int(k): v for k, v in re.findall(r'(\d+)\s*:\s*"([^"]+)"', block)}


def decode_js_unicode_escapes(escaped: str) -> list[int]:
    units = [int(h, 16) for h in re.findall(r"\\u([0-9a-fA-F]{4})", escaped)]
    out: list[int] = []
    i = 0
    while i < len(units):
        u = units[i]
        if 0xD800 <= u <= 0xDBFF and i + 1 < len(units) and 0xDC00 <= units[i + 1] <= 0xDFFF:
            out.append(0x10000 + ((u - 0xD800) << 10) + (units[i + 1] - 0xDC00))
            i += 2
        else:
            out.append(u)
            i += 1
    return out


def parse_bar_map(block: str | None) -> dict[str, int]:
    if not block:
        return {}
    out: dict[str, int] = {}
    for key, escaped in re.findall(
        r'"((?:[^"\\]|\\.)*)"\s*:\s*"((?:\\u[0-9a-fA-F]{4})+)"', block or ""
    ):
        cps = decode_js_unicode_escapes(escaped)
        if cps:
            out[key] = cps[0]
    return out


def resolve_name(name: str, lucide_map: dict[str, int]) -> str:
    if name in lucide_map:
        return name
    cand = FALLBACK_CANDIDATES.get(name)
    if cand and cand in lucide_map:
        return cand
    raise KeyError(f"Lucide icon not found in data/lucide-codepoints.json: {name!r}")


def to_js_escape(cp: int) -> str:
    if cp <= 0xFFFF:
        return f"\\u{cp:04x}"
    v = cp - 0x10000
    hi = 0xD800 + (v >> 10)
    lo = 0xDC00 + (v & 0x3FF)
    return f"\\u{hi:04x}\\u{lo:04x}"


def main() -> int:
    with open(LUCIDE_JSON, "r", encoding="utf-8") as f:
        lucide_map: dict[str, int] = json.load(f)

    old_txt = ""
    if os.path.exists(ICONMAP_PATH):
        with open(ICONMAP_PATH, "r", encoding="utf-8") as f:
            old_txt = f.read()

    material_block = extract_block(old_txt, "MATERIAL_ALIAS")
    pua_block = extract_block(old_txt, "PUA_TO_LUCIDE")
    bar_block = extract_block(old_txt, "BAR_NERD_BY_NAME")

    # ---- MATERIAL_ALIAS: preserve every existing entry, then canonicalize ----
    material_alias: dict[str, str] = parse_string_map(material_block)
    for mat_key, target in MATERIAL_TO_LUCIDE.items():
        material_alias[mat_key] = resolve_name(target, lucide_map)

    # ---- PUA_TO_LUCIDE: preserve every existing codepoint mapping ----
    pua_to_lucide: dict[int, str] = parse_pua_map(pua_block)

    # Legacy BY_NAME / BY_PUA fallback for very old IconMap.js schemas.
    if material_block is None or pua_block is None:
        bn_block = extract_block(old_txt, "BY_NAME")
        bp_block = extract_block(old_txt, "BY_PUA")
        if bn_block and bp_block:
            old_by_name_hex = dict(
                re.findall(r'"([^"]+)"\s*:\s*"\\u([0-9a-fA-F]+)"', bn_block)
            )
            old_by_pua = {
                int(k): v.lower()
                for k, v in re.findall(r'(\d+)\s*:\s*"\\u([0-9a-fA-F]+)"', bp_block)
            }
            for mat_key in set(old_by_name_hex) | set(MATERIAL_TO_LUCIDE):
                target = MATERIAL_TO_LUCIDE.get(mat_key, mat_key.replace("_", "-"))
                material_alias.setdefault(mat_key, resolve_name(target, lucide_map))
            hex_to_mat: dict[str, str] = {}
            for k, hx in old_by_name_hex.items():
                hex_to_mat.setdefault(hx.lower(), k)
            for pua_cp, mat_hex in sorted(old_by_pua.items()):
                mat_key = hex_to_mat.get(mat_hex)
                if mat_key and mat_key in material_alias:
                    pua_to_lucide.setdefault(pua_cp, material_alias[mat_key])

    # Explicit extra glyphs (canonical).
    for pua_cp, lucide_name in EXTRA_PUA.items():
        pua_to_lucide[pua_cp] = resolve_name(lucide_name, lucide_map)

    # Verify every PUA target is a real Lucide icon.
    bad_targets = [(cp, name) for cp, name in pua_to_lucide.items() if name not in lucide_map]
    if bad_targets:
        print(f"ERROR: {len(bad_targets)} PUA entries map to unknown Lucide icons: {bad_targets[:10]}", file=sys.stderr)
        return 1

    # ---- Repo-wide raw PUA coverage guard ----
    used_pua = scan_repo_pua()
    uncovered = sorted(cp for cp in used_pua if cp not in pua_to_lucide)
    if uncovered:
        print("ERROR: raw PUA glyphs used in the audited paths are missing from PUA_TO_LUCIDE:", file=sys.stderr)
        for cp in uncovered:
            print(f"  U+{cp:05X}", file=sys.stderr)
        return 1

    # ---- BAR_NERD_BY_NAME: authored canonical table + preserved file-only keys ----
    bar_nerd: dict[str, int] = dict(BAR_NERD_BY_NAME)
    bad_bar_keys = [k for k in bar_nerd if k not in lucide_map and k not in BAR_LEGACY_KEYS]
    if bad_bar_keys:
        print(f"ERROR: new BAR_NERD_BY_NAME keys are not Lucide names: {bad_bar_keys}", file=sys.stderr)
        return 1
    # Lossless: carry over any BAR keys present only in the previous IconMap.js.
    for key, cp in parse_bar_map(bar_block).items():
        bar_nerd.setdefault(key, cp)

    # Build JS content
    lines = [
        ".pragma library",
        "// Auto-generated by scripts/build-lucide-iconmap.py from data/lucide-codepoints.json (Lucide v1.96.0).",
        "// Maps ALL Lucide kebab-case names, legacy Material snake_case keys, and legacy Nerd Font PUA glyphs",
        "// to verified Lucide font codepoints (~/.local/share/fonts/lucide.ttf).",
        "",
        "var LUCIDE_BY_NAME = {",
    ]
    lucide_items = sorted(lucide_map.items())
    for i, (name, cp) in enumerate(lucide_items):
        comma = "," if i < len(lucide_items) - 1 else ""
        lines.append(f'    "{name}": "{to_js_escape(cp)}"{comma}')
    lines.append("};")
    lines.append("")

    lines.append("var MATERIAL_ALIAS = {")
    alias_items = sorted(material_alias.items())
    for i, (mat, luc) in enumerate(alias_items):
        comma = "," if i < len(alias_items) - 1 else ""
        lines.append(f'    "{mat}": "{luc}"{comma}')
    lines.append("};")
    lines.append("")

    lines.append("var PUA_TO_LUCIDE = {")
    pua_items = sorted(pua_to_lucide.items())
    for i, (cp, luc) in enumerate(pua_items):
        comma = "," if i < len(pua_items) - 1 else ""
        lines.append(f'    {cp}: "{luc}"{comma}')
    lines.append("};")
    lines.append("")

    lines.extend([
        "var LUCIDE_CODEPOINT_SET = (function () {",
        "    var set = {};",
        "    var keys = Object.keys(LUCIDE_BY_NAME);",
        "    for (var i = 0; i < keys.length; i++) {",
        "        set[LUCIDE_BY_NAME[keys[i]]] = true;",
        "    }",
        "    return set;",
        "})();",
        "",
        "function codePointAt0(s) {",
        "    if (!s || s.length === 0) return 0;",
        "    var hi = s.charCodeAt(0);",
        "    if (hi >= 0xD800 && hi <= 0xDBFF && s.length > 1) {",
        "        var lo = s.charCodeAt(1);",
        "        if (lo >= 0xDC00 && lo <= 0xDFFF) {",
        "            return ((hi - 0xD800) << 10) + (lo - 0xDC00) + 0x10000;",
        "        }",
        "    }",
        "    return hi;",
        "}",
        "",
        "function lookupLucideName(input) {",
        '    var s = String(input || "").trim();',
        '    if (s.length === 0) return "";',
        "    if (LUCIDE_BY_NAME.hasOwnProperty(s)) return s;",
        "    if (MATERIAL_ALIAS.hasOwnProperty(s)) return MATERIAL_ALIAS[s];",
        '    var kebab = s.replace(/_/g, "-");',
        "    if (LUCIDE_BY_NAME.hasOwnProperty(kebab)) return kebab;",
        "    var cp0 = codePointAt0(s);",
        "    if (PUA_TO_LUCIDE.hasOwnProperty(cp0)) return PUA_TO_LUCIDE[cp0];",
        '    return "";',
        "}",
        "",
        "// Resolve any Lucide name, Material snake_case name, or legacy Nerd PUA glyph to Lucide char.",
        "function resolveLucide(input) {",
        '    var s = String(input || "").trim();',
        '    if (s.length === 0) return "";',
        "    var name = lookupLucideName(s);",
        "    if (name.length > 0) return LUCIDE_BY_NAME[name];",
        "    if (LUCIDE_CODEPOINT_SET.hasOwnProperty(s)) return s;",
        "    return s;",
        "}",
        "",
        "// True iff input resolves to a real Lucide glyph in lucide.ttf.",
        "function hasLucide(input) {",
        '    var s = String(input || "").trim();',
        "    if (s.length === 0) return false;",
        "    if (lookupLucideName(s).length > 0) return true;",
        "    return LUCIDE_CODEPOINT_SET.hasOwnProperty(s);",
        "}",
        "",
    ])

    # BAR_NERD_BY_NAME is authored in Python (BAR_NERD_BY_NAME above) and emitted
    # sorted; file-only keys parsed from the previous IconMap.js are merged in.
    lines.append("var BAR_NERD_BY_NAME = {")
    bar_items = sorted(bar_nerd.items())
    for i, (key, cp) in enumerate(bar_items):
        comma = "," if i < len(bar_items) - 1 else ""
        lines.append(f'    "{key}": "{to_js_escape(cp)}"{comma}')
    lines.append("};")
    lines.append("")

    lines.extend([
        "// Resolve top-bar icons to JetBrainsMono Nerd Font glyphs; pass existing PUA glyphs through untouched.",
        "function resolveBarNerd(input) {",
        '    var s = String(input || "").trim();',
        '    if (s.length === 0) return "";',
        "    if (BAR_NERD_BY_NAME.hasOwnProperty(s)) return BAR_NERD_BY_NAME[s];",
        "    return s;",
        "}",
        "",
        "// Route legacy callers straight to Lucide.",
        "function resolve(input) { return resolveLucide(input); }",
        "function resolveNerd(input) { return resolveLucide(input); }",
        "function isMappedIcon(input) { return hasLucide(input); }",
        "",
    ])

    with open(ICONMAP_PATH, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))

    new_bar_keys = sorted(k for k in BAR_NERD_BY_NAME if k not in BAR_LEGACY_KEYS)
    print(
        f"Generated IconMap.js: {len(lucide_items)} Lucide icons, "
        f"{len(alias_items)} Material aliases, {len(pua_items)} PUA->Lucide mappings, "
        f"{len(bar_nerd)} BAR Nerd keys ({len(new_bar_keys)} new canonical)."
    )
    print(f"Repo PUA coverage: {len(used_pua)} raw glyphs all mapped.")
    print("New BAR_NERD_BY_NAME keys: " + ", ".join(new_bar_keys))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
