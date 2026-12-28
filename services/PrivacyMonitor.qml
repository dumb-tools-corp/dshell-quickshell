pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Live privacy indicators: polls scripts/privacy-monitor.py (PipeWire pw-dump
// + /dev/video* fd scan) every 3s and exposes mic / camera / screen-share
// accessors for the bar module, popup, and Privacy settings pane.
Singleton {
    id: root

    readonly property string _scriptPath: (Quickshell.env("HOME") || "") + "/.config/quickshell/scripts/privacy-monitor.py"

    property var micApps: []
    property var cameraApps: []
    property var screenApps: []
    property bool loading: false
    property bool _pendingRefresh: false

    readonly property bool micActive: micApps.length > 0
    readonly property bool cameraActive: cameraApps.length > 0
    readonly property bool screenActive: screenApps.length > 0
    readonly property bool anyActive: micActive || cameraActive || screenActive

    function _asArray(value) {
        return Array.isArray(value) ? value : [];
    }

    function refresh() {
        if (ShellState.screenLocked) return;
        if (pollProc.running) {
            root._pendingRefresh = true;
            return;
        }
        root.loading = true;
        pollProc.running = true;
    }

    function _scheduleRefresh() {
        refreshDebounce.restart();
    }

    function muteDefaultMic() {
        const src = Audio.source;
        if (src && src.audio) {
            src.audio.muted = true;
            Notify.status("Microphone muted");
        } else {
            Quickshell.execDetached(["pactl", "set-source-mute", "@DEFAULT_SOURCE@", "1"]);
            Notify.status("Microphone muted");
        }
        _scheduleRefresh();
    }

    function stopAppStream(pid) {
        const n = Math.round(Number(pid) || 0);
        if (n <= 0) return;
        Quickshell.execDetached(["kill", String(n)]);
        Notify.status("Stopped stream (PID " + n + ")");
        postStopTimer.restart();
    }

    function statusJson() {
        return JSON.stringify({
            mic: root.micApps,
            camera: root.cameraApps,
            screen: root.screenApps,
            micActive: root.micActive,
            cameraActive: root.cameraActive,
            screenActive: root.screenActive,
            anyActive: root.anyActive
        });
    }

    function _summaryLine(kind, apps) {
        if (!apps || apps.length === 0) return "";
        const names = [];
        for (let i = 0; i < apps.length; i++) {
            const a = apps[i];
            const label = a && a.app ? String(a.app) : "App";
            if (names.indexOf(label) < 0) names.push(label);
        }
        return kind + ": " + names.join(", ");
    }

    readonly property string tooltipText: {
        const parts = [];
        const mic = root._summaryLine("Mic", root.micApps);
        const cam = root._summaryLine("Camera", root.cameraApps);
        const scr = root._summaryLine("Screen", root.screenApps);
        if (mic.length > 0) parts.push(mic);
        if (cam.length > 0) parts.push(cam);
        if (scr.length > 0) parts.push(scr);
        return parts.length > 0 ? parts.join(" · ") : "No hardware access";
    }

    Process {
        id: pollProc
        command: ["python3", root._scriptPath]
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    root.micApps = root._asArray(obj.mic);
                    root.cameraApps = root._asArray(obj.camera);
                    root.screenApps = root._asArray(obj.screen);
                } catch (e) {
                    root.micApps = [];
                    root.cameraApps = [];
                    root.screenApps = [];
                }
            }
        }
        onExited: {
            root.loading = false;
            if (root._pendingRefresh) {
                root._pendingRefresh = false;
                root.refresh();
            }
        }
    }

    Timer {
        id: refreshDebounce
        interval: 200
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        id: postStopTimer
        interval: 700
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        id: pollTimer
        interval: 3000
        repeat: true
        running: !ShellState.screenLocked
        onTriggered: root.refresh()
    }

    Connections {
        target: Audio
        function onInputStreamsChanged() { root._scheduleRefresh(); }
    }

    Connections {
        target: ShellState
        function onRecordingChanged() { root._scheduleRefresh(); }
        function onScreenLockedChanged() {
            if (!ShellState.screenLocked) root.refresh();
        }
    }

    Component.onCompleted: root.refresh()
}
