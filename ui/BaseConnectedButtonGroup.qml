import QtQuick
import QtQuick.Layouts
import ".."

// Base UI connected button group inside a crisp 4px outer frame.
Rectangle {
    id: root

    // Array of { value (or id/v), label (or l), icon? }
    property var options: []
    property var currentValue: null
    property bool fillWidth: false
    property bool showCheckIcon: true
    property int buttonHeight: 32
    property int horizontalPadding: 14
    property int spacing: 0

    signal selected(var value)

    function _valOf(item) {
        if (item.value !== undefined) return item.value;
        if (item.v !== undefined) return item.v;
        return item.id;
    }

    function _labelOf(item) {
        if (item.label !== undefined) return String(item.label);
        if (item.l !== undefined) return String(item.l);
        return String(_valOf(item) || "");
    }

    readonly property int activeIndex: {
        const list = root.options || [];
        for (let i = 0; i < list.length; i++) {
            if (String(root.currentValue) === String(root._valOf(list[i]))) return i;
        }
        return -1;
    }

    property Item _activeSeg: null
    property bool _animatePill: false

    function _syncActiveSeg(allowAnimate) {
        const idx = root.activeIndex;
        const nextItem = (idx >= 0 && idx < segRep.count) ? segRep.itemAt(idx) : null;
        const prevItem = root._activeSeg;
        root._animatePill = !!allowAnimate
            && root.visible
            && !Config.reducedMotion
            && prevItem !== null
            && nextItem !== null
            && prevItem !== nextItem
            && prevItem.width > 0
            && nextItem.width > 0;
        root._activeSeg = nextItem;
    }

    onActiveIndexChanged: root._syncActiveSeg(true)
    onVisibleChanged: {
        if (!visible) root._animatePill = false;
        else root._syncActiveSeg(false);
    }
    Component.onCompleted: root._syncActiveSeg(false)

    Layout.fillWidth: fillWidth
    implicitWidth: inner.implicitWidth + Theme.strokeThin * 2
    implicitHeight: buttonHeight
    opacity: enabled ? 1.0 : 0.42
    radius: Theme.radiusMedium
    color: Theme.bg2
    border.width: Theme.strokeThin
    border.color: Theme.stroke1

    // Sliding active pill background behind the active segment
    Item {
        anchors.fill: parent
        anchors.margins: Theme.strokeThin
        clip: true

        Rectangle {
            id: activePill
            visible: root._activeSeg !== null && root._activeSeg.width > 0
            x: root._activeSeg ? root._activeSeg.x : 0
            y: 0
            width: root._activeSeg ? root._activeSeg.width : 0
            height: parent.height
            radius: Theme.windowRounding
            color: Theme.bg1Selected

            Behavior on x {
                enabled: root._animatePill
                NumberAnimation {
                    duration: Theme.durationNormal
                    easing.type: Theme.easingDecelerate
                }
            }
            Behavior on width {
                enabled: root._animatePill
                NumberAnimation {
                    duration: Theme.durationNormal
                    easing.type: Theme.easingDecelerate
                }
            }
        }

        Rectangle {
            id: activeIndicator
            visible: root._activeSeg !== null && root._activeSeg.width > 0
            x: root._activeSeg ? (root._activeSeg.x + Theme.spaceSNudge) : 0
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.spaceXXS
            width: root._activeSeg ? Math.max(0, root._activeSeg.width - Theme.spaceSNudge * 2) : 0
            height: Theme.strokeThick
            radius: Theme.radiusCircular
            color: Theme.compoundBrandStroke
            z: 2

            Behavior on x {
                enabled: root._animatePill
                NumberAnimation {
                    duration: Theme.durationNormal
                    easing.type: Theme.easingDecelerate
                }
            }
            Behavior on width {
                enabled: root._animatePill
                NumberAnimation {
                    duration: Theme.durationNormal
                    easing.type: Theme.easingDecelerate
                }
            }
        }
    }

    RowLayout {
        id: inner
        anchors.fill: parent
        anchors.margins: Theme.strokeThin
        spacing: root.spacing

        Repeater {
            id: segRep
            model: root.options

            onItemAdded: (index, item) => {
                if (index === root.activeIndex) {
                    root._animatePill = false;
                    root._activeSeg = item;
                } else {
                    root._syncActiveSeg(false);
                }
            }
            onItemRemoved: (index, item) => {
                if (root._activeSeg === item) {
                    root._animatePill = false;
                    root._activeSeg = null;
                }
                root._syncActiveSeg(false);
            }

            delegate: Rectangle {
                id: seg
                required property var modelData
                required property int index

                readonly property var segVal: root._valOf(modelData)
                readonly property string segLabel: root._labelOf(modelData)
                readonly property string segIcon: modelData.icon ? String(modelData.icon) : ""
                readonly property bool active: String(root.currentValue) === String(segVal)
                readonly property bool pressed: segMouse.pressed && root.enabled
                readonly property bool hovered: segMouse.containsMouse && root.enabled

                Layout.fillWidth: root.fillWidth
                Layout.fillHeight: true
                implicitWidth: segRow.implicitWidth + root.horizontalPadding * 2
                implicitHeight: root.buttonHeight - Theme.strokeThin * 2
                radius: Theme.windowRounding
                color: pressed
                    ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.10 : 0.08)
                    : (hovered && !active ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.06 : 0.04) : "transparent")
                clip: true

                Accessible.role: Accessible.RadioButton
                Accessible.checked: active
                Accessible.name: segLabel

                activeFocusOnTab: root.enabled
                border.width: seg.activeFocus ? Theme.strokeThick : 0
                border.color: Theme.strokeFocus

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.durationFaster
                        easing.type: Theme.easingEasyEase
                    }
                }

                Keys.onReturnPressed: if (root.enabled) root.selected(seg.segVal)
                Keys.onSpacePressed: if (root.enabled) root.selected(seg.segVal)

                Row {
                    id: segRow
                    anchors.centerIn: parent
                    spacing: Theme.spaceSNudge

                    BaseIcon {
                        visible: seg.active && root.showCheckIcon
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "check"
                        size: Theme.sf(12)
                        color: Theme.compoundBrandFg
                    }

                    BaseIcon {
                        visible: seg.segIcon.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        icon: seg.segIcon
                        size: Theme.sf(13)
                        filled: seg.active
                        color: seg.active ? Theme.compoundBrandFg : Theme.fg3
                        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: seg.segLabel
                        color: seg.active ? Theme.fg1 : (seg.hovered || seg.pressed ? Theme.fg1 : Theme.fg2)
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeBody1
                        font.weight: seg.active ? Font.DemiBold : Font.Medium
                        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                    }
                }

                MouseArea {
                    id: segMouse
                    anchors.fill: parent
                    enabled: root.enabled
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selected(seg.segVal)
                }
            }
        }
    }
}
