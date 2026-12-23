import QtQuick
import ".."

// Material 3 Expressive Icon Button (m3.material.io/components/all-buttons)
// Variants: "standard" | "filled" | "tonal" | "outlined"
// Circular at rest; morphs into rounded-square on press or toggle-selected with spring physics.
Rectangle {
    id: root

    property string icon: ""
    property string variant: "standard"
    property int buttonSize: 32
    property int iconSize: Theme.sf(15)
    property bool checkable: false
    property bool checked: false
    property bool danger: false
    property bool showFocusRing: true
    property string accessibleName: ""

    signal clicked()

    readonly property bool hovered: icMouse.containsMouse && enabled
    readonly property bool pressed: icMouse.pressed && enabled
    readonly property bool focusHighlighted: activeFocus && showFocusRing

    readonly property color bgColor: {
        if (danger && (hovered || pressed)) return Theme.error;
        if (checkable && checked) {
            if (variant === "filled") return Theme.primary;
            if (variant === "outlined") return Theme.inverseSurface;
            return Theme.primaryContainer;
        }
        if (variant === "filled") return Theme.primary;
        if (variant === "tonal") return Theme.surfaceContainerHigh;
        return "transparent";
    }
    readonly property color fgColor: {
        if (danger && (hovered || pressed)) return Theme.on_error;
        if (danger) return Theme.error;
        if (checkable && checked) {
            if (variant === "filled") return Theme.on_primary;
            if (variant === "outlined") return Theme.on_inverse_surface;
            return Theme.primary;
        }
        if (variant === "filled") return Theme.on_primary;
        if (variant === "tonal") return Theme.foreground;
        return Theme.on_surface_variant;
    }

    activeFocusOnTab: enabled
    Accessible.role: checkable ? Accessible.CheckBox : Accessible.Button
    Accessible.checked: checkable ? checked : false
    Accessible.name: accessibleName.length > 0 ? accessibleName : icon

    implicitWidth: buttonSize
    implicitHeight: buttonSize
    opacity: enabled ? 1.0 : 0.42
    color: bgColor
    border.width: focusHighlighted ? 2 : (variant === "outlined" ? 1 : 0)
    border.color: focusHighlighted
        ? Theme.primary
        : ((checkable && checked) ? Theme.primary : Theme.outline_variant)
    radius: (pressed || (checkable && checked)) ? Theme.pressMorphRadius : Theme.radiusPill
    clip: true

    Behavior on radius {
        NumberAnimation {
            duration: Theme.motionFastSpatialDuration
            easing.type: Theme.motionSpatialEasing
            easing.overshoot: Theme.motionFastOvershoot
        }
    }
    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

    Keys.onReturnPressed: if (enabled) root.clicked()
    Keys.onSpacePressed: if (enabled) root.clicked()

    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: Theme.stateLayer(root.fgColor, root.hovered, root.pressed, root.focusHighlighted)
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }

    M3Icon {
        anchors.centerIn: parent
        icon: root.icon
        size: root.iconSize
        filled: root.checkable && root.checked
        color: root.fgColor
    }

    MouseArea {
        id: icMouse
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
