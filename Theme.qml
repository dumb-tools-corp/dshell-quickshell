pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "IconMap.js" as IconMap

Singleton {
    id: root

    FontLoader {
        id: m3IconFontLoader
        source: "file://" + Quickshell.env("HOME") + "/.local/share/fonts/MaterialSymbolsRounded.ttf"
    }

    readonly property string fontFamily: Config.fontFamily
    // Material Symbols Rounded (Material 3 icon set). Icon names are resolved to codepoints by IconMap.js;
    // legacy Nerd Font glyph literals are remapped to their Material equivalents.
    readonly property string iconFontFamily: (m3IconFontLoader.status === FontLoader.Ready && m3IconFontLoader.name.length > 0)
        ? m3IconFontLoader.name
        : "Material Symbols Rounded"

    function icon(str) { return IconMap.resolve(str); }
    function isM3Icon(str) { return IconMap.isMappedIcon(str); }
    function iconFontFor(str) { return IconMap.isMappedIcon(str) ? iconFontFamily : fontFamily; }
    // Material Symbols glyphs render optically smaller than text glyphs; scale them like M3Icon does.
    function escapeHtml(s) { return String(s === undefined || s === null ? "" : s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }
    // Inline icon + label for a single Text (set textFormat: Text.StyledText).
    function iconLabel(str, label) {
        const label_ = escapeHtml(label);
        if (!IconMap.isMappedIcon(str)) return escapeHtml(icon(str)) + " " + label_;
        return "<font face=\"" + iconFontFamily + "\">" + escapeHtml(icon(str)) + "</font> " + label_;
    }
    function iconPx(str, px) { return IconMap.isMappedIcon(str) ? Math.max(12, Math.round(px * 1.15)) : px; }

    readonly property int fontSize: Math.max(10, Math.round(13 * Config.fontScale))
    readonly property int fontSizeSmall: Math.max(9, Math.round(11 * Config.fontScale))
    readonly property int fontSizeLarge: Math.max(12, Math.round(15 * Config.fontScale))
    function sf(px) { return Math.max(8, Math.round(Number(px) * Config.fontScale)); }
    readonly property int barHeight: Config.barHeight
    // Bar and popup geometry is driven by the user's persisted settings.
    readonly property int barMargin: Config.barMargin
    readonly property int barMarginLeft: Config.barMarginLeft
    readonly property int barMarginRight: Config.barMarginRight
    // Fixed width of every icon module on the right (like Waybar)
    readonly property int moduleWidth: 31

    // ---- Material 3 Shape Scale Levels ----
    // brutalist (0px sharp) → material3 (M3 baseline 4/8/12/16/28) →
    // expressive (spring physics + larger shapes) → full (Material You 3 / full material).
    readonly property string designLevel: {
        const l = String(Config.designLevel || "brutalist").toLowerCase();
        return (l === "material3" || l === "expressive" || l === "full") ? l : "brutalist";
    }
    readonly property int designLevelIndex: designLevel === "material3" ? 1 : (designLevel === "expressive" ? 2 : (designLevel === "full" ? 3 : 0))
    readonly property bool expressive: designLevel !== "brutalist"
    readonly property bool springMotion: designLevel === "expressive" || designLevel === "full"
    readonly property int _baseRadius: designLevel === "material3" ? 12 : (designLevel === "expressive" ? 16 : (designLevel === "full" ? 24 : 0))
    readonly property int shapeNone: 0
    readonly property int shapeExtraSmall: designLevel === "brutalist" ? 0 : (designLevel === "material3" ? 4 : (designLevel === "expressive" ? 6 : 8))
    readonly property int shapeSmall: designLevel === "brutalist" ? 0 : (designLevel === "material3" ? 8 : (designLevel === "expressive" ? 10 : 16))
    readonly property int shapeMedium: designLevel === "brutalist" ? 0 : (designLevel === "material3" ? 12 : (designLevel === "expressive" ? 16 : 24))
    readonly property int shapeLarge: designLevel === "brutalist" ? 0 : (designLevel === "material3" ? 16 : (designLevel === "expressive" ? 22 : 32))
    readonly property int shapeExtraLarge: designLevel === "brutalist" ? 0 : (designLevel === "material3" ? 28 : (designLevel === "expressive" ? 32 : 38))
    readonly property int shapeFull: expressive ? 999 : 0
    readonly property int iconMicroRadius: expressive ? Math.max(3, Math.round(shapeExtraSmall * 0.75)) : 0
    readonly property int notifRadius: shapeLarge
    readonly property int osdRadius: shapeFull

    readonly property int barRadius: 0
    readonly property int popupRadius: shapeLarge
    readonly property int dialogRadius: shapeExtraLarge
    readonly property int radiusLg: shapeLarge
    readonly property int cardRadius: shapeMedium
    readonly property int radiusMd: shapeMedium
    readonly property int controlRadius: shapeSmall
    readonly property int radiusSm: shapeSmall
    readonly property int navRadius: shapeFull
    readonly property bool navAccentBar: designLevel === "brutalist"
    readonly property int trackRadius: shapeFull
    readonly property int toggleRadius: shapeFull
    readonly property int radiusPill: shapeFull
    readonly property int moduleRadius: shapeFull
    readonly property int pressMorphRadius: expressive ? shapeSmall : 0
    // M3 Expressive Segmented List radii & gap (outer corners large, inner corners 4px w/ 2px gap)
    readonly property int listOuterRadius: shapeLarge
    readonly property int listInnerRadius: shapeExtraSmall
    readonly property int listGap: expressive ? 2 : 0

    // Material 3 Motion Tokens (spatial springs with overshoot in Expressive/Full vs smooth effects curves)
    readonly property int motionFastSpatialDuration: Config.reducedMotion ? 0 : (springMotion ? 175 : 140)
    readonly property int motionDefaultSpatialDuration: Config.reducedMotion ? 0 : (springMotion ? 240 : 185)
    readonly property int motionSlowSpatialDuration: Config.reducedMotion ? 0 : (springMotion ? 320 : 240)
    readonly property int motionFastEffectsDuration: Config.reducedMotion ? 0 : 120
    readonly property int motionDefaultEffectsDuration: Config.reducedMotion ? 0 : 165
    readonly property int motionSpatialEasing: springMotion ? Easing.OutBack : Easing.OutCubic
    readonly property int motionEffectsEasing: Easing.OutCubic
    readonly property real motionFastOvershoot: springMotion ? 0.85 : 0.0
    readonly property real motionDefaultOvershoot: springMotion ? 0.65 : 0.0

    // M3 State Layer Opacities
    readonly property real stateHoverOpacity: 0.08
    readonly property real stateFocusOpacity: 0.10
    readonly property real statePressedOpacity: 0.12
    function stateLayer(contentColor, hovered, pressed, focused) {
        if (pressed) return alpha(contentColor, statePressedOpacity);
        if (focused) return alpha(contentColor, stateFocusOpacity);
        if (hovered) return alpha(contentColor, stateHoverOpacity);
        return "transparent";
    }

    // M3 Tonal Surface Containers
    function mix(c1, c2, t) {
        const k = Math.max(0.0, Math.min(1.0, Number(t) || 0.0));
        return Qt.rgba(
            c1.r * (1.0 - k) + c2.r * k,
            c1.g * (1.0 - k) + c2.g * k,
            c1.b * (1.0 - k) + c2.b * k,
            c1.a * (1.0 - k) + c2.a * k
        );
    }
    readonly property color surfaceContainerLowest: background
    readonly property color surfaceContainerLow: mix(background, surface, 0.55)
    readonly property color surfaceContainer: surface
    readonly property color surfaceContainerHigh: surface_variant
    readonly property color surfaceContainerHighest: mix(surface_variant, foreground, isDark ? 0.08 : 0.06)
    readonly property color primaryContainer: mix(surface_variant, primary, isDark ? 0.24 : 0.16)
    readonly property color on_primary_container: isDark ? mix(foreground, primary, 0.20) : mix(foreground, primary, 0.35)
    readonly property color secondaryContainer: mix(surface_variant, secondary, isDark ? 0.22 : 0.16)
    readonly property color on_secondary_container: isDark ? mix(foreground, secondary, 0.18) : mix(foreground, secondary, 0.32)
    readonly property color inverseSurface: isDark ? mix(foreground, surface, 0.08) : mix(foreground, background, 0.08)
    readonly property color on_inverse_surface: isDark ? background : surface
    readonly property color inverse_primary: isDark ? mix(primary, background, 0.22) : mix(primary, surface, 0.22)
    readonly property color popupBorderColor: Config.highContrast
        ? (isDark ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(0, 0, 0, 0.55))
        : (isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.14))
    readonly property int popupBorderWidth: Config.highContrast ? 2 : 1
    // Synced with Hyprland general:gaps_out & general:border_size so popups
    // align cleanly with tiled windows without breaking their outer border.
    property int windowGapTop: 11
    property int windowGapRight: 11
    property int windowGapBottom: 11
    property int windowGapLeft: 11
    property int windowBorderSize: 1
    readonly property int popupGapTop: windowGapTop + windowBorderSize
    readonly property int popupGapRight: windowGapRight + windowBorderSize
    readonly property int popupGapBottom: windowGapBottom + windowBorderSize
    readonly property int popupGapLeft: windowGapLeft + windowBorderSize

    // Theme mode tracked from ~/.config/theme/state/mode (symlinked at ~/.config/hypr/theme-mode).
    readonly property string dthemeBin: Quickshell.env("HOME") + "/.local/bin/dtheme"
    readonly property string themeModePath: Quickshell.env("HOME") + "/.config/theme/state/mode"
    property string mode: "dark"
    property string inspiration: "vercel-black"
    property real accentStrength: 0.75
    readonly property bool isDark: mode !== "light"

    // Live smart-contrast telemetry updated by Bar when transparent mode is active
    property var barSmartState: ({
        active: false,
        leftLight: false, leftScore: 0.0,
        centerLight: false, centerScore: 0.0,
        rightLight: false, rightScore: 0.0
    })

    // Event-driven wallpaper change tracker (watched per-output via awww cache + dtheme palette reload,
    // zero polling so bar modules & desktop folder labels update ONCE per wallpaper change).
    property string awwwCachePath: ""
    property string activeWallpaperPath: ""
    property int wallpaperRevision: 0
    property var outputWallpaperRevisions: ({})

    signal outputWallpaperChanged(string outputName)
    signal awwwReloadRequested()

    function notifyWallpaperChanged() {
        root.wallpaperRevision += 1;
    }

    function outputWallpaperRevision(name) {
        const key = String(name || "");
        if (!key) return 0;
        const map = root.outputWallpaperRevisions;
        return (map && map[key] !== undefined) ? Number(map[key]) : 0;
    }

    function _recordOutputWallpaper(outputName, path, fromChangeEvent) {
        const key = String(outputName || "");
        if (key.length > 0) {
            const next = Object.assign({}, root.outputWallpaperRevisions || ({}));
            next[key] = Number(next[key] || 0) + 1;
            root.outputWallpaperRevisions = next;
            root.outputWallpaperChanged(key);
        }
        const wp = String(path || "").trim();
        const isPrimary = !key || key === root.primaryScreenName;
        if (wp.length > 0 && isPrimary && wp !== root.activeWallpaperPath) {
            root.activeWallpaperPath = wp;
            root.notifyWallpaperChanged();
        } else if (fromChangeEvent && isPrimary) {
            root.notifyWallpaperChanged();
        }
    }

    // Defaults mirror palette.json so there is no flash of another theme at startup.
    property color background: "#050505"
    property color foreground: "#ededed"
    property color cursor: "#4688df"
    property color surface: "#0a0a0a"
    property color on_surface: "#fafafa"
    property color surface_variant: "#141414"
    property color on_surface_variant: "#a1a1aa"
    property color primary: "#4688df"
    property color on_primary: "#fafafa"
    property color secondary: "#df8957"
    readonly property color on_secondary: {
        const lum = 0.2126 * secondary.r + 0.7152 * secondary.g + 0.0722 * secondary.b;
        return lum > 0.45 ? "#050505" : "#fafafa";
    }
    property color outline: "#52525b"
    property color outline_variant: "#262626"
    property color error: "#c91c51"
    property color on_error: "#fafafa"
    property color warning: "#f09434"
    property color on_warning: "#050505"
    property color success: "#15c988"
    property color on_success: "#050505"
    property color color0: "#0a0a0a"
    property color color1: "#c91c51"
    property color color2: "#15c988"
    property color color3: "#f09434"
    property color color4: "#4688df"
    property color color5: "#df8957"
    property color color6: "#52bad1"
    property color color7: "#a1a1aa"
    property color color8: "#52525b"
    property color color9: "#bf2443"
    property color color10: "#15c988"
    property color color11: "#f09434"
    property color color12: "#4688df"
    property color color13: "#df8957"
    property color color14: "#52bad1"
    property color color15: "#fafafa"

    function alpha(c, a) {
        const col = (typeof c === "string") ? Qt.color(c) : c;
        if (!col) return Qt.rgba(0, 0, 0, Number(a) || 0);
        return Qt.rgba(col.r, col.g, col.b, a);
    }

    function _runDtheme(args, followUpArgs) {
        const a = (args || []).map(String);
        const hasFollow = Array.isArray(followUpArgs) && followUpArgs.length > 0;
        if (hasFollow) {
            const scriptSafe =
                "dt=\"$1\"; acc=\"$2\"; shift 2; " +
                "\"$dt\" \"$@\" >/dev/null 2>&1; " +
                "\"$dt\" strength set accents \"$acc\" >/dev/null 2>&1; " +
                "quickshell ipc call theme reload >/dev/null 2>&1 || true";
            Quickshell.execDetached(["sh", "-c", scriptSafe, "_", root.dthemeBin, String(followUpArgs[0])].concat(a));
        } else {
            Quickshell.execDetached([
                "sh", "-c",
                "\"$@\" >/dev/null 2>&1; quickshell ipc call theme reload >/dev/null 2>&1 || true",
                "_", root.dthemeBin
            ].concat(a));
        }
        dthemeReloadTimer.restart();
    }

    Timer {
        id: dthemeReloadTimer
        interval: 350
        repeat: false
        onTriggered: {
            root.lastText = "";
            paletteFile.reload();
            modeFile.reload();
        }
    }

    function toggleMode() {
        root.mode = root.isDark ? "light" : "dark";
        _runDtheme(["toggle"]);
    }

    function setMode(nextMode) {
        const m = String(nextMode || "").trim().toLowerCase();
        if (m !== "dark" && m !== "light") return;
        root.mode = m;
        _runDtheme([m]);
    }

    function setPreset(name, matchWallpaper) {
        const p = String(name || "").trim();
        if (p.length === 0) return;
        root.inspiration = p;
        const doMatch = (matchWallpaper !== undefined) ? !!matchWallpaper : !!Config.themeMatchWallpaper;
        const args = ["preset", "set", p];
        if (doMatch) args.push("--match-wallpaper");
        // dtheme's `preset set` resets low accent strengths (<0.55) to 0.75; preserve
        // the wallpaper-based accent blend so Palette Behaviour survives preset changes.
        const keepAccent = Number(root.accentStrength);
        const restoreAccents = !isNaN(keepAccent) && keepAccent >= 0 && keepAccent < 0.55;
        const clampedAccent = Math.max(0, Math.min(1, keepAccent));
        if (restoreAccents) root.accentStrength = clampedAccent;
        _runDtheme(args, restoreAccents ? [clampedAccent.toFixed(2)] : null);
        if (doMatch) wpPostApplyTimer.restart();
    }

    function setStrength(key, value) {
        const k = String(key || "").trim();
        if (k.length === 0) return;
        if (k === "accents") {
            const n = Number(value);
            if (!isNaN(n)) root.accentStrength = Math.max(0.0, Math.min(1.0, n));
        }
        _runDtheme(["strength", "set", k, String(value)]);
    }

    function reapply() {
        _runDtheme(["apply"]);
    }

    function applyWallpaper(path, outputName) {
        const p = String(path || "").trim();
        if (p.length === 0 || p.indexOf("\n") >= 0 || p.indexOf("\r") >= 0) return;
        const looksLikeImage = /\.(png|jpe?g|webp|avif|heic|heif|jxl|bmp|gif|tiff?)$/i.test(p);
        const out = String(outputName || "").trim();
        const isSingle = out.length > 0 && out.toLowerCase() !== "all";
        const primaryName = Quickshell.screens.length > 0 ? String(Quickshell.screens[0].name || "") : "";
        const updatePalette = !isSingle || out === primaryName;
        const script =
            "wp=\"$1\"; dt=\"$2\"; out=\"$3\"; run_dt=\"$4\"; " +
            "if [ ! -f \"$wp\" ]; then exit 1; fi; " +
            "if ! pgrep -x awww-daemon >/dev/null 2>&1; then (awww-daemon >/dev/null 2>&1 &); sleep 0.25; fi; " +
            "if [ -n \"$out\" ]; then " +
            "  awww img -o \"$out\" --transition-type grow --transition-pos 0.5,0.5 --transition-fps 60 --transition-duration 1.2 -- \"$wp\" >/dev/null 2>&1; " +
            "else " +
            "  awww img --transition-type grow --transition-pos 0.5,0.5 --transition-fps 60 --transition-duration 1.2 -- \"$wp\" >/dev/null 2>&1; " +
            "fi; " +
            "if [ \"$run_dt\" = \"1\" ] && [ -x \"$dt\" ]; then \"$dt\" apply -- \"$wp\" >/dev/null 2>&1; fi";
        Quickshell.execDetached(["sh", "-c", script, "_", p, root.dthemeBin, isSingle ? out : "", updatePalette ? "1" : "0"]);
        if (updatePalette && looksLikeImage) root.activeWallpaperPath = p;
        root.notifyWallpaperChanged();
        wpPostApplyTimer.restart();
    }

    readonly property var defaultOnColors: ({
        on_error: "#fafafa",
        on_warning: "#050505",
        on_success: "#050505"
    })

    readonly property var paletteKeys: [
        "background", "foreground", "cursor", "surface", "on_surface",
        "surface_variant", "on_surface_variant", "primary", "on_primary",
        "secondary", "outline", "outline_variant",
        "error", "on_error", "warning", "on_warning", "success", "on_success",
        "color0", "color1", "color2", "color3", "color4", "color5", "color6", "color7",
        "color8", "color9", "color10", "color11", "color12", "color13", "color14", "color15"
    ]

    property string lastText: ""

    function loadPalette(txt) {
        if (!txt || txt === root.lastText) return;
        try {
            const p = JSON.parse(txt);
            if (typeof p.inspiration === "string" && p.inspiration.length > 0) {
                root.inspiration = p.inspiration;
            }
            if (p.mode === "dark" || p.mode === "light") {
                root.mode = p.mode;
            }
            for (const k of root.paletteKeys) {
                if (typeof p[k] === "string" && p[k].trim().length > 0) {
                    root[k] = p[k].trim();
                } else if (root.defaultOnColors.hasOwnProperty(k)) {
                    root[k] = root.defaultOnColors[k];
                }
            }
            root.lastText = txt;
        } catch (e) {
            console.warn("Theme: could not parse palette.json:", e);
        }
    }

    FileView {
        id: paletteFile
        path: Quickshell.shellPath("palette.json")
        watchChanges: true
        printErrors: false   // palette.json is generated; the built-in colours cover a fresh install
        onFileChanged: reload()
        onLoaded: root.loadPalette(text())
    }

    // Persisted accent blend strength lives in dtheme's config.toml ([strength] accents).
    FileView {
        id: dthemeConfigFile
        path: Quickshell.env("HOME") + "/.config/dtheme/config.toml"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const txt = String(text() || "");
            const sec = txt.split(/^\[strength\]\s*$/m)[1];
            if (!sec) return;
            const m = sec.split(/^\[/m)[0].match(/^\s*accents\s*=\s*([0-9.]+)/m);
            if (m) {
                const n = Number(m[1]);
                if (!isNaN(n)) root.accentStrength = Math.max(0.0, Math.min(1.0, n));
            }
        }
    }

    FileView {
        id: modeFile
        path: root.themeModePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const m = String(text() || "").trim().toLowerCase();
            if (m === "dark" || m === "light") root.mode = m;
        }
    }

    function applyWindowMetrics(raw) {
        const parts = String(raw || "").split("===SEP===");
        const gapsRaw = (parts[0] || "").trim();
        const borderRaw = (parts[1] || "").trim();
        try {
            const obj = JSON.parse(gapsRaw || "{}");
            const spec = typeof obj.css === "string" ? obj.css
                       : (typeof obj.custom === "string" ? obj.custom : "");
            let vals = [];
            if (spec.length > 0) {
                vals = spec.trim().split(/[\s,]+/).map(Number).filter(n => !isNaN(n) && n >= 0);
            } else if (typeof obj.int === "number" && obj.int >= 0) {
                vals = [obj.int];
            }
            if (vals.length === 1) {
                root.windowGapTop = vals[0];
                root.windowGapRight = vals[0];
                root.windowGapBottom = vals[0];
                root.windowGapLeft = vals[0];
            } else if (vals.length === 2) {
                root.windowGapTop = vals[0];
                root.windowGapBottom = vals[0];
                root.windowGapRight = vals[1];
                root.windowGapLeft = vals[1];
            } else if (vals.length === 3) {
                root.windowGapTop = vals[0];
                root.windowGapRight = vals[1];
                root.windowGapLeft = vals[1];
                root.windowGapBottom = vals[2];
            } else if (vals.length >= 4) {
                root.windowGapTop = vals[0];
                root.windowGapRight = vals[1];
                root.windowGapBottom = vals[2];
                root.windowGapLeft = vals[3];
            }
        } catch (e) {}
        try {
            const bObj = JSON.parse(borderRaw || "{}");
            if (typeof bObj.int === "number" && bObj.int >= 0) {
                root.windowBorderSize = Math.round(bObj.int);
            }
        } catch (e) {}
    }

    function refreshWindowGaps() {
        if (!gapsProc.running) gapsProc.running = true;
    }

    Process {
        id: gapsProc
        command: [
            "sh", "-c",
            "hyprctl getoption general:gaps_out -j 2>/dev/null || echo '{}'; " +
            "echo '===SEP==='; " +
            "hyprctl getoption general:border_size -j 2>/dev/null || echo '{}'"
        ]
        stdout: StdioCollector {
            onStreamFinished: root.applyWindowMetrics(text)
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event ? String(event.name || "") : "";
            if (name === "configreloaded") {
                root.refreshWindowGaps();
            } else if (name === "monitoradded" || name === "monitorremoved") {
                root.awwwReloadRequested();
            }
        }
    }

    readonly property string primaryScreenName: Quickshell.screens.length > 0 ? String(Quickshell.screens[0].name || "") : ""
    onPrimaryScreenNameChanged: {
        root.awwwReloadRequested();
    }

    Timer {
        id: wpPostApplyTimer
        interval: 450
        repeat: false
        onTriggered: {
            root.awwwReloadRequested();
            root.notifyWallpaperChanged();
        }
    }

    ThemeAwwwWatchers {
        id: awwwScreenWatchers
        theme: root
    }

    ThemeSddmSync {
        id: sddmSync
        theme: root
    }

    function scheduleSddmSync() { sddmSync.schedule(); }
    function syncSddmAssets() { sddmSync.runSync(); }

    onModeChanged: scheduleSddmSync()
    onLastTextChanged: scheduleSddmSync()
    onActiveWallpaperPathChanged: scheduleSddmSync()

    Component.onCompleted: {
        root.refreshWindowGaps();
        root.scheduleSddmSync();
    }

    // dtheme requests an immediate refresh after writing palette.json.
    // Hyprland keybinds can also toggle or set theme mode/preset directly through Quickshell.
    IpcHandler {
        target: "theme"
        function reload(): void {
            paletteFile.reload();
            modeFile.reload();
            root.awwwReloadRequested();
            root.refreshWindowGaps();
            root.notifyWallpaperChanged();
        }
        function toggle(): void { root.toggleMode(); }
        function setMode(mode: string): void { root.setMode(mode); }
        function setPreset(name: string): void { root.setPreset(name); }
        function setStrength(key: string, value: string): void { root.setStrength(key, value); }
        function apply(path: string): void { root.applyWallpaper(path, ""); }
        function applyOn(path: string, output: string): void { root.applyWallpaper(path, output); }
        function reapply(): void { root.reapply(); }
    }
}
