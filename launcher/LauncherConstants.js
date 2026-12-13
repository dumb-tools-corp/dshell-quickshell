.pragma library

// Static configuration metadata and system command catalog for Launcher.qml.

const MODE_ORDER = ["all", "files", "clipboard", "emoji", "wallpapers", "widgets"];

const MODE_META = {
    all:        { label: "All",         shortLabel: "All",     sigil: "",  glyph: "󰍉", hint: "Search Apps, Files, Commands…" },
    files:      { label: "Files",       shortLabel: "Files",   sigil: "/", glyph: "󰈔", hint: "Search Files…" },
    clipboard:  { label: "Clipboard",   shortLabel: "Clip",    sigil: ";", glyph: "󰅌", hint: "Search Clipboard…" },
    emoji:      { label: "Emoji",       shortLabel: "Emoji",   sigil: "'", glyph: "󰞅", hint: "Search Emoji…" },
    wallpapers: { label: "Wallpapers",  shortLabel: "Wall",    sigil: "",  glyph: "󰸉", hint: "Search Wallpapers…" },
    widgets:    { label: "Widgets",     shortLabel: "Widgets", sigil: "",  glyph: "󰕮", hint: "Search Widgets…" },
    widgetdata: { label: "Widget Data", shortLabel: "Data",    sigil: "",  glyph: "󰆼", hint: "Search Widget Data…" },
    hidden:     { label: "Hidden",      shortLabel: "Hidden",  sigil: "",  glyph: "󰈉", hint: "Search Hidden Apps…" },
    dmenu:      { label: "Select",      shortLabel: "Select",  sigil: "",  glyph: "󰘳", hint: "Filter options…" }
};

// Typed as the very first character in "All" mode to jump to a mode.
const SIGILS = { "/": "files", ";": "clipboard", "'": "emoji" };

const SYS_COMMANDS = [
    { id: "settings",     title: "Control Center",                         kw: "settings preferences control center appearance theme bar launcher config", glyph: "󰒓", cmd: ["quickshell", "ipc", "call", "popup", "toggle", "settings"] },
    { id: "powermenu",    title: "Power / Session Menu",                   kw: "power session menu shutdown reboot sleep lock logout",      glyph: "󰐥", cmd: ["quickshell", "ipc", "call", "powermenu", "toggle"] },
    { id: "lock",         title: "Lock Screen",                            kw: "lock hyprlock screen",                                      glyph: "󰌾", cmd: ["quickshell", "ipc", "call", "lockscreen", "lock"] },
    { id: "sleep",        title: "Sleep",                                  kw: "suspend sleep",                                             glyph: "󰒲", cmd: ["systemctl", "suspend"] },
    { id: "logout",       title: "Log Out",                                kw: "logout sign out exit",                                      glyph: "󰍃", confirm: true, cmd: ["sh", "-c", "if [ -n \"$XDG_SESSION_ID\" ]; then loginctl terminate-session \"$XDG_SESSION_ID\"; else hyprctl dispatch exit; fi"] },
    { id: "reboot",       title: "Restart",                                kw: "reboot restart",                                            glyph: "󰜉", confirm: true, cmd: ["systemctl", "reboot"] },
    { id: "poweroff",     title: "Shut Down",                              kw: "poweroff shutdown power off",                               glyph: "󰐥", confirm: true, cmd: ["systemctl", "poweroff"] },
    { id: "theme",        title: "Toggle Theme",                           kw: "theme dark light mode",                                     glyph: "󰏘", handlerKey: "theme" },
    { id: "wall",         title: "Choose Wallpaper",                       kw: "wallpaper background picker",                               glyph: "󰸉", mode: "wallpapers" },
    { id: "widgets",      title: "Desktop Widgets",                        kw: "widgets desktop customize settings",                        glyph: "󰕮", mode: "widgets" },
    { id: "wdata",        title: "Widget Data",                            kw: "widget data inspector json notes todos habits",             glyph: "󰆼", mode: "widgetdata" },
    { id: "caf",          title: "Toggle Caffeine",                        kw: "caffeine awake idle inhibit",                               glyph: "󰅶", handlerKey: "caf" },
    { id: "shot",         title: "Capture Screenshot (Region / Window)",   kw: "screenshot snip capture region window",                     glyph: "󰄀", cmd: ["quickshell", "ipc", "call", "capture", "toggle", "smart"] },
    { id: "fullshot",     title: "Capture Fullscreen (Ctrl+A)",            kw: "fullscreen screenshot capture monitor all",                 glyph: "󰍹", cmd: ["quickshell", "ipc", "call", "capture", "fullscreen"] },
    { id: "scroll",       title: "Capture Scrolling Screenshot",           kw: "scroll screenshot long page stitch capture",                glyph: "󰹑", cmd: ["quickshell", "ipc", "call", "capture", "scroll"] },
    { id: "record",       title: "Record Screen (MP4)",                    kw: "record video screen mp4 wf-recorder",                       glyph: "󰑋", cmd: ["quickshell", "ipc", "call", "capture", "record"] },
    { id: "color",        title: "Screen Color Picker (Eyedropper)",       kw: "color picker eyedropper hex rgb oklch swatch",              glyph: "󰈊", cmd: ["quickshell", "ipc", "call", "capture", "colorpicker"] },
    { id: "mode-foc",     title: "Toggle Focus Mode",                      kw: "focus mode dnd pomodoro work",                              glyph: "󰔟", handlerKey: "mode-foc" },
    { id: "mode-pre",     title: "Toggle Presentation Mode",               kw: "presentation screen share dnd caffeine",                    glyph: "󰐨", handlerKey: "mode-pre" },
    { id: "mode-ngt",     title: "Toggle Night Mode",                      kw: "night mode dark warm light dnd",                            glyph: "󰖔", handlerKey: "mode-ngt" },
    { id: "wifi",         title: "Wi-Fi Panel",                            kw: "wifi wi-fi network internet",                               glyph: "󰖩", cmd: ["quickshell", "ipc", "call", "popup", "toggle", "wifi"] },
    { id: "bluetooth",    title: "Bluetooth Panel",                        kw: "bluetooth devices pair",                                    glyph: "󰂯", cmd: ["quickshell", "ipc", "call", "popup", "toggle", "bluetooth"] },
    { id: "reidx",        title: "Refresh File & Vector Index",            kw: "reindex refresh files vector fts5 cache",                   glyph: "󰑓", keepOpen: true, handlerKey: "reidx" },
    { id: "reidx-img",    title: "Index Images (Rust OCR + Vision)",       kw: "reindex images ocr vision captions photos",                 glyph: "󰋩", keepOpen: true, handlerKey: "reidx-img" },
    { id: "semantic",     title: "Build Semantic & Visual Index",          kw: "semantic vector embeddings minilm clip visual search",      glyph: "󰍉", keepOpen: true, handlerKey: "semantic" },
    { id: "semantic-off", title: "Disable Semantic & Visual Search",       kw: "disable semantic vector embeddings visual search",          glyph: "󰍉", keepOpen: true, handlerKey: "semantic-off" },
    { id: "m-hidden",     title: "Show Hidden Apps",                       kw: "hidden unhide apps invisible",                              glyph: "󰈉", mode: "hidden" },
    { id: "m-files",      title: "Search Files",                           kw: "files find search vector content",                          glyph: "󰈔", mode: "files" },
    { id: "m-clip",       title: "Clipboard History",                      kw: "clipboard history paste copy",                              glyph: "󰅌", mode: "clipboard" },
    { id: "m-emoji",      title: "Emoji Picker",                           kw: "emoji emoticon smiley",                                     glyph: "󰞅", mode: "emoji" }
];

function emptyText(opts) {
    const mode = opts.mode;
    if (mode === "dmenu") return "No matching options";
    if (mode === "hidden") return "No hidden apps";
    if (mode === "clipboard") return "No clipboard history yet.\nEnable the cliphist watcher: wl-paste --type text --watch cliphist store";
    if (mode === "files") {
        if (opts.dsearchError && opts.dsearchError.length > 0) return opts.dsearchError;
        return opts.fileIndexing ? "Indexing files, vectors & FTS5…" : "No matching files, images, or contents";
    }
    if (mode === "emoji") return opts.emojiCount === 0 ? "Loading emoji…" : "No emoji found";
    if (mode === "wallpapers") return opts.wallpaperLoading ? "Scanning wallpapers…" : "No matching wallpapers in " + opts.wallpaperDirTilde;
    return "No results";
}
