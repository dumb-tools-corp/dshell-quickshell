.pragma library

// Complete catalog of the built-in Quickshell desktop widgets.
var CATEGORIES = [
    "All", "Active", "Core", "Productivity",
    "Time", "Utilities"
];

var FOLDER_ICONS = [
    { glyph: "󰉋", name: "Folder" },
    { glyph: "󰟀", name: "Desktop" },
    { glyph: "󰈙", name: "Documents" },
    { glyph: "󰉍", name: "Downloads" },
    { glyph: "󰉏", name: "Pictures" },
    { glyph: "󰲂", name: "Projects" },
    { glyph: "󰌳", name: "Music" },
    { glyph: "󰕧", name: "Videos" },
    { glyph: "󰂺", name: "Books" },
    { glyph: "󰊗", name: "Games" },
    { glyph: "󰚝", name: "Archive" },
    { glyph: "󰋜", name: "Home" },
    { glyph: "󰒓", name: "Config" },
    { glyph: "󰣆", name: "Apps" },
    { glyph: "󰃭", name: "Calendar" },
    { glyph: "󰌾", name: "Private" },
    { glyph: "󰅩", name: "Code" },
    { glyph: "󰊢", name: "Git" },
    { glyph: "󰆍", name: "Terminal" },
    { glyph: "󰅟", name: "Cloud" },
    { glyph: "󰓎", name: "Starred" },
    { glyph: "󰣐", name: "Favorites" },
    { glyph: "󰠮", name: "Notes" },
    { glyph: "󰏘", name: "Design" }
];

// Fixed, wallpaper-independent folder colors so user-chosen folder colors never
// shift when changing wallpapers (users can also enter any custom #RRGGBB hex).
var FOLDER_COLORS = [
    "#4A90E2", // Blue
    "#3B82F6", // Royal
    "#06B6D4", // Cyan
    "#26B99A", // Teal
    "#4CAF50", // Green
    "#84CC16", // Lime
    "#F5A623", // Amber
    "#F97316", // Orange
    "#E55353", // Red
    "#F06292", // Pink
    "#EC4899", // Magenta
    "#8E6CEF", // Purple
    "#6366F1", // Indigo
    "#A1887F", // Warm Taupe
    "#90A4AE", // Slate
    "#E5E7EB"  // Light Silver
];

var LEGACY_FOLDER_COLOR_MAP = {
    "primary":    "#4A90E2",
    "secondary":  "#8E6CEF",
    "warning":    "#F5A623",
    "success":    "#4CAF50",
    "color6":     "#26B99A",
    "error":      "#E55353",
    "foreground": "#90A4AE"
};

function resolveFolderColor(colorKey) {
    var k = String(colorKey || "").trim();
    if (k.indexOf("#") === 0 && (k.length === 4 || k.length === 7 || k.length === 9)) {
        return k;
    }
    if (LEGACY_FOLDER_COLOR_MAP[k]) {
        return LEGACY_FOLDER_COLOR_MAP[k];
    }
    return "#4A90E2";
}

var WIDGETS = [
    // =========================================================================
    // CORE (3)
    // =========================================================================
    { id: "system",       name: "CPU & System",      category: "Core",         icon: "󰍛", file: "SystemWidget.qml",
      desc: "Live CPU %, sparkline graph, per-core bars, temperature, RAM, disk & top processes.",
      cw: 292, ch: 158, ew: 368, eh: 344, x: 36,  y: 232, defOn: true },
    { id: "media",        name: "Media Player",      category: "Core",         icon: "󰝚", file: "MediaWidget.qml",
      desc: "Now-playing album art, playback controls, progress bar & multi-player switch via MPRIS.",
      cw: 292, ch: 134, ew: 360, eh: 256, x: 36,  y: 412, defOn: true },
    { id: "weather",      name: "Weather",           category: "Core",         icon: "󰖐", file: "WeatherWidget.qml",
      desc: "Live conditions, feels-like, humidity, wind speed, and 3-day forecast.",
      cw: 268, ch: 132, ew: 356, eh: 268, x: 350, y: 84,  defOn: true, hasSettings: true },

    // =========================================================================
    // PRODUCTIVITY (1)
    // =========================================================================
    { id: "pomodoro",     name: "Pomodoro Timer",    category: "Productivity", icon: "󰔟", file: "PomodoroWidget.qml",
      desc: "Focus & break timer (25/5/15m) with progress bar, session count & desktop alerts.",
      cw: 260, ch: 146, ew: 330, eh: 228, x: 640, y: 84,  defOn: false, hasSettings: true },

    // =========================================================================
    // TIME (1)
    // =========================================================================
    { id: "analog",       name: "Analog Clock",      category: "Time",         icon: "󱑆", file: "AnalogClockWidget.qml",
      desc: "Minimalist Swiss/Braun Canvas analog clock with customizable seconds hand & ticks.",
      cw: 224, ch: 228, ew: 300, eh: 304, x: 940, y: 270, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "showSeconds",  label: "Show Seconds Hand", type: "toggle", fallback: true },
          { key: "showNumerals", label: "Show Quarter Labels", type: "toggle", fallback: true }
      ] },

    // =========================================================================
    // UTILITIES (2)
    // =========================================================================
    { id: "quicklaunch",  name: "Quick Dock",        category: "Utilities",    icon: "󰀻", file: "QuickLaunchWidget.qml",
      desc: "Clean one-click launcher dock for Terminal, Browser, Files, Wallpapers, Lock & Snip.",
      cw: 284, ch: 138, ew: 376, eh: 214, x: 640, y: 450, defOn: false },
    { id: "bookmarks",    name: "Quick Links",       category: "Utilities",    icon: "󰌷", file: "BookmarksWidget.qml",
      desc: "Customizable one-click quick links to your favorite web apps, docs & tools.",
      cw: 276, ch: 172, ew: 360, eh: 256, x: 1240, y: 84, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "links", label: "Links (Label|URL, comma-separated)", type: "text", fallback: "dsearch|http://127.0.0.1:17891, GitHub|https://github.com, Arch Wiki|https://wiki.archlinux.org, Hyprland|https://wiki.hypr.land, YouTube|https://youtube.com, ChatGPT|https://chatgpt.com" }
      ] }
];

function byId(id) {
    for (var i = 0; i < WIDGETS.length; i++) {
        if (WIDGETS[i].id === id) return WIDGETS[i];
    }
    return null;
}
