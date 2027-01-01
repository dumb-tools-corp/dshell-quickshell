import QtQuick
import ".."

// Base UI icon button.
// Variants: "standard" | "subtle" | "tonal" | "secondary" | "filled" | "primary"
//           "outlined" | "outline" | "transparent"
Rectangle {
    id: root

    property string icon: ""
    property string variant: "standard"
    property string size: "sm"
    property int buttonSize: size === "xs" ? Theme.controlHeightXs
        : (size === "md" ? Theme.controlHeightMd : Theme.controlHeightSm)
    property int iconSize: size === "xs" ? Theme.sf(12) : (size === "md" ? Theme.sf(16) : Theme.sf(15))
    property bool checkable: false
    property bool checked: false
    property bool danger: false
    property bool showFocusRing: true
    property string accessibleName: ""

    signal clicked()

    readonly property bool hovered: icMouse.containsMouse && enabled
    readonly property bool pressed: icMouse.pressed && enabled
    readonly property string _v: variant.toLowerCase()
    readonly property bool isSubtle: _v === "standard" || _v === "subtle" || _v === ""
    readonly property bool isTonal: _v === "tonal" || _v === "secondary"
    readonly property bool isFilled: _v === "filled" || _v === "primary"
    readonly property bool isOutline: _v === "outlined" || _v === "outline"
    readonly property bool isTransparent: _v === "transparent"
    readonly property bool selected: checkable && checked
    readonly property bool focusHighlighted: activeFocus && showFocusRing

    readonly property color bgColor: {
        if (danger && (hovered || pressed)) return pressed ? Theme.mix(Theme.error, Theme.bg3, 0.20) : Theme.error;
        if (selected) {
            if (isFilled) return pressed ? Theme.brandBgPressed : (hovered ? Theme.brandBgHover : Theme.brandBg);
            if (isTonal) return pressed ? Theme.brandBg2Pressed : (hovered ? Theme.brandBg2Hover : Theme.brandBg2);
            if (isOutline || isSubtle || isTransparent) return pressed ? Theme.subtleBgPressed : (hovered ? Theme.subtleBgHover : Theme.subtleBgSelected);
        }
        if (isFilled) return pressed ? Theme.brandBgPressed : (hovered ? Theme.brandBgHover : Theme.brandBg);
        if (isTonal) return pressed ? Theme.brandBg2Pressed : (hovered ? Theme.brandBg2Hover : Theme.brandBg2);
        if (isTransparent) return "transparent";
        return pressed ? Theme.subtleBgPressed : (hovered ? Theme.subtleBgHover : Theme.subtleBg);
    }

    readonly property color fgColor: {
        if (danger && (hovered || pressed)) return Theme.on_error;
        if (danger) return Theme.error;
        if (isFilled) return Theme.fgOnBrand;
        if (isTonal) return pressed ? Theme.compoundBrandFgPressed : (hovered ? Theme.compoundBrandFgHover : Theme.compoundBrandFg);
        if (selected) return pressed ? Theme.compoundBrandFgPressed : (hovered ? Theme.compoundBrandFgHover : Theme.compoundBrandFg);
        if (hovered) return Theme.compoundBrandFg;
        if (pressed) return Theme.compoundBrandFgPressed;
        if (isOutline) return Theme.fg1;
        return Theme.fg2;
    }

    readonly property color borderColor: {
        if (focusHighlighted) return Theme.strokeFocus;
        if (isOutline) return pressed ? Theme.stroke1Pressed : (hovered ? Theme.stroke1Hover : Theme.stroke1);
        return "transparent";
    }

    activeFocusOnTab: enabled
    Accessible.role: checkable ? Accessible.CheckBox : Accessible.Button
    Accessible.checked: checkable ? checked : false
    Accessible.name: accessibleName.length > 0 ? accessibleName : icon

    implicitWidth: buttonSize
    implicitHeight: buttonSize
    opacity: enabled ? 1.0 : 0.42
    radius: Theme.radiusMedium
    color: bgColor
    border.width: focusHighlighted ? Theme.strokeThick : (isOutline ? Theme.strokeThin : 0)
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

    BaseIcon {
        anchors.centerIn: parent
        icon: root.icon
        size: root.iconSize
        filled: root.selected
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
