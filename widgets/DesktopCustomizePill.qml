import QtQuick
import ".."
import "../services"

// Subtle floating "Widgets" customize pill in bottom-right corner of desktop (extracted from Desktop.qml).
Rectangle {
    id: customizePill
    signal pickerRequested()

    visible: Config.showDesktopWidgetsButton && !ShellState.screenLocked
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.margins: 16
    z: 100000
    width: pillRow.implicitWidth + 18
    height: 28
    radius: Config.cornerRadius
    color: Theme.alpha(Theme.surface, pillMouse.containsMouse ? 0.94 : 0.62)
    border.width: 1
    border.color: pillMouse.containsMouse ? Theme.primary : Theme.alpha(Theme.outline_variant, 0.7)
    Accessible.role: Accessible.Button
    Accessible.name: "Customize desktop widgets"

    Behavior on color { ColorAnimation { duration: 120 } }
    Behavior on border.color { ColorAnimation { duration: 120 } }

    Row {
        id: pillRow
        anchors.centerIn: parent
        spacing: 6
        Text {
            text: Theme.icon("󰕮")
            color: Theme.primary
            font.family: Theme.iconFontFor("󰕮")
            font.pixelSize: Theme.fontSize
        }
        Text {
            text: "Widgets"
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }
    }

    MouseArea {
        id: pillMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: customizePill.pickerRequested()
    }
}
