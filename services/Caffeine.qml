pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Single source of truth for Caffeine (inhibit idle/sleep) flag state.
// Watches ${XDG_RUNTIME_DIR}/dshell_caffeine_on created/removed by ~/.config/hypr/scripts/caffeine.sh.
Singleton {
    id: root

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ""
    readonly property string flagPath: runtimeDir ? (runtimeDir + "/dshell_caffeine_on") : ""
    readonly property string scriptPath: Quickshell.env("HOME") + "/.config/hypr/scripts/caffeine.sh"
    property bool active: false
    property bool _pendingVerify: false
    property bool _pendingWantOn: false

    function toggle() {
        root._pendingVerify = false;
        fallbackTimer.stop();
        if (!toggleProc.running) {
            toggleProc.command = [root.scriptPath, "toggle"];
            toggleProc.running = true;
        }
    }

    function setEnabled(wantOn) {
        const target = !!wantOn;
        if (target === root.active) return;
        root._pendingWantOn = target;
        root._pendingVerify = true;
        if (!toggleProc.running) {
            toggleProc.command = [root.scriptPath, target ? "on" : "off"];
            toggleProc.running = true;
        }
        fallbackTimer.restart();
    }

    function refresh() {
        if (root.flagPath) flag.reload();
    }

    function _finishFlagSync(isOn) {
        root.active = !!isOn;
        if (root._pendingVerify && !fallbackTimer.running) {
            root._pendingVerify = false;
            if (root.active !== root._pendingWantOn) {
                root.toggle();
            }
        }
    }

    FileView {
        id: flag
        path: root.flagPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root._finishFlagSync(true)
        onLoadFailed: root._finishFlagSync(false)
    }

    Timer {
        id: fallbackTimer
        interval: 450
        repeat: false
        onTriggered: {
            // Trigger async reload; verification runs in onLoaded/onLoadFailed once I/O settles.
            if (root.flagPath) flag.reload();
        }
    }

    Process {
        id: toggleProc
        command: [root.scriptPath, "toggle"]
        onExited: {
            fallbackTimer.stop();
            if (root.flagPath) flag.reload();
        }
    }
}
