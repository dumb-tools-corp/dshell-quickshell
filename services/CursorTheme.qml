pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Discovers installed XCursor themes, optionally paints the active cursor theme
// with the current wallpaper/dtheme palette, and applies it live to Hyprland,
// GTK, and XCursor defaults.
Singleton {
    id: root

    readonly property string scriptPath: Quickshell.shellPath("scripts/cursor-theme.py")

    property var themes: []
    property bool loading: false
    property bool applying: false
    property string effectiveTheme: String(Quickshell.env("XCURSOR_THEME") || "Win11Concept-Light")
    property string paintedBodyColor: ""
    property string paintedOutlineColor: ""
    property string paintedAccentColor: ""
    property string themedPreviewPath: ""
    property string lastError: ""
    property bool _pendingApply: false
    property bool _initialized: false

    readonly property string selectedTheme: {
        const cfg = String(Config.cursorTheme || "").trim();
        if (cfg.length > 0 && cfg.indexOf("dshell-themed-cursor") !== 0) return cfg;
        const envT = String(Quickshell.env("XCURSOR_THEME") || "").trim();
        if (envT.length > 0 && envT.indexOf("dshell-themed-cursor") !== 0) return envT;
        if (Array.isArray(root.themes) && root.themes.length > 0 && root.themes[0] && root.themes[0].id) {
            return String(root.themes[0].id);
        }
        return "Win11Concept-Light";
    }

    readonly property int selectedSize: {
        const s = Math.round(Number(Config.cursorSize || 32));
        return Math.max(16, Math.min(64, isNaN(s) || s <= 0 ? 32 : s));
    }

    readonly property bool followTheme: !!Config.cursorFollowTheme
    readonly property string colorStyle: {
        const st = String(Config.cursorColorStyle || "accent").trim().toLowerCase();
        if (st === "surface" || st === "duo") return st;
        return "accent";
    }

    function _hex(c, fallback) {
        const s = String(c || "").trim();
        if (/^#[0-9a-fA-F]{6}$/.test(s)) return s;
        if (/^#[0-9a-fA-F]{8}$/.test(s)) return "#" + s.slice(3);
        return fallback || "#4688df";
    }

    function refreshThemes(forcePreviews) {
        if (listProc.running) return;
        root.loading = true;
        const cmd = ["python3", root.scriptPath, "list"];
        if (forcePreviews) cmd.push("--refresh");
        listProc.command = cmd;
        listTimeoutTimer.restart();
        listProc.running = true;
    }

    function selectTheme(themeId) {
        const clean = String(themeId || "").trim();
        if (!clean || clean.indexOf("dshell-themed-cursor") === 0) return;
        Config.set("cursorTheme", clean);
        scheduleApply(true);
    }

    function setFollowTheme(enabled) {
        const next = !!enabled;
        Config.set("cursorFollowTheme", next);
        scheduleApply(true);
    }

    function setColorStyle(style) {
        const st = String(style || "accent").trim().toLowerCase();
        const clean = (st === "surface" || st === "duo") ? st : "accent";
        Config.set("cursorColorStyle", clean);
        scheduleApply(true);
    }

    function setCursorSize(px) {
        const v = Math.max(16, Math.min(64, Math.round(Number(px) || 32)));
        Config.set("cursorSize", v);
        scheduleApply(true);
    }

    function scheduleApply(immediate) {
        if (immediate) {
            applyDebounce.stop();
            _runApply();
        } else {
            applyDebounce.restart();
        }
    }

    function _runApply() {
        if (applyProc.running) {
            root._pendingApply = true;
            return;
        }
        root.applying = true;
        root.lastError = "";

        const args = [
            "python3", root.scriptPath, "apply",
            "--theme", root.selectedTheme,
            "--size", String(root.selectedSize),
            "--style", root.colorStyle,
            "--palette-file", Quickshell.shellPath("palette.json"),
            "--primary", root._hex(Theme.primary, "#4688df"),
            "--secondary", root._hex(Theme.secondary, "#df8957"),
            "--background", root._hex(Theme.background, "#0a0a0a"),
            "--foreground", root._hex(Theme.foreground, "#f0f0f0"),
            "--surface", root._hex(Theme.surface, "#161616"),
            "--on-primary", root._hex(Theme.on_primary, "#fafafa"),
            "--mode", String(Theme.mode || "dark")
        ];
        if (root.followTheme) {
            args.push("--follow-theme");
        }

        applyProc.command = args;
        applyTimeoutTimer.restart();
        applyProc.running = true;
    }

    Timer {
        id: applyDebounce
        interval: 260
        repeat: false
        onTriggered: root._runApply()
    }

    Timer {
        id: listTimeoutTimer
        interval: 25000
        repeat: false
        onTriggered: {
            if (listProc.running) {
                listProc.running = false;
                root.loading = false;
                root.lastError = "Timed out scanning cursor themes";
            }
        }
    }

    Timer {
        id: applyTimeoutTimer
        interval: 30000
        repeat: false
        onTriggered: {
            if (applyProc.running) {
                applyProc.running = false;
                root.applying = false;
                root._pendingApply = false;
                root.lastError = "Timed out applying cursor theme";
            }
        }
    }

    Timer {
        id: bootSyncTimer
        interval: 650
        repeat: false
        onTriggered: {
            root._initialized = true;
            if (String(Config.cursorTheme || "").trim().length === 0) {
                root.refreshThemes(false);
            }
            if (root.followTheme || String(Config.cursorTheme || "").trim().length > 0) {
                root.scheduleApply(true);
            }
        }
    }

    Process {
        id: listProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                try {
                    const data = JSON.parse(String(text || "{}"));
                    if (data && data.ok && Array.isArray(data.themes)) {
                        root.themes = data.themes;
                        if (typeof data.themedPreview === "string" && data.themedPreview.length > 0) {
                            root.themedPreviewPath = data.themedPreview;
                        }
                        if (data.state && typeof data.state === "object") {
                            if (data.state.colors && typeof data.state.colors === "object") {
                                if (data.state.colors.body) root.paintedBodyColor = String(data.state.colors.body);
                                if (data.state.colors.outline) root.paintedOutlineColor = String(data.state.colors.outline);
                                if (data.state.colors.accent) root.paintedAccentColor = String(data.state.colors.accent);
                            }
                            if (root.followTheme && data.state.slot) {
                                root.effectiveTheme = String(data.state.slot);
                            }
                        }
                        if (!Config.cursorTheme || String(Config.cursorTheme).trim().length === 0) {
                            const envT = String(data.currentEnvTheme || "").trim();
                            if (envT.length > 0 && envT.indexOf("dshell-themed-cursor") !== 0) {
                                Config.cursorTheme = envT;
                            } else if (data.state && data.state.baseTheme) {
                                Config.cursorTheme = String(data.state.baseTheme);
                            } else if (data.themes.length > 0 && data.themes[0].id) {
                                Config.cursorTheme = String(data.themes[0].id);
                            }
                        }
                    }
                } catch (e) {
                    console.warn("CursorTheme: failed to parse theme list:", e);
                }
            }
        }
        onExited: (code) => {
            listTimeoutTimer.stop();
            root.loading = false;
            if (code !== 0) root.lastError = "Failed to scan installed cursor themes";
        }
    }

    Process {
        id: applyProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(String(text || "{}"));
                    if (data && data.ok) {
                        if (data.effectiveTheme) root.effectiveTheme = String(data.effectiveTheme);
                        if (data.followTheme && data.preview) {
                            root.themedPreviewPath = String(data.preview);
                        }
                        if (data.colors && typeof data.colors === "object") {
                            root.paintedBodyColor = String(data.colors.body || "");
                            root.paintedOutlineColor = String(data.colors.outline || "");
                            root.paintedAccentColor = String(data.colors.accent || "");
                        }
                        if (typeof Accessibility !== "undefined" && Accessibility.cursorSize !== root.selectedSize) {
                            Accessibility.cursorSize = root.selectedSize;
                        }
                    } else if (data && data.error) {
                        root.lastError = String(data.error);
                    }
                } catch (e) {
                    console.warn("CursorTheme: failed to parse apply output:", e);
                }
            }
        }
        onExited: (code) => {
            applyTimeoutTimer.stop();
            root.applying = false;
            if (code !== 0 && !root.lastError) {
                root.lastError = "Could not apply cursor theme";
            }
            if (root._pendingApply) {
                root._pendingApply = false;
                applyDebounce.restart();
            }
        }
    }

    Connections {
        target: Theme
        function onLastTextChanged() {
            if (root._initialized && root.followTheme) root.scheduleApply(false);
        }
        function onModeChanged() {
            if (root._initialized && root.followTheme) root.scheduleApply(false);
        }
    }

    Component.onCompleted: {
        bootSyncTimer.start();
    }
}
