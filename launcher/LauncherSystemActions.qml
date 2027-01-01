import QtQuick
import Quickshell
import Quickshell.Io
import "LauncherHelpers.js" as Helpers
import ".."

// Process execution, terminal wrapping, scoped app launching, Hyprland window tracking,
// and refocus + terminal-aware paste (with optional cliphist skipHistory cleanup for emojis).
Item {
    id: sys

    property string terminal: Config.terminalCmd || "ghostty"
    property string homeDir: Quickshell.env("HOME")
    property string dsearchBin: "dsearch"
    property var pdfViewerCmd: []
    property var editorCmd: ["nvim", "+{line}", "{file}"]
    property bool editorInTerminal: Config.launcherEditorInTerminal

    property string previousWindowAddress: ""
    property string previousWindowClass: ""
    property var openWindows: []
    property int presentGeneration: 0
    property string pendingPasteText: ""
    property bool pendingPasteSkipHistory: false
    readonly property bool pasteBusy: pasteTimer.running

    signal windowsUpdated()

    Component {
        id: capComp
        Process {
            id: cap
            property var cb: null
            property string outText: ""
            property string errText: ""
            property int exitCodeVal: 0
            property bool outDone: false
            property bool errDone: false
            property bool exitedDone: false
            property bool cbFired: false

            function maybeFinish() {
                if (cbFired || !exitedDone || !outDone || !errDone) return;
                cbFired = true;
                if (cap.cb) cap.cb(outText, exitCodeVal, errText);
                cap.destroy(500);
            }

            property Timer finishFallbackTimer: Timer {
                id: finishFallback
                interval: 300
                repeat: false
                onTriggered: {
                    cap.outDone = true;
                    cap.errDone = true;
                    cap.maybeFinish();
                }
            }

            stdout: StdioCollector {
                onStreamFinished: {
                    cap.outText = text;
                    cap.outDone = true;
                    cap.maybeFinish();
                }
            }
            stderr: StdioCollector {
                onStreamFinished: {
                    cap.errText = text;
                    if (text && text.trim().length > 0) {
                        console.warn("launcher process stderr:", text.trim());
                    }
                    cap.errDone = true;
                    cap.maybeFinish();
                }
            }
            onExited: (code) => {
                cap.exitCodeVal = code;
                cap.exitedDone = true;
                cap.maybeFinish();
                if (!cap.cbFired) finishFallback.start();
            }
        }
    }

    function runCapture(cmd, cb) {
        return capComp.createObject(sys, { command: cmd, cb: cb, running: true });
    }

    function sh(script, args) {
        Quickshell.execDetached(["sh", "-c", script, "_"].concat(args || []));
    }

    function terminalBaseName() {
        const raw = String(sys.terminal || "ghostty").trim();
        const slash = raw.lastIndexOf("/");
        return (slash >= 0 ? raw.slice(slash + 1) : raw).toLowerCase();
    }

    function terminalExecArgs(argv) {
        const t = String(sys.terminal || "ghostty").trim() || "ghostty";
        const base = terminalBaseName();
        if (base === "wezterm") return [t, "start", "--"].concat(argv);
        if (base === "kitty") return [t, "--"].concat(argv);
        return [t, "-e"].concat(argv);
    }

    function terminalDirArgs(dirPath) {
        const t = String(sys.terminal || "ghostty").trim() || "ghostty";
        const base = terminalBaseName();
        const d = String(dirPath || sys.homeDir);
        if (base === "ghostty") return [t, "--working-directory=" + d];
        if (base === "kitty") return [t, "--directory", d];
        if (base === "foot" || base === "alacritty") return [t, "--working-directory", d];
        if (base === "wezterm") return [t, "start", "--cwd", d];
        return ["sh", "-c", "cd \"$1\" && exec \"$2\"", "_", d, t];
    }

    // Strip Quickshell-only service env vars (especially QT_QUICK_BACKEND=software,
    // which crashes GPU/Skia QtQuick apps like Scrivano) before launching child apps.
    readonly property var _scrubEnvArgs: [
        "env",
        "-u", "QT_QUICK_BACKEND",
        "-u", "QSG_RENDER_LOOP",
        "-u", "QT_LOGGING_RULES",
        "-u", "MALLOC_CONF",
        "-u", "MALLOC_TRIM_THRESHOLD_",
        "-u", "MEMORY_PRESSURE_WATCH",
        "-u", "MEMORY_PRESSURE_WRITE",
        "--"
    ]

    function _cleanDesktopArgs(args) {
        const cleaned = [];
        for (let i = 0; i < args.length; i++) {
            const tok = String(args[i] || "");
            if (tok === "%u" || tok === "%U" || tok === "%f" || tok === "%F"
                    || tok === "%i" || tok === "%c" || tok === "%k"
                    || tok === "@@" || tok === "@@u") continue;
            cleaned.push(tok);
        }
        return cleaned;
    }

    function spawnScoped(args, workDir) {
        if (!args || args.length === 0) return;
        const cleaned = _cleanDesktopArgs(args);
        if (cleaned.length === 0) return;
        const isFlatpak = cleaned.some(a => {
            const s = String(a || "").toLowerCase();
            return s === "flatpak" || s.endsWith("/flatpak");
        });
        const isAppImage = cleaned.some(a => /\.appimage$/i.test(String(a || "")));
        if (isFlatpak) {
            const fpCmd = [
                "sh", "-c",
                "if [ -n \"$XDG_RUNTIME_DIR\" ] && [ -d \"$XDG_RUNTIME_DIR/.flatpak-helper\" ]; then " +
                "  _fp_ok=0; for _fp_p in \"$XDG_RUNTIME_DIR/.flatpak-helper\"/pkcs11-flatpak-*; do [ -e \"$_fp_p\" ] && _fp_ok=1 && break; done; " +
                "  [ \"$_fp_ok\" -eq 1 ] || systemctl --user restart flatpak-session-helper.service >/dev/null 2>&1 || true; " +
                "fi; exec \"$@\"",
                "_"
            ];
            for (let i = 0; i < _scrubEnvArgs.length; i++) fpCmd.push(_scrubEnvArgs[i]);
            for (let i = 0; i < cleaned.length; i++) fpCmd.push(cleaned[i]);
            Quickshell.execDetached(fpCmd);
            return;
        }
        if (isAppImage) {
            const direct = [];
            for (let i = 0; i < _scrubEnvArgs.length; i++) direct.push(_scrubEnvArgs[i]);
            for (let i = 0; i < cleaned.length; i++) direct.push(cleaned[i]);
            Quickshell.execDetached(direct);
            return;
        }
        const cmd = ["systemd-run", "--user", "--scope", "--slice=app.slice", "--collect"];
        if (workDir && String(workDir).length > 0) cmd.push("--working-directory=" + String(workDir));
        cmd.push("--");
        for (let i = 0; i < _scrubEnvArgs.length; i++) cmd.push(_scrubEnvArgs[i]);
        for (let i = 0; i < cleaned.length; i++) cmd.push(cleaned[i]);
        Quickshell.execDetached(cmd);
    }

    function openUrl(u) {
        const s = String(u || "").trim();
        if (!s) return;
        const shellDocsPrefix = "file://" + Quickshell.shellPath("");
        if (!/^https?:\/\//i.test(s) && s.indexOf(shellDocsPrefix) !== 0) {
            console.warn("launcher: blocked non-http(s) URL:", s);
            return;
        }
        sys.openFile(s);
    }

    function openFile(p) {
        if (!p) return;
        const target = String(p);
        if (/\.appimage$/i.test(target) && !/^https?:\/\//i.test(target)) {
            Quickshell.execDetached(
                _scrubEnvArgs.concat([
                    "sh", "-c",
                    "if [ -x \"$1\" ]; then exec \"$1\"; elif command -v gio >/dev/null 2>&1; then exec gio open -- \"$1\"; else exec xdg-open \"$1\"; fi",
                    "_", target
                ])
            );
            return;
        }
        sys.spawnScoped([
            "sh", "-c",
            'if command -v gio >/dev/null 2>&1; then exec gio open -- "$1"; else exec xdg-open "$1"; fi',
            "_", target
        ]);
    }

    function ocrImageFile(filePath, math) {
        if (!filePath) return;
        const args = [sys.dsearchBin, "ocr", "file", String(filePath)];
        if (sys.previousWindowAddress) args.push("--window", sys.previousWindowAddress);
        if (math) args.push("--math");
        Quickshell.execDetached(args);
    }

    function openInNeovim(filePath, line) {
        if (!filePath) return;
        const ln = Number(line) > 0 ? Number(line) : 1;
        const cmd = ln > 1 ? ["nvim", "+" + ln, "--", String(filePath)] : ["nvim", "--", String(filePath)];
        sys.spawnScoped(sys.editorInTerminal ? sys.terminalExecArgs(cmd) : cmd);
    }

    function openAtMatch(p, jump) {
        const pathStr = String(p || "");
        const cmd = Helpers.buildJumpSpawnCmd(pathStr, jump, sys.pdfViewerCmd, sys.editorCmd, sys.editorInTerminal, sys.terminalExecArgs);
        if (cmd) sys.spawnScoped(cmd);
        else sys.openFile(pathStr);
    }

    function showInFolder(filePath) {
        if (!filePath) return;
        Quickshell.execDetached([Config.helperBin, "show-in-folder", String(filePath)]);
    }

    function resolveDesktopPath(id, callback) {
        const raw = String(id || "").trim();
        if (!raw) { if (callback) callback(""); return; }
        const file = raw.endsWith(".desktop") ? raw : (raw + ".desktop");
        const script =
            "for d in \"$HOME/.local/share/applications\" " +
            "\"$HOME/.local/share/flatpak/exports/share/applications\" " +
            "\"/var/lib/flatpak/exports/share/applications\" " +
            "\"/usr/local/share/applications\" " +
            "\"/usr/share/applications\"; do " +
            "  if [ -f \"$d/$1\" ]; then printf '%s' \"$d/$1\"; exit 0; fi; " +
            "done; " +
            "IFS=':'; for base in $XDG_DATA_DIRS; do " +
            "  [ -n \"$base\" ] && [ -f \"$base/applications/$1\" ] && { printf '%s' \"$base/applications/$1\"; exit 0; }; " +
            "done; unset IFS; " +
            "found=$(find \"$HOME/.local/share/applications\" /usr/share/applications /var/lib/flatpak/exports/share/applications -maxdepth 3 -name \"$1\" 2>/dev/null | head -n1); " +
            "[ -n \"$found\" ] && printf '%s' \"$found\"";
        runCapture(["sh", "-c", script, "_", file], function (out, code) {
            const p = String(out || "").trim();
            if (callback) callback(p);
        });
    }

    function copyDesktopPath(id) {
        const file = id.endsWith(".desktop") ? id : (id + ".desktop");
        const script =
            "for d in \"$HOME/.local/share/applications\" " +
            "\"$HOME/.local/share/flatpak/exports/share/applications\" " +
            "\"/var/lib/flatpak/exports/share/applications\" " +
            "\"/usr/local/share/applications\" " +
            "\"/usr/share/applications\"; do " +
            "  if [ -f \"$d/$1\" ]; then printf '%s' \"$d/$1\" | wl-copy; exit 0; fi; " +
            "done; " +
            "found=$(find /usr/share/applications \"$HOME/.local/share/applications\" -name \"$1\" 2>/dev/null | head -n1); " +
            "[ -n \"$found\" ] && printf '%s' \"$found\" | wl-copy || printf '%s' \"$1\" | wl-copy";
        sh(script, [file]);
    }

    function syncFromShellState(shellState) {
        if (!shellState) return false;
        const clients = shellState.dockClients;
        if (!Array.isArray(clients) || clients.length === 0) return false;
        const list = [];
        for (let i = 0; i < clients.length; i++) {
            const c = clients[i];
            if (!c || !c.address) continue;
            list.push({
                address: String(c.address),
                title: String(c.title || c.className || "Window"),
                className: String(c.className || ""),
                initialClass: String(c.initialClass || ""),
                wsId: Number(c.wsId) || 0,
                wsName: String(c.wsName || ""),
                minimized: !!c.minimized,
                focusHistoryID: (c.focusHistoryID !== undefined && c.focusHistoryID !== null) ? Number(c.focusHistoryID) : 999
            });
        }
        list.sort((a, b) => a.focusHistoryID - b.focusHistoryID);
        sys.openWindows = list;
        const activeAddr = String(shellState.activeWindowAddress || "");
        let matched = null;
        if (activeAddr) {
            for (let i = 0; i < list.length; i++) {
                if (list[i].address === activeAddr) { matched = list[i]; break; }
            }
        }
        if (!matched && list.length > 0) matched = list[0];
        if (matched) {
            sys.previousWindowAddress = matched.address;
            sys.previousWindowClass = matched.className || matched.initialClass || "";
        }
        return true;
    }

    function captureActiveWindow() {
        const request = ++sys.presentGeneration;
        runCapture(["hyprctl", "-j", "activewindow"], function (raw, code) {
            if (request !== sys.presentGeneration) return;
            if (code !== 0) return;
            try {
                const active = JSON.parse(raw);
                sys.previousWindowAddress = active && active.address ? String(active.address) : "";
                sys.previousWindowClass = active ? String(active.class || active.initialClass || "") : "";
            } catch (e) {
                sys.previousWindowAddress = "";
                sys.previousWindowClass = "";
            }
        });
    }

    function refreshOpenWindows() {
        runCapture(["hyprctl", "clients", "-j"], function (raw, code) {
            if (code !== 0) return;
            try {
                const arr = JSON.parse(raw);
                if (!Array.isArray(arr)) return;
                const list = [];
                for (let i = 0; i < arr.length; i++) {
                    const c = arr[i];
                    if (!c || !c.mapped || !c.address || c.address === "0x0") continue;
                    const wsName = c.workspace ? String(c.workspace.name || c.workspace.id || "") : "";
                    const isMin = wsName === "special:minimized";
                    if (c.hidden && !isMin) continue;
                    list.push({
                        address: String(c.address),
                        title: String(c.title || c.initialTitle || c.class || "Window"),
                        className: String(c.class || ""),
                        initialClass: String(c.initialClass || ""),
                        wsId: c.workspace ? (Number(c.workspace.id) || 0) : 0,
                        wsName: wsName,
                        minimized: isMin,
                        focusHistoryID: (c.focusHistoryID !== undefined && c.focusHistoryID !== null) ? Number(c.focusHistoryID) : 999
                    });
                }
                list.sort((a, b) => a.focusHistoryID - b.focusHistoryID);
                sys.openWindows = list;
                if (!sys.previousWindowAddress && list.length > 0) {
                    sys.previousWindowAddress = list[0].address;
                    sys.previousWindowClass = list[0].className || list[0].initialClass || "";
                }
                sys.windowsUpdated();
            } catch (e) {}
        });
    }

    function focusWindow(address, minimized) {
        const addr = String(address || "").replace(/[^0-9a-fxA-FX]/g, "");
        if (!addr) return;
        if (minimized) {
            sh(
                "hyprctl eval \"if hypr_floating_layout and hypr_floating_layout.restore_minimized then hypr_floating_layout.restore_minimized('$1') end\" >/dev/null 2>&1 || " +
                "hyprctl dispatch focuswindow \"address:$1\" >/dev/null 2>&1 || true",
                [addr]
            );
        } else {
            sh(
                "hyprctl dispatch focuswindow \"address:$1\" >/dev/null 2>&1 || " +
                "hyprctl eval \"hl.dispatch(hl.dsp.focus({ window = 'address:$1' }))\" >/dev/null 2>&1 || true",
                [addr]
            );
        }
    }

    function closeWindow(address) {
        const addr = String(address || "").replace(/[^0-9a-fxA-FX]/g, "");
        if (!addr) return;
        sh(
            "hyprctl dispatch closewindow \"address:$1\" >/dev/null 2>&1 || " +
            "hyprctl eval \"hl.dispatch(hl.dsp.window.close({ window = 'address:$1' }))\" >/dev/null 2>&1 || true",
            [addr]
        );
        sys.openWindows = (sys.openWindows || []).filter(w => w.address !== address);
        sys.windowsUpdated();
    }

    function schedulePaste(text, skipHistory) {
        const content = String(text || "");
        if (!content.length) return false;
        sys.pendingPasteText = content;
        sys.pendingPasteSkipHistory = !!skipHistory;
        pasteTimer.restart();
        return true;
    }

    Timer {
        id: pasteTimer
        interval: 220
        repeat: false
        onTriggered: {
            const text = sys.pendingPasteText;
            const skipHist = sys.pendingPasteSkipHistory;
            const address = String(sys.previousWindowAddress || "").replace(/[^0-9a-fxA-FX]/g, "");
            const isTerm = Helpers.isTerminalClass(sys.previousWindowClass);
            const pasteCmd = isTerm ? "wtype -M ctrl -M shift v -m shift -m ctrl" : "wtype -M ctrl v -m ctrl";
            sys.pendingPasteText = "";
            sys.pendingPasteSkipHistory = false;
            if (!text.length) return;
            const cleanup = skipHist
                ? "; sleep 0.18; first=$(cliphist list 2>/dev/null | head -n 1); tab=$(printf '\\t'); if [ -n \"$first\" ] && [ \"${first#*\"$tab\"}\" = \"$2\" ]; then printf '%s\\n' \"$first\" | cliphist delete >/dev/null 2>&1 || true; fi"
                : "";
            sys.sh(
                "printf '%s' \"$2\" | wl-copy --type 'text/plain;charset=utf-8'; " +
                "if [ -n \"$1\" ]; then " +
                "  hyprctl dispatch focuswindow \"address:$1\" >/dev/null 2>&1 || " +
                "  hyprctl eval \"hl.dispatch(hl.dsp.focus({ window = 'address:$1' }))\" >/dev/null 2>&1 || true; " +
                "fi; " +
                "sleep 0.18; " + pasteCmd + cleanup,
                [address, text]
            );
        }
    }
}
