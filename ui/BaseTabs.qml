import QtQuick
import QtQuick.Layouts
import ".."

// Base UI Tabs
// Subtle hover pills, brand active icon, semibold active label,
// sliding 3px rounded brand bottom indicator bar, and subtle hover underline preview.
Item {
    id: root

    // Array of { id, label, icon? }
    property var tabs: []
    property string activeId: ""
    property bool fillWidth: true
    property int tabHeight: 40

    signal selected(string id)

    readonly property int activeIndex: {
        const list = tabs || [];
        for (let i = 0; i < list.length; i++) {
            if (String(list[i].id) === String(activeId)) return i;
        }
        return list.length > 0 ? 0 : -1;
    }

    property Item _activeTab: null
    property bool _animateBar: false

    function _syncActiveTab(allowAnimate) {
        const idx = root.activeIndex;
        const nextItem = (idx >= 0 && idx < tabRep.count) ? tabRep.itemAt(idx) : null;
        const prevItem = root._activeTab;
        root._animateBar = !!allowAnimate
            && root.visible
            && !Config.reducedMotion
            && prevItem !== null
            && nextItem !== null
            && prevItem !== nextItem
            && prevItem.width > 0
            && nextItem.width > 0;
        root._activeTab = nextItem;
    }

    onActiveIndexChanged: root._syncActiveTab(true)
    onVisibleChanged: {
        if (!visible) root._animateBar = false;
        else root._syncActiveTab(false);
    }
    Component.onCompleted: root._syncActiveTab(false)

    Layout.fillWidth: fillWidth
    implicitWidth: Math.max(160, tabRow.implicitWidth)
    implicitHeight: tabHeight

    // Bottom hairline
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Theme.strokeThin
        color: Theme.stroke3
    }

    RowLayout {
        id: tabRow
        anchors.fill: parent
        spacing: 0

        Repeater {
            id: tabRep
            model: root.tabs

            onItemAdded: (index, item) => {
                if (index === root.activeIndex) {
                    root._animateBar = false;
                    root._activeTab = item;
                } else {
                    root._syncActiveTab(false);
                }
            }
            onItemRemoved: (index, item) => {
                if (root._activeTab === item) {
                    root._animateBar = false;
                    root._activeTab = null;
                }
                root._syncActiveTab(false);
            }

            delegate: Item {
                id: tabItem
                required property var modelData
                required property int index

                readonly property bool active: String(root.activeId) === String(modelData.id)
                readonly property bool hovered: tabM.containsMouse && root.enabled
                readonly property bool pressed: tabM.pressed && root.enabled
                readonly property real contentW: tabInner.implicitWidth

                Layout.fillWidth: root.fillWidth
                Layout.fillHeight: true
                implicitWidth: tabInner.implicitWidth + Theme.spaceXXL

                // Subtle hover/pressed pill background
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: Theme.spaceXXS
                    radius: Theme.radiusMedium
                    color: tabItem.pressed
                        ? Theme.subtleBgPressed
                        : (tabItem.hovered ? Theme.subtleBgHover : Theme.subtleBg)
                    Behavior on color {
                        ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate }
                    }
                }

                // Subtle hover underline preview for inactive tabs
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: Theme.strokeThicker
                    width: Math.max(24, Math.min(parent.width - Theme.spaceL, tabItem.contentW + Theme.spaceS))
                    radius: Theme.radiusCircular
                    opacity: (!tabItem.active && (tabItem.hovered || tabItem.pressed)) ? 1.0 : 0.0
                    color: tabItem.pressed ? Theme.stroke1Pressed : Theme.stroke1Hover
                    Behavior on opacity {
                        NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate }
                    }
                    Behavior on color {
                        ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate }
                    }
                }

                Row {
                    id: tabInner
                    anchors.centerIn: parent
                    spacing: Theme.spaceSNudge

                    BaseIcon {
                        visible: tabItem.modelData.icon && String(tabItem.modelData.icon).length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        icon: String(tabItem.modelData.icon || "")
                        size: Theme.sf(15)
                        filled: tabItem.active
                        color: {
                            if (!root.enabled) return Theme.fgDisabled;
                            if (tabItem.active) {
                                return tabItem.pressed
                                    ? Theme.compoundBrandFgPressed
                                    : (tabItem.hovered ? Theme.compoundBrandFgHover : Theme.compoundBrandFg);
                            }
                            return tabItem.pressed
                                ? Theme.fg2Pressed
                                : (tabItem.hovered ? Theme.fg2Hover : Theme.fg2);
                        }
                        Behavior on color {
                            ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(tabItem.modelData.label || "")
                        color: {
                            if (!root.enabled) return Theme.fgDisabled;
                            if (tabItem.active) return Theme.fg1;
                            return tabItem.pressed
                                ? Theme.fg2Pressed
                                : (tabItem.hovered ? Theme.fg2Hover : Theme.fg2);
                        }
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeBody1
                        font.weight: tabItem.active ? Font.DemiBold : Font.Normal
                        Behavior on color {
                            ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate }
                        }
                    }
                }

                MouseArea {
                    id: tabM
                    anchors.fill: parent
                    enabled: root.enabled
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selected(String(tabItem.modelData.id))
                }
            }
        }
    }

    // Sliding 3px rounded brand active indicator bar
    Rectangle {
        id: activeBar
        readonly property real targetW: root._activeTab
            ? Math.max(28, Math.min(root._activeTab.width - Theme.spaceL, root._activeTab.contentW + Theme.spaceS))
            : 0
        visible: root._activeTab !== null && root._activeTab.width > 0
        anchors.bottom: parent.bottom
        height: Theme.strokeThicker
        width: targetW
        x: root._activeTab ? Math.round(root._activeTab.x + (root._activeTab.width - targetW) * 0.5) : 0
        radius: Theme.radiusCircular
        color: root.enabled ? Theme.compoundBrandStroke : Theme.fgDisabled

        Behavior on x {
            enabled: root._animateBar
            NumberAnimation {
                duration: Theme.durationNormal
                easing.type: Theme.easingDecelerate
            }
        }
        Behavior on width {
            enabled: root._animateBar
            NumberAnimation {
                duration: Theme.durationNormal
                easing.type: Theme.easingDecelerate
            }
        }
    }
}
