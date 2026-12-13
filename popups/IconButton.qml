import QtQuick
import ".."

Rectangle {
    id: root

    property string glyph: ""
    property bool active: false
    property bool showFocusRing: true
    property string accessibleName: ""
    readonly property bool focusHighlighted: activeFocus && showFocusRing
    signal clicked()

    implicitWidth: 26
    implicitHeight: 26
    radius: Theme.isExpressive ? Theme.shapeFull : Theme.controlRadius
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: root.accessibleName.length > 0 ? root.accessibleName : root.glyph
    color: (mouse.containsMouse || focusHighlighted) ? Theme.surface_variant : "transparent"
    border.color: focusHighlighted ? Theme.primary : Theme.outline_variant
    border.width: focusHighlighted ? 2 : 1

    Keys.onReturnPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    M3Icon {
        anchors.centerIn: parent
        icon: root.glyph
        size: Math.max(12, Math.round(14 * Config.fontScale))
        color: root.active ? Theme.primary : Theme.foreground
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
