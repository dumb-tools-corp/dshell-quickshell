import QtQuick
import ".."

// Material 3 Expressive Switch:
// - Pill track (50x28) with 2px outline when off, filled primary when on
// - Morphing thumb: 14px unchecked -> 22px checked with checkmark icon -> expands on press
// - Falls back to sharp 0px Brutalist geometry when Config.cornerRadius === 0
Rectangle {
    id: root

    property bool checked: false
    property bool interactive: true
    signal toggled()

    readonly property bool pressed: toggleMouse.pressed && root.interactive

    implicitWidth: Theme.expressive ? 50 : 44
    implicitHeight: Theme.expressive ? 28 : 22
    radius: Theme.toggleRadius
    activeFocusOnTab: root.interactive
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: root.checked
    color: checked ? Theme.primary : Theme.surfaceContainerHighest
    border.color: (checked || activeFocus) ? Theme.primary : Theme.outline
    border.width: (activeFocus || (!checked && Theme.expressive)) ? 2 : 1
    opacity: interactive ? 1.0 : 0.45

    Keys.onReturnPressed: if (root.interactive) root.toggled()
    Keys.onSpacePressed: if (root.interactive) root.toggled()

    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }

    Rectangle {
        id: thumb
        readonly property int baseSz: Theme.expressive
            ? (root.pressed ? 24 : (root.checked ? 22 : 14))
            : 16
        readonly property int padOff: Theme.expressive
            ? Math.round((root.height - baseSz) * 0.5)
            : 3
        width: baseSz
        height: baseSz
        radius: Theme.toggleRadius
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked
            ? (root.width - width - (Theme.expressive ? Math.max(3, Math.round((root.height - width) * 0.5)) : 3))
            : (Theme.expressive ? Math.max(3, padOff) : 3)
        color: root.checked ? Theme.on_primary : Theme.outline

        Behavior on x {
            NumberAnimation {
                duration: Theme.motionFastSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionFastOvershoot
            }
        }
        Behavior on width {
            NumberAnimation {
                duration: Theme.motionFastSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionFastOvershoot
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: Theme.motionFastSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionFastOvershoot
            }
        }
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
        Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }

        M3Icon {
            anchors.centerIn: parent
            visible: Theme.expressive
            opacity: root.checked ? 1.0 : 0.0
            scale: root.checked ? 1.0 : 0.5
            icon: "check"
            size: 13
            color: Theme.primary

            Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration } }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.motionFastSpatialDuration
                    easing.type: Theme.motionSpatialEasing
                    easing.overshoot: Theme.motionFastOvershoot
                }
            }
        }
    }

    MouseArea {
        id: toggleMouse
        anchors.fill: parent
        enabled: root.interactive
        // The switch lives inside a Flickable in the bar control centre.
        // Keep short toggle clicks from being grabbed by the parent scroll view.
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
