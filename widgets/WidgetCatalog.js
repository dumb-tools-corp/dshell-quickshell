.pragma library

// Complete catalog of all 15 built-in Quickshell desktop widgets.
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
    // PRODUCTIVITY (6)
    // =========================================================================
    { id: "pomodoro",     name: "Pomodoro Timer",    category: "Productivity", icon: "󰔟", file: "PomodoroWidget.qml",
      desc: "Focus & break timer (25/5/15m) with progress bar, session count & desktop alerts.",
      cw: 260, ch: 146, ew: 330, eh: 228, x: 640, y: 84,  defOn: false, hasSettings: true },
    { id: "notes",        name: "Quick Scratchpad",  category: "Productivity", icon: "󱞁", file: "NotesWidget.qml",
      desc: "Persistent desk scratchpad with live word/character count and quick copy.",
      cw: 280, ch: 176, ew: 400, eh: 320, x: 640, y: 248, defOn: false },
    { id: "todo",         name: "Task Checklist",    category: "Productivity", icon: "󰄲", file: "TodoWidget.qml",
      desc: "Interactive persistent to-do checklist with completion progress bar.",
      cw: 284, ch: 210, ew: 380, eh: 340, x: 940, y: 84,  defOn: false },
    { id: "habits",       name: "Daily Habits",      category: "Productivity", icon: "󰔚", file: "HabitsWidget.qml",
      desc: "Track daily streaks across core habits with 7-day dot matrix and one-click toggles.",
      cw: 292, ch: 186, ew: 390, eh: 280, x: 940, y: 310, defOn: false, hasSettings: true },
    { id: "sticky",       name: "Sticky Note",       category: "Productivity", icon: "󰎞", file: "StickyNoteWidget.qml",
      desc: "Color-tinted translucent desk sticky note that auto-saves every keystroke.",
      cw: 248, ch: 188, ew: 340, eh: 280, x: 660, y: 450, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "tint", label: "Note Tint", type: "choice", choices: ["Warning", "Primary", "Success", "Secondary", "Error"], fallback: "Warning" }
      ] },
    { id: "quicktimer",   name: "Quick Timers",      category: "Productivity", icon: "󱎫", file: "QuickTimerWidget.qml",
      desc: "One-tap preset timers (3m, 5m, 10m, 15m, 30m, 45m) with progress bar & desktop alert.",
      cw: 268, ch: 176, ew: 344, eh: 246, x: 350, y: 84,  defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "presets", label: "Presets (mins, comma-separated)", type: "text", fallback: "3, 5, 10, 15, 30, 45" }
      ] },

    // =========================================================================
    // TIME (4)
    // =========================================================================
    { id: "worldclock",   name: "World Clocks",      category: "Time",         icon: "󰥔", file: "WorldClockWidget.qml",
      desc: "DST-aware multi-timezone live clock strip with day/night glyphs and customizable cities.",
      cw: 280, ch: 168, ew: 360, eh: 274, x: 350, y: 84,  defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "zones", label: "Cities (City|IANA_Zone, comma-separated)", type: "text", fallback: "UTC|UTC, London|Europe/London, New York|America/New_York, Tokyo|Asia/Tokyo, Sydney|Australia/Sydney, San Fran|America/Los_Angeles" }
      ] },
    { id: "stopwatch",    name: "Stopwatch & Laps",  category: "Time",         icon: "󰔛", file: "StopwatchWidget.qml",
      desc: "Tenths-of-a-second stopwatch with Start, Pause, Lap splits, and Reset.",
      cw: 264, ch: 142, ew: 332, eh: 264, x: 640, y: 84,  defOn: false },
    { id: "minical",      name: "Mini Calendar",     category: "Time",         icon: "󰃭", file: "MiniCalWidget.qml",
      desc: "Compact interactive month calendar grid with month navigation and Today jump.",
      cw: 268, ch: 236, ew: 332, eh: 292, x: 350, y: 270, defOn: false },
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
