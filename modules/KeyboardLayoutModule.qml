import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import ".."

// Minimal top-bar Keyboard Layout (XKB) indicator + 1-click layout switcher with OSD feedback.
Item {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.alpha(Theme.foreground, 0.1)

    property string activeLayoutName: ""
    property string shortCode: "US"
    property bool hovered: false

    implicitWidth: Math.max(26, lbl.implicitWidth + 10)
    implicitHeight: Theme.barHeight
    width: implicitWidth
    height: implicitHeight

    function computeCode(name) {
        const s = String(name || "").trim();
        if (!s) return String(HyprSettings.kbLayout || "us").split(",")[0].trim().slice(0, 2).toUpperCase() || "US";
        const m = s.match(/\(([A-Za-z]{2,3})\)/);
        if (m) return m[1].toUpperCase();
        const low = s.toLowerCase();
        if (low.indexOf("english (uk)") >= 0 || low.indexOf("british") >= 0) return "GB";
        if (low.indexOf("english") >= 0) return "US";
        if (low.indexOf("german") >= 0) return "DE";
        if (low.indexOf("french") >= 0) return "FR";
        if (low.indexOf("spanish") >= 0) return "ES";
        if (low.indexOf("portuguese") >= 0) return "PT";
        if (low.indexOf("russian") >= 0) return "RU";
        if (low.indexOf("japanese") >= 0) return "JP";
        if (low.indexOf("korean") >= 0) return "KR";
        if (low.indexOf("arabic") >= 0) return "AR";
        return s.slice(0, 2).toUpperCase();
    }

    function refreshLayout() {
        if (!devProc.running) devProc.running = true;
    }

    function cycleLayout() {
        Quickshell.execDetached(["hyprctl", "switchxkblayout", "current", "next"]);
    }

    Process {
        id: devProc
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(text || "{}");
                    const kbs = Array.isArray(obj.keyboards) ? obj.keyboards : [];
                    for (let i = 0; i < kbs.length; i++) {
                        if (kbs[i] && kbs[i].main && kbs[i].active_keymap) {
                            root.activeLayoutName = String(kbs[i].active_keymap);
                            root.shortCode = root.computeCode(root.activeLayoutName);
                            return;
                        }
                    }
                    if (kbs.length > 0 && kbs[0] && kbs[0].active_keymap) {
                        root.activeLayoutName = String(kbs[0].active_keymap);
                        root.shortCode = root.computeCode(root.activeLayoutName);
                    }
                } catch (e) {}
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!event || String(event.name || "") !== "activelayout") return;
            const raw = String(event.data || "");
            const comma = raw.indexOf(",");
            const layoutName = comma >= 0 ? raw.slice(comma + 1).trim() : raw.trim();
            if (layoutName.length > 0) {
                root.activeLayoutName = layoutName;
                root.shortCode = root.computeCode(layoutName);
                if (Config.nativeOsdEnabled) {
                    ShellState.osdRequested("keyboard", "Layout · " + root.shortCode, -1, "primary");
                }
            }
        }
    }

    Component.onCompleted: refreshLayout()

    Rectangle {
        anchors.fill: parent
        radius: Theme.moduleRadius
        color: root.hovered ? root.hoverColor : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }

    Text {
        id: lbl
        anchors.centerIn: parent
        text: root.shortCode
        color: root.fgColor
        font.family: Theme.fontFamily
        font.pixelSize: Theme.sf(10)
        font.bold: true
        font.letterSpacing: 0.6
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onEntered: root.hovered = true
        onExited: root.hovered = false
        onClicked: (m) => {
            if (m.button === Qt.RightButton) {
                Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "open", "keyboard"]);
            } else {
                root.cycleLayout();
            }
        }
    }
}
