import QtQuick
import ".."

// Base UI checkbox with checked, indeterminate and optional label states.
Item {
    id: root

    property bool checked: false
    property bool indeterminate: false
    property string label: ""
    property bool interactive: true
    property string size: "medium"

    signal toggled()

    readonly property bool isOn: checked || indeterminate
    readonly property bool hovered: cbMouse.containsMouse && interactive
    readonly property bool pressed: cbMouse.pressed && interactive
    readonly property real boxSize: size === "large" ? 20 : 16

    readonly property color boxBg: {
        if (root.indeterminate) return "transparent";
        if (root.checked) return root.pressed ? Theme.compoundBrandBgPressed : (root.hovered ? Theme.compoundBrandBgHover : Theme.compoundBrandBg);
        return "transparent";
    }
    readonly property color boxBorderColor: {
        if (!root.interactive) return Theme.strokeDisabled;
        if (root.indeterminate) return root.pressed ? Theme.compoundBrandStrokePressed : (root.hovered ? Theme.compoundBrandStrokeHover : Theme.compoundBrandStroke);
        if (root.checked) return root.pressed ? Theme.compoundBrandBgPressed : (root.hovered ? Theme.compoundBrandBgHover : Theme.compoundBrandBg);
        return root.pressed ? Theme.strokeAccessiblePressed : (root.hovered ? Theme.strokeAccessibleHover : Theme.strokeAccessible);
    }
    readonly property color markColor: {
        if (root.indeterminate) return root.pressed ? Theme.compoundBrandFgPressed : (root.hovered ? Theme.compoundBrandFgHover : Theme.compoundBrandFg);
        return Theme.fgOnBrand;
    }
    readonly property color labelColor: {
        if (!root.interactive) return Theme.fgDisabled;
        if (root.isOn || root.pressed) return Theme.fg1;
        return root.hovered ? Theme.fg2 : Theme.fg3;
    }

    activeFocusOnTab: interactive
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: checked
    Accessible.name: label.length > 0 ? label : "Checkbox"

    implicitWidth: cbRow.implicitWidth
    implicitHeight: Math.max(32, cbRow.implicitHeight)
    opacity: interactive ? 1.0 : 0.42

    Keys.onReturnPressed: if (interactive) root.toggled()
    Keys.onSpacePressed: if (interactive) root.toggled()

    Row {
        id: cbRow
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.label.length > 0 ? Theme.spaceS : 0

        Item {
            width: 32
            height: 32
            anchors.verticalCenter: parent.verticalCenter

            // 2px keyboard focus ring.
            Rectangle {
                anchors.centerIn: parent
                width: root.boxSize + Theme.spaceXS
                height: root.boxSize + Theme.spaceXS
                radius: Theme.radiusMedium
                color: "transparent"
                border.width: Theme.strokeThick
                border.color: Theme.strokeFocus
                visible: root.activeFocus
                z: 2
            }

            Rectangle {
                id: cbBox
                anchors.centerIn: parent
                width: root.boxSize
                height: root.boxSize
                radius: Theme.radiusSmall
                color: root.boxBg
                border.width: Theme.strokeThin
                border.color: root.boxBorderColor
                scale: root.pressed ? 0.92 : 1.0

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.durationFaster
                        easing.type: Theme.easingEasyEase
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.durationFaster
                        easing.type: Theme.easingEasyEase
                    }
                }

                BaseIcon {
                    anchors.centerIn: parent
                    visible: root.checked && !root.indeterminate
                    icon: "check"
                    size: Math.round(root.boxSize * 0.75)
                    color: Theme.fgOnBrand
                }

                Rectangle {
                    anchors.centerIn: parent
                    visible: root.indeterminate
                    width: Math.round(root.boxSize * 0.5)
                    height: Theme.strokeThick
                    radius: Theme.radiusSmall
                    color: root.markColor
                }
            }
        }

        Text {
            visible: root.label.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.labelColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeBody1

            Behavior on color {
                ColorAnimation {
                    duration: Theme.durationFaster
                    easing.type: Theme.easingEasyEase
                }
            }
        }
    }

    MouseArea {
        id: cbMouse
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
