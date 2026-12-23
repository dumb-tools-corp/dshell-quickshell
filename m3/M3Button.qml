import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Button (m3.material.io/components/all-buttons)
// Variants: "filled" | "tonal" | "outlined" | "text" | "elevated" | "danger"
// Sizes:    "xs" (28px) | "sm" (32px) | "md" (38px)
// Morphs from full pill to rounded-rect on press or when toggle-selected, with spring physics.
Rectangle {
    id: root

    property string variant: "tonal"
    property string size: "sm"
    property string label: ""
    property string icon: ""
    property string trailingIcon: ""
    property bool checkable: false
    property bool checked: false
    property bool iconFilled: false
    property bool fillWidth: false
    property string accessibleName: ""

    signal clicked()

    readonly property bool hovered: btnMouse.containsMouse && enabled
    readonly property bool pressed: btnMouse.pressed && enabled
    readonly property int btnHeight: size === "xs" ? 28 : (size === "md" ? 38 : 32)
    readonly property int padX: size === "xs" ? 12 : (size === "md" ? 20 : 14)
    readonly property int iconPx: size === "xs" ? Theme.sf(13) : (size === "md" ? Theme.sf(16) : Theme.sf(14))

    readonly property color bgColor: {
        if (checkable && checked) return Theme.primary;
        if (variant === "filled") return Theme.primary;
        if (variant === "danger") return Theme.error;
        if (variant === "tonal") return Theme.primaryContainer;
        if (variant === "elevated") return Theme.surfaceContainerHigh;
        if (variant === "outlined") return "transparent";
        return "transparent";
    }
    readonly property color fgColor: {
        if (checkable && checked) return Theme.on_primary;
        if (variant === "filled") return Theme.on_primary;
        if (variant === "danger") return Theme.on_error;
        if (variant === "tonal") return Theme.on_primary_container;
        if (variant === "elevated") return Theme.primary;
        if (variant === "text") return Theme.primary;
        return Theme.foreground;
    }

    activeFocusOnTab: enabled
    Accessible.role: checkable ? Accessible.CheckBox : Accessible.Button
    Accessible.checked: checkable ? checked : false
    Accessible.name: accessibleName.length > 0 ? accessibleName : (label.length > 0 ? label : icon)

    Layout.fillWidth: fillWidth
    implicitWidth: contentRow.implicitWidth + padX * 2
    implicitHeight: btnHeight
    opacity: enabled ? 1.0 : 0.42
    color: bgColor
    border.width: activeFocus ? 2 : (variant === "outlined" || (!Theme.expressive && variant !== "text") ? 1 : 0)
    border.color: activeFocus
        ? Theme.primary
        : (variant === "danger" ? Theme.error : (checkable && checked ? Theme.primary : Theme.outline_variant))
    radius: pressed
        ? Theme.pressMorphRadius
        : (checkable && checked ? Theme.shapeMedium : Theme.radiusPill)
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

    // M3 State layer overlay
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: Theme.stateLayer(root.fgColor, root.hovered, root.pressed, root.activeFocus)
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: (root.icon.length > 0 && root.label.length > 0) ? 6 : 0

        M3Icon {
            visible: root.icon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            icon: root.icon
            size: root.iconPx
            filled: root.iconFilled || (root.checkable && root.checked)
            color: root.fgColor
        }

        Text {
            visible: root.label.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.fgColor
            font.family: Theme.fontFamily
            font.pixelSize: root.size === "xs" ? Theme.sf(10) : Theme.fontSizeSmall
            font.weight: (root.variant === "filled" || root.variant === "danger" || (root.checkable && root.checked))
                ? Font.DemiBold
                : Font.Medium
        }

        M3Icon {
            visible: root.trailingIcon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            icon: root.trailingIcon
            size: root.iconPx
            color: root.fgColor
        }
    }

    MouseArea {
        id: btnMouse
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
