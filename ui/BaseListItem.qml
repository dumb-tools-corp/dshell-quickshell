import QtQuick
import QtQuick.Layouts
import ".."

// Base UI List Item
// 4px rounded subtle row with hover/pressed/selected states, 3px left brand accent pill
// when selected, optional leading icon/badge, overline/headline/supporting text, trailing slot,
// and optional crisp hairline divider.
Rectangle {
    id: root

    property string position: "single" // "single" | "first" | "middle" | "last"
    property string headline: ""
    property string supportingText: ""
    property string overline: ""
    property string leadingIcon: ""
    property color leadingIconColor: selected ? Theme.compoundBrandFg : Theme.fg2
    property bool leadingIconBadge: false
    property bool interactive: false
    property bool selected: false
    property bool showDivider: false
    property int padX: 16
    property int padY: 12
    default property alias trailing: trailingSlot.data

    signal clicked()
    signal rightClicked()

    readonly property bool hovered: (interactive ? itemMouse.containsMouse : itemHover.hovered) && enabled
    readonly property bool pressed: interactive && itemMouse.pressed && enabled

    Layout.fillWidth: true
    implicitHeight: Math.max(48, bodyRow.implicitHeight + padY * 2)
    opacity: enabled ? 1.0 : 0.45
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

    activeFocusOnTab: interactive && enabled
    Accessible.role: Accessible.ListItem
    Accessible.name: headline + (supportingText.length > 0 ? (", " + supportingText) : "")

    Keys.onReturnPressed: if (interactive && enabled) root.clicked()
    Keys.onSpacePressed: if (interactive && enabled) root.clicked()

    // 3px left vertical brand accent pill when selected
    Rectangle {
        visible: root.selected
        anchors.left: parent.left
        anchors.leftMargin: Theme.spaceXXS
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.strokeThicker
        height: Math.min(20, Math.max(16, Math.round(parent.height * 0.45)))
        radius: Theme.radiusCircular
        color: Theme.compoundBrandStroke
    }

    // Optional crisp hairline divider
    Rectangle {
        visible: root.showDivider && (root.position === "first" || root.position === "middle")
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.padX
        anchors.rightMargin: root.padX
        height: Theme.strokeThin
        color: Theme.stroke3
    }

    HoverHandler {
        id: itemHover
        enabled: !root.interactive
    }

    MouseArea {
        id: itemMouse
        anchors.fill: parent
        visible: root.interactive
        enabled: root.interactive && root.enabled
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (m) => {
            if (m.button === Qt.RightButton) root.rightClicked();
            else root.clicked();
        }
    }

    RowLayout {
        id: bodyRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: root.padX
        anchors.rightMargin: root.padX
        spacing: Theme.spaceM

        Rectangle {
            visible: root.leadingIcon.length > 0 && root.leadingIconBadge
            Layout.preferredWidth: 32
            Layout.preferredHeight: 32
            radius: Theme.radiusMedium
            color: root.selected ? Theme.brandBg2 : Theme.bg2

            BaseIcon {
                anchors.fill: parent
                icon: root.leadingIcon
                size: Theme.sf(16)
                filled: root.selected
                color: root.selected ? Theme.compoundBrandFg : root.leadingIconColor
            }
        }

        BaseIcon {
            visible: root.leadingIcon.length > 0 && !root.leadingIconBadge
            icon: root.leadingIcon
            size: Theme.sf(18)
            filled: root.selected
            color: root.leadingIconColor
        }

        ColumnLayout {
            visible: root.headline.length > 0 || root.supportingText.length > 0 || root.overline.length > 0
            Layout.fillWidth: true
            spacing: Theme.spaceXXS

            Text {
                visible: root.overline.length > 0
                Layout.fillWidth: true
                text: root.overline
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption2
                font.weight: Font.DemiBold
                font.letterSpacing: 0.6
                elide: Text.ElideRight
            }

            Text {
                visible: root.headline.length > 0
                Layout.fillWidth: true
                text: root.headline
                color: root.enabled ? Theme.fg1 : Theme.fgDisabled
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeBody1
                font.weight: root.selected ? Font.DemiBold : Font.Medium
                elide: Text.ElideRight
            }

            Text {
                visible: root.supportingText.length > 0
                Layout.fillWidth: true
                text: root.supportingText
                color: root.enabled ? Theme.fg3 : Theme.fgDisabled
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption1
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }

        RowLayout {
            id: trailingSlot
            spacing: Theme.spaceSNudge
            visible: children.length > 0
        }
    }
}
