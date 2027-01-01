.pragma library

// Unified General Settings catalog for the standalone GNOME-inspired Settings app.
// Organized into clean categories and AdwPreferencesGroup-style sections with zero
// duplicate popup headers or duplicated controls across sections.

var CATEGORIES = [
    // ---- CONNECTIVITY ----
    { id: "wifi",       group: "CONNECTIVITY", label: "Network",          glyph: "wifi",           nativePanel: true },
    { id: "bluetooth",  group: "CONNECTIVITY", label: "Bluetooth",        glyph: "bluetooth",      nativePanel: true },
    // ---- HARDWARE ----
    { id: "audio",      group: "HARDWARE",     label: "Sound",            glyph: "speaker",        nativePanel: true },
    { id: "display",    group: "HARDWARE",     label: "Display",          glyph: "monitor",        nativePanel: true },
    { id: "printers",   group: "HARDWARE",     label: "Printers",         glyph: "printer",        customPane: "printers" },
    { id: "power",      group: "HARDWARE",     label: "Power & Lock",     glyph: "zap",           nativePanel: true },
    // ---- SHELL & DESKTOP ----
    { id: "appearance", group: "SHELL",        label: "Appearance",       glyph: "palette",        customPane: "appearance" },
    { id: "bar",        group: "SHELL",        label: "Bar",              glyph: "layout-dashboard",      nativePanel: true },
    { id: "dock",       group: "SHELL",        label: "Dock",             glyph: "panel-bottom", nativePanel: true },
    { id: "launcher",   group: "SHELL",        label: "Launcher",         glyph: "search",         nativePanel: true },
    // ---- WINDOWS & INPUT ----
    { id: "layout",     group: "WINDOWS & INPUT", label: "Windows",       glyph: "layout-dashboard" },
    { id: "mouse",      group: "WINDOWS & INPUT", label: "Pointer",       glyph: "mouse",          customPane: "mouse" },
    { id: "keyboard",   group: "WINDOWS & INPUT", label: "Keyboard",      glyph: "keyboard",       customPane: "keyboard" },
    { id: "dictation",  group: "WINDOWS & INPUT", label: "Dictation",     glyph: "mic",            customPane: "dictation" },
    { id: "shortcuts",  group: "WINDOWS & INPUT", label: "Shortcuts",     glyph: "keyboard",   customPane: "shortcuts" },
    { id: "accessibility", group: "WINDOWS & INPUT", label: "Accessibility", glyph: "accessibility", customPane: "accessibility" },
    // ---- SYSTEM ----
    { id: "privacy",    group: "SYSTEM",       label: "Privacy & Security", glyph: "shield",       customPane: "privacy" },
    { id: "apps",       group: "SYSTEM",       label: "Apps & Startup",   glyph: "layout-grid",           customPane: "apps" },
    { id: "storage",    group: "SYSTEM",       label: "Storage",          glyph: "hard-drive",     customPane: "storage" },
    { id: "calendar",   group: "SYSTEM",       label: "Calendar",         glyph: "calendar",       customPane: "calendar" },
    { id: "datetime",   group: "SYSTEM",       label: "Date & Time",      glyph: "clock",       customPane: "datetime" },
    { id: "backup",     group: "SYSTEM",       label: "System & Backup",  glyph: "folder-archive",     customPane: "backup" }
];

var CAT_META = {
    wifi:       { label: "Network",         shortLabel: "NETWORK",    desc: "Wi-Fi, wired Ethernet, DNS, VPN, Tailscale, and hotspot." },
    bluetooth:  { label: "Bluetooth",       shortLabel: "BLUETOOTH",  desc: "Pair, connect, and manage Bluetooth audio and peripherals." },
    audio:      { label: "Sound",           shortLabel: "SOUND",      desc: "Output devices, microphones, audio effects, and card profiles." },
    display:    { label: "Display",         shortLabel: "DISPLAY",    desc: "Monitor arrangement, resolution, refresh rate, scaling, VRR, ICC, HDR, and topologies." },
    printers:   { label: "Printers",        shortLabel: "PRINTERS",   desc: "CUPS printers, print queues, test pages, and network/USB discovery." },
    power:      { label: "Power & Lock",    shortLabel: "POWER",      desc: "Power profiles, battery health, charge limits, and lock screen privacy." },
    appearance: { label: "Appearance",      shortLabel: "APPEARANCE", desc: "Light/dark schedule, color palettes, wallpapers, icon shapes, borders, and typography." },
    bar:        { label: "Bar",             shortLabel: "BAR",        desc: "Top bar layout mode, height, surface transparency, and zone modules." },
    dock:       { label: "Dock",            shortLabel: "DOCK",       desc: "Dock position, style, visibility, icon size, previews, and pinned apps." },
    desktop:    { label: "Desktop",         shortLabel: "DESKTOP",    desc: "Desktop widgets, grid snap, on-screen display, and notification alerts." },
    launcher:   { label: "Launcher",        shortLabel: "LAUNCHER",   desc: "Launcher preferences, default apps, and dsearch file/semantic indexing." },
    layout:     { label: "Windows",         shortLabel: "WINDOWS",    desc: "Workspace layouts, borderless solo windows, snapping, and rules." },
    mouse:      { label: "Pointer",         shortLabel: "POINTER",    desc: "Mouse speed, touchpad behavior, cursor options, multi-finger gestures, and corner shortcuts." },
    keyboard:   { label: "Keyboard",        shortLabel: "KEYBOARD",   desc: "Keyboard layout (US / UK), key repeat, IME, and typing tools." },
    dictation:  { label: "Dictation",       shortLabel: "DICTATION",  desc: "Voice dictation (TinyASR), language packs, voice commands, and snippets." },
    shortcuts:  { label: "Shortcuts",       shortLabel: "SHORTCUTS",  desc: "Hyprland keybinds, live key-capture rebinding, XKB remaps, and custom shortcuts." },
    accessibility: { label: "Accessibility", shortLabel: "A11Y",      desc: "Screen magnifier, color-blindness filters, mono audio, shake-to-locate cursor, and Orca." },
    privacy:    { label: "Privacy & Security", shortLabel: "PRIVACY", desc: "Live mic/cam/screen access, Flatpak/portal permissions, firewall, LUKS, and accounts." },
    apps:       { label: "Apps & Startup",  shortLabel: "APPS",       desc: "Installed apps, login autostart entries, and systemd user background services." },
    storage:    { label: "Storage",         shortLabel: "STORAGE",    desc: "Disk usage, category cleanup, and S.M.A.R.T. drive health." },
    calendar:   { label: "Calendar",        shortLabel: "CALENDAR",   desc: "Google Calendar sync, CalDAV/iCal accounts, reminders, Meet links, and agenda." },
    datetime:   { label: "Date & Time",     shortLabel: "TIME",       desc: "NTP sync, timezone, clock format, first day of week, and regional units." },
    backup:     { label: "System & Backup", shortLabel: "SYSTEM",     desc: "Export or restore settings, rendering backend, warm surfaces, and watchdog." }
};

var ITEMS = [
    // =========================================================================
    // APPEARANCE & COLOR (Shell-level typography & accessibility; compositor options live in General)
    // =========================================================================
    {
        id: "font_scale", cat: "appearance", section: "Typography & Accessibility", domain: "config", path: "fontScale", prop: "fontScale",
        title: "UI Font Scale", desc: "Global typography scale across bar, popups, and apps",
        kind: "float", min: 0.85, max: 1.35, step: 0.05, unit: "x",
        kw: "font scale size typography text"
    },
    {
        id: "reduced_motion", cat: "appearance", section: "Typography & Accessibility", domain: "config", path: "reducedMotion", prop: "reducedMotion",
        title: "Reduced Motion", desc: "Disable shell UI transitions and animations",
        kind: "bool", kw: "accessibility reduced motion animations"
    },
    {
        id: "high_contrast", cat: "appearance", section: "Typography & Accessibility", domain: "config", path: "highContrast", prop: "highContrast",
        title: "High Contrast Borders", desc: "Use 2px high-contrast outlines on popups and menus",
        kind: "bool", kw: "accessibility high contrast borders"
    },

    // =========================================================================
    // DISPLAY & COLOR (supplements DisplayPanel without duplicating per-monitor VRR)
    // =========================================================================
    {
        id: "night_light", cat: "display", section: "Color Temperature", domain: "nightLight", path: "nightLightEnabled", prop: "enabled",
        title: "Night Light", desc: "Warm display color temperature for eye comfort",
        kind: "bool", kw: "night light warm blue filter color display"
    },
    {
        id: "night_light_temp", cat: "display", section: "Color Temperature", domain: "nightLightTemp", path: "nightLightTemp", prop: "nightLightTemp",
        title: "Color Temperature", desc: "Target warmth when Night Light is enabled",
        kind: "choice", choices: [{ v: "2700K", l: "2700K" }, { v: "3400K", l: "3400K" }, { v: "4000K", l: "4000K" }, { v: "4500K", l: "4500K" }],
        kw: "night light temperature kelvin warm color"
    },

    // =========================================================================
    // WINDOWING · LAYOUT & SNAP (Rendered cleanly by WindowSnapVisualCard & SettingsWorkspaceLayouts)
    // =========================================================================
    {
        id: "default_layout", cat: "layout", section: "Workspace Layout", domain: "hypr", path: "general.layout", prop: "layout",
        title: "Default Layout", desc: "Default layout used by workspaces set to Same as Default",
        kind: "choice", choices: [{ v: "dwindle", l: "Dwindle" }, { v: "master", l: "Master" }, { v: "scrolling", l: "Scrolling" }, { v: "lua:floating", l: "Floating" }],
        kw: "default layout dwindle master scrolling floating workspace general"
    },
    {
        id: "resize_on_border", cat: "layout", section: "Workspace Layout", domain: "hypr", path: "general.resize_on_border", prop: "resizeOnBorder",
        title: "Resize on Border", desc: "Drag window borders and split dividers with the pointer to resize",
        kind: "bool", kw: "resize border edge divider drag split window"
    },
    {
        id: "dwindle_preserve_split", cat: "layout", section: "Dwindle Layout", domain: "hypr", path: "dwindle.preserve_split", prop: "dwindlePreserveSplit",
        title: "Dwindle Preserve Split", desc: "Keep split orientation fixed when windows open or close",
        kind: "bool", kw: "dwindle preserve split orientation tiling"
    },
    {
        id: "dwindle_force_split", cat: "layout", section: "Dwindle Layout", domain: "hypr", path: "dwindle.force_split", prop: "dwindleForceSplit",
        title: "Dwindle New Split Side", desc: "Force where newly opened windows are placed in the split",
        kind: "choice", choices: [{ v: 0, l: "Cursor" }, { v: 1, l: "Left / Top" }, { v: 2, l: "Right / Bot" }],
        kw: "dwindle force split side direction cursor left right"
    },
    {
        id: "dwindle_smart_split", cat: "layout", section: "Dwindle Layout", domain: "hypr", path: "dwindle.smart_split", prop: "dwindleSmartSplit",
        title: "Dwindle Smart Split", desc: "Choose split direction from cursor position inside the active pane",
        kind: "bool", kw: "dwindle smart split cursor direction"
    },
    {
        id: "dwindle_smart_resizing", cat: "layout", section: "Dwindle Layout", domain: "hypr", path: "dwindle.smart_resizing", prop: "dwindleSmartResizing",
        title: "Dwindle Smart Resizing", desc: "Determine resize direction from pointer quadrant on the window",
        kind: "bool", kw: "dwindle smart resizing quadrant mouse"
    },
    {
        id: "dwindle_default_split_ratio", cat: "layout", section: "Dwindle Layout", domain: "hypr", path: "dwindle.default_split_ratio", prop: "dwindleDefaultSplitRatio",
        title: "Dwindle Default Split Ratio", desc: "Initial size ratio when splitting a window",
        kind: "float", min: 0.5, max: 1.5, step: 0.05, unit: "",
        kw: "dwindle split ratio size default"
    },
    {
        id: "master_orientation", cat: "layout", section: "Master Layout", domain: "hypr", path: "master.orientation", prop: "masterOrientation",
        title: "Master Placement", desc: "Side of the screen reserved for the master area",
        kind: "choice", choices: [{ v: "left", l: "Left" }, { v: "right", l: "Right" }, { v: "top", l: "Top" }, { v: "bottom", l: "Bottom" }, { v: "center", l: "Center" }],
        kw: "master orientation placement left right top bottom center"
    },
    {
        id: "master_mfact", cat: "layout", section: "Master Layout", domain: "hypr", path: "master.mfact", prop: "masterMfact",
        title: "Master Size Ratio", desc: "Fraction of screen area allocated to the master window",
        kind: "float", min: 0.25, max: 0.85, step: 0.05, unit: "",
        kw: "master mfact ratio size percentage"
    },
    {
        id: "master_new_status", cat: "layout", section: "Master Layout", domain: "hypr", path: "master.new_status", prop: "masterNewStatus",
        title: "Master New Window Role", desc: "Whether new windows join the stack, replace master, or inherit focus",
        kind: "choice", choices: [{ v: "slave", l: "Stack" }, { v: "master", l: "Master" }, { v: "inherit", l: "Inherit" }],
        kw: "master new status slave stack inherit"
    },
    {
        id: "master_new_on_top", cat: "layout", section: "Master Layout", domain: "hypr", path: "master.new_on_top", prop: "masterNewOnTop",
        title: "Master New Window on Top", desc: "Insert newly opened stack windows at the top instead of bottom",
        kind: "bool", kw: "master new on top stack order"
    },
    {
        id: "master_focus_on_close", cat: "layout", section: "Master Layout", domain: "hypr", path: "master.focus_master_on_close", prop: "masterFocusMasterOnClose",
        title: "Focus Master on Close", desc: "Return focus to the master window whenever a window closes",
        kind: "bool", kw: "master focus on close"
    },
    {
        id: "scrolling_column_width", cat: "layout", section: "Scrolling Layout", domain: "hypr", path: "scrolling.column_width", prop: "scrollingColumnWidth",
        title: "Scrolling Column Width", desc: "Default width fraction assigned to each newly opened column",
        kind: "float", min: 0.25, max: 1.0, step: 0.05, unit: "",
        kw: "scrolling column width fraction strip"
    },
    {
        id: "scrolling_direction", cat: "layout", section: "Scrolling Layout", domain: "hypr", path: "scrolling.direction", prop: "scrollingDirection",
        title: "Scrolling Direction", desc: "Direction in which new columns append and the strip scrolls",
        kind: "choice", choices: [{ v: "right", l: "Right" }, { v: "left", l: "Left" }, { v: "down", l: "Down" }, { v: "up", l: "Up" }],
        kw: "scrolling direction right left down up"
    },
    {
        id: "scrolling_fullscreen_single", cat: "layout", section: "Scrolling Layout", domain: "hypr", path: "scrolling.fullscreen_on_one_column", prop: "scrollingFullscreenOnOneColumn",
        title: "Expand Single Column", desc: "Stretch a lone column to span the full monitor width",
        kind: "bool", kw: "scrolling fullscreen single one column expand"
    },
    {
        id: "scrolling_focus_fit", cat: "layout", section: "Scrolling Layout", domain: "hypr", path: "scrolling.focus_fit_method", prop: "scrollingFocusFitMethod",
        title: "Scrolling Focus Fit", desc: "How the strip scrolls to bring a focused column into view",
        kind: "choice", choices: [{ v: 0, l: "Center" }, { v: 1, l: "Fit Edge" }],
        kw: "scrolling focus fit method center edge"
    },
    {
        id: "scrolling_follow_focus", cat: "layout", section: "Scrolling Layout", domain: "hypr", path: "scrolling.follow_focus", prop: "scrollingFollowFocus",
        title: "Scrolling Follow Focus", desc: "When focusing a column automatically scrolls the tape",
        kind: "choice", choices: [{ v: 0, l: "Off" }, { v: 1, l: "Click + Focus" }, { v: 2, l: "Always" }],
        kw: "scrolling follow focus tape scroll"
    },
    {
        id: "scrolling_wrap_focus", cat: "layout", section: "Scrolling Layout", domain: "hypr", path: "scrolling.wrap_focus", prop: "scrollingWrapFocus",
        title: "Scrolling Wrap Focus", desc: "Cycle from the last column back to the first when navigating",
        kind: "bool", kw: "scrolling wrap focus loop cycle"
    },
    {
        id: "workspace_count", cat: "layout", section: "Workspace Layout", domain: "config", path: "workspaceCount", prop: "workspaceCount",
        title: "Workspace Count", desc: "How many workspaces are available in the bar and settings (max 10)",
        kind: "int", min: 1, max: 10, step: 1,
        kw: "workspaces workspace count number how many possible total persistent bar roman numerals switcher"
    },
    {
        id: "solo_window_no_borders", cat: "layout", section: "Workspace Layout", domain: "config", path: "soloWindowNoBorders", prop: "soloWindowNoBorders",
        title: "Borderless Solo Windows", desc: "Remove borders, rounding, and outer gaps when one window fills the workspace",
        kind: "bool", kw: "borderless solo single window no borders gaps rounding workspace layout"
    },
    {
        id: "float_snap_enabled", cat: "layout", section: "Floating Window Snapping", domain: "config", path: "floatSnapEnabled", prop: "floatSnapEnabled",
        title: "Edge Snapping & Tiling", desc: "Snap floating windows to halves, thirds, or top-edge layouts",
        kind: "bool", kw: "floating snap tiling edge aero split"
    },
    {
        id: "float_snap_topbar", cat: "layout", section: "Floating Window Snapping", domain: "config", path: "floatSnapTopBar", prop: "floatSnapTopBar",
        title: "Top-Edge Snap Bar", desc: "Show snap layout picker when dragging a window to the top edge",
        kind: "bool", kw: "floating snap top bar layouts"
    },
    {
        id: "float_snap_assist", cat: "layout", section: "Floating Window Snapping", domain: "config", path: "floatSnapAssist", prop: "floatSnapAssist",
        title: "Snap Assist Picker", desc: "Offer open windows to fill remaining snapped space",
        kind: "bool", kw: "floating snap assist picker"
    },
    {
        id: "float_snap_unsnap", cat: "layout", section: "Floating Window Snapping", domain: "config", path: "floatSnapUnsnapOnDrag", prop: "floatSnapUnsnapOnDrag",
        title: "Unsnap on Drag", desc: "Restore floating size when dragging a snapped window away",
        kind: "bool", kw: "floating unsnap drag restore"
    },
    {
        id: "float_snap_side", cat: "layout", section: "Floating Window Snapping", domain: "config", path: "floatSnapSideMode", prop: "floatSnapSideMode",
        title: "Side Snap Geometry", desc: "Default layout when snapping to left/right screen edges",
        kind: "choice", choices: [{ v: "halves", l: "Halves" }, { v: "thirds", l: "Thirds" }, { v: "columns", l: "Columns" }],
        kw: "floating snap side halves thirds columns"
    },
    {
        id: "float_snap_top_action", cat: "layout", section: "Floating Window Snapping", domain: "config", path: "floatSnapTopAction", prop: "floatSnapTopAction",
        title: "Top Edge Action", desc: "Behavior when dragging a window to the top edge",
        kind: "choice", choices: [{ v: "layouts", l: "Layouts" }, { v: "maximize", l: "Maximize" }, { v: "top_half", l: "Top Half" }],
        kw: "floating snap top action layouts maximize"
    },
    {
        id: "float_snap_directional", cat: "layout", section: "Floating Window Snapping", domain: "config", path: "floatSnapDirectional", prop: "floatSnapDirectional",
        title: "Corner & Horizontal Edge Zones", desc: "Enable corner quarter-snapping when dragging into screen corners",
        kind: "bool", advanced: true, kw: "floating snap directional split corner"
    },
    {
        id: "float_snap_edge", cat: "layout", section: "Floating Window Snapping", domain: "config", path: "floatSnapEdgeThreshold", prop: "floatSnapEdgeThreshold",
        title: "Snap Edge Threshold", desc: "Pointer distance from edge to trigger snap preview",
        kind: "int", min: 8, max: 64, step: 4, unit: "px", advanced: true,
        kw: "floating snap edge threshold distance"
    },
    {
        id: "float_snap_gap", cat: "layout", section: "Floating Window Snapping", domain: "config", path: "floatSnapGap", prop: "floatSnapGap",
        title: "Snapped Window Gap", desc: "Spacing between snapped floating windows",
        kind: "int", min: 0, max: 28, step: 2, unit: "px", advanced: true,
        kw: "floating snap gap spacing"
    },
    {
        id: "float_snap_autocommit", cat: "layout", section: "Floating Window Snapping", domain: "config", path: "floatSnapAutoCommitMs", prop: "floatSnapAutoCommitMs",
        title: "Snap Hover Auto-Commit", desc: "Delay before a hovered snap zone commits (0 = off)",
        kind: "int", min: 0, max: 4000, step: 250, unit: "ms", advanced: true,
        kw: "floating snap auto commit delay ms"
    },

    // =========================================================================
    // INPUT · KEYBOARD
    // =========================================================================
    {
        id: "kb_layout", cat: "keyboard", section: "Input Sources", domain: "hypr", path: "input.kb_layout", prop: "kbLayout",
        title: "Keyboard Layout", desc: "Comma-separated XKB layouts (e.g. us, gb, de)",
        kind: "string", presets: ["us", "gb", "de", "fr", "es", "us,de"],
        kw: "keyboard layout xkb language us gb de fr"
    },
    {
        id: "kb_options", cat: "keyboard", subTab: "typing", section: "Key Remapping (XKB)", domain: "hypr", path: "input.kb_options", prop: "kbOptions",
        title: "Key Remapping (XKB)", desc: "Remap Caps Lock or layout switch shortcuts",
        kind: "string", presets: ["", "caps:escape", "caps:ctrl_modifier", "caps:swapescape", "grp:alt_shift_toggle", "grp:win_space_toggle"],
        kw: "keyboard options xkb remap caps escape ctrl alt shift toggle"
    },
    {
        id: "repeat_rate", cat: "keyboard", section: "Key Repeat", domain: "hypr", path: "input.repeat_rate", prop: "repeatRate",
        title: "Repeat Speed", desc: "Characters per second when holding a key",
        kind: "int", min: 10, max: 80, step: 5, unit: "/s",
        kw: "keyboard repeat rate speed"
    },
    {
        id: "repeat_delay", cat: "keyboard", section: "Key Repeat", domain: "hypr", path: "input.repeat_delay", prop: "repeatDelay",
        title: "Repeat Delay", desc: "Milliseconds before a held key begins repeating",
        kind: "int", min: 150, max: 1000, step: 50, unit: "ms",
        kw: "keyboard repeat delay ms"
    },
    {
        id: "numlock", cat: "keyboard", section: "Startup", domain: "hypr", path: "input.numlock_by_default", prop: "numlockByDefault",
        title: "NumLock on Startup", desc: "Enable NumLock automatically at session start",
        kind: "bool", kw: "numlock keyboard startup"
    },

    // =========================================================================
    // INPUT · MOUSE & TOUCHPAD (searchable items; visual UI rendered by SettingsMouseTouchpadPane)
    // =========================================================================
    {
        id: "left_handed", cat: "mouse", section: "General", domain: "hypr", path: "input.left_handed", prop: "leftHanded",
        title: "Left-Handed Primary Button", desc: "Swap primary and secondary physical mouse buttons",
        kind: "bool", kw: "mouse primary button left right handed"
    },
    {
        id: "sensitivity", cat: "mouse", section: "Mouse", domain: "hypr", path: "input.sensitivity", prop: "sensitivity",
        title: "Pointer Speed", desc: "Cursor speed adjustment (-1.0 to +1.0)",
        kind: "float", min: -1.0, max: 1.0, step: 0.1, unit: "",
        kw: "mouse sensitivity pointer speed dpi"
    },
    {
        id: "accel_profile", cat: "mouse", section: "Mouse", domain: "hypr", path: "input.accel_profile", prop: "accelProfile",
        title: "Pointer Acceleration", desc: "Flat disables pointer acceleration",
        kind: "choice", choices: [{ v: "", l: "Adaptive" }, { v: "flat", l: "Flat" }],
        kw: "mouse acceleration flat adaptive profile"
    },
    {
        id: "mouse_natural_scroll", cat: "mouse", section: "Mouse", domain: "hypr", path: "input.natural_scroll", prop: "mouseNaturalScroll",
        title: "Mouse Natural Scrolling", desc: "Mouse wheel moves content instead of view",
        kind: "bool", kw: "mouse wheel natural scroll direction invert"
    },
    {
        id: "focus_tiled", cat: "mouse", section: "General", domain: "config", path: "focusTiled", prop: "focusTiled",
        title: "Focus in Tiled Layouts", desc: "Dwindle, Master and Scrolling workspaces",
        kind: "choice", choices: [{ v: "hover", l: "Hover" }, { v: "loose", l: "Loose" }, { v: "click", l: "Click" }],
        kw: "focus follow mouse window policy hover loose click pointer tiled layout dwindle master scrolling"
    },
    {
        id: "focus_floating_tiled", cat: "mouse", section: "General", domain: "config", path: "focusFloatingTiled", prop: "focusFloatingTiled",
        title: "Focus on Snapped Windows", desc: "Floating layout: windows tiled/snapped into a layout",
        kind: "choice", choices: [{ v: "hover", l: "Hover" }, { v: "loose", l: "Loose" }, { v: "click", l: "Click" }],
        kw: "focus follow mouse window policy hover loose click pointer floating layout snapped tiled windows"
    },
    {
        id: "focus_floating_free", cat: "mouse", section: "General", domain: "config", path: "focusFloatingFree", prop: "focusFloatingFree",
        title: "Focus on Free Windows", desc: "Floating layout: free (not tiled) floating windows",
        kind: "choice", choices: [{ v: "hover", l: "Hover" }, { v: "loose", l: "Loose" }, { v: "click", l: "Click" }],
        kw: "focus follow mouse window policy hover loose click pointer floating layout free windows"
    },
    {
        id: "natural_scroll", cat: "mouse", section: "Touchpad", domain: "hypr", path: "input.touchpad.natural_scroll", prop: "naturalScroll",
        title: "Touchpad Natural Scrolling", desc: "Content tracks finger movement",
        kind: "bool", kw: "touchpad natural scroll invert direction"
    },
    {
        id: "tap_to_click", cat: "mouse", section: "Touchpad", domain: "hypr", path: "input.touchpad.tap_to_click", prop: "tapToClick",
        title: "Tap to Click", desc: "Single tap registers a left click",
        kind: "bool", kw: "touchpad tap click"
    },
    {
        id: "dwt", cat: "mouse", section: "Touchpad", domain: "hypr", path: "input.touchpad.disable_while_typing", prop: "disableWhileTyping",
        title: "Disable While Typing", desc: "Ignore accidental palm touches while typing",
        kind: "bool", kw: "touchpad disable typing palm"
    },
    {
        id: "drag_lock", cat: "mouse", section: "Touchpad", domain: "hypr", path: "input.touchpad.drag_lock", prop: "dragLock",
        title: "Drag Lock", desc: "Keep dragging briefly after lifting finger",
        kind: "bool", advanced: true, kw: "touchpad drag lock"
    },
    {
        id: "tp_scroll", cat: "mouse", section: "Touchpad", domain: "hypr", path: "input.touchpad.scroll_factor", prop: "touchpadScrollFactor",
        title: "Touchpad Scroll Speed", desc: "Multiplier for touchpad two-finger scroll",
        kind: "float", min: 0.4, max: 2.4, step: 0.2, unit: "x", advanced: true,
        kw: "touchpad scroll speed factor"
    },
    {
        id: "cursor_zoom", cat: "mouse", section: "Cursor", domain: "hypr", path: "cursor.zoom_factor", prop: "cursorZoomFactor",
        title: "Cursor Screen Zoom", desc: "Live magnifier zoom centered on pointer (1.0 = off)",
        kind: "float", min: 1.0, max: 4.0, step: 0.25, unit: "x", advanced: true,
        kw: "cursor zoom magnifier accessibility"
    },
    {
        id: "cursor_hide", cat: "mouse", section: "Cursor", domain: "hypr", path: "cursor.inactive_timeout", prop: "cursorInactiveTimeout",
        title: "Auto-Hide Cursor", desc: "Seconds of inactivity before hiding cursor (0 = never)",
        kind: "int", min: 0, max: 30, step: 1, unit: "s", advanced: true,
        kw: "cursor hide inactive timeout"
    },

    // =========================================================================
    // SHELL · POWER & LOCK (supplements BatteryPanel)
    // =========================================================================
    {
        id: "lock_privacy", cat: "power", section: "Lock Screen", domain: "config", path: "lockScreenPrivacy", prop: "lockScreenPrivacy",
        title: "Lock Screen Privacy Mode", desc: "Hide media controls and status details while locked",
        kind: "bool", kw: "lock screen privacy hide"
    },
    {
        id: "lock_grace", cat: "power", section: "Lock Screen", domain: "config", path: "lockScreenGraceSeconds", prop: "lockScreenGraceSeconds",
        title: "Lock Screen Grace Period", desc: "Seconds after locking before password is required",
        kind: "int", min: 0, max: 30, step: 5, unit: "s",
        kw: "lock screen grace period seconds"
    },
    {
        id: "lock_power", cat: "power", section: "Lock Screen", domain: "config", path: "lockScreenAllowPowerActions", prop: "lockScreenAllowPowerActions",
        title: "Power Actions on Lock Screen", desc: "Allow reboot/shutdown/suspend buttons while locked",
        kind: "bool", kw: "lock screen power shutdown reboot"
    }
];

// Comprehensive searchable index of ALL sub-settings across custom panels & sub-tabs
// (consumed by Launcher so every setting and sub-setting can be found & jumped to directly).
var SUB_SETTINGS_INDEX = [
    // Bar / Dock
    { id: "bar_height",        cat: "bar",     subTab: "",        item: "bar_height",        title: "Bar Height",                                   subtitle: "Bar",                       glyph: "layout-dashboard",      kw: "status bar height compact regular spacious top bar px" },
    { id: "bar_surface",       cat: "bar",     subTab: "",        item: "bar_surface",       title: "Bar Surface & Transparency",                   subtitle: "Bar",                       glyph: "contrast",       kw: "bar transparent opacity solid adaptive clear dynamic status bar" },
    { id: "bar_elements",      cat: "bar",     subTab: "",        item: "",                  title: "Bar Elements & Module Order",                  subtitle: "Bar",                       glyph: "layout-dashboard",     kw: "bar modules elements reorder zones hide clock tray workspaces battery wifi bluetooth" },
    { id: "dock_position",     cat: "dock",    subTab: "",        item: "dock_position",     title: "Dock Position & Style",                        subtitle: "Dock",                      glyph: "panel-bottom", kw: "dock edge left right bottom panel floating style" },
    { id: "dock_visibility",   cat: "dock",    subTab: "",        item: "dock_visibility",   title: "Dock Visibility (Always / Dodge / Auto-Hide)", subtitle: "Dock",                      glyph: "panel-bottom", kw: "dock pin always visible smart dodge windows auto hide autohide" },
    { id: "dock_icon_size",    cat: "dock",    subTab: "",        item: "dock_icon_size",    title: "Dock Icon Size",                               subtitle: "Dock",                      glyph: "panel-bottom", kw: "dock icon size px scale" },
    { id: "dock_previews",     cat: "dock",    subTab: "",        item: "dock_previews",     title: "Dock Window Previews",                         subtitle: "Dock",                      glyph: "app-window",         kw: "dock hover window previews thumbnails screencopy" },
    { id: "dock_active_box",   cat: "dock",    subTab: "",        item: "dock_active_box",   title: "Opened Item Square Indicator",                 subtitle: "Dock",                      glyph: "square",    kw: "dock opened active item square box highlight indicator" },
    { id: "dock_transparent",  cat: "dock",    subTab: "",        item: "dock_transparent",  title: "Transparent Dock",                             subtitle: "Dock",                      glyph: "contrast",       kw: "dock transparent background clear" },
    { id: "dock_tooltips",     cat: "dock",    subTab: "",        item: "dock_tooltips",     title: "Dock Hover Tooltips",                          subtitle: "Dock",                      glyph: "info",           kw: "dock tooltips labels app names hover" },
    { id: "dock_alignment",    cat: "dock",    subTab: "",        item: "dock_alignment",    title: "Dock Item Alignment",                          subtitle: "Dock",                      glyph: "panel-bottom", kw: "dock align left center right top bottom" },
    { id: "dock_pinned_apps",  cat: "dock",    subTab: "",        item: "",                  title: "Pinned Dock Apps & Files",                     subtitle: "Dock",                      glyph: "pin",       kw: "dock pinned apps files reorder unpin" },

    // Network
    { id: "wifi_hotspot",      cat: "wifi",    subTab: "",        item: "",                  title: "Wi-Fi Hotspot & Repeater",                     subtitle: "Network",                   glyph: "wifi",           kw: "hotspot access point repeater range extender share internet virtual ap" },
    { id: "wifi_vpn",          cat: "wifi",    subTab: "",        item: "",                  title: "VPN, WireGuard & Tailscale",                   subtitle: "Network",                   glyph: "key-round",        kw: "vpn wireguard tailscale tunnel privacy network" },
    { id: "wifi_dns",          cat: "wifi",    subTab: "",        item: "",                  title: "DNS Providers & Network Privacy",              subtitle: "Network",                   glyph: "server",            kw: "dns cloudflare quad9 google custom resolver privacy mac" },
    { id: "wifi_hidden",       cat: "wifi",    subTab: "",        item: "",                  title: "Hidden Wi-Fi Network & Wired Ethernet",        subtitle: "Network",                   glyph: "wifi",           kw: "hidden ssid enterprise eap wired ethernet lan" },

    // Bluetooth
    { id: "bt_devices",        cat: "bluetooth", subTab: "",      item: "",                  title: "Bluetooth Devices & Pairing",                  subtitle: "Bluetooth",                 glyph: "bluetooth",      kw: "bluetooth pair scan headphones speaker controller audio" },

    // Sound
    { id: "audio_output",      cat: "audio",   subTab: "",        item: "",                  title: "Audio Output & Over-Amplification",            subtitle: "Sound",                     glyph: "speaker",        kw: "speaker headphones output volume boost over amplification 150%" },
    { id: "audio_input",       cat: "audio",   subTab: "",        item: "",                  title: "Microphone & Recording Streams",               subtitle: "Sound",                     glyph: "mic",            kw: "microphone input gain mute capture streams" },
    { id: "audio_mixer",       cat: "audio",   subTab: "",        item: "",                  title: "Audio Profiles & Effects",                     subtitle: "Sound",                     glyph: "sliders-horizontal",           kw: "equalizer eq voice isolation audio effects pipewire alsa card profiles" },

    // Display
    { id: "display_arrange",   cat: "display", subTab: "",        item: "",                  title: "Monitor Arrangement & Multi-Display",          subtitle: "Display",                   glyph: "monitor",        kw: "monitors extend mirror arrangement position primary screen" },
    { id: "display_mode",      cat: "display", subTab: "",        item: "",                  title: "Resolution, Refresh Rate & Scale",             subtitle: "Display",                   glyph: "monitor",        kw: "resolution hz refresh rate scale fractional dpi rotation transform" },
    { id: "display_vrr",       cat: "display", subTab: "",        item: "",                  title: "VRR (Adaptive Sync) & HDR",                    subtitle: "Display",                   glyph: "monitor",        kw: "vrr variable refresh rate freesync gsync hdr 10-bit brightness ddc" },

    // Power & Lock
    { id: "power_profile",     cat: "power",   subTab: "",        item: "",                  title: "Power Profile & Auto-Switching",               subtitle: "Power & Lock",              glyph: "zap",           kw: "power profile performance balanced power saver ac battery auto" },
    { id: "battery_threshold", cat: "power",   subTab: "",        item: "",                  title: "Battery Charge Threshold & History",           subtitle: "Power & Lock",              glyph: "battery-full",   kw: "battery charge limit threshold 80% health graph history peripheral" },

    // Appearance
    { id: "theme_mode",        cat: "appearance", subTab: "",     item: "",                  title: "Light / Dark Mode & Auto Schedule",            subtitle: "Appearance",                glyph: "moon",      kw: "dark mode light mode auto day night schedule hours" },
    { id: "color_palette",     cat: "appearance", subTab: "",     item: "",                  title: "Color Palette Presets & Accent Strength",      subtitle: "Appearance",                glyph: "palette",        kw: "theme preset palette vercel catppuccin nord tokyo night gruvbox dracula rose pine kanagawa accent wallpaper match" },
    { id: "wallpaper_sched",   cat: "appearance", subTab: "",     item: "",                  title: "Wallpaper Slideshow & Rotation",               subtitle: "Appearance",                glyph: "wallpaper",      kw: "wallpaper slideshow random rotation interval directory" },
    { id: "window_borders",    cat: "appearance", subTab: "",     item: "",                  title: "Window Border Color & Width",                  subtitle: "Appearance",                glyph: "square",    kw: "window border color width active inactive theme match" },
    { id: "cursor_theme",      cat: "appearance", subTab: "",     item: "cursor_theme",      title: "Cursor Theme Switcher & Wallpaper Colors",     subtitle: "Appearance · Pointer",      glyph: "paintbrush", kw: "cursor theme switcher installed cursors follow theme wallpaper colors paint tint recolor pointer size" },

    // Launcher
    { id: "launcher_prefs",    cat: "launcher", subTab: "",       item: "",                  title: "Launcher Collapsible Mode & Default Apps",     subtitle: "Launcher",                  glyph: "search",         kw: "launcher collapsible web search url terminal editor neovim pdf viewer" },
    { id: "launcher_bangs",    cat: "launcher", subTab: "",       item: "",                  title: "Bangs Editor (!yt, !docs, Custom Bangs)",      subtitle: "Launcher › Bangs",          glyph: "zap",           kw: "bang bangs editor shortcuts search custom commands delete edit" },
    { id: "dsearch_index",     cat: "launcher", subTab: "",       item: "",                  title: "dsearch Folders, OCR & Semantic Indexing",     subtitle: "Launcher",                  glyph: "scan-text", kw: "dsearch indexed folders excluded extensions pdf ocr notes scrivano semantic visual embeddings models" },

    // Windows -> Layout / Rules
    { id: "default_layout",    cat: "layout",  subTab: "layout",  item: "default_layout",    title: "Default Layout (Dwindle / Master / Scrolling / Floating)", subtitle: "Windows › Layout", glyph: "layout-dashboard",    kw: "default layout dwindle master scrolling floating same as default" },
    { id: "dwindle_settings",  cat: "layout",  subTab: "layout",  item: "dwindle_preserve_split", title: "Dwindle Layout Settings",                 subtitle: "Windows › Layout",          glyph: "layout-dashboard",     kw: "dwindle preserve split force smart resizing ratio" },
    { id: "master_settings",   cat: "layout",  subTab: "layout",  item: "master_orientation", title: "Master Layout Settings",                       subtitle: "Windows › Layout",          glyph: "layout-dashboard",      kw: "master mfact orientation placement stack slave new status" },
    { id: "scrolling_settings",cat: "layout",  subTab: "layout",  item: "scrolling_column_width", title: "Scrolling Layout Settings",                subtitle: "Windows › Layout",          glyph: "gallery-horizontal",  kw: "scrolling column width direction follow focus wrap strip" },
    { id: "workspace_layouts", cat: "layout",  subTab: "layout",  item: "",                  title: "Per-Workspace Layouts (Dwindle / Floating)",   subtitle: "Windows › Layout",          glyph: "layout-dashboard",     kw: "workspace layout dwindle master scrolling floating per workspace" },
    { id: "window_rules",      cat: "layout",  subTab: "rules",   item: "",                  title: "Window Rules (Per-App Opacity / Float)",       subtitle: "Windows › Rules",           glyph: "app-window",         kw: "window rules per app float size workspace opacity fullscreen hyprland" },

    // Pointer -> Mouse / Touchpad / Gestures
    { id: "touchpad_gestures", cat: "mouse",   subTab: "gestures", item: "",                 title: "Touchpad Multi-Finger Gestures",               subtitle: "Pointer › Gestures",        glyph: "hand",      kw: "gestures swipe 3 finger 4 finger overview workspace record custom gesture" },

    // Keyboard / Dictation / Shortcuts
    { id: "voice_dictation",   cat: "dictation", subTab: "",       item: "",                 title: "Voice Dictation & WhisperFlow (TinyASR)",      subtitle: "Dictation",                 glyph: "mic",            kw: "dictation speech to text stt voice typing whisperflow wispr tinyasr telegram microphone" },
    { id: "dictation_models",  cat: "dictation", subTab: "",       item: "",                 title: "Dictation Languages & TinyASR Model Packs",    subtitle: "Dictation",                 glyph: "globe",       kw: "dictation language packs tinyasr models download auto detect tinylid" },
    { id: "dictation_cleanup", cat: "dictation", subTab: "",       item: "",                 title: "Filler Removal, Voice Commands & Snippets",    subtitle: "Dictation",                 glyph: "sparkles",   kw: "dictation filler words um uh stutters self corrections scratch that punctuation snippets vocabulary hotwords" },
    { id: "custom_shortcuts",  cat: "shortcuts", subTab: "",       item: "",                 title: "Keyboard Shortcuts & Custom Keybinds",         subtitle: "Shortcuts",                 glyph: "keyboard",   kw: "shortcuts keybinds hotkeys super key custom bindings conflicts" },

    // System & Backup
    { id: "settings_backup",   cat: "backup",  subTab: "",        item: "",                  title: "Export & Restore Settings Backup",             subtitle: "System & Backup",           glyph: "folder-archive",     kw: "backup export restore archive config settings json" },
    { id: "install_widget",    cat: "backup",  subTab: "",        item: "",                  title: "Install External Desktop Widget",              subtitle: "System & Backup",           glyph: "package-plus",       kw: "install widget package external desktop folder manifest" },
    { id: "system_health",     cat: "backup",  subTab: "",        item: "",                  title: "System Diagnostics & Shell Health",            subtitle: "System & Backup",           glyph: "check",          kw: "health diagnostics dependencies missing tools status" },
    { id: "render_watchdog",   cat: "backup",  subTab: "",        item: "",                  title: "GPU Rendering, Warm Surfaces & Watchdog",      subtitle: "System & Backup",           glyph: "zap",           kw: "gpu vulkan software rendering warm surfaces latency watchdog qt abi" },

    // Adaptive App Icon Shapes & New Feature Index
    { id: "app_icon_shape",    cat: "appearance", subTab: "",     item: "",                  title: "App Icon Shape (Squircle / Circle / Square)",  subtitle: "Appearance",                glyph: "palette",        kw: "icon shape squircle circle square rounded adaptive android uniform backdrop" },
    { id: "audio_effects",     cat: "audio",   subTab: "",        item: "",                  title: "Voice Isolation, App Routing & Equalizer",     subtitle: "Sound",                     glyph: "sliders-horizontal",           kw: "voice isolation noise cancellation equalizer eq bass vocal routing sink" },
    { id: "display_icc_topo",  cat: "display", subTab: "",        item: "",                  title: "ICC Color Profiles & Saved Display Topologies", subtitle: "Display",                  glyph: "monitor",        kw: "icc color profile hdr sdr brightness topology multi monitor restore" },
    { id: "kbd_ime_osk",       cat: "keyboard", subTab: "",        item: "",                 title: "IME, On-Screen Keyboard & Accent Picker",      subtitle: "Keyboard",                  glyph: "keyboard",       kw: "osk virtual keyboard accent picker diacritics fcitx5 ibus ime" },

    // Privacy & Security
    { id: "priv_permissions",  cat: "privacy", subTab: "privacy", item: "",                  title: "Live Mic/Cam/Screen Access & App Permissions", subtitle: "Privacy & Security › Privacy", glyph: "eye",  kw: "privacy microphone camera screen sharing flatpak portal permissions" },
    { id: "priv_security",     cat: "privacy", subTab: "security", item: "",                 title: "Firewall & Disk Encryption (LUKS)",            subtitle: "Privacy & Security › Security", glyph: "shield",      kw: "security firewall ufw nftables encryption luks sessions" },
    { id: "priv_users",        cat: "privacy", subTab: "users",   item: "",                  title: "User Accounts & Passwords",                    subtitle: "Privacy & Security › Users", glyph: "user",        kw: "users accounts password display name admin" },

    // Accessibility
    { id: "a11y_vision",       cat: "accessibility", subTab: "",  item: "",                  title: "Zoom, Color Filters & Shake-to-Locate Cursor", subtitle: "Accessibility",             glyph: "accessibility",  kw: "accessibility a11y zoom magnifier colorblind deuteranopia protanopia grayscale shake cursor" },
    { id: "a11y_audio_orca",   cat: "accessibility", subTab: "",  item: "",                  title: "Mono Audio, AT-SPI & Orca Screen Reader",      subtitle: "Accessibility",             glyph: "volume-2",      kw: "mono audio orca screen reader at-spi hearing" },

    // Apps & Startup
    { id: "apps_installed",    cat: "apps",    subTab: "installed", item: "",                title: "Installed Apps (Flatpak / Pacman / AppImage)", subtitle: "Apps & Startup › Installed", glyph: "layout-grid",          kw: "apps installed packages uninstall flatpak pacman appimage" },
    { id: "apps_startup",      cat: "apps",    subTab: "startup", item: "",                  title: "Startup Apps & Login Autostart",               subtitle: "Apps & Startup › Startup",  glyph: "zap",           kw: "startup autostart login desktop systemd" },
    { id: "apps_services",     cat: "apps",    subTab: "services", item: "",                 title: "Background User Services",                     subtitle: "Apps & Startup › Services", glyph: "cpu",         kw: "services systemd user background restart ram" },

    // Storage
    { id: "storage_cleanup",   cat: "storage", subTab: "",        item: "",                  title: "Disk Usage, Cleanup & S.M.A.R.T. Health",      subtitle: "Storage",                   glyph: "hard-drive",     kw: "storage disk space cleanup trash cache smart health" },

    // Printers
    { id: "printers_cups",     cat: "printers", subTab: "",       item: "",                  title: "CUPS Printers, Queue & Discovery",             subtitle: "Printers",                  glyph: "printer",        kw: "printers scanners cups queue test page usb network" },

    // Date & Time + Calendar
    { id: "datetime_region",   cat: "datetime", subTab: "",       item: "",                  title: "Timezone, NTP, First Day & Units",             subtitle: "Date & Time",               glyph: "clock",       kw: "date time timezone ntp clock format week sunday monday metric imperial" },
    { id: "google_calendar",   cat: "calendar", subTab: "",       item: "calendar_accounts", title: "Google Calendar Sync, Reminders & Meet Links", subtitle: "Calendar",                  glyph: "calendar",    kw: "google calendar sync ics ical caldav accounts reminders meet zoom week numbers all day events" },
    { id: "corner_shortcuts",  cat: "mouse",    subTab: "corners", item: "",                 title: "Corner Shortcuts (Hot Corners)",               subtitle: "Pointer · Corners",         glyph: "fullscreen",     kw: "corner shortcuts hot corners top right top left bottom left bottom right screen edge trigger" }
];

function subTabForLegacyCat(rawCat) {
    var s = String(rawCat || "").trim().toLowerCase();
    if (s === "rules") return "rules";
    if (s === "gestures") return "gestures";
    if (s === "corners" || s === "hotcorners" || s === "hot-corners") return "corners";
    if (s === "touchpad") return "touchpad";
    if (s === "security") return "security";
    if (s === "users" || s === "accounts") return "users";
    if (s === "startup" || s === "autostart") return "startup";
    if (s === "services") return "services";
    return "";
}

function validCategoryId(catId) {
    var s = String(catId || "").trim().toLowerCase();
    if (s === "general" || s === "bardock" || s === "bar" || s === "desktop" || s === "notifications" || s === "osd") return "bar";
    if (s === "dock") return "dock";
    if (s === "misc") return "display";
    if (s === "visuals") return "appearance";
    if (s === "floating" || s === "rules" || s === "windows") return "layout";
    if (s === "input" || s === "touchpad" || s === "gestures" || s === "corners" || s === "hotcorners" || s === "hot-corners" || s === "pointer") return "mouse";
    if (s === "battery" || s === "lock") return "power";
    if (s === "dictation" || s === "voice" || s === "speech" || s === "whisperflow") return "dictation";
    if (s === "keybinds" || s === "keymaps" || s === "shortcuts") return "shortcuts";
    if (s === "system" || s === "diagnostics" || s === "export" || s === "restore") return "backup";
    if (s === "security" || s === "users" || s === "accounts") return "privacy";
    if (s === "a11y") return "accessibility";
    if (s === "startup" || s === "autostart" || s === "services") return "apps";
    if (s === "disk" || s === "disks") return "storage";
    if (s === "cups" || s === "printer") return "printers";
    if (s === "time" || s === "clock" || s === "timezone" || s === "region" || s === "calendar" || s === "google-calendar") return "datetime";
    for (var i = 0; i < CATEGORIES.length; i++) {
        if (CATEGORIES[i].id === s) return s;
    }
    return "appearance";
}

function hasAdvancedItems(catId) {
    // Dock exposes bespoke advanced options in addition to catalog items.
    if (catId === "dock") return true;
    for (var i = 0; i < ITEMS.length; i++) {
        if (ITEMS[i].cat === catId && ITEMS[i].advanced) return true;
    }
    return false;
}

function filterItems(catId, query, includeAdvanced) {
    var q = String(query || "").trim().toLowerCase();
    var out = [];
    for (var i = 0; i < ITEMS.length; i++) {
        var it = ITEMS[i];
        if (q.length === 0) {
            if (it.cat !== catId) continue;
            if (it.advanced && !includeAdvanced) continue;
            out.push(it);
        } else {
            var meta = CAT_META[it.cat];
            var catLbl = meta ? (meta.label + " " + meta.shortLabel) : "";
            var hay = (it.title + " " + it.desc + " " + it.path + " " + it.kw + " " + (it.section || "") + " " + catLbl).toLowerCase();
            var tokens = q.split(/\s+/);
            var ok = true;
            for (var t = 0; t < tokens.length; t++) {
                if (hay.indexOf(tokens[t]) < 0) { ok = false; break; }
            }
            if (ok) out.push(it);
        }
    }
    return out;
}

// Group filtered items into AdwPreferencesGroup-style sections:
// [{ title: string, items: [...] }]
function groupItems(catId, query, includeAdvanced) {
    var items = filterItems(catId, query, includeAdvanced);
    var q = String(query || "").trim();
    var groups = [];
    var byKey = {};
    for (var i = 0; i < items.length; i++) {
        var it = items[i];
        var key = q.length > 0
            ? ((CAT_META[it.cat] ? CAT_META[it.cat].label : it.cat) + (it.section ? (" · " + it.section) : ""))
            : (it.section || "Settings");
        if (!byKey[key]) {
            byKey[key] = { title: key, items: [] };
            groups.push(byKey[key]);
        }
        byKey[key].items.push(it);
    }
    return groups;
}

function formatValue(item, val) {
    if (!item) return "";
    if (item.kind === "bool") return val ? "ON" : "OFF";
    if (item.kind === "choice") {
        for (var i = 0; i < item.choices.length; i++) {
            if (String(item.choices[i].v) === String(val)) return item.choices[i].l;
        }
        return String(val);
    }
    if (item.kind === "string") return String(val || "").length > 0 ? String(val) : "";
    var num = Number(val);
    if (isNaN(num)) return "—";
    if (item.pct) return Math.round(num * 100) + "%";
    if (item.kind === "float") return (Math.round(num * 100) / 100).toFixed(item.step < 0.1 ? 2 : 1) + (item.unit || "");
    return Math.round(num) + (item.unit || "");
}
