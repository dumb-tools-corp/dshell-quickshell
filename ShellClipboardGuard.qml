import QtQuick
import Quickshell
import Quickshell.Io

// Automatically clears clipboard history and active selection after 1 hour 30 minutes (90 min).
// Event-driven via cliphist DB watch + one-shot expiry timer (no 60s background Python polling).
Scope {
    id: guard

    readonly property string _scriptPath: Quickshell.shellPath("scripts/clipboard-ttl.py")
    readonly property string _cliphistDbPath: {
        const cache = Quickshell.env("XDG_CACHE_HOME") || ((Quickshell.env("HOME") || "") + "/.cache");
        return cache + "/cliphist/db";
    }

    function runCheck() {
        if (ShellState.screenLocked) return;
        if (!clipboardInactivityGuard.running) clipboardInactivityGuard.running = true;
    }

    Process {
        id: clipboardInactivityGuard
        command: ["python3", guard._scriptPath]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    const nextSec = Number(obj && obj.nextCheckSec) || 0;
                    if (nextSec > 0) {
                        expiryTimer.interval = Math.max(15000, Math.min(5405000, Math.round(nextSec * 1000)));
                        expiryTimer.restart();
                    } else {
                        expiryTimer.stop();
                    }
                } catch (e) {}
            }
        }
    }

    FileView {
        id: cliphistDbWatch
        path: guard._cliphistDbPath
        watchChanges: true
        printErrors: false
        onFileChanged: dbChangeDebounce.restart()
    }

    Timer {
        id: dbChangeDebounce
        interval: 2000
        repeat: false
        onTriggered: guard.runCheck()
    }

    Timer {
        id: expiryTimer
        interval: 5400000
        repeat: false
        onTriggered: guard.runCheck()
    }

    Connections {
        target: ShellState
        function onScreenLockedChanged() {
            if (!ShellState.screenLocked) {
                guard.runCheck();
            }
        }
    }

    Timer {
        id: clipboardInactivityBootTimer
        interval: 5000
        repeat: false
        running: true
        onTriggered: guard.runCheck()
    }
}
