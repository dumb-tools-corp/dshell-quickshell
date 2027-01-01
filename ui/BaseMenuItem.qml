import QtQuick
import QtQuick.Layouts
import ".."

// Base UI Menu Item
// 32px minimum height, 4px radius, subtle hover/pressed backgrounds,
// brand-accented icon on hover/selection, and muted caption shortcut.
Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property string shortcut: ""
    property string trailingIcon: ""
    property bool selected: false
    property bool danger: false

    signal clicked()

    readonly property bool hovered: itemM.containsMouse && enabled
    readonly property bool pressed: itemM.pressed && enabled
    readonly property color fgColor: {
        if (!enabled) return Theme.fgDisabled;
        if (danger) return Theme.error;
        if (selected || hovered || pressed) return Theme.fg1;
        return Theme.fg2;
    }

    Layout.fillWidth: true
    implicitHeight: Math.max(28, itemRow.implicitHeight + Theme.spaceXS * 2)
    radius: Theme.radiusMedium
    clip: true

    color: {
        if (!enabled) return Theme.subtleBg;
        if (pressed) return danger ? Theme.alpha(Theme.error, 0.16) : Theme.subtleBgPressed;
        if (hovered) return danger ? Theme.alpha(Theme.error, 0.10) : Theme.subtleBgHover;
        if (selected) return danger ? Theme.alpha(Theme.error, 0.14) : Theme.subtleBgSelected;
        return Theme.subtleBg;
    }
    border.width: activeFocus ? Theme.strokeThick : 0
    border.color: activeFocus ? Theme.strokeFocus : "transparent"

    activeFocusOnTab: enabled
    Accessible.role: Accessible.MenuItem
    Accessible.name: label

    Behavior on color {
        ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate }
    }

    Keys.onReturnPressed: if (enabled) root.clicked()
    Keys.onSpacePressed: if (enabled) root.clicked()

    RowLayout {
        id: itemRow
        anchors.fill: parent
        anchors.leftMargin: Theme.spaceS
        anchors.rightMargin: Theme.spaceS
        spacing: Theme.spaceS

        BaseIcon {
            visible: root.icon.length > 0
            icon: root.icon
            size: Theme.sf(14)
            filled: root.selected || root.hovered
            color: {
                if (!root.enabled) return Theme.fgDisabled;
                if (root.danger) return Theme.error;
                if (root.hovered || root.selected) return Theme.fg1;
                return Theme.fg2;
            }
            Behavior on color {
                ColorAnimation { duration: Theme.durationUltraFast }
            }
        }

        Text {
            Layout.fillWidth: true
            text: root.label
            elide: Text.ElideRight
            color: root.fgColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.weight: root.selected ? Font.DemiBold : Font.Normal
        }

        Text {
            visible: root.shortcut.length > 0
            text: root.shortcut
            color: root.enabled ? Theme.fg3 : Theme.fgDisabled
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeCaption1
        }

        BaseIcon {
            visible: root.trailingIcon.length > 0
            icon: root.trailingIcon
            size: Theme.sf(14)
            color: root.enabled ? Theme.fg3 : Theme.fgDisabled
        }
    }

    MouseArea {
        id: itemM
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
