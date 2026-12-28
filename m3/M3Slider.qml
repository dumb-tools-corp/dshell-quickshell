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

    readonly property int trackH: 4
    readonly property int baseHandleW: activeFocus ? 16 : 14
    readonly property int handleW: baseHandleW
    readonly property int handleH: baseHandleW
    readonly property real handleCenter: Math.max(baseHandleW * 0.5, Math.min(width - baseHandleW * 0.5, baseHandleW * 0.5 + (width - baseHandleW) * norm))

    activeFocusOnTab: interactive
    Accessible.role: Accessible.Slider
    Accessible.name: accessibleName.length > 0 ? accessibleName : (valueLabel.length > 0 ? valueLabel : String(Math.round(norm * 100)) + "%")

    implicitWidth: 160
    implicitHeight: 28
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

    // Inactive track
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: 0
        width: root.width
        height: root.trackH
        radius: 0
        color: Theme.outline_variant
    }

    // Active filled track
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: 0
        width: Math.round(root.handleCenter)
        height: root.trackH
        radius: 0
        color: root.accentColor
    }

    // Optional nominal/center tick mark
    Rectangle {
        visible: root.nominalTick >= 0.0 && root.nominalTick <= 1.0
        anchors.verticalCenter: parent.verticalCenter
        x: Math.round(root.width * Math.max(0, Math.min(1, root.nominalTick))) - 1
        width: 2
        height: 10
        radius: 0
        color: Theme.outline
        opacity: 0.72
    }

    // Brutalist square slider handle
    Rectangle {
        id: handleRect
        anchors.verticalCenter: parent.verticalCenter
        width: root.handleW
        height: root.handleH
        x: Math.round(root.handleCenter - width * 0.5)
        radius: 0
        color: Theme.foreground
        border.color: root.accentColor
        border.width: 2

        Behavior on width {
            NumberAnimation {
                duration: Theme.motionFastSpatialDuration
                easing.type: Easing.OutCubic
            }
        }
    }

    // Floating value indicator while dragging
    Rectangle {
        readonly property bool bubbleShown: root.showValueBubble && root.pressed && root.valueLabel.length > 0
        visible: opacity > 0.01
        x: Math.max(0, Math.min(root.width - width, Math.round(root.handleCenter - width * 0.5)))
        y: -height - 8
        width: Math.max(38, bubbleTxt.implicitWidth + 16)
        height: 24
        radius: 0
        color: Theme.inverseSurface
        border.width: 0
        opacity: bubbleShown ? 1.0 : 0.0
        scale: bubbleShown ? 1.0 : 0.85
        transformOrigin: Item.Bottom
        z: 10

        Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.motionFastSpatialDuration
                easing.type: Easing.OutCubic
            }
        }

        Text {
            id: bubbleTxt
            anchors.centerIn: parent
            text: root.valueLabel
            color: Theme.on_inverse_surface
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.weight: Font.Medium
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
