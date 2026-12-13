import QtQuick
import ".."

Rectangle {
    id: root

    property bool checked: false
    property bool interactive: true
    signal toggled()

    implicitWidth: Theme.isExpressive ? 48 : 44
    implicitHeight: Theme.isExpressive ? 26 : 22
    radius: Theme.toggleRadius
    activeFocusOnTab: root.interactive
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: root.checked
    color: checked ? Theme.primary : Theme.surfaceContainerHighest
    border.color: (checked || activeFocus) ? Theme.primary : Theme.outline
    border.width: activeFocus ? 2 : 1
    opacity: interactive ? 1.0 : 0.45

    Keys.onReturnPressed: if (root.interactive) root.toggled()
    Keys.onSpacePressed: if (root.interactive) root.toggled()

    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

    Rectangle {
        readonly property int knobSz: Theme.isExpressive ? (root.checked ? 20 : 14) : 16
        width: knobSz
        height: knobSz
        radius: Theme.toggleRadius
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked ? (root.width - width - 3) : (Theme.isExpressive ? 5 : 3)
        color: root.checked ? Theme.on_primary : Theme.on_surface_variant

        Behavior on x { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
        Behavior on width { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
        Behavior on height { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.interactive
        // The switch lives inside a Flickable in the bar control centre.
        // Keep short toggle clicks from being grabbed by the parent scroll view.
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
