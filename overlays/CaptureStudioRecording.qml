import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Detached wf-recorder session plumbing (launch, stop, recover, countdown)
// extracted from CaptureStudio.qml.
Item {
    id: rec
    required property var studio

    readonly property bool busy: recordVerifyProc.running || recordLaunchProc.running
        || recordStopProc.running || recordRecoverProc.running || recordStartTimer.running

    function start(geometry, outputName) {
        studio.recordSeconds = 0;

        const saveDir = Config.expandHome(Config.recordingSaveDir);
        const ext = (studio.recordFormat === "mkv") ? "mkv" : "mp4";
        const outPath = studio.nextRecordPath(ext);
        studio.recordPath = outPath;

        recordStartTimer.geometry = geometry || "";
        recordStartTimer.outputName = outputName || "";
        recordStartTimer.saveDir = saveDir;
        recordStartTimer.outPath = outPath;
        recordStartTimer.restart();
    }

    function finalize() {
        const wasActive = studio.recordActive;
        const savedPath = studio.recordPath;
        const elapsed = studio.recordSeconds;
        const fmt = studio.recordFormat;
        const fps = studio.recordFps;
        studio.recordActive = false;
        studio._recordStopping = false;
        studio.recordPid = 0;
        studio.recordStartMs = 0;
        ShellState.recording = false;
        Quickshell.execDetached(["rm", "-f", studio.recordStatePath]);
        if (!wasActive || !savedPath) return;

        recordVerifyProc.savedPath = savedPath;
        recordVerifyProc.elapsed = elapsed;
        recordVerifyProc.fmt = fmt;
        recordVerifyProc.fps = fps;
        recordVerifyProc.command = [
            "sh", "-c",
            "if [ -s \"$1\" ]; then " +
            "  if [ \"$2\" != \"gif\" ]; then printf 'file://%s\\n' \"$1\" | wl-copy -t text/uri-list; fi; " +
            "  echo OK; " +
            "else rm -f \"$1\"; echo EMPTY; fi",
            "sh", savedPath, fmt
        ];
        recordVerifyProc.running = true;
    }

    function stop() {
        if (!studio.recordActive || studio._recordStopping) return;
        studio._recordStopping = true;
        if (studio.recordPid > 0) {
            recordStopProc.command = [
                "sh", "-c",
                "PID=\"$1\"; kill -INT \"$PID\" 2>/dev/null || true; " +
                "for i in 1 2 3 4 5 6 7 8 9 10; do kill -0 \"$PID\" 2>/dev/null || break; sleep 0.15; done",
                "sh", String(studio.recordPid)
            ];
            recordStopProc.running = true;
        } else {
            finalize();
        }
    }

    function startCountdown(geometry, outputName, seconds) {
        const secs = Math.max(1, Math.round(Number(seconds) || 3));
        studio.countdownGeometry = geometry || "";
        studio.countdownOutput = outputName || "";
        studio.countdownRemaining = secs;
        studio.countdownActive = true;
        ShellState.recordCountdownRemaining = secs;
        ShellState.recordCountdownActive = true;
        recordCountdownTimer.restart();
    }

    function cancelCountdown() {
        recordCountdownTimer.stop();
        studio.countdownActive = false;
        studio.countdownRemaining = 0;
        studio.countdownGeometry = "";
        studio.countdownOutput = "";
        ShellState.recordCountdownActive = false;
        ShellState.recordCountdownRemaining = 0;
    }

    Timer {
        id: recordCountdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (studio.countdownRemaining > 1) {
                studio.countdownRemaining--;
                ShellState.recordCountdownRemaining = studio.countdownRemaining;
            } else {
                const geom = studio.countdownGeometry;
                const outMon = studio.countdownOutput;
                cancelCountdown();
                start(geom, outMon);
            }
        }
    }

    Process {
        id: recordVerifyProc
        property string savedPath: ""
        property int elapsed: 0
        property string fmt: "mp4"
        property int fps: 60
        stdout: StdioCollector {
            onStreamFinished: {
                if (String(text || "").indexOf("OK") === -1) {
                    Notify.status("Recording failed (no video saved)");
                    return;
                }
                if (recordVerifyProc.fmt === "gif") {
                    studio.convertVideoToGif(recordVerifyProc.savedPath, true);
                    return;
                }
                studio.showToast(recordVerifyProc.savedPath, "video", "");
            }
        }
    }

    Timer {
        id: recordStartTimer
        property string geometry: ""
        property string outputName: ""
        property string saveDir: ""
        property string outPath: ""
        interval: 150
        repeat: false
        onTriggered: {
            const startMs = Date.now();
            studio.recordStartMs = startMs;
            studio._recordStopping = false;

            const fpsFlag = studio.recordFps > 0 ? (" -r " + String(studio.recordFps)) : "";
            const dmgFlag = studio.recordConstantFps ? " -D" : "";
            const targetFlag = geometry.length > 0 ? " -g \"$2\"" : (outputName.length > 0 ? " -o \"$6\"" : "");
            let qualityFlags = "";
            if (studio.recordFormat !== "gif") {
                if (studio.recordQuality === "lossless") qualityFlags = " -c libx264 -p crf=0 -p preset=ultrafast";
                else if (studio.recordQuality === "high") qualityFlags = " -c libx264 -p crf=18 -p preset=veryfast";
                else qualityFlags = " -c libx264 -p crf=24 -p preset=veryfast";
            }

            let recCmd = "setsid wf-recorder" + fpsFlag + dmgFlag + qualityFlags + targetFlag + " -f \"$3\" </dev/null >/dev/null 2>&1 &";
            if (studio.recordFormat !== "gif" && studio.audioMode === "system") {
                recCmd = "MON=$(pactl get-default-sink 2>/dev/null).monitor; setsid wf-recorder" + fpsFlag + dmgFlag + qualityFlags + targetFlag + " --audio=\"$MON\" -f \"$3\" </dev/null >/dev/null 2>&1 &";
            } else if (studio.recordFormat !== "gif" && studio.audioMode === "mic") {
                recCmd = "setsid wf-recorder" + fpsFlag + dmgFlag + qualityFlags + targetFlag + " --audio -f \"$3\" </dev/null >/dev/null 2>&1 &";
            } else if (studio.recordFormat !== "gif" && studio.audioMode === "custom" && studio.customAudioSource.length > 0) {
                recCmd = "setsid wf-recorder" + fpsFlag + dmgFlag + qualityFlags + targetFlag + " --audio=\"$7\" -f \"$3\" </dev/null >/dev/null 2>&1 &";
            }
            const script =
                "mkdir -p \"$1\"; " + recCmd + " " +
                "echo \"$!\"";

            recordLaunchProc.command = [
                "sh", "-c", script, "sh",
                saveDir, geometry, outPath, String(startMs), studio.recordStatePath, outputName, studio.customAudioSource
            ];
            studio.recordActive = true;
            ShellState.recording = true;
            ShellState.recordingSeconds = 0;
            ShellState.recordingPath = studio.recordPath;
            recordLaunchProc.running = true;
        }
    }

    AtomicFileWriter {
        id: recordStateWriter
        helperBin: Config.helperBin
        targetPath: studio.recordStatePath
        label: "CaptureStudio (record-state)"
    }

    Process {
        id: recordLaunchProc
        stdout: StdioCollector {
            onStreamFinished: {
                const pid = parseInt(String(text || "").trim());
                if (!isNaN(pid) && pid > 0) {
                    studio.recordPid = pid;
                    recordStateWriter.write(JSON.stringify({
                        pid: pid,
                        path: studio.recordPath,
                        startMs: studio.recordStartMs
                    }));
                }
            }
        }
    }

    Process {
        id: recordStopProc
        onExited: finalize()
    }

    // Re-attach to any running detached wf-recorder session after a Quickshell reload/restart.
    Process {
        id: recordRecoverProc
        command: [
            "sh", "-c",
            "if [ -f \"$1\" ]; then " +
            "  raw=$(cat \"$1\" 2>/dev/null); " +
            "  pid=$(printf '%s' \"$raw\" | sed -n 's/.*\"pid\"[[:space:]]*:[[:space:]]*\\([0-9][0-9]*\\).*/\\1/p'); " +
            "  if [ -n \"$pid\" ] && kill -0 \"$pid\" 2>/dev/null; then printf '%s\\n' \"$raw\"; " +
            "  else rm -f \"$1\"; echo '{}'; fi; " +
            "else echo '{}'; fi",
            "sh", studio.recordStatePath
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(String(text || "{}"));
                    const pid = Number(d.pid) || 0;
                    const path = String(d.path || "");
                    const startMs = Number(d.startMs) || 0;
                    if (pid > 0 && path.length > 0 && startMs > 0) {
                        studio.recordPid = pid;
                        studio.recordPath = path;
                        studio.recordStartMs = startMs;
                        const secs = Math.max(0, Math.floor((Date.now() - startMs) / 1000));
                        studio.recordSeconds = secs;
                        studio.recordActive = true;
                        ShellState.recording = true;
                        ShellState.recordingPath = path;
                        ShellState.recordingSeconds = secs;
                    }
                } catch (e) {}
            }
        }
    }

    // Detect if the detached wf-recorder process exits externally.
    Process {
        id: recordAliveProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (studio.recordActive && !studio._recordStopping && String(text || "").trim() === "dead") {
                    finalize();
                }
            }
        }
    }

    Timer {
        id: recordClock
        interval: 1000
        repeat: true
        running: studio.recordActive
        onTriggered: {
            if (studio.recordStartMs > 0) {
                studio.recordSeconds = Math.max(0, Math.floor((Date.now() - studio.recordStartMs) / 1000));
            } else {
                studio.recordSeconds++;
            }
            ShellState.recordingSeconds = studio.recordSeconds;
            if (studio.recordPid > 0 && !studio._recordStopping && !recordAliveProc.running && (studio.recordSeconds % 2 === 0)) {
                recordAliveProc.command = [
                    "sh", "-c",
                    "kill -0 \"$1\" 2>/dev/null && echo alive || echo dead",
                    "sh", String(studio.recordPid)
                ];
                recordAliveProc.running = true;
            }
        }
    }

    Component.onCompleted: {
        recordRecoverProc.running = true;
    }
}
