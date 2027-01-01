pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Accessibility suite: screen magnifier (Hyprland cursor zoom via hl.config),
// color-vision screen shaders (via hl.config decoration.screen_shader),
// cursor size + shake-to-locate, mono audio downmix (routed to default sink),
// reduced motion, and AT-SPI / Orca screen-reader opt-in.
Singleton {
    id: root

    readonly property string scriptsDir: Quickshell.env("HOME") + "/.config/quickshell/scripts"
    readonly property string cursorTheme: (typeof CursorTheme !== "undefined" && CursorTheme.effectiveTheme.length > 0)
        ? CursorTheme.effectiveTheme
        : String(Quickshell.env("XCURSOR_THEME") || "default")

    // ---- Screen magnifier ----
    property real zoomFactor: 1.0

    // ---- Color filters via Hyprland screen shaders ----
    property string colorFilter: "none" // none|deuteranopia|protanopia|tritanopia|grayscale|invert
    readonly property var colorFilters: ["none", "deuteranopia", "protanopia", "tritanopia", "grayscale", "invert"]
    property string _pendingColorFilter: ""
    property bool hyprshadeInstalled: false

    // ---- Cursor size & shake-to-locate ----
    property int cursorSize: 32
    property bool shakeCursorEnabled: false
    readonly property bool shakeCursorRunning: shakeProc.running

    // ---- Mono audio (PipeWire remap sink + active stream routing) ----
    property bool monoAudioEnabled: false
    property int _monoModuleId: -1
    property string _prevDefaultSink: ""

    // ---- Screen reader / AT-SPI opt-in ----
    property bool atSpiEnabled: false
    property bool orcaInstalled: false
    property bool orcaRunning: false

    function _luaQuote(val) {
        return "\"" + String(val || "").replace(/\\/g, "\\\\").replace(/"/g, "\\\"") + "\"";
    }

    function _hyprEvalConfig(expr) {
        Quickshell.execDetached(["hyprctl", "eval", expr]);
    }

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

        const cs = Number(root._cfg("cursorSize", NaN));
        if (!isNaN(cs) && cs > 0) root.cursorSize = Math.max(16, Math.min(64, Math.round(cs)));

        root.shakeCursorEnabled = !!root._cfg("a11yShakeCursor", false);
        root.monoAudioEnabled = !!root._cfg("a11yMonoAudio", false);
        root.atSpiEnabled = !!root._cfg("a11yScreenReader", false);
    }

    function refreshStatus() {
        if (!probeProc.running) probeProc.running = true;
    }

    // ---- Magnifier (Hyprland 0.57 Lua hl.config) ----
    function setZoom(val) {
        const v = Math.max(1.0, Math.min(4.0, Math.round((Number(val) || 1.0) * 20) / 20));
        root.zoomFactor = v;
        HyprSettings.cursorZoomFactor = v;
        root._hyprEvalConfig("hl.config({ cursor = { zoom_factor = " + v.toFixed(2) + " } })");
        root._setCfg("a11yZoomFactor", v);
    }

    function zoomIn() { root.setZoom(root.zoomFactor + 0.25); }
    function zoomOut() { root.setZoom(root.zoomFactor - 0.25); }
    function zoomReset() { root.setZoom(1.0); }

    // ---- Reduced Motion (shell transitions + Hyprland animations) ----
    function setReducedMotion(on) {
        const enabled = !!on;
        Config.set("reducedMotion", enabled);
        root._hyprEvalConfig("hl.config({ animations = { enabled = " + (!enabled ? "true" : "false") + " } })");
        Notify.status(enabled ? "Reduced motion enabled" : "Reduced motion disabled");
    }

    // ---- Color filters (Hyprland 0.57 GLSL 300 es screen_shader via hl.config) ----
    function _clearScreenShader() {
        if (root.hyprshadeInstalled) {
            Quickshell.execDetached(["hyprshade", "off"]);
        }
        root._hyprEvalConfig('hl.config({ decoration = { screen_shader = "" } })');
    }

    function _applyShaderPath(shaderPath) {
        const p = String(shaderPath || "").trim();
        if (!p) {
            root._clearScreenShader();
            return;
        }
        root._hyprEvalConfig("hl.config({ decoration = { screen_shader = " + root._luaQuote(p) + " } })");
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
                if (!shaderPath) {
                    shaderPath = Quickshell.env("HOME") + "/.config/hypr/shaders/" + filter + ".glsl";
                }
                root._applyShaderPath(shaderPath);
                Notify.status("Color filter: " + filter);
            }
        }
    }

    // ---- Cursor size & shake-to-locate ----
    function setCursorSize(sz) {
        const v = Math.max(16, Math.min(64, Math.round(Number(sz) || 32)));
        root.cursorSize = v;
        if (typeof CursorTheme !== "undefined" && typeof CursorTheme.setCursorSize === "function") {
            CursorTheme.setCursorSize(v);
        } else {
            Quickshell.execDetached(["hyprctl", "setcursor", root.cursorTheme, String(v)]);
        }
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

    onCursorThemeChanged: {
        if (root.shakeCursorEnabled && shakeProc.running) {
            shakeProc.running = false;
            shakeProc.command = [
                "python3", root.scriptsDir + "/shake-cursor.py",
                "--theme", root.cursorTheme, "--size", String(root.cursorSize)
            ];
            shakeProc.running = true;
        }
    }

    Process {
        id: shakeProc
        command: ["python3", root.scriptsDir + "/shake-cursor.py"]
    }

    // ---- Mono audio (creates remap sink, sets it default, routes active streams) ----
    function toggleMonoAudio() {
        if (root.monoAudioEnabled || root._monoModuleId >= 0) {
            monoUnloadProc.running = true;
        } else {
            monoLoadProc.running = true;
        }
    }

    Process {
        id: monoLoadProc
        command: [
            "sh", "-c",
            "PREV=$(pactl get-default-sink 2>/dev/null || true); " +
            "if [ \"$PREV\" = 'dshell_mono' ]; then PREV=''; fi; " +
            "if ! pactl list sinks short 2>/dev/null | grep -q dshell_mono; then " +
            "  if [ -n \"$PREV\" ]; then " +
            "    MOD=$(pactl load-module module-remap-sink sink_name=dshell_mono master=\"$PREV\" channels=1 channel_map=mono 2>/dev/null); " +
            "  else " +
            "    MOD=$(pactl load-module module-remap-sink sink_name=dshell_mono channels=1 channel_map=mono 2>/dev/null); " +
            "  fi; " +
            "else MOD=0; fi; " +
            "pactl set-default-sink dshell_mono 2>/dev/null && " +
            "for inp in $(pactl list short sink-inputs 2>/dev/null | awk '{print $1}'); do " +
            "  pactl move-sink-input \"$inp\" dshell_mono 2>/dev/null || true; " +
            "done; " +
            "printf '%s|%s\\n' \"${MOD:-0}\" \"$PREV\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const line = String(text || "").trim().split(/\r?\n/)[0] || "";
                const parts = line.split("|");
                const n = parseInt(parts[0] || "", 10);
                root._monoModuleId = isNaN(n) ? 0 : n;
                if (parts[1] && parts[1].trim().length > 0) root._prevDefaultSink = parts[1].trim();
                root.monoAudioEnabled = true;
                root._setCfg("a11yMonoAudio", true);
                Notify.status("Mono audio enabled");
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
        command: [
            "sh", "-c",
            "PREV=\"$1\"; " +
            "if [ -z \"$PREV\" ] || ! pactl list sinks short 2>/dev/null | awk '{print $2}' | grep -qx \"$PREV\"; then " +
            "  PREV=$(pactl list sinks short 2>/dev/null | awk '$2 != \"dshell_mono\" {print $2; exit}'); " +
            "fi; " +
            "if [ -n \"$PREV\" ]; then " +
            "  pactl set-default-sink \"$PREV\" 2>/dev/null || true; " +
            "  for inp in $(pactl list short sink-inputs 2>/dev/null | awk '{print $1}'); do " +
            "    pactl move-sink-input \"$inp\" \"$PREV\" 2>/dev/null || true; " +
            "  done; " +
            "fi; " +
            "pactl unload-module module-remap-sink 2>/dev/null || true",
            "_", root._prevDefaultSink
        ]
        onExited: {
            const wasOn = root.monoAudioEnabled || root._monoModuleId >= 0;
            root._monoModuleId = -1;
            root.monoAudioEnabled = false;
            root._setCfg("a11yMonoAudio", false);
            if (wasOn) Notify.status("Mono audio disabled");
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
            ? "AT-SPI enabled — restart session to apply"
            : "AT-SPI disabled — restart session to apply");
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

    // ---- Environment probes (hyprshade / orca / mono sink / active shader) ----
    Process {
        id: probeProc
        command: [
            "sh", "-c",
            "printf 'hyprshade=%s\\n' \"$(command -v hyprshade >/dev/null 2>&1 && echo yes || echo no)\"; " +
            "printf 'orca=%s\\n' \"$(command -v orca >/dev/null 2>&1 && echo yes || echo no)\"; " +
            "printf 'orcaRunning=%s\\n' \"$(pgrep -x orca >/dev/null 2>&1 && echo yes || echo no)\"; " +
            "printf 'mono=%s\\n' \"$(command -v pactl >/dev/null 2>&1 && [ \"$(pactl get-default-sink 2>/dev/null)\" = 'dshell_mono' ] && echo on || echo off)\""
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
        function onIsLoadedChanged() {
            if (Config.isLoaded) {
                root._syncFromConfig();
                if (root.colorFilter !== "none") root.setColorFilter(root.colorFilter);
                if (root.zoomFactor > 1.0) root.setZoom(root.zoomFactor);
            }
        }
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
        if (!isNaN(envSize) && envSize > 0) root.cursorSize = Math.max(16, Math.min(64, envSize));
        root._syncFromConfig();
        root.refreshStatus();
        if (root.shakeCursorEnabled) root.setShakeCursor(true, true);
    }
}
