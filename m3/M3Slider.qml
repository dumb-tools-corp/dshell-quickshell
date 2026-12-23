import QtQuick
import ".."

// Material 3 Expressive Slider (m3.material.io/components/sliders/overview)
// Thick pill tracks with clean gap on both sides of a vertical 4..6px pill handle,
// end stop indicator dot, optional nominal/center tick, and floating value bubble on drag.
Item {
    id: root

    property real value: 0.0
    property real minValue: 0.0
    property real maxValue: 1.0
    property real stepSize: 0.0
    property real nominalTick: -1.0 // normalized 0..1 tick (e.g. 0.5 for center or 1.0/1.5 for 100%)
    property color accentColor: Theme.primary
    property bool showValueBubble: false
    property string valueLabel: ""
    property bool interactive: true
    property string accessibleName: ""

    signal moved(real nextValue)

    readonly property real span: Math.max(0.0001, maxValue - minValue)
    readonly property real norm: Math.max(0.0, Math.min(1.0, (value - minValue) / span))
    readonly property bool hovered: sMouse.containsMouse && interactive
    readonly property bool pressed: sMouse.pressed && interactive

    readonly property int trackH: Theme.expressive ? 12 : 4
    readonly property int handleW: Theme.expressive
        ? (pressed ? 6 : (hovered ? 5 : 4))
        : (activeFocus ? 16 : 14)
    readonly property int handleH: Theme.expressive ? 26 : handleW
    readonly property real handleX: Math.max(0, Math.min(width - handleW, (width - handleW) * norm))
    readonly property real handleCenter: handleX + handleW * 0.5
    readonly property int handleGap: Theme.expressive ? 5 : 0

    activeFocusOnTab: interactive
    Accessible.role: Accessible.Slider
    Accessible.name: accessibleName.length > 0 ? accessibleName : (valueLabel.length > 0 ? valueLabel : String(Math.round(norm * 100)) + "%")

    implicitWidth: 160
    implicitHeight: 30
    opacity: interactive ? 1.0 : 0.42

    function _emitRatio(r) {
        const clamped = Math.max(0.0, Math.min(1.0, r));
        let v = root.minValue + clamped * root.span;
        if (root.stepSize > 0) {
            v = Math.round((v - root.minValue) / root.stepSize) * root.stepSize + root.minValue;
            v = Math.round(v * 1000) / 1000;
        }
        root.moved(Math.max(root.minValue, Math.min(root.maxValue, v)));
    }

    Keys.onLeftPressed: (ev) => {
        if (!root.interactive) return;
        ev.accepted = true;
        const delta = root.stepSize > 0 ? (root.stepSize / root.span) : 0.05;
        root._emitRatio(root.norm - delta);
    }
    Keys.onRightPressed: (ev) => {
        if (!root.interactive) return;
        ev.accepted = true;
        const delta = root.stepSize > 0 ? (root.stepSize / root.span) : 0.05;
        root._emitRatio(root.norm + delta);
    }

    // Inactive track (right of handle with expressive gap)
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: Theme.expressive ? Math.min(root.width, root.handleCenter + root.handleW * 0.5 + root.handleGap) : 0
        width: Math.max(0, root.width - x)
        height: root.trackH
        radius: Theme.trackRadius
        color: Theme.expressive ? Theme.surfaceContainerHighest : Theme.outline_variant
        Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }

        // M3 Expressive end stop dot
        Rectangle {
            visible: Theme.expressive && parent.width >= 10
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: 4
            height: 4
            radius: Theme.shapeFull
            color: root.accentColor
            opacity: 0.72
        }
    }

    // Active filled track (left of handle with expressive gap)
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: 0
        width: Theme.expressive
            ? Math.max(0, root.handleCenter - root.handleW * 0.5 - root.handleGap)
            : Math.round(root.width * root.norm)
        height: root.trackH
        radius: Theme.trackRadius
        color: root.accentColor
        Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }
    }

    // Optional nominal/center tick mark
    Rectangle {
        visible: root.nominalTick >= 0.0 && root.nominalTick <= 1.0
        anchors.verticalCenter: parent.verticalCenter
        x: Math.round(root.width * Math.max(0, Math.min(1, root.nominalTick))) - 1
        width: 2
        height: Theme.expressive ? 16 : 10
        radius: Theme.shapeFull
        color: Theme.outline
        opacity: 0.72
    }

    // M3 Expressive vertical pill handle (or Brutalist square thumb at 0px)
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: root.handleX
        width: root.handleW
        height: root.handleH
        radius: Theme.trackRadius
        color: Theme.expressive ? root.accentColor : Theme.foreground
        border.color: root.accentColor
        border.width: Theme.expressive ? 0 : 2

        Behavior on width {
            NumberAnimation {
                duration: Theme.motionFastSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionFastOvershoot
            }
        }
    }

    // M3 Expressive floating inverse-surface pill value indicator while dragging
    Rectangle {
        visible: root.showValueBubble && root.pressed && root.valueLabel.length > 0
        x: Math.max(0, Math.min(root.width - width, Math.round(root.handleCenter - width * 0.5)))
        y: -height - 6
        width: Math.max(36, bubbleTxt.implicitWidth + 14)
        height: 24
        radius: Theme.radiusPill
        color: Theme.inverseSurface
        z: 10

        Text {
            id: bubbleTxt
            anchors.centerIn: parent
            text: root.valueLabel
            color: Theme.on_inverse_surface
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
        }
    }

    MouseArea {
        id: sMouse
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        onPressed: (m) => root._emitRatio(root.width > 0 ? (m.x / root.width) : 0)
        onPositionChanged: (m) => { if (pressed) root._emitRatio(root.width > 0 ? (m.x / root.width) : 0); }
        onWheel: (w) => {
            const dy = w.angleDelta.y;
            if (dy === 0) return;
            w.accepted = true;
            const delta = root.stepSize > 0 ? (root.stepSize / root.span) : 0.05;
            root._emitRatio(root.norm + (dy > 0 ? delta : -delta));
        }
    }
}
