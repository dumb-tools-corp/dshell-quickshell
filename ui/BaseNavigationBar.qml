import QtQuick
import QtQuick.Layouts
import ".."

// Base UI Navigation Bar / Rail
// Set orientation: "horizontal" (bottom 3px brand pill indicator) or "vertical" (left 3px brand pill indicator).
Rectangle {
    id: root

    property var items: []          // [{ id, icon, label, badge? }]
    property string activeId: ""
    property string orientation: "horizontal" // "horizontal" | "vertical"
    property bool showLabels: true

    signal selected(string id)

    readonly property bool isRail: orientation === "vertical"

    implicitWidth: isRail ? 76 : Math.max(200, barRow.implicitWidth + Theme.spaceL)
    implicitHeight: isRail ? Math.max(200, railCol.implicitHeight + Theme.spaceL) : 64
    color: Theme.bg1

    RowLayout {
        id: barRow
        visible: !root.isRail
        anchors.fill: parent
        anchors.leftMargin: Theme.spaceS
        anchors.rightMargin: Theme.spaceS
        anchors.topMargin: Theme.spaceXS
        anchors.bottomMargin: Theme.spaceXS
        spacing: Theme.spaceXS

        Repeater {
            model: !root.isRail ? root.items : []
            delegate: NavDest {
                Layout.fillWidth: true
                Layout.fillHeight: true
            }
        }
    }

    ColumnLayout {
        id: railCol
        visible: root.isRail
        anchors.fill: parent
        anchors.leftMargin: Theme.spaceXS
        anchors.rightMargin: Theme.spaceXS
        anchors.topMargin: Theme.spaceMNudge
        anchors.bottomMargin: Theme.spaceMNudge
        spacing: Theme.spaceXS

        Repeater {
            model: root.isRail ? root.items : []
            delegate: NavDest {
                Layout.fillWidth: true
                Layout.preferredHeight: root.showLabels ? 52 : 44
            }
        }

        Item { Layout.fillHeight: true }
    }

    component NavDest: Rectangle {
        id: dest
        required property var modelData
        readonly property bool isActive: root.activeId === String(modelData.id)
        readonly property bool hovered: destM.containsMouse && root.enabled
        readonly property bool pressed: destM.pressed && root.enabled

        radius: Theme.radiusMedium
        color: {
            if (!root.enabled) return Theme.subtleBg;
            if (pressed) return Theme.subtleBgPressed;
            if (isActive) return Theme.subtleBgSelected;
            if (hovered) return Theme.subtleBgHover;
            return Theme.subtleBg;
        }
        Behavior on color {
            ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate }
        }

        // Vertical rail: 3px left vertical brand pill indicator
        Rectangle {
            visible: root.isRail && dest.isActive
            anchors.left: parent.left
            anchors.leftMargin: Theme.spaceXXS
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.strokeThicker
            height: 18
            radius: Theme.radiusCircular
            color: Theme.compoundBrandStroke
        }

        // Horizontal bar: 3px bottom brand pill indicator
        Rectangle {
            visible: !root.isRail && dest.isActive
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.spaceXXS
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.max(20, Math.min(parent.width - Theme.spaceL, 32))
            height: Theme.strokeThicker
            radius: Theme.radiusCircular
            color: Theme.compoundBrandStroke
        }

        Column {
            anchors.centerIn: parent
            spacing: Theme.spaceXXS

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 36
                height: 24

                BaseIcon {
                    anchors.centerIn: parent
                    icon: String(dest.modelData.icon || "")
                    size: Theme.sf(18)
                    filled: dest.isActive
                    color: {
                        if (!root.enabled) return Theme.fgDisabled;
                        if (dest.isActive) return Theme.compoundBrandFg;
                        return dest.hovered ? Theme.fg2Hover : Theme.fg2;
                    }
                    Behavior on color {
                        ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate }
                    }
                }

                Rectangle {
                    visible: String(dest.modelData.badge || "").length > 0
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: -2
                    anchors.rightMargin: 0
                    implicitWidth: Math.max(14, railBadgeLbl.implicitWidth + Theme.spaceSNudge)
                    implicitHeight: 14
                    radius: Theme.radiusCircular
                    color: dest.isActive ? Theme.brandBg : Theme.bg6

                    Text {
                        id: railBadgeLbl
                        anchors.centerIn: parent
                        text: String(dest.modelData.badge || "")
                        color: dest.isActive ? Theme.fgOnBrand : Theme.fg2
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(8)
                        font.weight: Font.DemiBold
                    }
                }
            }

            Text {
                visible: root.showLabels && String(dest.modelData.label || "").length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                text: String(dest.modelData.label || "")
                color: {
                    if (!root.enabled) return Theme.fgDisabled;
                    if (dest.isActive) return Theme.fg1;
                    return dest.hovered ? Theme.fg2Hover : Theme.fg2;
                }
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption2
                font.weight: dest.isActive ? Font.DemiBold : Font.Normal
            }
        }

        MouseArea {
            id: destM
            anchors.fill: parent
            enabled: root.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.selected(String(dest.modelData.id))
        }
    }
}
