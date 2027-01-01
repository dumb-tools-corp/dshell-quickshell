import QtQuick
import QtQuick.Layouts
import ".."

// Base UI button.
// Variants: "secondary" | "tonal" | "primary" | "filled" | "outline" | "outlined"
//           "subtle" | "text" | "transparent" | "elevated" | "danger"
// Sizes:    "xs" (24px) | "sm" (32px) | "md" (38px)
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
    readonly property string _v: variant.toLowerCase()
    readonly property bool isPrimary: _v === "primary" || _v === "filled"
    readonly property bool isSecondary: _v === "secondary" || _v === "tonal" || _v === ""
    readonly property bool isOutline: _v === "outline" || _v === "outlined"
    readonly property bool isSubtle: _v === "subtle" || _v === "text"
    readonly property bool isTransparent: _v === "transparent"
    readonly property bool isElevated: _v === "elevated"
    readonly property bool isDanger: _v === "danger"
    readonly property bool selected: checkable && checked

    readonly property int btnHeight: size === "xs" ? Theme.controlHeightXs
        : (size === "md" ? Theme.controlHeightMd : Theme.controlHeightSm)
    readonly property int padX: size === "xs" ? Theme.spaceS : (size === "md" ? Theme.spaceL : Theme.spaceM)
    readonly property int iconPx: size === "xs" ? Theme.sf(12) : (size === "md" ? Theme.sf(16) : Theme.sf(14))

    readonly property color bgColor: {
        if (selected) return pressed ? Theme.brandBgPressed : (hovered ? Theme.brandBgHover : Theme.brandBg);
        if (isDanger) return pressed ? Theme.mix(Theme.error, Theme.bg3, 0.20) : (hovered ? Theme.mix(Theme.error, Theme.fg1, 0.14) : Theme.error);
        if (isPrimary) return pressed ? Theme.brandBgPressed : (hovered ? Theme.brandBgHover : Theme.brandBg);
        if (isSecondary) return pressed ? Theme.bg1Pressed : (hovered ? Theme.bg1Hover : Theme.bg1);
        if (isElevated) return pressed ? Theme.cardBgPressed : (hovered ? Theme.cardBgHover : Theme.cardBg);
        return pressed ? Theme.subtleBgPressed : (hovered ? Theme.subtleBgHover : Theme.subtleBg);
    }

    readonly property color fgColor: {
        if (selected || isPrimary) return Theme.fgOnBrand;
        if (isDanger) return Theme.on_error;
        if (isSubtle) return pressed ? Theme.fg2Pressed : (hovered ? Theme.fg2Hover : Theme.fg2);
        return Theme.fg1;
    }

    readonly property color borderColor: {
        if (activeFocus) return Theme.strokeFocus;
        if (isSecondary) return pressed ? Theme.stroke1Pressed : (hovered ? Theme.stroke1Hover : Theme.stroke1);
        if (isOutline) return pressed ? Theme.stroke1Pressed : (hovered ? Theme.stroke1Hover : Theme.stroke1);
        if (isElevated) return Theme.stroke2;
        return "transparent";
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
    radius: Theme.radiusMedium
    border.width: activeFocus ? Theme.strokeThick : ((isSecondary || isOutline || isElevated) ? Theme.strokeThin : 0)
    border.color: borderColor
    clip: true

    Behavior on color {
        ColorAnimation {
            duration: Theme.durationFaster
            easing.type: Theme.easingEasyEase
        }
    }

    Keys.onReturnPressed: if (enabled) root.clicked()
    Keys.onSpacePressed: if (enabled) root.clicked()

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: (root.icon.length > 0 && root.label.length > 0) ? (root.size === "xs" ? Theme.spaceXS : Theme.spaceS) : 0

        BaseIcon {
            visible: root.icon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            icon: root.icon
            size: root.iconPx
            filled: root.iconFilled || root.selected
            color: (root.isSubtle && root.hovered && !root.selected) ? Theme.compoundBrandFg : root.fgColor
        }

        Text {
            visible: root.label.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.fgColor
            font.family: Theme.fontFamily
            font.pixelSize: root.size === "md" ? Theme.fontSizeBody1 : Theme.fontSizeCaption1
            font.weight: (root.selected || root.isPrimary || root.isDanger) ? Font.DemiBold : Font.Medium
        }

        BaseIcon {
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
