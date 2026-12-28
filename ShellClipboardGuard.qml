import QtQuick
import Quickshell
import Quickshell.Io

// Automatically clears clipboard history and active selection after 1 hour 30 minutes (90 min).
Scope {
    id: guard

    Process {
        id: clipboardInactivityGuard
        command: [
            "python3",
            Quickshell.env("HOME") + "/.config/quickshell/scripts/clipboard-ttl.py"
        ]
    }

    Connections {
        target: ShellState
        function onScreenLockedChanged() {
            if (!ShellState.screenLocked && !clipboardInactivityGuard.running) {
                clipboardInactivityGuard.running = true;
            }
        }
    }

    Timer {
        id: clipboardInactivityBootTimer
        interval: 5000
        repeat: false
        running: true
        onTriggered: if (!clipboardInactivityGuard.running) clipboardInactivityGuard.running = true
    }

    Timer {
        id: clipboardInactivityTimer
        interval: 60 * 1000
        repeat: true
        running: !ShellState.screenLocked
        onTriggered: if (!clipboardInactivityGuard.running) clipboardInactivityGuard.running = true
    }
}
