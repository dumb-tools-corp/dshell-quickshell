import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Top-bar Removable Drives / USB indicator (auto-hides when no removable media is connected).
Item {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.alpha(Theme.foreground, 0.1)

    property int driveCount: 0
    property bool hovered: false

    readonly property bool active: parentBar && parentBar.activePopup === "drives"

    visible: root.driveCount > 0 || root.active
    implicitWidth: visible ? Math.max(Theme.moduleWidth, row.implicitWidth + 10) : 0
    implicitHeight: Theme.barHeight
    width: implicitWidth
    height: implicitHeight

    Process {
        id: probeProc
        command: ["sh", "-c", "lsblk -J -o NAME,RM,TRAN,TYPE,MOUNTPOINT 2>/dev/null || echo '{}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(text || "{}");
                    const devs = Array.isArray(obj.blockdevices) ? obj.blockdevices : [];
                    let count = 0;
                    for (let i = 0; i < devs.length; i++) {
                        const d = devs[i];
                        if (!d) continue;
                        const isRem = d.rm === true || d.rm === 1 || String(d.tran || "").toLowerCase() === "usb";
                        if (isRem) count++;
                    }
                    root.driveCount = count;
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 8000
        running: !ShellState.screenLocked
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!probeProc.running) probeProc.running = true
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
            text: Theme.barIcon("usb")
            font.family: Theme.barIconFont
            font.pixelSize: Theme.sf(14)
            color: root.active ? Theme.primary : root.fgColor
        }

        Text {
            visible: root.driveCount > 0
            anchors.verticalCenter: parent.verticalCenter
            text: String(root.driveCount)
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
        onClicked: if (root.parentBar) root.parentBar.togglePopup("drives")
    }
}
