import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: root

    property string glyph: ""
    property string label: ""
    signal clicked()

    Layout.fillWidth: true
    implicitHeight: 30
    radius: Theme.isExpressive ? 15 : Theme.controlRadius
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: root.label
    color: (mouse.containsMouse || activeFocus) ? Theme.surfaceContainerHigh : (Theme.isExpressive ? Theme.surfaceContainerLow : "transparent")
    border.color: activeFocus ? Theme.primary : Theme.outline_variant
    border.width: activeFocus ? 2 : (Theme.isExpressive ? 0 : 1)

    Keys.onReturnPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    Row {
        anchors.centerIn: parent
        spacing: 6

        M3Icon {
            visible: root.glyph.length > 0
            anchors.verticalCenter: parent.verticalCenter
            icon: root.glyph
            size: Theme.sf(13)
            color: Theme.primary
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
            color: Theme.foreground
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
