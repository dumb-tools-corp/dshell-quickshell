import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Connected Button Group (m3.material.io/components/all-buttons)
// Outer items carry full pill end-caps and 4px inner corners with 2px separation.
// Selected item morphs all four corners into a full pill with spring physics and check icon.
RowLayout {
    id: root

    // Array of { value (or id/v), label (or l), icon? }
    property var options: []
    property var currentValue: null
    property bool fillWidth: false
    property bool showCheckIcon: true
    property int buttonHeight: 32
    property int horizontalPadding: 14

    signal selected(var value)

    spacing: Theme.expressive ? 2 : 0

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

    Repeater {
        model: root.options

        delegate: Rectangle {
            id: seg
            required property var modelData
            required property int index

            readonly property var segVal: root._valOf(modelData)
            readonly property string segLabel: root._labelOf(modelData)
            readonly property string segIcon: modelData.icon ? String(modelData.icon) : ""
            readonly property bool isFirst: index === 0
            readonly property bool isLast: index === root.options.length - 1
            readonly property bool active: String(root.currentValue) === String(segVal)
            readonly property bool pressed: segMouse.pressed && root.enabled
            readonly property bool hovered: segMouse.containsMouse && root.enabled

            readonly property int outerR: Theme.expressive ? Math.round(height * 0.5) : 0
            readonly property int innerR: Theme.expressive ? Theme.shapeExtraSmall : 0
            readonly property int morphR: Theme.expressive ? Theme.pressMorphRadius : 0

            Layout.fillWidth: root.fillWidth
            implicitWidth: segRow.implicitWidth + root.horizontalPadding * 2
            implicitHeight: root.buttonHeight
            opacity: root.enabled ? 1.0 : 0.42

            topLeftRadius: pressed ? morphR : ((active || isFirst) ? outerR : innerR)
            bottomLeftRadius: pressed ? morphR : ((active || isFirst) ? outerR : innerR)
            topRightRadius: pressed ? morphR : ((active || isLast) ? outerR : innerR)
            bottomRightRadius: pressed ? morphR : ((active || isLast) ? outerR : innerR)

            color: active ? Theme.primary : Theme.surfaceContainerHigh
            border.width: Theme.expressive ? (active ? 0 : 1) : 1
            border.color: active ? Theme.primary : Theme.outline_variant
            clip: true

            Accessible.role: Accessible.RadioButton
            Accessible.checked: active
            Accessible.name: segLabel

            Behavior on topLeftRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
            Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
            Behavior on topRightRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
            Behavior on bottomRightRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

            Rectangle {
                anchors.fill: parent
                topLeftRadius: parent.topLeftRadius
                bottomLeftRadius: parent.bottomLeftRadius
                topRightRadius: parent.topRightRadius
                bottomRightRadius: parent.bottomRightRadius
                color: Theme.stateLayer(seg.active ? Theme.on_primary : Theme.foreground, seg.hovered, seg.pressed, false)
                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
            }

            Row {
                id: segRow
                anchors.centerIn: parent
                spacing: 5

                M3Icon {
                    visible: seg.segIcon.length > 0 || (Theme.expressive && root.showCheckIcon && seg.active)
                    anchors.verticalCenter: parent.verticalCenter
                    icon: seg.segIcon.length > 0 ? seg.segIcon : "check"
                    size: Theme.sf(13)
                    filled: seg.active
                    color: seg.active ? Theme.on_primary : Theme.primary
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: seg.segLabel
                    color: seg.active ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.weight: seg.active ? Font.DemiBold : Font.Medium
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
