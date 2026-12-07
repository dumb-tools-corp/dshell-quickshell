pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    readonly property string fontFamily: Config.fontFamily
    readonly property int fontSize: Math.max(10, Math.round(13 * Config.fontScale))
    readonly property int fontSizeSmall: Math.max(9, Math.round(11 * Config.fontScale))
    readonly property int fontSizeLarge: Math.max(12, Math.round(15 * Config.fontScale))
    function sf(px) { return Math.max(8, Math.round(Number(px) * Config.fontScale)); }
    readonly property int barHeight: Config.barHeight
    // Bar and popup geometry is driven by the user's persisted settings.
    readonly property int barRadius: Config.cornerRadius
    readonly property int barMargin: Config.barMargin
    readonly property int barMarginLeft: Config.barMarginLeft
    readonly property int barMarginRight: Config.barMarginRight
    // Fixed width of every icon module on the right (like Waybar)
    readonly property int moduleWidth: 31
    readonly property bool isBrutalist: Config.cornerRadius === 0
    readonly property int shapeNone: 0
    readonly property int shapeExtraSmall: Math.min(4, Config.cornerRadius)
    readonly property int shapeSmall: Math.min(8, Config.cornerRadius)
    readonly property int shapeMedium: Config.cornerRadius
    readonly property int shapeLarge: Config.cornerRadius
    readonly property int shapeExtraLarge: Config.cornerRadius
    readonly property int shapeFull: Config.cornerRadius > 0 ? 999 : 0
    readonly property int popupRadius: Config.cornerRadius
    readonly property int radiusLg: Config.cornerRadius
    readonly property int cardRadius: Config.cornerRadius
    readonly property int radiusMd: Config.cornerRadius
    readonly property int controlRadius: Config.cornerRadius
    readonly property int radiusSm: Math.min(6, Config.cornerRadius)
    readonly property int navRadius: Config.cornerRadius
    readonly property bool navAccentBar: true
    readonly property int trackRadius: Config.cornerRadius > 0 ? 999 : 0
    readonly property int toggleRadius: Config.cornerRadius > 0 ? 999 : 0
    readonly property int radiusPill: Config.cornerRadius > 0 ? 999 : 0
    readonly property int moduleRadius: Config.cornerRadius
    readonly property color popupBorderColor: isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.14)
    readonly property int popupBorderWidth: 1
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
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    function _runDtheme(args) {
        const cmd = [root.dthemeBin].concat(args || []);
        Quickshell.execDetached([
            "sh", "-c",
            "\"$@\" >/dev/null 2>&1; quickshell ipc call theme reload >/dev/null 2>&1 || true",
            "_"
        ].concat(cmd));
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

    function setPreset(name) {
        const p = String(name || "").trim();
        if (p.length === 0) return;
        root.inspiration = p;
        _runDtheme(["preset", "set", p]);
    }

    function setStrength(key, value) {
        const k = String(key || "").trim();
        if (k.length === 0) return;
        _runDtheme(["strength", "set", k, String(value)]);
    }

    function reapply() {
        _runDtheme(["apply"]);
    }

    function applyWallpaper(path, outputName) {
        const p = String(path || "").trim();
        if (p.length === 0) return;
        const out = String(outputName || "").trim();
        const isSingle = out.length > 0 && out.toLowerCase() !== "all";
        const primaryName = Quickshell.screens.length > 0 ? String(Quickshell.screens[0].name || "") : "";
        const updatePalette = !isSingle || out === primaryName;
        const script =
            "wp=\"$1\"; dt=\"$2\"; out=\"$3\"; run_dt=\"$4\"; " +
            "if ! pgrep -x awww-daemon >/dev/null 2>&1; then (awww-daemon >/dev/null 2>&1 &); sleep 0.25; fi; " +
            "if [ -n \"$out\" ]; then " +
            "  awww img -o \"$out\" \"$wp\" --transition-type grow --transition-pos 0.5,0.5 --transition-fps 60 --transition-duration 1.2 >/dev/null 2>&1; " +
            "else " +
            "  awww img \"$wp\" --transition-type grow --transition-pos 0.5,0.5 --transition-fps 60 --transition-duration 1.2 >/dev/null 2>&1; " +
            "fi; " +
            "if [ \"$run_dt\" = \"1\" ] && [ -x \"$dt\" ]; then \"$dt\" apply \"$wp\" >/dev/null 2>&1; fi";
        Quickshell.execDetached(["sh", "-c", script, "_", p, root.dthemeBin, isSingle ? out : "", updatePalette ? "1" : "0"]);
        if (updatePalette) root.activeWallpaperPath = p;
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

    // Single centralized per-output awww cache watcher shared by Theme, Bar, and DesktopFolderContrast.
    Variants {
        id: awwwScreenWatchers
        model: Quickshell.screens

        Scope {
            id: screenWatch
            required property var modelData
            readonly property string screenName: modelData ? String(modelData.name || "") : ""
            property string cachePath: ""

            Process {
                id: finder
                command: [
                    Config.helperBin,
                    "wallpaper-contrast",
                    "--cache-file",
                    screenWatch.screenName
                ]
                stdout: StdioCollector {
                    onStreamFinished: {
                        const p = String(text || "").trim();
                        if (p.length > 0 && p !== screenWatch.cachePath) {
                            screenWatch.cachePath = p;
                            if (screenWatch.screenName === root.primaryScreenName) {
                                root.awwwCachePath = p;
                            }
                        }
                    }
                }
            }

            FileView {
                id: cacheFile
                path: screenWatch.cachePath
                watchChanges: screenWatch.cachePath.length > 0
                printErrors: false
                onFileChanged: {
                    reload();
                    root._recordOutputWallpaper(screenWatch.screenName, "", true);
                }
                onLoaded: {
                    const raw = String(text() || "");
                    const m = raw.match(/\/[^\x00-\x1f\x7f]+/);
                    if (m && m[0]) {
                        root._recordOutputWallpaper(screenWatch.screenName, m[0].trim(), false);
                    }
                }
            }

            Connections {
                target: root
                function onAwwwReloadRequested() {
                    if (cacheFile.path.length > 0) cacheFile.reload();
                    else if (screenWatch.screenName.length > 0 && !finder.running) finder.running = true;
                }
            }

            Component.onCompleted: {
                if (screenWatch.screenName.length > 0) finder.running = true;
            }
        }
    }

    // Automatic sync of theme tokens, settings, wallpaper, and avatar to /var/lib/sddm-quickshell
    // (group-writable by wheel; no sudo needed) so the SDDM login screen always matches LockScreen.qml.
    Timer {
        id: sddmSyncTimer
        interval: 450
        repeat: false
        onTriggered: root.syncSddmAssets()
    }

    function scheduleSddmSync() {
        sddmSyncTimer.restart();
    }

    function _hexColor(c, fallback) {
        const s = String(c || "").trim();
        if (/^#[0-9a-fA-F]{6}$/.test(s)) return s;
        if (/^#[0-9a-fA-F]{8}$/.test(s)) return "#" + s.slice(3);
        return fallback || "#000000";
    }

    property bool _pendingSddmSync: false

    function syncSddmAssets() {
        if (sddmSyncProc.running) {
            root._pendingSddmSync = true;
            return;
        }
        const confLines = [
            "[General]",
            "background=/var/lib/sddm-quickshell/wallpaper",
            "avatar=/var/lib/sddm-quickshell/face",
            "fontFamily=" + String(Config.fontFamily || "JetBrainsMono Nerd Font"),
            "fontScale=" + String(Number(Config.fontScale || 1.0).toFixed(2)),
            "cornerRadius=" + String(Math.round(Number(Config.cornerRadius || 0))),
            "lockScreenAllowPowerActions=" + ((Config.lockScreenAllowPowerActions !== false) ? "true" : "false"),
            "mode=" + String(root.mode || "dark"),
            "inspiration=" + String(root.inspiration || "vercel-black"),
            "colorBackground=" + _hexColor(root.background, "#050505"),
            "colorForeground=" + _hexColor(root.foreground, "#ededed"),
            "colorSurface=" + _hexColor(root.surface, "#0a0a0a"),
            "colorOnSurface=" + _hexColor(root.on_surface, "#fafafa"),
            "colorSurfaceVariant=" + _hexColor(root.surface_variant, "#141414"),
            "colorOnSurfaceVariant=" + _hexColor(root.on_surface_variant, "#a1a1aa"),
            "colorPrimary=" + _hexColor(root.primary, "#4688df"),
            "colorOnPrimary=" + _hexColor(root.on_primary, "#fafafa"),
            "colorSecondary=" + _hexColor(root.secondary, "#df8957"),
            "colorOutline=" + _hexColor(root.outline, "#52525b"),
            "colorOutlineVariant=" + _hexColor(root.outline_variant, "#262626"),
            "colorError=" + _hexColor(root.error, "#eb413a"),
            "colorOnError=" + _hexColor(root.on_error, "#fafafa"),
            "colorWarning=" + _hexColor(root.warning, "#f2a420"),
            "colorOnWarning=" + _hexColor(root.on_warning, "#050505"),
            "colorSuccess=" + _hexColor(root.success, "#2ab94d")
        ];
        const confPayload = confLines.join("\n") + "\n";
        const wpPath = String(root.activeWallpaperPath || "").trim();
        const script =
            "DIR=/var/lib/sddm-quickshell; " +
            "if [ ! -d \"$DIR\" ] || [ ! -w \"$DIR\" ]; then exit 0; fi; " +
            "printf '%s' \"$1\" > \"$DIR/theme.conf.tmp\" && chmod 664 \"$DIR/theme.conf.tmp\" && mv -f \"$DIR/theme.conf.tmp\" \"$DIR/theme.conf\"; " +
            "if [ -n \"$2\" ] && [ -f \"$2\" ]; then " +
            "  if [ ! -f \"$DIR/wallpaper\" ] || ! cmp -s \"$2\" \"$DIR/wallpaper\"; then " +
            "    cp -f \"$2\" \"$DIR/wallpaper.tmp\" && chmod 664 \"$DIR/wallpaper.tmp\" && mv -f \"$DIR/wallpaper.tmp\" \"$DIR/wallpaper\"; " +
            "  fi; " +
            "fi; " +
            "if [ -f \"$HOME/.face\" ]; then " +
            "  if [ ! -f \"$DIR/face\" ] || ! cmp -s \"$HOME/.face\" \"$DIR/face\"; then " +
            "    cp -f \"$HOME/.face\" \"$DIR/face.tmp\" && chmod 664 \"$DIR/face.tmp\" && mv -f \"$DIR/face.tmp\" \"$DIR/face\"; " +
            "  fi; " +
            "fi";
        sddmSyncProc.command = ["sh", "-c", script, "_", confPayload, wpPath];
        sddmSyncProc.running = true;
    }

    Process {
        id: sddmSyncProc
        onExited: {
            if (root._pendingSddmSync) {
                root._pendingSddmSync = false;
                root.syncSddmAssets();
            }
        }
    }

    Connections {
        target: Config
        function onFontFamilyChanged() { root.scheduleSddmSync(); }
        function onFontScaleChanged() { root.scheduleSddmSync(); }
        function onCornerRadiusChanged() { root.scheduleSddmSync(); }
        function onLockScreenAllowPowerActionsChanged() { root.scheduleSddmSync(); }
    }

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
