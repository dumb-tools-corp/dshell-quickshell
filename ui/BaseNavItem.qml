import QtQuick
import QtQuick.Layouts
import ".."

// Base UI Navigation Item
// 4px subtle hover/pressed/selected row with a 3px left vertical brand pill indicator,
// brand icon and semibold label when active, and an optional compact badge pill.
Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property bool selected: false
    property string badge: ""

    signal clicked()

    readonly property bool hovered: navM.containsMouse && enabled
    readonly property bool pressed: navM.pressed && enabled

    Layout.fillWidth: true
    implicitHeight: 36
    radius: Theme.radiusMedium
    clip: true

    color: {
        if (!enabled) return Theme.subtleBg;
        if (pressed) return Theme.subtleBgPressed;
        if (selected) return Theme.subtleBgSelected;
        if (hovered) return Theme.subtleBgHover;
        return Theme.subtleBg;
    }
    border.width: activeFocus ? Theme.strokeThick : 0
    border.color: activeFocus ? Theme.strokeFocus : "transparent"

    activeFocusOnTab: enabled
    Accessible.role: Accessible.ListItem
    Accessible.name: label

    Behavior on color {
        ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate }
    }

    Keys.onReturnPressed: if (enabled) root.clicked()
    Keys.onSpacePressed: if (enabled) root.clicked()

    // 3px left vertical brand accent pill indicator
    Rectangle {
        visible: root.selected
        anchors.left: parent.left
        anchors.leftMargin: Theme.spaceXXS
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.strokeThicker
        height: 16
        radius: Theme.radiusCircular
        color: Theme.compoundBrandStroke
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.spaceM
        anchors.rightMargin: Theme.spaceMNudge
        spacing: Theme.spaceMNudge

        BaseIcon {
            visible: root.icon.length > 0
            icon: root.icon
            size: Theme.sf(16)
            filled: root.selected
            color: {
                if (!root.enabled) return Theme.fgDisabled;
                if (root.selected) return Theme.compoundBrandFg;
                return root.hovered ? Theme.fg2Hover : Theme.fg2;
            }
            Behavior on color {
                ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate }
            }
        }

        Text {
            Layout.fillWidth: true
            text: root.label
            elide: Text.ElideRight
            color: {
                if (!root.enabled) return Theme.fgDisabled;
                if (root.selected) return Theme.fg1;
                return root.hovered ? Theme.fg2Hover : Theme.fg2;
            }
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeBody1
            font.weight: root.selected ? Font.DemiBold : Font.Normal
        }

        Rectangle {
            visible: root.badge.length > 0
            implicitWidth: Math.max(18, badgeLbl.implicitWidth + Theme.spaceMNudge)
            implicitHeight: 18
            radius: Theme.radiusCircular
            color: root.selected ? Theme.brandBg : Theme.bg6

            Text {
                id: badgeLbl
                anchors.centerIn: parent
                text: root.badge
                color: root.selected ? Theme.fgOnBrand : Theme.fg2
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption2
                font.weight: Font.DemiBold
            }
        }
    }

    MouseArea {
        id: navM
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
