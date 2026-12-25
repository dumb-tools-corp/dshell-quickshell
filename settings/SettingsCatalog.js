.pragma library

// Unified General Settings catalog for the standalone GNOME-inspired Settings app.
// Organized into clean categories and AdwPreferencesGroup-style sections with zero
// duplicate popup headers or duplicated controls across sections.

var CATEGORIES = [
    // ---- CONNECTIVITY ----
    { id: "wifi",          group: "CONNECTIVITY", label: "Wi-Fi & Network",    glyph: "wifi",               nativePanel: true },
    { id: "bluetooth",     group: "CONNECTIVITY", label: "Bluetooth",          glyph: "bluetooth",          nativePanel: true },
    // ---- HARDWARE ----
    { id: "audio",         group: "HARDWARE",     label: "Sound & Audio",      glyph: "volume_up",          nativePanel: true },
    { id: "display",       group: "HARDWARE",     label: "Display & Color",    glyph: "monitor",            nativePanel: true },
    { id: "power",         group: "HARDWARE",     label: "Power & Battery",    glyph: "bolt",               nativePanel: true },
    // ---- APPEARANCE & SHELL ----
    { id: "appearance",    group: "SHELL",        label: "Appearance & Color", glyph: "palette",            customPane: "appearance" },
    { id: "bardock",       group: "SHELL",        label: "Bar & Dock",         glyph: "dock_to_bottom",     nativePanel: true },
    { id: "desktop",       group: "SHELL",        label: "Desktop & OSD",      glyph: "wallpaper" },
    { id: "notifications", group: "SHELL",        label: "Notifications",      glyph: "notifications_none" },
    { id: "launcher",      group: "SHELL",        label: "Launcher & Search",  glyph: "search",             nativePanel: true },
    // ---- WINDOWING & INPUT ----
    { id: "layout",        group: "WINDOWING",    label: "Layout & Snap",      glyph: "view_quilt" },
    { id: "rules",         group: "WINDOWING",    label: "Window Rules",       glyph: "window",             customPane: "rules" },
    { id: "mouse",         group: "INPUT",        label: "Mouse & Touchpad",   glyph: "mouse",              customPane: "mouse" },
    { id: "keyboard",      group: "INPUT",        label: "Keyboard",           glyph: "keyboard",           customPane: "keyboard" },
    { id: "shortcuts",     group: "INPUT",        label: "Keyboard Shortcuts", glyph: "keyboard_alt",       customPane: "shortcuts" },
    // ---- SYSTEM ----
    { id: "backup",        group: "SYSTEM",       label: "Backup & Diagnostics", glyph: "folder_zip",       customPane: "backup" }
];

var CAT_META = {
    wifi:          { label: "Wi-Fi & Network",    shortLabel: "NETWORK",     desc: "Wireless networks, wired connections, DNS providers, privacy, and Wi-Fi extender." },
    bluetooth:     { label: "Bluetooth",          shortLabel: "BLUETOOTH",   desc: "Pair, connect, and manage Bluetooth audio and peripherals." },
    audio:         { label: "Sound & Audio",      shortLabel: "AUDIO",       desc: "Output devices, microphones, per-app volume streams, and hardware profiles." },
    display:       { label: "Display & Color",    shortLabel: "DISPLAY",     desc: "Monitor arrangement, resolution, refresh rate, scaling, and Night Light." },
    power:         { label: "Power & Battery",    shortLabel: "POWER",       desc: "Power profiles, battery health, charge thresholds, and lock screen behavior." },
    appearance:    { label: "Appearance & Color", shortLabel: "APPEARANCE",  desc: "Color themes, wallpaper matching, effects, and visual accessibility." },
    bardock:       { label: "Bar & Dock",         shortLabel: "BAR & DOCK",  desc: "Top bar behavior, bar modules, and application dock configuration." },
    desktop:       { label: "Desktop & OSD",      shortLabel: "DESKTOP",     desc: "Desktop widgets, alignment grid, folder labels, and on-screen display." },
    notifications: { label: "Notifications",      shortLabel: "NOTIFS",      desc: "Notification chimes and automatic Do Not Disturb triggers." },
    launcher:      { label: "Launcher & Search",  shortLabel: "LAUNCHER",    desc: "Launcher preferences, default terminal, and dsearch file/semantic indexing." },
    layout:        { label: "Layout & Snap",      shortLabel: "LAYOUT",      desc: "Dwindle, Master, Scrolling and Floating layouts, gaps, borders, and edge snapping." },
    rules:         { label: "Window Rules",       shortLabel: "RULES",       desc: "Per-application window placement, size, opacity, and compositor rules." },
    mouse:         { label: "Mouse & Touchpad",   shortLabel: "POINTER",     desc: "Primary button, pointer speed, scroll direction, and touchpad gestures." },
    keyboard:      { label: "Keyboard",           shortLabel: "KEYBOARD",    desc: "Keyboard layouts, XKB key remapping, and key repeat speed." },
    shortcuts:     { label: "Keyboard Shortcuts", shortLabel: "SHORTCUTS",   desc: "Create custom keybindings and browse active system shortcuts." },
    backup:        { label: "Backup & Diagnostics", shortLabel: "BACKUP", desc: "Export or restore shell configuration backups and verify required shell tools." }
};

var ITEMS = [
    // =========================================================================
    // APPEARANCE & COLOR (supplements SettingsAppearancePane)
    // =========================================================================
    {
        id: "animations", cat: "appearance", section: "Visual Effects", domain: "hypr", path: "animations.enabled", prop: "animationsEnabled",
        title: "Compositor Animations", desc: "Smooth window, workspace, and Windows 11 minimize/maximize motion",
        kind: "bool", kw: "animations motion transitions speed"
    },
    {
        id: "blur_enabled", cat: "appearance", section: "Visual Effects", domain: "hypr", path: "decoration.blur.enabled", prop: "blurEnabled",
        title: "Backdrop Blur", desc: "GPU blur behind translucent surfaces",
        kind: "bool", kw: "blur kawase glass"
    },
    {
        id: "shadow_enabled", cat: "appearance", section: "Visual Effects", domain: "hypr", path: "decoration.shadow.enabled", prop: "shadowEnabled",
        title: "Drop Shadows", desc: "Render subtle drop shadows around windows",
        kind: "bool", kw: "shadow drop elevation"
    },
    {
        id: "active_opacity", cat: "appearance", section: "Visual Effects", domain: "hypr", path: "decoration.active_opacity", prop: "activeOpacity",
        title: "Active Window Opacity", desc: "Opacity of the currently focused window",
        kind: "float", min: 0.70, max: 1.00, step: 0.02, unit: "%", pct: true, advanced: true,
        kw: "opacity active transparent alpha"
    },
    {
        id: "inactive_opacity", cat: "appearance", section: "Visual Effects", domain: "hypr", path: "decoration.inactive_opacity", prop: "inactiveOpacity",
        title: "Inactive Window Opacity", desc: "Opacity of unfocused background windows",
        kind: "float", min: 0.60, max: 1.00, step: 0.02, unit: "%", pct: true, advanced: true,
        kw: "opacity inactive unfocused transparent"
    },
    {
        id: "dim_inactive", cat: "appearance", section: "Visual Effects", domain: "hypr", path: "decoration.dim_inactive", prop: "dimInactive",
        title: "Dim Inactive Windows", desc: "Subtly darken unfocused windows",
        kind: "bool", advanced: true, kw: "dim inactive darken focus"
    },
    {
        id: "blur_size", cat: "appearance", section: "Visual Effects", domain: "hypr", path: "decoration.blur.size", prop: "blurSize",
        title: "Blur Radius", desc: "Sampling kernel radius for backdrop blur",
        kind: "int", min: 1, max: 20, step: 1, unit: "px", advanced: true,
        kw: "blur size radius"
    },
    {
        id: "blur_passes", cat: "appearance", section: "Visual Effects", domain: "hypr", path: "decoration.blur.passes", prop: "blurPasses",
        title: "Blur Passes", desc: "Number of blur iterations (higher = smoother)",
        kind: "int", min: 1, max: 6, step: 1, unit: "x", advanced: true,
        kw: "blur passes iterations quality"
    },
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
    {
        id: "vfr", cat: "display", section: "Compositor Rendering", domain: "hypr", path: "misc.vfr", prop: "miscVfr",
        title: "Variable Frame Rate (VFR)", desc: "Conserve GPU/battery when screen content is idle",
        kind: "bool", advanced: true, kw: "vfr battery power frame rate"
    },
    {
        id: "xwayland_zero", cat: "display", section: "Compositor Rendering", domain: "hypr", path: "xwayland.force_zero_scaling", prop: "xwaylandForceZeroScaling",
        title: "XWayland Crisp Scaling", desc: "Prevent blurry upscaling on legacy X11 apps",
        kind: "bool", advanced: true, kw: "xwayland scaling blurry hidpi"
    },

    // =========================================================================
    // WINDOWING · LAYOUT & SNAP
    // =========================================================================
    {
        id: "layout", cat: "layout", section: "Workspace Layout", domain: "hypr", path: "general.layout", prop: "layout",
        title: "Default Layout", desc: "Primary Hyprland layout engine (Dwindle, Master, Scrolling or Floating)",
        kind: "choice", dropdown: true, choices: [
            { v: "dwindle", l: "Dwindle" },
            { v: "master", l: "Master" },
            { v: "scrolling", l: "Scrolling" },
            { v: "lua:floating", l: "Floating" }
        ],
        kw: "layout tiling dwindle master scrolling floating lua"
    },
    {
        id: "workspace_count", cat: "layout", section: "Workspace Layout", domain: "config", path: "workspaceCount", prop: "workspaceCount",
        title: "Workspace Count", desc: "How many workspaces are available in the bar and settings (max 10)",
        kind: "int", min: 1, max: 10, step: 1,
        kw: "workspaces workspace count number how many possible total persistent bar roman numerals switcher"
    },
    {
        id: "gaps_in", cat: "layout", section: "Workspace Layout", domain: "hypr", path: "general.gaps_in", prop: "gapsIn",
        title: "Inner Gaps", desc: "Spacing between adjacent windows",
        kind: "int", min: 0, max: 32, step: 1, unit: "px",
        kw: "gaps inner spacing margin"
    },
    {
        id: "gaps_out", cat: "layout", section: "Workspace Layout", domain: "hypr", path: "general.gaps_out", prop: "gapsOut",
        title: "Outer Gaps", desc: "Spacing between windows and screen edges",
        kind: "int", min: 0, max: 48, step: 1, unit: "px",
        kw: "gaps outer edge margin"
    },
    {
        id: "border_size", cat: "layout", section: "Workspace Layout", domain: "hypr", path: "general.border_size", prop: "borderSize",
        title: "Border Width", desc: "Window border thickness in pixels",
        kind: "int", min: 0, max: 6, step: 1, unit: "px",
        kw: "border size width outline"
    },
    {
        id: "floating_titlebars", cat: "layout", section: "Floating Window Snapping", domain: "config", path: "floatingTitlebars", prop: "floatingTitlebars",
        title: "Floating Window Titlebars", desc: "Show theme-colored titlebars on floating non-CSD windows",
        kind: "bool", kw: "floating titlebars csd ssd hyprbars window decorations header bar"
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
    {
        id: "resize_on_border", cat: "layout", section: "Workspace Layout", domain: "hypr", path: "general.resize_on_border", prop: "resizeOnBorder",
        title: "Resize on Border", desc: "Drag window borders directly to resize",
        kind: "bool", advanced: true, kw: "resize border drag mouse"
    },
    {
        id: "allow_tearing", cat: "layout", section: "Workspace Layout", domain: "hypr", path: "general.allow_tearing", prop: "allowTearing",
        title: "Allow Tearing", desc: "Permit immediate-mode presentation for low latency",
        kind: "bool", advanced: true, kw: "tearing vsync gaming latency"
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
        id: "kb_options", cat: "shortcuts", section: "Key Remapping (XKB)", domain: "hypr", path: "input.kb_options", prop: "kbOptions",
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
    // SHELL · DESKTOP & OSD
    // =========================================================================
    {
        id: "desktop_widgets", cat: "desktop", section: "Desktop Layer", domain: "config", path: "desktopWidgetsEnabled", prop: "desktopWidgetsEnabled",
        title: "Desktop Widgets", desc: "Render pinned widgets and folders on the desktop layer",
        kind: "bool", kw: "desktop widgets enable"
    },
    {
        id: "desktop_grid", cat: "desktop", section: "Desktop Layer", domain: "config", path: "desktopGridSnap", prop: "desktopGridSnap",
        title: "Desktop Grid Snap", desc: "Snap widgets and folders to alignment guides while dragging",
        kind: "bool", kw: "desktop grid snap align"
    },
    {
        id: "folder_contrast", cat: "desktop", section: "Desktop Layer", domain: "config", path: "folderSmartContrast", prop: "folderSmartContrast",
        title: "Folder Label Smart Contrast", desc: "Automatically match folder text color to wallpaper brightness",
        kind: "bool", kw: "folder smart contrast wallpaper text"
    },
    {
        id: "stack_rotate", cat: "desktop", section: "Desktop Layer", domain: "config", path: "stackAutoRotateSeconds", prop: "stackAutoRotateSeconds",
        title: "Widget Stack Auto-Rotate", desc: "Seconds between cycling stacked widgets (0 = manual)",
        kind: "int", min: 0, max: 120, step: 10, unit: "s", advanced: true,
        kw: "stack auto rotate widgets"
    },
    {
        id: "native_osd", cat: "desktop", section: "On-Screen Display", domain: "config", path: "nativeOsdEnabled", prop: "nativeOsdEnabled",
        title: "Native Shell OSD", desc: "Show OSD overlay for volume, brightness, and toggles",
        kind: "bool", kw: "osd overlay volume brightness"
    },
    {
        id: "osd_fs", cat: "desktop", section: "On-Screen Display", domain: "config", path: "osdSuppressFullscreen", prop: "osdSuppressFullscreen",
        title: "Suppress OSD in Fullscreen", desc: "Hide non-critical OSD overlays over fullscreen apps/games",
        kind: "bool", kw: "osd fullscreen suppress games"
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
    },

    // =========================================================================
    // SHELL · NOTIFICATIONS
    // =========================================================================
    {
        id: "notif_sounds", cat: "notifications", section: "Alerts & Do Not Disturb", domain: "config", path: "notificationSounds", prop: "notificationSounds",
        title: "Notification Sounds", desc: "Play subtle audio chime for incoming notifications",
        kind: "bool", kw: "notifications sounds audio chime"
    },
    {
        id: "notif_dnd_fs", cat: "notifications", section: "Alerts & Do Not Disturb", domain: "config", path: "notificationAutoDndFullscreen", prop: "notificationAutoDndFullscreen",
        title: "Auto-DND in Fullscreen", desc: "Silence non-critical toasts while a fullscreen window is active",
        kind: "bool", kw: "notifications dnd fullscreen auto"
    },
    {
        id: "notif_dnd_rec", cat: "notifications", section: "Alerts & Do Not Disturb", domain: "config", path: "notificationAutoDndRecording", prop: "notificationAutoDndRecording",
        title: "Auto-DND While Recording", desc: "Silence non-critical toasts during screen recording or sharing",
        kind: "bool", kw: "notifications dnd recording share auto"
    }
];

function validCategoryId(catId) {
    var s = String(catId || "").trim().toLowerCase();
    if (s === "general" || s === "bar" || s === "dock") return "bardock";
    if (s === "misc") return "display";
    if (s === "visuals") return "appearance";
    if (s === "floating") return "layout";
    if (s === "input" || s === "touchpad") return "mouse";
    if (s === "battery" || s === "lock") return "power";
    if (s === "keybinds" || s === "keymaps") return "shortcuts";
    if (s === "system" || s === "diagnostics" || s === "export" || s === "restore") return "backup";
    for (var i = 0; i < CATEGORIES.length; i++) {
        if (CATEGORIES[i].id === s) return s;
    }
    return "appearance";
}

function hasAdvancedItems(catId) {
    if (catId === "mouse" || catId === "bardock") return true;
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
    if (item.kind === "string") return String(val || "").length > 0 ? String(val) : "None";
    var num = Number(val);
    if (isNaN(num)) return "—";
    if (item.pct) return Math.round(num * 100) + "%";
    if (item.kind === "float") return (Math.round(num * 100) / 100).toFixed(item.step < 0.1 ? 2 : 1) + (item.unit || "");
    return Math.round(num) + (item.unit || "");
}
