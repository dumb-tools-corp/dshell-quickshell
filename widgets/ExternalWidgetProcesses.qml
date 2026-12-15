import QtQuick
import Quickshell
import Quickshell.Io

// Process & clipboard bridge for ExternalWidgetHost (concurrent JSON IPC bridges,
// clipboard writers, and systemd-scoped detached launcher).
Item {
    id: procs
    visible: false
    width: 0
    height: 0

    // ---- Concurrent JSON-process bridge component (never drops overlapping requests) ----
    Component {
        id: jsonProcComp
        Process {
            id: dynProc
            property var callback: null
            property string errLabel: "bridge"
            property bool _streamHandled: false
            property int _exitCode: 0
            property Timer _cleanupFallback: Timer {
                interval: 80
                repeat: false
                onTriggered: {
                    if (dynProc._streamHandled) return;
                    const cb = dynProc.callback;
                    dynProc.callback = null;
                    if (typeof cb === "function") {
                        cb({ ok: false, error: dynProc.errLabel + " exited with code " + dynProc._exitCode });
                    }
                    dynProc.destroy();
                }
            }
            stdout: StdioCollector {
                onStreamFinished: {
                    dynProc._streamHandled = true;
                    dynProc._cleanupFallback.stop();
                    const cb = dynProc.callback;
                    dynProc.callback = null;
                    if (typeof cb === "function") {
                        try {
                            cb(JSON.parse(String(text || "{}")));
                        } catch (e) {
                            cb({ ok: false, error: "Invalid " + dynProc.errLabel + " response" });
                        }
                    }
                    dynProc.destroy();
                }
            }
            onExited: (code) => {
                dynProc._exitCode = code;
                if (!dynProc._streamHandled) {
                    dynProc._cleanupFallback.start();
                }
            }
        }
    }

    function spawnJsonBridge(cmd, errLabel, callback) {
        const proc = jsonProcComp.createObject(procs, {
            command: cmd,
            callback: callback,
            errLabel: errLabel
        });
        if (!proc) {
            if (typeof callback === "function") {
                callback({ ok: false, error: "Failed to spawn " + errLabel + " process" });
            }
            return false;
        }
        proc.running = true;
        return true;
    }

    Process {
        id: clipProc
        command: ["sh", "-c", "printf '%s' \"$QS_CLIP\" | wl-copy"]
        onExited: clipProc.environment = ({})
    }

    Process {
        id: clipSensitiveProc
        command: ["sh", "-c", "printf '%s' \"$QS_CLIP\" | wl-copy --sensitive -n"]
        onExited: clipSensitiveProc.environment = ({})
    }

    function copy(text) {
        const s = String(text || "");
        if (!s) return false;
        if (clipProc.running) clipProc.running = false;
        clipProc.environment = { QS_CLIP: s };
        clipProc.running = true;
        return true;
    }

    function copySensitive(text) {
        const s = String(text || "");
        if (!s) return false;
        if (clipSensitiveProc.running) clipSensitiveProc.running = false;
        clipSensitiveProc.environment = { QS_CLIP: s };
        clipSensitiveProc.running = true;
        return true;
    }

    function spawnScoped(argv) {
        if (!Array.isArray(argv) || argv.length === 0) return;
        const first = String(argv[0] || "");
        if (first === "quickshell" || first === "qs") {
            Quickshell.execDetached(argv);
            return;
        }
        const cmd = [
            "systemd-run", "--user", "--scope", "--slice=app.slice", "--collect", "--",
            "env",
            "-u", "QT_QUICK_BACKEND",
            "-u", "QSG_RENDER_LOOP",
            "-u", "QT_LOGGING_RULES",
            "-u", "MALLOC_CONF",
            "-u", "MALLOC_TRIM_THRESHOLD_",
            "-u", "MEMORY_PRESSURE_WATCH",
            "-u", "MEMORY_PRESSURE_WRITE",
            "--"
        ];
        for (let i = 0; i < argv.length; i++) cmd.push(String(argv[i]));
        Quickshell.execDetached(cmd);
    }
}
