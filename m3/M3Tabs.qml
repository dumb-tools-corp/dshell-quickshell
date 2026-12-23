import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Primary/Secondary Tabs (m3.material.io/components/tabs/overview)
// Sliding rounded active indicator bar (`3px`), filled active icon, bold active label, state layer.
Item {
    id: root

    // Array of { id, label, icon? }
    property var tabs: []
    property string activeId: ""
    property bool fillWidth: true
    property int tabHeight: 40

    signal selected(string id)

    readonly property int activeIndex: {
        for (let i = 0; i < tabs.length; i++) {
            if (String(tabs[i].id) === String(activeId)) return i;
        }
        return 0;
    }

    Layout.fillWidth: fillWidth
    implicitWidth: Math.max(160, tabRow.implicitWidth)
    implicitHeight: tabHeight

    // Bottom hairline
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Theme.outline_variant
    }

    RowLayout {
        id: tabRow
        anchors.fill: parent
        spacing: 0

        Repeater {
            id: tabRep
            model: root.tabs

            delegate: Item {
                id: tabItem
                required property var modelData
                required property int index

                readonly property bool active: String(root.activeId) === String(modelData.id)
                readonly property bool hovered: tabM.containsMouse
                readonly property bool pressed: tabM.pressed
                readonly property real contentW: tabInner.implicitWidth

                Layout.fillWidth: root.fillWidth
                Layout.fillHeight: true
                implicitWidth: tabInner.implicitWidth + 24

                // M3 State layer
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    radius: Theme.controlRadius
                    color: Theme.stateLayer(tabItem.active ? Theme.primary : Theme.foreground, tabItem.hovered, tabItem.pressed, false)
                    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                }

                Row {
                    id: tabInner
                    anchors.centerIn: parent
                    spacing: 6

                    M3Icon {
                        visible: tabItem.modelData.icon && String(tabItem.modelData.icon).length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        icon: String(tabItem.modelData.icon || "")
                        size: Theme.sf(15)
                        filled: tabItem.active
                        color: tabItem.active ? Theme.primary : Theme.on_surface_variant
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(tabItem.modelData.label || "")
                        color: tabItem.active ? Theme.primary : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: tabItem.active ? Font.DemiBold : Font.Medium
                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                    }
                }

                MouseArea {
                    id: tabM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selected(String(tabItem.modelData.id))
                }
            }
        }
    }

    // Sliding M3 Expressive active indicator pill bar (glides between tabs with spatial spring)
    Rectangle {
        id: activeBar
        readonly property Item curTab: tabRep.count > root.activeIndex ? tabRep.itemAt(root.activeIndex) : null
        visible: curTab !== null
        anchors.bottom: parent.bottom
        height: 3
        width: curTab ? Math.max(28, Math.min(curTab.width - 16, curTab.contentW + 10)) : 0
        x: curTab ? Math.round(curTab.x + (curTab.width - width) * 0.5) : 0
        topLeftRadius: Theme.expressive ? 3 : 0
        topRightRadius: Theme.expressive ? 3 : 0
        bottomLeftRadius: 0
        bottomRightRadius: 0
        color: Theme.primary

        Behavior on x {
            NumberAnimation {
                duration: Theme.motionDefaultSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionDefaultOvershoot * 0.5
            }
        }
        Behavior on width {
            NumberAnimation {
                duration: Theme.motionFastSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionFastOvershoot * 0.4
            }
        }
    }
}
