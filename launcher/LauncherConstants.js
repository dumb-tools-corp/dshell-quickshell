.pragma library
.import "../settings/SettingsCatalog.js" as SettingsLibrary

// Static configuration metadata and system command catalog for Launcher.qml.

const MODE_ORDER = ["all", "files", "clipboard", "emoji", "wallpapers", "widgets"];

const MODE_META = {
    all:        { label: "All",         shortLabel: "All",     sigil: "",  glyph: "󰍉", hint: "Search Apps, Files, Settings, Commands…" },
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
    { id: "hyprland",     title: "General Settings",                       kw: "general settings hyprland compositor floating snap tiling gaps borders rounding blur shadows animations input keyboard mouse touchpad natural scroll tap to click cursor zoom vrr vfr xwayland window rules layout scrolling appearance bar dock desktop osd lock power audio notifications launcher", glyph: "󰒓", cmd: ["quickshell", "ipc", "call", "settings", "open", ""] },
    { id: "powermenu",    title: "Power / Session Menu",                   kw: "power session menu shutdown reboot sleep lock logout",      glyph: "󰐥", cmd: ["quickshell", "ipc", "call", "powermenu", "toggle"] },
    { id: "lock",         title: "Lock Screen",                            kw: "lock hyprlock screen",                                      glyph: "󰌾", cmd: ["sh", "-c", "pidof hyprlock >/dev/null 2>&1 || exec hyprlock --immediate-render"] },
    { id: "sleep",        title: "Sleep",                                  kw: "suspend sleep",                                             glyph: "󰒲", cmd: ["systemctl", "suspend"] },
    { id: "logout",       title: "Log Out",                                kw: "logout sign out exit",                                      glyph: "󰍃", confirm: true, cmd: ["sh", "-c", "if [ -n \"$XDG_SESSION_ID\" ]; then loginctl terminate-session \"$XDG_SESSION_ID\"; else hyprctl dispatch exit; fi"] },
    { id: "reboot",       title: "Restart",                                kw: "reboot restart",                                            glyph: "󰜉", confirm: true, cmd: ["systemctl", "reboot"] },
    { id: "poweroff",     title: "Shut Down",                              kw: "poweroff shutdown power off",                               glyph: "󰐥", confirm: true, cmd: ["systemctl", "poweroff"] },
    { id: "theme",        title: "Toggle Theme",                           kw: "theme dark light mode",                                     glyph: "󰏘", handlerKey: "theme" },
    { id: "wall",         title: "Choose Wallpaper",                       kw: "wallpaper background picker",                               glyph: "󰸉", mode: "wallpapers" },
    { id: "widgets",      title: "Desktop Widgets",                        kw: "widgets desktop customize settings",                        glyph: "󰕮", mode: "widgets" },
    { id: "wdata",        title: "Widget Data",                            kw: "widget data inspector json",             glyph: "󰆼", mode: "widgetdata" },
    { id: "caf",          title: "Toggle Caffeine",                        kw: "caffeine awake idle inhibit",                               glyph: "󰅶", handlerKey: "caf" },
    { id: "shot",         title: "Capture Screenshot (Region / Window)",   kw: "screenshot snip capture region window",                     glyph: "󰄀", cmd: ["quickshell", "ipc", "call", "capture", "toggle", "smart"] },
    { id: "fullshot",     title: "Capture Fullscreen (Ctrl+A)",            kw: "fullscreen screenshot capture monitor all",                 glyph: "󰍹", cmd: ["quickshell", "ipc", "call", "capture", "fullscreen"] },
    { id: "scroll",       title: "Capture Scrolling Screenshot",           kw: "scroll screenshot long page stitch capture",                glyph: "󰹑", cmd: ["quickshell", "ipc", "call", "capture", "scroll"] },
    { id: "record",       title: "Record Screen (MP4)",                    kw: "record video screen mp4 wf-recorder",                       glyph: "󰑋", cmd: ["quickshell", "ipc", "call", "capture", "record"] },
    { id: "color",        title: "Screen Color Picker (Eyedropper)",       kw: "color picker eyedropper hex rgb oklch swatch",              glyph: "󰈊", cmd: ["quickshell", "ipc", "call", "capture", "colorpicker"] },
    { id: "mode-foc",     title: "Toggle Focus Mode",                      kw: "focus mode dnd pomodoro work",                              glyph: "󰔟", handlerKey: "mode-foc" },
    { id: "mode-pre",     title: "Toggle Presentation Mode",               kw: "presentation screen share dnd caffeine",                    glyph: "󰐨", handlerKey: "mode-pre" },
    { id: "mode-ngt",     title: "Toggle Night Mode",                      kw: "night mode dark warm light dnd",                            glyph: "󰖔", handlerKey: "mode-ngt" },
    { id: "wifi",         title: "Wi-Fi & Network Settings",               kw: "wifi wi-fi network internet ethernet wired hotspot vpn",     glyph: "󰖩", cmd: ["quickshell", "ipc", "call", "settings", "open", "wifi"] },
    { id: "bluetooth",    title: "Bluetooth Panel",                        kw: "bluetooth devices pair",                                    glyph: "󰂯", cmd: ["quickshell", "ipc", "call", "popup", "toggle", "bluetooth"] },
    { id: "drives",       title: "Removable Drives & USB",                 kw: "usb drive disk mount unmount eject removable storage",       glyph: "󰕓", cmd: ["quickshell", "ipc", "call", "popup", "toggle", "drives"] },
    { id: "updates",      title: "System Updates (Arch / AUR)",            kw: "updates upgrade pacman paru yay packages arch aur",         glyph: "󰚰", cmd: ["quickshell", "ipc", "call", "popup", "toggle", "updates"] },
    { id: "trash-open",   title: "Open Trash",                             kw: "trash recycle bin deleted files",                           glyph: "󰆴", cmd: ["xdg-open", "trash:///"] },
    { id: "trash-empty",  title: "Empty Trash",                            kw: "empty trash recycle bin clear delete permanently",          glyph: "󰆴", confirm: true, cmd: ["sh", "-c", "if command -v gio >/dev/null 2>&1; then gio trash --empty; else rm -rf ~/.local/share/Trash/files/* ~/.local/share/Trash/info/*; fi"] },
    { id: "reidx",        title: "Refresh File & Vector Index",            kw: "reindex refresh files vector fts5 cache",                   glyph: "󰑓", keepOpen: true, handlerKey: "reidx" },
    { id: "reidx-img",    title: "Index Images (Rust OCR + Vision)",       kw: "reindex images ocr vision captions photos",                 glyph: "󰋩", keepOpen: true, handlerKey: "reidx-img" },
    { id: "semantic",     title: "Build Semantic & Visual Index",          kw: "semantic vector embeddings minilm clip visual search",      glyph: "󰍉", keepOpen: true, handlerKey: "semantic" },
    { id: "semantic-off", title: "Disable Semantic & Visual Search",       kw: "disable semantic vector embeddings visual search",          glyph: "󰍉", keepOpen: true, handlerKey: "semantic-off" },
    { id: "m-hidden",     title: "Show Hidden Apps",                       kw: "hidden unhide apps invisible",                              glyph: "󰈉", mode: "hidden" },
    { id: "m-files",      title: "Search Files",                           kw: "files find search vector content",                          glyph: "󰈔", mode: "files" },
    { id: "m-clip",       title: "Clipboard History",                      kw: "clipboard history paste copy",                              glyph: "󰅌", mode: "clipboard" },
    { id: "m-emoji",      title: "Emoji Picker",                           kw: "emoji emoticon smiley",                                     glyph: "󰞅", mode: "emoji" }
];

// Searchable Settings catalog (opens directly to view + sub-page).
const LEGACY_SETTINGS_CATALOG = [
    // Bar & Shell
    { id: "general",          title: "Bar & Shell",             subtitle: "Control Center",                  view: "general",    page: "",          glyph: "󰕮", kw: "bar shell settings general dock lock desktop overlays" },
    { id: "general-bar",      title: "Bar & Behaviour",         subtitle: "Bar & Shell",                     view: "general",    page: "bar",       glyph: "󰕮", kw: "bar height transparent opacity dynamic top bar status bar" },
    { id: "general-elements", title: "Bar Elements",            subtitle: "Bar & Shell",                     view: "general",    page: "elements",  glyph: "󰕮", kw: "bar modules elements zones reorder layout hidden tray apps system tray clock workspaces" },
    { id: "general-dock",     title: "Dock Settings",           subtitle: "Bar & Shell › Dock",              view: "general",    page: "dock",      glyph: "󰘔", kw: "dock show position bottom left right alignment icon size offset opacity auto-hide dodge windows workspace indicators tooltips pinned apps files" },
    { id: "general-desktop",  title: "Desktop & Overlays",      subtitle: "Bar & Shell",                     view: "general",    page: "desktop",   glyph: "󰕮", kw: "desktop widgets grid snap auto-color folder names native osd suppress fullscreen window snap overlays" },
    { id: "general-input",    title: "Input & Accessibility",   subtitle: "Bar & Shell",                     view: "general",    page: "input",     glyph: "󰌌", kw: "input mouse touchpad keyboard layout accessibility reduced motion high contrast cursor zoom magnifier" },
    { id: "general-lock",     title: "Lock Screen Settings",    subtitle: "Bar & Shell › Lock Screen",       view: "general",    page: "lock",      glyph: "󰌾", kw: "lock screen privacy mode power actions grace period hyprlock" },

    // Appearance
    { id: "appearance",           title: "Appearance",              subtitle: "Control Center",              view: "appearance", page: "",          glyph: "󰏘", kw: "appearance theme mode light dark auto schedule colors" },
    { id: "appearance-presets",   title: "Theme Presets",           subtitle: "Appearance",                  view: "appearance", page: "presets",   glyph: "󰏘", kw: "theme presets palette colors match wallpaper accent blend vercel catppuccin nord tokyo night gruvbox rose pine dracula kanagawa everforest one dark solarized monokai ayu oxocarbon" },
    { id: "appearance-style",     title: "Typography & Motion",     subtitle: "Appearance",                  view: "appearance", page: "style",     glyph: "󰛖", kw: "font scale size typography animations motion hyprland" },
    { id: "appearance-window",    title: "Window & Compositor",     subtitle: "Appearance › Hyprland",       view: "appearance", page: "window",    glyph: "󰖯", kw: "window compositor active inactive opacity blur inner outer gaps hyprland overrides" },
    { id: "appearance-wallpaper", title: "Wallpaper & Schedule",    subtitle: "Appearance",                  view: "appearance", page: "wallpaper", glyph: "󰸉", kw: "wallpaper picker random slideshow rotation interval pause battery auto day night schedule" },

    // Launcher & Search (dsearch)
    { id: "launcher",          title: "Launcher & Search",       subtitle: "Control Center",                 view: "launcher",   page: "",          glyph: "󰍉", kw: "launcher dsearch search index settings" },
    { id: "launcher-general",  title: "Launcher General",        subtitle: "Launcher",                       view: "launcher",   page: "launcher",  glyph: "󰍉", kw: "launcher collapsible search url web engine terminal command" },
    { id: "launcher-open",     title: "Opening Files",           subtitle: "Launcher",                       view: "launcher",   page: "open",      glyph: "󰏌", kw: "open files editor neovim terminal pdf viewer command" },
    { id: "launcher-filters",  title: "Result Filters",          subtitle: "Launcher",                       view: "launcher",   page: "filters",   glyph: "󰈲", kw: "result filters excluded allowed extensions hidden files" },
    { id: "launcher-folders",  title: "Folders & Exclusions",    subtitle: "Launcher › dsearch",             view: "launcher",   page: "folders",   glyph: "󰉋", kw: "folders index excluded directories ignored file types extensions dsearch" },
    { id: "launcher-search",   title: "Search & Watcher",        subtitle: "Launcher › dsearch",             view: "launcher",   page: "search",    glyph: "󰜏", kw: "semantic visual search embeddings hidden files result limit scan depth watcher debounce poll rescan" },
    { id: "launcher-pdfnotes", title: "PDFs & Notes Indexing",   subtitle: "Launcher › dsearch",             view: "launcher",   page: "pdfnotes",  glyph: "󰈙", kw: "pdf ocr scanned pages page limit handwritten notes scrivano" },
    { id: "launcher-media",    title: "Documents & Images",      subtitle: "Launcher › dsearch",             view: "launcher",   page: "media",     glyph: "󰋩", kw: "documents images ocr captions indexing vision" },
    { id: "launcher-models",   title: "Models & Resources",      subtitle: "Launcher › dsearch",             view: "launcher",   page: "models",    glyph: "󰍛", kw: "models inference threads cpu load battery pause idle timeout dsearch" },

    // System Panels
    { id: "wifi",      title: "Wi-Fi & Network",          subtitle: "Control Center", view: "wifi",      page: "", glyph: "󰖩", kw: "wifi wi-fi network internet ethernet wired hotspot extend repeater range extender vpn tailscale captive portal" },
    { id: "bluetooth", title: "Bluetooth Settings",       subtitle: "Control Center", view: "bluetooth", page: "", glyph: "󰂯", kw: "bluetooth devices pair connect headphones audio" },
    { id: "audio",     title: "Sound & Audio",            subtitle: "Control Center", view: "audio",     page: "", glyph: "󰕾", kw: "sound audio volume speaker output microphone input mixer streams over-amplification boost" },
    { id: "display",   title: "Display & Monitors",       subtitle: "Control Center", view: "display",   page: "", glyph: "󰍹", kw: "display monitor screen resolution refresh rate scale rotation vrr hdr night light brightness arrangement" },
    { id: "battery",   title: "Battery & Power Profile",  subtitle: "Control Center", view: "battery",   page: "", glyph: "󰁹", kw: "battery power profile balanced performance saver auto threshold charging history" },
    { id: "status",    title: "System Status & Health",   subtitle: "Control Center", view: "status",    page: "", glyph: "󰄬", kw: "system status health diagnostics cpu memory ram disk updates privacy camera mic" },
    { id: "power",     title: "Power & Session",          subtitle: "Control Center", view: "power",     page: "", glyph: "󰐥", kw: "power session shutdown reboot restart sleep suspend lock logout" }
];

function _legacySettingsCat(view, page) {
    const v = String(view || "").trim().toLowerCase();
    const p = String(page || "").trim().toLowerCase();
    if (v === "general") {
        if (p === "dock") return "dock";
        if (p === "desktop") return "desktop";
        if (p === "lock") return "power";
        if (p === "input") return "mouse";
        return "bar";
    }
    if (v === "battery") return "power";
    if (v === "status") return "backup";
    return SettingsLibrary.validCategoryId(v);
}

// Full Settings catalog: every category, preference item, sub-setting across all tabs/panels,
// plus legacy view/sub-page shortcuts with their keywords merged where titles match.
function _buildSettingsCatalog() {
    const out = [];
    const titleIndex = {};
    const add = (entry, allowTitleMerge) => {
        if (!entry || !entry.id) return;
        const title = String(entry.title || "").trim();
        const tk = title.toLowerCase();
        if (allowTitleMerge && tk.length > 0 && titleIndex[tk] !== undefined) {
            const existing = out[titleIndex[tk]];
            if (existing) existing.kw = String(existing.kw || "") + " " + String(entry.kw || "");
            return;
        }
        if (titleIndex[tk] !== undefined) return;
        titleIndex[tk] = out.length;
        out.push(entry);
    };

    const catGlyph = {};
    for (let i = 0; i < SettingsLibrary.CATEGORIES.length; i++) {
        const cat = SettingsLibrary.CATEGORIES[i];
        catGlyph[cat.id] = cat.glyph || "󰒓";
        const meta = SettingsLibrary.CAT_META[cat.id] || {};
        add({
            id: "cat-" + cat.id,
            title: meta.label || cat.label,
            subtitle: "Settings",
            cat: cat.id,
            subTab: "",
            view: cat.id,
            page: "",
            glyph: cat.glyph || "󰒓",
            kw: [cat.label, meta.label, meta.shortLabel, meta.desc].join(" ")
        }, false);
    }

    for (let i = 0; i < SettingsLibrary.ITEMS.length; i++) {
        const it = SettingsLibrary.ITEMS[i];
        const meta = SettingsLibrary.CAT_META[it.cat] || {};
        add({
            id: "item-" + it.cat + "-" + it.id,
            title: it.title,
            subtitle: (meta.label || it.cat) + (it.section ? " › " + it.section : ""),
            cat: it.cat,
            subTab: it.subTab || "",
            view: it.cat,
            page: it.section || "",
            item: it.id,
            glyph: catGlyph[it.cat] || "󰒓",
            kw: [it.desc, it.kw, it.path, it.section, meta.label, meta.shortLabel].join(" ")
        }, false);
    }

    const subIndex = SettingsLibrary.SUB_SETTINGS_INDEX || [];
    for (let i = 0; i < subIndex.length; i++) {
        const sub = subIndex[i];
        const meta = SettingsLibrary.CAT_META[sub.cat] || {};
        add({
            id: "sub-" + sub.cat + "-" + sub.id,
            title: sub.title,
            subtitle: sub.subtitle || (meta.label || sub.cat),
            cat: sub.cat,
            subTab: sub.subTab || "",
            view: sub.cat,
            page: sub.subTab || "",
            item: sub.item || "",
            glyph: sub.glyph || catGlyph[sub.cat] || "󰒓",
            kw: [sub.kw, sub.subtitle, meta.label, meta.shortLabel].join(" ")
        }, true);
    }

    for (let i = 0; i < LEGACY_SETTINGS_CATALOG.length; i++) {
        const legacy = LEGACY_SETTINGS_CATALOG[i];
        const cat = _legacySettingsCat(legacy.view, legacy.page);
        const subTab = SettingsLibrary.subTabForLegacyCat(legacy.page || legacy.view);
        add({
            id: "nav-" + legacy.id,
            title: legacy.title,
            subtitle: legacy.subtitle || "Settings",
            cat: cat,
            subTab: subTab,
            view: cat,
            page: legacy.page || "",
            glyph: legacy.glyph || catGlyph[cat] || "󰒓",
            kw: legacy.kw || ""
        }, true);
    }
    return out;
}

const SETTINGS_CATALOG = _buildSettingsCatalog();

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
