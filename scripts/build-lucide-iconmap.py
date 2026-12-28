#!/usr/bin/env python3
"""Generate IconMap.js backed exclusively by verified Lucide v1.96.0 codepoints.

Reads:
  - data/lucide-codepoints.json (canonical Lucide kebab-case -> integer codepoint)
  - Existing IconMap.js (BY_NAME and BY_PUA tables for lossless backward-compat mapping)
  - Also supports two extra PUA glyphs discovered in the repo: 0xf0553 (usb), 0xf06d6 (type).

Writes:
  - IconMap.js with:
      LUCIDE_BY_NAME   - all 2,537 Lucide kebab-case names -> Unicode char
      MATERIAL_ALIAS   - all Material snake_case keys -> verified Lucide kebab-case name
      PUA_TO_LUCIDE    - all legacy JetBrains Nerd Font PUA codepoints -> verified Lucide name
      resolveLucide(), hasLucide(), resolve(), resolveNerd(), isMappedIcon()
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
    "wifi_find": "wifi",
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

    with open(ICONMAP_PATH, "r", encoding="utf-8") as f:
        old_txt = f.read()

    m_bn = re.search(r"var BY_NAME\s*=\s*\{(.*?)\n\};", old_txt, re.S)
    m_bp = re.search(r"var BY_PUA\s*=\s*\{(.*?)\n\};", old_txt, re.S)
    if not m_bn or not m_bp:
        print("ERROR: Could not parse BY_NAME/BY_PUA from existing IconMap.js", file=sys.stderr)
        return 1

    old_by_name = dict(re.findall(r'"([^"]+)"\s*:\s*"\\u([0-9a-fA-F]+)"', m_bn.group(1)))
    old_by_pua = dict((int(k), v.lower()) for k, v in re.findall(r'(\d+)\s*:\s*"\\u([0-9a-fA-F]+)"', m_bp.group(1)))

    # Validate & finalize MATERIAL_ALIAS
    material_alias: dict[str, str] = {}
    for mat_key in sorted(set(old_by_name.keys()) | set(MATERIAL_TO_LUCIDE.keys())):
        target = MATERIAL_TO_LUCIDE.get(mat_key, mat_key.replace("_", "-"))
        material_alias[mat_key] = resolve_name(target, lucide_map)

    # Reverse map old Material hex codepoint -> Material key (prefer exact canonical name)
    hex_to_mat: dict[str, str] = {}
    for k, hx in old_by_name.items():
        hex_to_mat.setdefault(hx.lower(), k)

    # Build PUA_TO_LUCIDE for every legacy Nerd Font PUA codepoint
    pua_to_lucide: dict[int, str] = {}
    unmapped_pua = []
    for pua_cp, mat_hex in sorted(old_by_pua.items()):
        mat_key = hex_to_mat.get(mat_hex)
        if not mat_key:
            unmapped_pua.append((pua_cp, mat_hex))
            continue
        pua_to_lucide[pua_cp] = material_alias[mat_key]

    for pua_cp, lucide_name in EXTRA_PUA.items():
        pua_to_lucide[pua_cp] = resolve_name(lucide_name, lucide_map)

    if unmapped_pua:
        print(f"WARNING: {len(unmapped_pua)} old PUA entries had no Material hex match: {unmapped_pua[:10]}", file=sys.stderr)

    # Check every PUA target is verified
    for cp, name in pua_to_lucide.items():
        assert name in lucide_map, f"PUA {cp} mapped to unknown Lucide icon {name}"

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
        "var BAR_NERD_BY_NAME = {",
        '    "expand_more": "\\udb80\\udd40",',
        '    "usb": "\\udb81\\udd53",',
        '    "update": "\\udb81\\udeb0",',
        '    "notifications": "\\udb80\\udc9a",',
        '    "notifications_active": "\\udb84\\udd6b",',
        '    "notifications_off": "\\udb80\\udc9b",',
        '    "view_quilt": "\\udb81\\udd70",',
        '    "dashboard": "\\udb81\\ude40",',
        '    "view_carousel": "\\udb81\\udd74",',
        '    "window": "\\udb81\\uddaf",',
        '    "battery-charging": "\\udb80\\udc84",',
        '    "battery-full": "\\udb80\\udc79",',
        '    "battery-medium": "\\udb80\\udc7f",',
        '    "battery-low": "\\udb80\\udc7a",',
        '    "plug": "\\uf1e6",',
        '    "speaker": "\\uf028",',
        '    "earbuds": "\\udb80\\udecb",',
        '    "volume-x": "\\ueee8",',
        '    "palette": "\\udb80\\udfd8",',
        '    "settings": "\\udb81\\udc93",',
        '    "shield": "\\udb81\\udc83",',
        '    "menu": "\\udb80\\udf5c",',
        '    "keyboard": "\\udb80\\udf0c"',
        "};",
        "",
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

    print(
        f"Generated IconMap.js: {len(lucide_items)} Lucide icons, "
        f"{len(alias_items)} Material aliases, {len(pua_items)} PUA->Lucide mappings."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
