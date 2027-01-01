import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Detached wf-recorder session plumbing (launch, stop, recover, countdown)
// extracted from CaptureStudio.qml.
Scope {
    id: rec
    required property var studio

    readonly property string logPath: studio.runtimeDir + "/qs_wf_recorder.log"
    readonly property bool busy: recordVerifyProc.running || recordLaunchProc.running
        || recordStopProc.running || recordPauseProc.running || recordConcatProc.running
        || recordRecoverProc.running || recordStartTimer.running

    // Active target for the current session (reused when resuming after a pause).
    property string _geometry: ""
    property string _outputName: ""

    // ---- Clock helpers (recording time excludes paused spans) ----
    function elapsedMs() {
        const live = (studio.recordActive && !studio.recordPaused && !studio._recordStopping && studio.recordStartMs > 0)
            ? Math.max(0, Date.now() - studio.recordStartMs) : 0;
        return studio.recordBaseMs + live;
    }

    function syncClock() {
        const secs = Math.floor(elapsedMs() / 1000);
        studio.recordSeconds = secs;
        ShellState.recordingSeconds = secs;
    }

    // Fold the running segment into the accumulated base so the clock can freeze.
    function freezeClock() {
        if (studio.recordPaused || studio._recordStopping || studio.recordStartMs <= 0) return;
        studio.recordBaseMs += Math.max(0, Date.now() - studio.recordStartMs);
    }

    function pad2(n) { return (n < 10 ? "0" : "") + n; }

    function formatStamp(ms) {
        const t = Math.max(0, Math.floor(ms / 1000));
        return pad2(Math.floor(t / 3600)) + ":" + pad2(Math.floor((t % 3600) / 60)) + ":" + pad2(t % 60);
    }

    function splitExt(path) {
        const slash = path.lastIndexOf("/");
        const dot = path.lastIndexOf(".");
        if (dot <= slash) return { base: path, ext: "" };
        return { base: path.slice(0, dot), ext: path.slice(dot) };
    }

    function segmentPath(index) {
        if (index <= 0) return studio.recordPath;
        const p = splitExt(studio.recordPath);
        return p.base + ".part" + (index + 1) + p.ext;
    }

    function marksPathFor(videoPath) {
        return splitExt(videoPath).base + "-marks.txt";
    }

    function persistState() {
        recordStateWriter.write(JSON.stringify({
            pid: studio.recordPid,
            path: studio.recordPath,
            startMs: studio.recordStartMs,
            paused: studio.recordPaused,
            baseMs: studio.recordBaseMs,
            segments: studio.recordSegments,
            marks: studio.recordMarks,
            geometry: rec._geometry,
            outputName: rec._outputName
        }));
    }

    function start(geometry, outputName) {
        studio.recordSeconds = 0;
        studio.recordPaused = false;
        studio._recordPausing = false;
        studio.recordBaseMs = 0;
        studio.recordMarks = [];
        ShellState.recordingPaused = false;
        ShellState.recordingMarks = 0;
        rec._geometry = geometry || "";
        rec._outputName = outputName || "";

        const ext = (studio.recordFormat === "mkv") ? "mkv" : "mp4";
        const outPath = studio.nextRecordPath(ext);
        studio.recordPath = outPath;
        studio.recordSegments = [outPath];

        recordStartTimer.restart();
    }

    // ---- Pause / resume (each pause closes a segment; segments are joined on stop) ----
    function pause() {
        if (!studio.recordActive || studio.recordPaused || studio._recordStopping || studio._recordPausing) return;
        if (studio.recordPid <= 0) return;
        freezeClock();
        studio.recordPaused = true;
        studio._recordPausing = true;
        ShellState.recordingPaused = true;
        syncClock();
        recordPauseProc.command = rec.interruptCommand(studio.recordPid);
        recordPauseProc.running = true;
    }

    function resume() {
        if (!studio.recordActive || !studio.recordPaused || studio._recordPausing || studio._recordStopping) return;
        const seg = segmentPath(studio.recordSegments.length);
        studio.recordSegments = studio.recordSegments.concat([seg]);
        studio.recordStartMs = Date.now();
        studio.recordPaused = false;
        ShellState.recordingPaused = false;
        launchSegment(seg);
    }

    function addMark() {
        if (!studio.recordActive || studio._recordStopping) return;
        const ms = elapsedMs();
        const n = studio.recordMarks.length + 1;
        studio.recordMarks = studio.recordMarks.concat([{ ms: Math.round(ms), label: "Mark " + n }]);
        ShellState.recordingMarks = n;
        Notify.status("Mark " + n + " added · " + formatStamp(ms));
        if (studio.recordPid > 0 || studio.recordPaused) persistState();
    }

    function cancelPendingStart() {
        recordStartTimer.stop();
    }

    function isSafeRecordingPath(p) {
        const s = String(p || "").trim();
        if (!s || s.indexOf("\n") >= 0 || s.indexOf("\r") >= 0 || s.indexOf("..") >= 0) return false;
        const base = Config.expandHome(Config.recordingSaveDir).replace(/\/+$/, "");
        return base.length > 0 && s.startsWith(base + "/");
    }

    function interruptCommand(pid) {
        return [
            "sh", "-c",
            "PID=\"$1\"; " +
            "if [ \"$(cat \"/proc/$PID/comm\" 2>/dev/null)\" != \"wf-recorder\" ]; then exit 0; fi; " +
            "kill -INT \"$PID\" 2>/dev/null || true; " +
            "i=0; while [ \"$i\" -lt 40 ]; do [ \"$(cat \"/proc/$PID/comm\" 2>/dev/null)\" = \"wf-recorder\" ] || break; sleep 0.15; i=$((i+1)); done",
            "sh", String(pid)
        ];
    }

    function writeMarks(videoPath, marks) {
        if (!Array.isArray(marks) || marks.length === 0) return "";
        const path = marksPathFor(videoPath);
        const lines = [];
        for (let i = 0; i < marks.length; i++) {
            lines.push(formatStamp(marks[i].ms) + "  " + marks[i].label);
        }
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$2\" > \"$1\"", "sh", path, lines.join("\n")]);
        return path;
    }

    function finalize() {
        const wasActive = studio.recordActive;
        const savedPath = studio.recordPath;
        const segments = studio.recordSegments.slice();
        const marks = studio.recordMarks.slice();
        const fmt = studio.recordFormat;
        const fps = studio.recordFps;
        freezeClock();
        const elapsed = Math.floor(studio.recordBaseMs / 1000);
        studio.recordActive = false;
        studio._recordStopping = false;
        studio._recordPausing = false;
        studio.recordPaused = false;
        studio.recordPid = 0;
        studio.recordStartMs = 0;
        studio.recordBaseMs = 0;
        studio.recordSegments = [];
        studio.recordMarks = [];
        ShellState.recording = false;
        ShellState.recordingPaused = false;
        ShellState.recordingMarks = 0;
        Quickshell.execDetached(["rm", "-f", "--", studio.recordStatePath]);
        if (!wasActive || !savedPath) return;

        recordVerifyProc.subtitle = "";
        const marksPath = rec.writeMarks(savedPath, marks);
        if (marksPath.length > 0) {
            recordVerifyProc.subtitle = marks.length + (marks.length === 1 ? " mark" : " marks") + " · " + marksPath.slice(marksPath.lastIndexOf("/") + 1);
        }

        if (segments.length > 1) {
            const p = splitExt(savedPath);
            recordConcatProc.savedPath = savedPath;
            recordConcatProc.elapsed = elapsed;
            recordConcatProc.fmt = fmt;
            recordConcatProc.fps = fps;
            recordConcatProc.command = [
                "sh", "-c",
                "out=\"$1\"; tmp=\"$2\"; lst=$(mktemp) || exit 1; shift 2; : > \"$lst\"; " +
                "for f in \"$out\" \"$@\"; do [ -s \"$f\" ] || continue; " +
                "  esc=$(printf '%s' \"$f\" | sed \"s/'/'\\\\\\\\''/g\"); printf \"file '%s'\\n\" \"$esc\" >> \"$lst\"; done; " +
                "if [ -s \"$lst\" ] && ffmpeg -y -loglevel error -f concat -safe 0 -i \"$lst\" -c copy \"$tmp\" && [ -s \"$tmp\" ]; then " +
                "  mv -f \"$tmp\" \"$out\"; rm -f \"$@\"; echo JOINED; " +
                "else rm -f \"$tmp\"; echo FAILED; fi; rm -f \"$lst\"",
                "sh", savedPath, p.base + ".joined" + p.ext
            ].concat(segments.slice(1));
            recordConcatProc.running = true;
            return;
        }
        verify(savedPath, elapsed, fmt, fps);
    }

    function verify(savedPath, elapsed, fmt, fps) {
        const thumbPath = studio.runtimeDir + "/qs_rec_thumb.jpg";
        recordVerifyProc.savedPath = savedPath;
        recordVerifyProc.thumbPath = thumbPath;
        recordVerifyProc.elapsed = elapsed;
        recordVerifyProc.fmt = fmt;
        recordVerifyProc.fps = fps;
        recordVerifyProc.command = [
            "sh", "-c",
            "SZ=$(stat -c%s \"$1\" 2>/dev/null || echo 0); " +
            "if [ -f \"$1\" ] && [ \"$SZ\" -gt 512 ]; then " +
            "  if [ \"$2\" != \"gif\" ]; then " +
            "    printf 'file://%s\\n' \"$1\" | wl-copy -t text/uri-list; " +
            "    rm -f -- \"$4\"; " +
            "    ffmpeg -y -loglevel error -ss 0.2 -i \"$1\" -frames:v 1 -vf 'scale=480:-2' \"$4\" 2>/dev/null || " +
            "    ffmpeg -y -loglevel error -i \"$1\" -frames:v 1 -vf 'scale=480:-2' \"$4\" 2>/dev/null || true; " +
            "  fi; " +
            "  echo OK; " +
            "else " +
            "  rm -f \"$1\"; " +
            "  ERR=$(grep -E 'Assertion|Failed|Error|error|Unable|Invalid|Cannot' \"$3\" 2>/dev/null | tail -n 1); " +
            "  echo \"EMPTY:${ERR}\"; " +
            "fi",
            "sh", savedPath, fmt, rec.logPath, thumbPath
        ];
        recordVerifyProc.running = true;
    }

    function stop() {
        if (!studio.recordActive || studio._recordStopping) return;
        freezeClock();
        studio._recordStopping = true;
        if (studio.recordPaused) {
            // No wf-recorder running; if a pause is still winding down, its exit handler finalizes.
            if (!studio._recordPausing) finalize();
            return;
        }
        if (studio.recordPid > 0) {
            recordStopProc.command = rec.interruptCommand(studio.recordPid);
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
                rec.cancelCountdown();
                rec.start(geom, outMon);
            }
        }
    }

    Process {
        id: recordVerifyProc
        property string savedPath: ""
        property string thumbPath: ""
        property int elapsed: 0
        property string fmt: "mp4"
        property int fps: 30
        property string subtitle: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const out = String(text || "").trim();
                if (out.indexOf("OK") === -1) {
                    const idx = out.indexOf("EMPTY:");
                    const detail = idx !== -1 ? out.slice(idx + 6).trim() : "";
                    if (detail.length > 0) console.warn("CaptureStudio recording failed:", detail);
                    Notify.status(detail.length > 0 ? ("Recording failed: " + detail.slice(0, 72)) : "Recording failed (no video saved)");
                    return;
                }
                if (recordVerifyProc.fmt === "gif") {
                    studio.convertVideoToGif(recordVerifyProc.savedPath, true);
                    return;
                }
                const el = Math.max(0, Number(recordVerifyProc.elapsed) || 0);
                const dur = Math.floor(el / 60) + ":" + rec.pad2(el % 60);
                const sub = recordVerifyProc.subtitle.length > 0
                    ? (dur + " · " + recordVerifyProc.subtitle)
                    : (dur + " · " + recordVerifyProc.fmt.toUpperCase());
                studio.showToast(recordVerifyProc.savedPath, "video", sub, recordVerifyProc.thumbPath);
            }
        }
    }

    Process {
        id: recordConcatProc
        property string savedPath: ""
        property int elapsed: 0
        property string fmt: "mp4"
        property int fps: 30
        stdout: StdioCollector {
            onStreamFinished: {
                if (String(text || "").indexOf("JOINED") === -1) {
                    Notify.status("Couldn't join recording parts; parts kept next to " + recordConcatProc.savedPath.slice(recordConcatProc.savedPath.lastIndexOf("/") + 1));
                }
                rec.verify(recordConcatProc.savedPath, recordConcatProc.elapsed, recordConcatProc.fmt, recordConcatProc.fps);
            }
        }
    }

    Timer {
        id: recordStartTimer
        interval: 150
        repeat: false
        onTriggered: {
            studio.recordStartMs = Date.now();
            studio._recordStopping = false;
            studio.recordActive = true;
            ShellState.recording = true;
            ShellState.recordingSeconds = 0;
            ShellState.recordingPath = studio.recordPath;
            rec.launchSegment(studio.recordPath);
        }
    }

    // Launch wf-recorder (detached) writing to segPath, using the session's saved target.
    function launchSegment(segPath) {
        const geometry = rec._geometry;
        const outputName = rec._outputName;
        const saveDir = Config.expandHome(Config.recordingSaveDir);

        const fpsFlag = studio.recordFps > 0 ? (" -r " + String(studio.recordFps)) : "";
        const dmgFlag = studio.recordConstantFps ? " -D" : "";
        const targetFlag = geometry.length > 0 ? " -g \"$2\"" : (outputName.length > 0 ? " -o \"$6\"" : "");
        let qualityFlags = "";
        if (studio.recordFormat !== "gif") {
            if (studio.recordQuality === "lossless") qualityFlags = " -c libx264 -p crf=0 -p preset=ultrafast";
            else if (studio.recordQuality === "high") qualityFlags = " -c libx264 -p crf=18 -p preset=veryfast";
            else qualityFlags = " -c libx264 -p crf=24 -p preset=veryfast";
        }

        let audioFlag = "";
        if (studio.recordFormat !== "gif" && studio.audioMode === "system") {
            // @DEFAULT_MONITOR@ dynamically follows the active default sink (speakers, USB, or Bluetooth headphones).
            audioFlag = " --audio=\"@DEFAULT_MONITOR@\"";
        } else if (studio.recordFormat !== "gif" && studio.audioMode === "mic") {
            // Use @DEFAULT_SOURCE@ explicitly: bare --audio passes "default" which aborts in wf-recorder 0.6 on PipeWire-Pulse.
            audioFlag = " --audio=\"@DEFAULT_SOURCE@\"";
        } else if (studio.recordFormat !== "gif" && studio.audioMode === "custom") {
            audioFlag = studio.customAudioSource.length > 0 ? " --audio=\"$7\"" : " --audio=\"@DEFAULT_MONITOR@\"";
        }
        const recCmd = "setsid wf-recorder -y" + fpsFlag + dmgFlag + qualityFlags + targetFlag + audioFlag + " -f \"$3\" </dev/null >/dev/null 2>\"$8\" &";
        const script =
            "mkdir -p \"$1\"; : > \"$8\"; " + recCmd + " " +
            "echo \"$!\"";

        recordLaunchProc.command = [
            "sh", "-c", script, "sh",
            saveDir, geometry, segPath, String(studio.recordStartMs), studio.recordStatePath, outputName, studio.customAudioSource, rec.logPath
        ];
        recordLaunchProc.running = true;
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
                    rec.persistState();
                } else {
                    finalize();
                }
            }
        }
    }

    Process {
        id: recordStopProc
        onExited: finalize()
    }

    Process {
        id: recordPauseProc
        onExited: {
            studio._recordPausing = false;
            studio.recordPid = 0;
            if (studio._recordStopping) { rec.finalize(); return; }
            rec.persistState();
        }
    }

    // Re-attach to any running detached wf-recorder session after a Quickshell reload/restart.
    Process {
        id: recordRecoverProc
        command: [
            "sh", "-c",
            "if [ -f \"$1\" ] && [ ! -L \"$1\" ]; then " +
            "  raw=$(cat -- \"$1\" 2>/dev/null); " +
            "  pid=$(printf '%s' \"$raw\" | sed -n 's/.*\"pid\"[[:space:]]*:[[:space:]]*\\([0-9][0-9]*\\).*/\\1/p'); " +
            "  if printf '%s' \"$raw\" | grep -q '\"paused\":true'; then printf '%s\\n' \"$raw\"; " +
            "  elif [ -n \"$pid\" ] && [ \"$pid\" -gt 0 ] && [ \"$(cat \"/proc/$pid/comm\" 2>/dev/null)\" = \"wf-recorder\" ]; then printf '%s\\n' \"$raw\"; " +
            "  else rm -f -- \"$1\"; echo '{}'; fi; " +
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
                    const paused = d.paused === true;
                    if (!rec.isSafeRecordingPath(path)) return;
                    const rawSegs = (Array.isArray(d.segments) && d.segments.length > 0) ? d.segments : [path];
                    const safeSegs = [];
                    for (let i = 0; i < rawSegs.length; i++) {
                        if (rec.isSafeRecordingPath(rawSegs[i])) safeSegs.push(String(rawSegs[i]));
                    }
                    if (safeSegs.length === 0) return;
                    if (paused || (pid > 0 && startMs > 0)) {
                        studio.recordPid = paused ? 0 : pid;
                        studio.recordPath = path;
                        studio.recordStartMs = startMs;
                        studio.recordBaseMs = Number(d.baseMs) || 0;
                        studio.recordSegments = safeSegs;
                        studio.recordMarks = Array.isArray(d.marks) ? d.marks : [];
                        studio.recordPaused = paused;
                        rec._geometry = String(d.geometry || "");
                        rec._outputName = String(d.outputName || "");
                        studio.recordActive = true;
                        ShellState.recording = true;
                        ShellState.recordingPaused = paused;
                        ShellState.recordingMarks = studio.recordMarks.length;
                        ShellState.recordingPath = path;
                        rec.syncClock();
                    }
                } catch (e) {}
            }
        }
    }

    // Detect if the detached wf-recorder process exits externally.
    Process {
        id: recordAliveProc
        property int checkedPid: 0
        stdout: StdioCollector {
            onStreamFinished: {
                if (studio.recordActive && !studio._recordStopping && !studio.recordPaused && !studio._recordPausing
                    && recordAliveProc.checkedPid === studio.recordPid && String(text || "").trim() === "dead") {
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
            rec.syncClock();
            if (studio.recordPid > 0 && !studio.recordPaused && !studio._recordPausing && !studio._recordStopping
                && !recordAliveProc.running && (studio.recordSeconds % 2 === 0)) {
                recordAliveProc.checkedPid = studio.recordPid;
                recordAliveProc.command = [
                    "sh", "-c",
                    "[ \"$(cat \"/proc/$1/comm\" 2>/dev/null)\" = \"wf-recorder\" ] && echo alive || echo dead",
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
