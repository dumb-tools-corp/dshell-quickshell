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
            property Timer _timeoutGuard: Timer {
                interval: 25000
                repeat: false
                onTriggered: {
                    if (dynProc._streamHandled) return;
                    dynProc._streamHandled = true;
                    dynProc._cleanupFallback.stop();
                    const cb = dynProc.callback;
                    dynProc.callback = null;
                    if (dynProc.running) dynProc.running = false;
                    if (typeof cb === "function") {
                        cb({ ok: false, error: dynProc.errLabel + " timed out" });
                    }
                    dynProc.destroy();
                }
            }
            stdout: StdioCollector {
                onStreamFinished: {
                    if (dynProc._streamHandled) return;
                    dynProc._streamHandled = true;
                    dynProc._cleanupFallback.stop();
                    dynProc._timeoutGuard.stop();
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
            onStarted: _timeoutGuard.start()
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

    property string _clipPayload: ""
    property string _clipSensitivePayload: ""

    // Pipe clipboard text directly over stdin (never via environment variables, which persist
    // in wl-copy's forked selection-owner /proc/<pid>/environ).
    Process {
        id: clipProc
        command: ["wl-copy"]
        stdinEnabled: true
        onStarted: {
            const payload = procs._clipPayload;
            procs._clipPayload = "";
            clipProc.write(payload);
            clipProc.stdinEnabled = false;
        }
        onExited: procs._clipPayload = ""
    }

    Process {
        id: clipSensitiveProc
        command: ["wl-copy", "--sensitive", "-n"]
        stdinEnabled: true
        onStarted: {
            const payload = procs._clipSensitivePayload;
            procs._clipSensitivePayload = "";
            clipSensitiveProc.write(payload);
            clipSensitiveProc.stdinEnabled = false;
        }
        onExited: procs._clipSensitivePayload = ""
    }

    function copy(text) {
        const s = String(text || "");
        if (!s) return false;
        if (clipProc.running) clipProc.running = false;
        procs._clipPayload = s;
        clipProc.stdinEnabled = true;
        clipProc.running = true;
        return true;
    }

    function copySensitive(text) {
        const s = String(text || "");
        if (!s) return false;
        if (clipSensitiveProc.running) clipSensitiveProc.running = false;
        procs._clipSensitivePayload = s;
        clipSensitiveProc.stdinEnabled = true;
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
