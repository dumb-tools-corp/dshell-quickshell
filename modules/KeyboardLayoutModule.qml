import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Minimal top-bar Keyboard Layout (XKB) indicator + 1-click layout switcher with OSD feedback.
// Delegates layout tracking/switching to ShellState, and probes optional Fcitx5 / IBus
// input methods only when installed (stopping the timer permanently if neither exists).
// Left-click: cycle layout · Right-click: accent picker · Middle-click: on-screen keyboard.
Item {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.subtleBgHover

    readonly property string activeLayoutName: String(ShellState.keyboardLayoutFull || "")
    readonly property string shortCode: {
        const s = String(ShellState.keyboardLayout || "").trim();
        if (s.length > 0) return s;
        return String(HyprSettings.kbLayout || "us").split(",")[0].trim().slice(0, 2).toUpperCase() || "US";
    }
    property bool hovered: false
    property bool _layoutReady: false

    property bool imeAvailable: true
    property string imeBackend: ""
    property string imeEngine: ""
    property string imeBadge: ""

    readonly property string tooltipText: {
        let t = "Keyboard layout: " + (root.activeLayoutName.length > 0 ? root.activeLayoutName : root.shortCode);
        if (root.imeEngine.length > 0) {
            const label = root.imeBackend === "fcitx5" ? "Fcitx5" : "IBus";
            t += " · IME: " + root.imeEngine + " (" + label + ")";
        }
        t += " · Left-click: cycle layout · Right-click: accent picker · Middle-click: on-screen keyboard";
        return t;
    }

    implicitWidth: Math.max(26, contentRow.implicitWidth + 10)
    implicitHeight: Theme.barHeight
    width: implicitWidth
    height: implicitHeight
    Accessible.role: Accessible.Button
    Accessible.name: root.tooltipText
    Accessible.description: root.tooltipText

    function computeImeBadge(engine, backend) {
        const s = String(engine || "").trim();
        if (s.length === 0) return "";
        const low = s.toLowerCase();
        const fallback = backend === "fcitx5" ? "FC" : "IB";
        if (low === "keyboard-us" || low === "us" || low === "xkb:us::eng" || low === "keyboard" || low === "default")
            return fallback;
        const clean = s.replace(/^.*:/, "").replace(/[^A-Za-z0-9]+/g, " ").trim();
        if (clean.length === 0) return fallback;
        const parts = clean.split(/\s+/);
        if (parts.length > 1) return (parts[0].charAt(0) + parts[1].charAt(0)).toUpperCase();
        return clean.slice(0, 3).toUpperCase();
    }

    function refreshIme() {
        if (!root.imeAvailable || ShellState.screenLocked) return;
        if (!imeProc.running) imeProc.running = true;
    }

    function cycleLayout() {
        ShellState.switchKeyboardLayout();
    }

    Process {
        id: imeProc
        command: [
            "sh", "-c",
            "has=0; f=''; i=''; " +
            "if command -v fcitx5-remote >/dev/null 2>&1; then has=1; f=$(fcitx5-remote -n 2>/dev/null || true); fi; " +
            "if command -v ibus >/dev/null 2>&1; then has=1; i=$(ibus engine 2>/dev/null || true); fi; " +
            "printf 'A%s\\nF%s\\nI%s\\n' \"$has\" \"$f\" \"$i\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split("\n");
                let has = false;
                let f = "";
                let i = "";
                for (let n = 0; n < lines.length; n++) {
                    const ln = String(lines[n]);
                    if (ln.charAt(0) === "A") has = ln.slice(1).trim() === "1";
                    else if (ln.charAt(0) === "F") f = ln.slice(1).trim();
                    else if (ln.charAt(0) === "I") i = ln.slice(1).trim();
                }
                root.imeAvailable = has;
                if (f.length > 0) {
                    root.imeBackend = "fcitx5";
                    root.imeEngine = f;
                } else if (i.length > 0) {
                    root.imeBackend = "ibus";
                    root.imeEngine = i;
                } else {
                    root.imeBackend = "";
                    root.imeEngine = "";
                }
                root.imeBadge = root.computeImeBadge(root.imeEngine, root.imeBackend);
            }
        }
    }

    Timer {
        interval: 4000
        running: root.imeAvailable && !ShellState.screenLocked
        repeat: true
        onTriggered: root.refreshIme()
    }

    Connections {
        target: ShellState
        function onKeyboardLayoutChanged() {
            if (!root._layoutReady) return;
            if (Config.nativeOsdEnabled && root.shortCode.length > 0) {
                ShellState.osdRequested("keyboard", "Layout · " + root.shortCode, -1, "primary");
            }
        }
    }

    Component.onCompleted: {
        refreshIme();
        Qt.callLater(() => { root._layoutReady = true; });
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.moduleRadius
        color: root.hovered ? root.hoverColor : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 3

        Text {
            id: lbl
            anchors.verticalCenter: parent.verticalCenter
            text: root.shortCode
            color: root.fgColor
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            font.letterSpacing: 0.6
        }

        Rectangle {
            visible: root.imeBadge.length > 0
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: imeTxt.implicitWidth + 6
            height: 12
            radius: Theme.controlRadius
            color: Theme.alpha(Theme.primary, 0.16)
            border.width: 1
            border.color: Theme.alpha(Theme.primary, 0.45)

            Text {
                id: imeTxt
                anchors.centerIn: parent
                text: root.imeBadge
                color: Theme.primary
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.sf(7)
                font.bold: true
                font.letterSpacing: 0.4
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onEntered: {
            root.hovered = true;
            root.refreshIme();
        }
        onExited: root.hovered = false
        onClicked: (m) => {
            if (m.button === Qt.RightButton) {
                if (ShellState.shellRoot) ShellState.shellRoot.callAccent("toggle", "");
                else Quickshell.execDetached(["quickshell", "ipc", "call", "accent", "toggle"]);
            } else if (m.button === Qt.MiddleButton) {
                if (ShellState.shellRoot) ShellState.shellRoot.callOsk("toggle");
                else Quickshell.execDetached(["quickshell", "ipc", "call", "osk", "toggle"]);
            } else {
                root.cycleLayout();
            }
        }
    }
}
