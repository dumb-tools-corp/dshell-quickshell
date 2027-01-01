import QtQuick
import ".."

// Base UI chip.
// Variants: "filter" | "assist" | "input" | "suggestion" | "filled" | "outline" | "brand"
Rectangle {
    id: root

    property string variant: "filter"
    property string label: ""
    property string icon: ""
    property bool selected: false
    property bool closable: variant === "input"
    property int chipHeight: 28
    property bool circular: false

    signal clicked()
    signal closeClicked()

    readonly property bool hovered: chipMouse.containsMouse && enabled
    readonly property bool pressed: chipMouse.pressed && enabled
    readonly property string _v: variant.toLowerCase()
    readonly property bool _filled: _v === "filled" || _v === "assist" || _v === "input"
    readonly property bool _brand: _v === "brand"

    readonly property color fgColor: {
        if (root.selected) return Theme.fgOnBrand;
        if (root._brand) return root.pressed ? Theme.compoundBrandFgPressed : (root.hovered ? Theme.compoundBrandFgHover : Theme.compoundBrandFg);
        if (root.pressed) return Theme.fg1;
        return root.hovered ? Theme.fg2Hover : Theme.fg2;
    }

    readonly property color bgColor: {
        if (root.selected) return root.pressed ? Theme.brandBgPressed : (root.hovered ? Theme.brandBgHover : Theme.brandBg);
        if (root._brand) return root.pressed ? Theme.brandBg2Pressed : (root.hovered ? Theme.brandBg2Hover : Theme.brandBg2);
        if (root._filled) return root.pressed ? Theme.bg2Pressed : (root.hovered ? Theme.bg2Hover : Theme.bg2);
        return root.pressed ? Theme.subtleBgPressed : (root.hovered ? Theme.subtleBgHover : Theme.subtleBg);
    }

    readonly property color borderColor: {
        if (root.activeFocus) return Theme.strokeFocus;
        if (root.selected) return Theme.compoundBrandStroke;
        if (root._filled || root._brand) return "transparent";
        return root.pressed ? Theme.stroke1Pressed : (root.hovered ? Theme.stroke1Hover : Theme.stroke1);
    }

    activeFocusOnTab: enabled
    Accessible.role: variant === "filter" ? Accessible.CheckBox : Accessible.Button
    Accessible.checked: selected
    Accessible.name: label

    implicitWidth: chipRow.implicitWidth + Theme.spaceXL
    implicitHeight: chipHeight
    opacity: enabled ? 1.0 : 0.42
    color: bgColor
    radius: Theme.windowRounding
    border.width: activeFocus ? Theme.strokeThick : Theme.strokeThin
    border.color: borderColor
    clip: true

    Behavior on color {
        ColorAnimation {
            duration: Theme.durationFaster
            easing.type: Theme.easingEasyEase
        }
    }
    Behavior on radius {
        NumberAnimation {
            duration: Theme.durationFaster
            easing.type: Theme.easingEasyEase
        }
    }

    Keys.onReturnPressed: if (enabled) root.clicked()
    Keys.onSpacePressed: if (enabled) root.clicked()

    Row {
        id: chipRow
        anchors.centerIn: parent
        spacing: Theme.spaceXS

        BaseIcon {
            visible: (root._v === "filter" && root.selected) || root.icon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            icon: (root._v === "filter" && root.selected) ? "check" : root.icon
            size: Theme.sf(13)
            filled: root.selected
            color: root.selected ? Theme.fgOnBrand : (root._brand ? Theme.compoundBrandFg : Theme.fg3)
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.fgColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeCaption1
            font.weight: root.selected ? Font.DemiBold : Font.Medium
        }

        Item {
            visible: root.closable
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16

            BaseIcon {
                anchors.centerIn: parent
                icon: "x"
                size: Theme.sf(12)
                color: root.selected ? Theme.fgOnBrand : (closeM.containsMouse ? Theme.compoundBrandFgHover : Theme.fg3)
            }

            MouseArea {
                id: closeM
                anchors.fill: parent
                anchors.margins: -3
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeClicked()
            }
        }
    }

    MouseArea {
        id: chipMouse
        anchors.fill: parent
        anchors.rightMargin: root.closable ? 22 : 0
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
