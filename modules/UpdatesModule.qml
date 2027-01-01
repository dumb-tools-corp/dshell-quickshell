import QtQuick
import ".."

// Top-bar Arch/AUR System Updates indicator driven by the shared ShellHealth service.
Item {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.subtleBgHover

    readonly property int updateCount: ShellHealth.pacmanUpdates + ShellHealth.yayUpdates
    property bool hovered: false

    readonly property bool active: parentBar && parentBar.activePopup === "updates"

    visible: root.updateCount > 0 || root.active
    implicitWidth: visible ? Math.max(Theme.moduleWidth, row.implicitWidth + 10) : 0
    implicitHeight: Theme.barHeight
    width: implicitWidth
    height: implicitHeight

    Timer {
        interval: 1800000 // 30 minutes
        running: !ShellState.screenLocked
        repeat: true
        triggeredOnStart: true
        onTriggered: ShellHealth.refreshUpdates(false)
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.moduleRadius
        color: (root.hovered || root.active) ? root.hoverColor : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Theme.barIcon("refresh-cw")
            font.family: Theme.barIconFont
            font.pixelSize: Theme.sf(13)
            color: root.active ? Theme.primary : root.fgColor
        }

        Text {
            visible: root.updateCount > 0
            anchors.verticalCenter: parent.verticalCenter
            text: String(root.updateCount)
            color: root.active ? Theme.primary : root.fgColor
            font.family: Theme.monoFontFamily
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
