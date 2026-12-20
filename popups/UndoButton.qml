import QtQuick
import ".."

// Reusable HyprSettings undo history button for settings panel headers.
Rectangle {
    id: root

    property string accessibleName: "Undo last setting change"

    visible: HyprSettings.history.length > 0
    implicitWidth: undoRow.implicitWidth + 14
    implicitHeight: 26
    radius: Theme.controlRadius
    color: undoM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainerHigh
    border.width: 1
    border.color: undoM.containsMouse ? Theme.primary : Theme.outline_variant
    Accessible.role: Accessible.Button
    Accessible.name: root.accessibleName

    Row {
        id: undoRow
        anchors.centerIn: parent
        spacing: 4
        M3Icon {
            anchors.verticalCenter: parent.verticalCenter
            icon: "undo"
            size: Theme.sf(13)
            color: Theme.primary
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: String(HyprSettings.history.length)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            color: Theme.foreground
        }
    }

    MouseArea {
        id: undoM
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: if (HyprSettings.history.length > 0) HyprSettings.undoOne(HyprSettings.history[0].id)
    }
}
