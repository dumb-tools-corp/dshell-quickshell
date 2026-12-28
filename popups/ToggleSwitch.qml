import QtQuick
import ".."

// Brutalist square toggle switch with smooth cubic glide.
Item {
    id: root

    property bool checked: false
    property bool interactive: true
    signal toggled()

    readonly property bool hovered: toggleMouse.containsMouse && root.interactive
    readonly property bool pressed: toggleMouse.pressed && root.interactive

    property real slideProgress: root.checked ? 1.0 : 0.0
    Behavior on slideProgress {
        NumberAnimation {
            duration: Config.reducedMotion ? 0 : 140
            easing.type: Easing.OutCubic
        }
    }

    readonly property real clampedP: Math.max(0.0, Math.min(1.0, slideProgress))
    readonly property real trackW: 44
    readonly property real trackH: 22
    readonly property real leftCX: 11
    readonly property real rightCX: trackW - 11
    readonly property real thumbCX: leftCX + (rightCX - leftCX) * slideProgress
    readonly property real thumbSz: 16

    implicitWidth: trackW
    implicitHeight: trackH
    activeFocusOnTab: root.interactive
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: root.checked
    opacity: interactive ? 1.0 : 0.38

    Keys.onReturnPressed: if (root.interactive) root.toggled()
    Keys.onSpacePressed: if (root.interactive) root.toggled()

    // Track (0px square brutalist)
    Rectangle {
        id: track
        anchors.fill: parent
        radius: 0
        color: Theme.mix(Theme.surfaceContainerHighest, Theme.primary, root.clampedP)
        border.width: root.activeFocus ? 2 : 1
        border.color: root.activeFocus
            ? Theme.primary
            : Theme.mix(Theme.outline, Theme.primary, root.clampedP)
    }

    // Thumb (0px square brutalist knob)
    Rectangle {
        id: thumb
        width: Math.round(root.thumbSz)
        height: width
        x: Math.round(root.thumbCX - width * 0.5)
        y: Math.round(root.height * 0.5 - height * 0.5)
        radius: 0
        color: Theme.mix(
            root.hovered && !root.checked ? Theme.foreground : Theme.on_surface_variant,
            Theme.on_primary,
            root.clampedP
        )
    }

    MouseArea {
        id: toggleMouse
        anchors.fill: parent
        anchors.margins: -4
        enabled: root.interactive
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
