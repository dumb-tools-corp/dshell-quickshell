pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Accessibility suite: screen magnifier (Hyprland cursor zoom), color-vision
// screen shaders, cursor size + shake-to-locate, mono audio downmix, and
// AT-SPI / Orca screen-reader opt-in. All Config keys are guarded so the
// service works before Wave 2 adds them to Config.qml / persistedKeys.
Singleton {
    id: root

    readonly property string scriptsDir: Quickshell.env("HOME") + "/.config/quickshell/scripts"
    readonly property string cursorTheme: String(Quickshell.env("XCURSOR_THEME") || "default")

    // ---- Screen magnifier ----
    property real zoomFactor: 1.0

    // ---- Color filters via Hyprland screen shaders ----
    property string colorFilter: "none" // none|deuteranopia|protanopia|tritanopia|grayscale|invert
    readonly property var colorFilters: ["none", "deuteranopia", "protanopia", "tritanopia", "grayscale", "invert"]
    property string _pendingColorFilter: ""
    property bool hyprshadeInstalled: false

    // ---- Cursor size & shake-to-locate ----
    property int cursorSize: 24
    property bool shakeCursorEnabled: false
    readonly property bool shakeCursorRunning: shakeProc.running

    // ---- Mono audio (PipeWire remap sink) ----
    property bool monoAudioEnabled: false
    property int _monoModuleId: -1

    // ---- Screen reader / AT-SPI opt-in ----
    property bool atSpiEnabled: false
    property bool orcaInstalled: false
    property bool orcaRunning: false

    function _cfg(key, fallback) {
        const v = Config[key];
        return v === undefined ? fallback : v;
    }

    function _setCfg(key, value) {
        if (typeof Config[key] !== "undefined" && typeof Config.set === "function")
            Config.set(key, value);
    }

    function _syncFromConfig() {
        const z = Number(root._cfg("a11yZoomFactor", NaN));
        if (!isNaN(z)) root.zoomFactor = Math.max(1.0, Math.min(4.0, z));
        else if (HyprSettings.cursorZoomFactor > 1.0) root.zoomFactor = Number(HyprSettings.cursorZoomFactor);

        const cf = String(root._cfg("a11yColorFilter", "none") || "none");
        root.colorFilter = root.colorFilters.indexOf(cf) >= 0 ? cf : "none";

        const cs = Number(root._cfg("a11yCursorSize", NaN));
        if (!isNaN(cs) && cs > 0) root.cursorSize = Math.max(12, Math.min(72, Math.round(cs)));

        root.shakeCursorEnabled = !!root._cfg("a11yShakeCursor", false);
        root.monoAudioEnabled = !!root._cfg("a11yMonoAudio", false);
        root.atSpiEnabled = !!root._cfg("a11yScreenReader", false);
    }

    function refreshStatus() {
        if (!probeProc.running) probeProc.running = true;
    }

    // ---- Magnifier ----
    function setZoom(val) {
        const v = Math.max(1.0, Math.min(4.0, Math.round((Number(val) || 1.0) * 20) / 20));
        root.zoomFactor = v;
        HyprSettings.cursorZoomFactor = v;
        Quickshell.execDetached(["hyprctl", "keyword", "cursor:zoom_factor", String(v)]);
        root._setCfg("a11yZoomFactor", v);
    }

    function zoomIn() { root.setZoom(root.zoomFactor + 0.25); }
    function zoomOut() { root.setZoom(root.zoomFactor - 0.25); }
    function zoomReset() { root.setZoom(1.0); }

    // ---- Color filters ----
    function _clearScreenShader() {
        if (root.hyprshadeInstalled) {
            Quickshell.execDetached(["hyprshade", "off"]);
        } else {
            Quickshell.execDetached(["hyprctl", "keyword", "decoration:screen_shader", "[[EMPTY]]"]);
        }
    }

    function setColorFilter(name) {
        const filter = String(name || "none");
        if (root.colorFilters.indexOf(filter) < 0) return;
        root.colorFilter = filter;
        root._setCfg("a11yColorFilter", filter);
        if (filter === "none") {
            root._clearScreenShader();
            Notify.status("Color filter off");
            return;
        }
        root._pendingColorFilter = filter;
        if (!ensureShadersProc.running) ensureShadersProc.running = true;
    }

    Process {
        id: ensureShadersProc
        command: ["python3", root.scriptsDir + "/ensure-a11y-shaders.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                const filter = root._pendingColorFilter;
                root._pendingColorFilter = "";
                if (!filter || filter === "none") return;
                let shaderPath = "";
                try {
                    const data = JSON.parse(String(text || ""));
                    if (data && data.shaders) shaderPath = String(data.shaders[filter] || "");
                } catch (e) {}
                if (root.hyprshadeInstalled) {
                    Quickshell.execDetached(["hyprshade", "on", filter]);
                } else if (shaderPath.length > 0) {
                    Quickshell.execDetached(["hyprctl", "keyword", "decoration:screen_shader", shaderPath]);
                } else {
                    Quickshell.execDetached([
                        "hyprctl", "keyword", "decoration:screen_shader",
                        Quickshell.env("HOME") + "/.config/hypr/shaders/" + filter + ".glsl"
                    ]);
                }
                Notify.status("Color filter: " + filter);
            }
        }
    }

    // ---- Cursor size & shake-to-locate ----
    function setCursorSize(sz) {
        const v = Math.max(12, Math.min(72, Math.round(Number(sz) || 24)));
        root.cursorSize = v;
        Quickshell.execDetached(["hyprctl", "setcursor", root.cursorTheme, String(v)]);
        root._setCfg("a11yCursorSize", v);
        if (root.shakeCursorEnabled) {
            shakeProc.running = false;
            shakeProc.command = [
                "python3", root.scriptsDir + "/shake-cursor.py",
                "--theme", root.cursorTheme, "--size", String(root.cursorSize)
            ];
            shakeProc.running = true;
        }
    }

    function setShakeCursor(on, silent) {
        root.shakeCursorEnabled = !!on;
        root._setCfg("a11yShakeCursor", root.shakeCursorEnabled);
        shakeProc.command = [
            "python3", root.scriptsDir + "/shake-cursor.py",
            "--theme", root.cursorTheme, "--size", String(root.cursorSize)
        ];
        if (root.shakeCursorEnabled) {
            if (!shakeProc.running) shakeProc.running = true;
        } else {
            shakeProc.running = false; // SIGTERM lets the script restore the cursor size
        }
        if (!silent) Notify.status(root.shakeCursorEnabled ? "Shake-to-locate on" : "Shake-to-locate off");
    }

    function toggleShakeCursor() { root.setShakeCursor(!root.shakeCursorEnabled, false); }

    Process {
        id: shakeProc
        command: ["python3", root.scriptsDir + "/shake-cursor.py"]
    }

    // ---- Mono audio ----
    function toggleMonoAudio() {
        if (root.monoAudioEnabled || root._monoModuleId >= 0) {
            monoUnloadProc.running = true;
        } else {
            monoLoadProc.running = true;
        }
    }

    Process {
        id: monoLoadProc
        command: ["pactl", "load-module", "module-remap-sink", "sink_name=dshell_mono", "channels=1", "channel_map=mono"]
        stdout: StdioCollector {
            onStreamFinished: {
                const n = parseInt(String(text || "").trim(), 10);
                root._monoModuleId = isNaN(n) ? -1 : n;
                root.monoAudioEnabled = true;
                root._setCfg("a11yMonoAudio", true);
                Notify.status("Mono audio on");
            }
        }
        onExited: (code) => {
            if (code !== 0) {
                root.monoAudioEnabled = false;
                Notify.status("Mono audio failed to start");
            }
        }
    }

    Process {
        id: monoUnloadProc
        command: ["pactl", "unload-module", root._monoModuleId >= 0 ? String(root._monoModuleId) : "module-remap-sink"]
        onExited: (code) => {
            const wasOn = root.monoAudioEnabled || root._monoModuleId >= 0;
            root._monoModuleId = -1;
            root.monoAudioEnabled = false;
            root._setCfg("a11yMonoAudio", false);
            if (wasOn) Notify.status(code === 0 ? "Mono audio off" : "Mono audio off (module may already be gone)");
        }
    }

    // ---- AT-SPI / Orca ----
    function setAtSpiEnabled(on) {
        root.atSpiEnabled = !!on;
        root._setCfg("a11yScreenReader", root.atSpiEnabled);
        atSpiWriteProc.command = [
            "sh", "-c",
            "f=\"$HOME/.config/environment.d/20-memory.conf\"; mkdir -p \"$(dirname \"$f\")\"; " +
            "tmp=$(mktemp); grep -v -E '^(NO_AT_BRIDGE|QT_ACCESSIBILITY)=' \"$f\" 2>/dev/null > \"$tmp\" || true; " +
            "printf 'NO_AT_BRIDGE=%s\\nQT_ACCESSIBILITY=%s\\n' \"$1\" \"$2\" >> \"$tmp\"; mv \"$tmp\" \"$f\"",
            "_", root.atSpiEnabled ? "0" : "1", root.atSpiEnabled ? "1" : "0"
        ];
        atSpiWriteProc.running = true;
        Notify.status(root.atSpiEnabled
            ? "AT-SPI enabled — restart the session for apps to pick it up"
            : "AT-SPI disabled — restart the session to apply");
    }

    Process {
        id: atSpiWriteProc
        command: ["true"]
    }

    function toggleOrca() {
        if (!root.orcaInstalled) {
            Notify.status("Orca not installed — sudo pacman -S orca");
            return;
        }
        if (root.orcaRunning) {
            Quickshell.execDetached(["sh", "-c", "pkill -x orca || true"]);
            root.orcaRunning = false;
            Notify.status("Orca stopped");
        } else {
            Quickshell.execDetached(["orca"]);
            root.orcaRunning = true;
            Notify.status("Orca launched");
        }
    }

    // ---- Environment probes (hyprshade / orca / mono sink) ----
    Process {
        id: probeProc
        command: [
            "sh", "-c",
            "printf 'hyprshade=%s\\n' \"$(command -v hyprshade >/dev/null 2>&1 && echo yes || echo no)\"; " +
            "printf 'orca=%s\\n' \"$(command -v orca >/dev/null 2>&1 && echo yes || echo no)\"; " +
            "printf 'orcaRunning=%s\\n' \"$(pgrep -x orca >/dev/null 2>&1 && echo yes || echo no)\"; " +
            "printf 'mono=%s\\n' \"$(command -v pactl >/dev/null 2>&1 && pactl list sinks short 2>/dev/null | grep -q dshell_mono && echo on || echo off)\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const parts = lines[i].split("=");
                    if (parts[0] === "hyprshade") root.hyprshadeInstalled = parts[1] === "yes";
                    else if (parts[0] === "orca") root.orcaInstalled = parts[1] === "yes";
                    else if (parts[0] === "orcaRunning") root.orcaRunning = parts[1] === "yes";
                    else if (parts[0] === "mono") root.monoAudioEnabled = parts[1] === "on";
                }
            }
        }
    }

    Connections {
        target: Config
        function onIsLoadedChanged() { if (Config.isLoaded) root._syncFromConfig(); }
    }

    Connections {
        target: HyprSettings
        function onCursorZoomFactorChanged() {
            const v = Number(HyprSettings.cursorZoomFactor) || 1.0;
            if (Math.abs(v - root.zoomFactor) > 0.001)
                root.zoomFactor = Math.max(1.0, Math.min(4.0, v));
        }
    }

    Component.onCompleted: {
        const envSize = parseInt(String(Quickshell.env("XCURSOR_SIZE") || ""), 10);
        if (!isNaN(envSize) && envSize > 0) root.cursorSize = Math.max(12, Math.min(72, envSize));
        root._syncFromConfig();
        root.refreshStatus();
        if (root.shakeCursorEnabled) root.setShakeCursor(true, true);
    }

    Component.onDestruction: {
        if (shakeProc.running) shakeProc.running = false;
    }
}
