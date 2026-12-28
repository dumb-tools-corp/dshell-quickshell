import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Top-bar Arch/AUR System Updates indicator (checks every 30m via checkupdates + paru/yay).
Item {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.alpha(Theme.foreground, 0.1)

    property int updateCount: 0
    property bool hovered: false

    readonly property bool active: parentBar && parentBar.activePopup === "updates"

    visible: root.updateCount > 0 || root.active
    implicitWidth: visible ? Math.max(Theme.moduleWidth, row.implicitWidth + 10) : 0
    implicitHeight: Theme.barHeight
    width: implicitWidth
    height: implicitHeight

    Process {
        id: countProc
        command: [
            "sh", "-c",
            "n=0; " +
            "if command -v checkupdates >/dev/null 2>&1; then c=$(checkupdates 2>/dev/null | wc -l); n=$((n + c)); fi; " +
            "if command -v paru >/dev/null 2>&1; then a=$(paru -Qua 2>/dev/null | wc -l); n=$((n + a)); " +
            "elif command -v yay >/dev/null 2>&1; then a=$(yay -Qua 2>/dev/null | wc -l); n=$((n + a)); fi; " +
            "echo \"$n\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const n = parseInt(String(text || "0").trim(), 10);
                root.updateCount = isNaN(n) ? 0 : Math.max(0, n);
            }
        }
    }

    Timer {
        interval: 1800000 // 30 minutes
        running: !ShellState.screenLocked
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!countProc.running) countProc.running = true
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.moduleRadius
        color: (root.hovered || root.active) ? root.hoverColor : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Theme.barIcon("update")
            font.family: Theme.barIconFont
            font.pixelSize: Theme.sf(13)
            color: root.active ? Theme.primary : root.fgColor
        }

        Text {
            visible: root.updateCount > 0
            anchors.verticalCenter: parent.verticalCenter
            text: String(root.updateCount)
            color: root.active ? Theme.primary : root.fgColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: root.hovered = true
        onExited: root.hovered = false
        onClicked: if (root.parentBar) root.parentBar.togglePopup("updates")
    }
}
