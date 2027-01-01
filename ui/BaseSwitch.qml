import QtQuick
import ".."

// Base UI switch with a circular pill track, animated thumb and optional label.
Item {
    id: root

    property bool checked: false
    property bool interactive: true
    property string size: "medium"
    property string label: ""
    signal toggled()

    readonly property bool hovered: toggleMouse.containsMouse && root.interactive
    readonly property bool pressed: toggleMouse.pressed && root.interactive
    readonly property bool isSmall: size === "small"

    property real slideProgress: root.checked ? 1.0 : 0.0
    Behavior on slideProgress {
        NumberAnimation {
            duration: Theme.durationNormal
            easing.type: Theme.easingEasyEase
        }
    }

    readonly property real clampedP: Math.max(0.0, Math.min(1.0, slideProgress))
    readonly property real trackW: isSmall ? 32 : 40
    readonly property real trackH: isSmall ? 16 : 20
    readonly property real thumbSz: isSmall ? 12 : 14
    readonly property real inset: (trackH - thumbSz) / 2
    readonly property real leftCX: inset + thumbSz * 0.5
    readonly property real rightCX: trackW - inset - thumbSz * 0.5
    readonly property real thumbCX: leftCX + (rightCX - leftCX) * clampedP
    readonly property real thumbW: thumbSz

    readonly property color trackColor: {
        if (root.checked) return root.pressed ? Theme.compoundBrandBgPressed : (root.hovered ? Theme.compoundBrandBgHover : Theme.compoundBrandBg);
        return "transparent";
    }
    readonly property color trackBorderColor: {
        if (root.checked) return "transparent";
        if (!root.interactive) return Theme.strokeDisabled;
        return root.pressed ? Theme.strokeAccessiblePressed : (root.hovered ? Theme.strokeAccessibleHover : Theme.strokeAccessible);
    }
    readonly property color thumbColor: {
        if (root.checked) return Theme.fgInverted;
        if (!root.interactive) return Theme.strokeDisabled;
        return root.pressed ? Theme.strokeAccessiblePressed : (root.hovered ? Theme.strokeAccessibleHover : Theme.strokeAccessible);
    }

    implicitWidth: trackW + (label.length > 0 ? Theme.spaceS + labelText.implicitWidth : 0)
    implicitHeight: Math.max(trackH, labelText.implicitHeight)
    activeFocusOnTab: root.interactive
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: root.checked
    Accessible.name: root.label.length > 0 ? root.label : "Switch"
    opacity: interactive ? 1.0 : 0.38

    Keys.onReturnPressed: if (root.interactive) root.toggled()
    Keys.onSpacePressed: if (root.interactive) root.toggled()

    Rectangle {
        id: track
        x: 0
        y: Math.round((root.height - root.trackH) * 0.5)
        width: root.trackW
        height: root.trackH
        radius: Theme.radiusCircular
        color: root.trackColor
        border.width: Theme.strokeThin
        border.color: root.trackBorderColor

        Behavior on color {
            ColorAnimation {
                duration: Theme.durationNormal
                easing.type: Theme.easingEasyEase
            }
        }
    }

    Rectangle {
        id: thumb
        width: Math.round(root.thumbW)
        height: Math.round(root.thumbSz)
        x: Math.round(root.thumbCX - width * 0.5)
        y: Math.round((root.height - root.thumbSz) * 0.5)
        radius: Theme.radiusCircular
        color: root.thumbColor
        z: 2

        Behavior on color {
            ColorAnimation {
                duration: Theme.durationNormal
                easing.type: Theme.easingEasyEase
            }
        }
    }

    // Keyboard focus ring.
    Rectangle {
        x: track.x - Theme.spaceXXS
        y: track.y - Theme.spaceXXS
        width: track.width + Theme.spaceXS
        height: track.height + Theme.spaceXS
        radius: Theme.radiusCircular
        color: "transparent"
        border.width: Theme.strokeThick
        border.color: Theme.strokeFocus
        visible: root.activeFocus
        z: 3
    }

    Text {
        id: labelText
        visible: root.label.length > 0
        x: root.trackW + (root.label.length > 0 ? Theme.spaceS : 0)
        y: Math.round((root.height - implicitHeight) * 0.5)
        text: root.label
        color: root.interactive ? Theme.fg1 : Theme.fgDisabled
        font.family: Theme.fontFamily
        font.pixelSize: root.isSmall ? Theme.fontSizeCaption1 : Theme.fontSizeBody1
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
