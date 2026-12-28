import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Navigation Bar / Rail (m3.material.io/components/navigation-bar & navigation-rail)
// Set orientation: "horizontal" (Navigation Bar) or "vertical" (Navigation Rail).
Rectangle {
    id: root

    property var items: []          // [{ id, icon, label, badge? }]
    property string activeId: ""
    property string orientation: "horizontal" // "horizontal" | "vertical"
    property bool showLabels: true

    signal selected(string id)

    readonly property bool isRail: orientation === "vertical"

    implicitWidth: isRail ? 76 : Math.max(200, barRow.implicitWidth + 16)
    implicitHeight: isRail ? Math.max(200, railCol.implicitHeight + 16) : 64
    color: Theme.surfaceContainer

    RowLayout {
        id: barRow
        visible: !root.isRail
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 4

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
        anchors.topMargin: 10
        anchors.bottomMargin: 10
        spacing: 4

        Repeater {
            model: root.isRail ? root.items : []
            delegate: NavDest {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
            }
        }

        Item { Layout.fillHeight: true }
    }

    component NavDest: Item {
        id: dest
        required property var modelData
        readonly property bool isActive: root.activeId === String(modelData.id)
        readonly property bool hovered: destM.containsMouse
        readonly property bool pressed: destM.pressed

        Column {
            anchors.centerIn: parent
            spacing: 4

            // Square active indicator around icon
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: dest.isActive ? 56 : (dest.hovered ? 48 : 36)
                height: 32
                radius: 0
                color: dest.isActive ? Theme.secondaryContainer : "transparent"
                Behavior on width {
                    NumberAnimation {
                        duration: Theme.motionFastSpatialDuration
                        easing.type: Theme.motionSpatialEasing
                        easing.overshoot: Theme.motionFastOvershoot
                    }
                }
                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: Theme.stateLayer(dest.isActive ? Theme.on_secondary_container : Theme.foreground, dest.hovered, dest.pressed, false)
                }

                M3Icon {
                    anchors.centerIn: parent
                    icon: String(dest.modelData.icon || "")
                    size: Theme.sf(18)
                    filled: dest.isActive
                    color: dest.isActive ? Theme.on_secondary_container : Theme.on_surface_variant
                }

                Rectangle {
                    visible: String(dest.modelData.badge || "").length > 0
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 2
                    anchors.rightMargin: 4
                    implicitWidth: Math.max(14, railBadgeLbl.implicitWidth + 6)
                    implicitHeight: 14
                    radius: Theme.radiusPill
                    color: dest.isActive ? Theme.primary : Theme.surfaceContainerHighest

                    Text {
                        id: railBadgeLbl
                        anchors.centerIn: parent
                        text: String(dest.modelData.badge || "")
                        color: dest.isActive ? Theme.on_primary : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(7)
                        font.bold: true
                    }
                }
            }

            Text {
                visible: root.showLabels && String(dest.modelData.label || "").length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                text: String(dest.modelData.label || "")
                color: dest.isActive ? Theme.foreground : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.weight: dest.isActive ? Font.DemiBold : Font.Normal
            }
        }

        MouseArea {
            id: destM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.selected(String(dest.modelData.id))
        }
    }
}
