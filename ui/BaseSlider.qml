import QtQuick
import ".."

// Base UI Slider
// 4px rounded rail, 20px circular thumb with inset halo and animated brand core,
// optional nominal tick mark, and floating value bubble while dragging.
Item {
    id: root

    property real value: 0.0
    property real minValue: 0.0
    property real maxValue: 1.0
    property real stepSize: 0.0
    property real nominalTick: -1.0
    property color accentColor: Theme.compoundBrandBg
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
    readonly property int thumbSize: 20
    readonly property real handleCenter: Math.max(
        thumbSize * 0.5,
        Math.min(width - thumbSize * 0.5, thumbSize * 0.5 + (width - thumbSize) * norm)
    )
    readonly property color activeColor: {
        if (!interactive) return Theme.fgDisabled;
        if (accentColor === Theme.compoundBrandBg) {
            return pressed ? Theme.compoundBrandBgPressed : (hovered ? Theme.compoundBrandBgHover : Theme.compoundBrandBg);
        }
        return pressed
            ? Theme.mix(accentColor, Theme.bg3, 0.24)
            : (hovered ? Theme.mix(accentColor, Theme.fg1, 0.14) : accentColor);
    }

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

    function _ratioFromX(mx) {
        const usable = Math.max(1, root.width - root.thumbSize);
        return (mx - root.thumbSize * 0.5) / usable;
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

    // Inactive rail
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: 0
        width: root.width
        height: root.trackH
        radius: Theme.radiusCircular
        color: root.interactive ? Theme.strokeAccessible : Theme.bgDisabled
    }

    // Active filled rail
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: 0
        width: Math.round(root.handleCenter)
        height: root.trackH
        radius: Theme.radiusCircular
        color: root.activeColor
        Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
    }

    // Optional nominal/center tick mark
    Rectangle {
        visible: root.nominalTick >= 0.0 && root.nominalTick <= 1.0
        anchors.verticalCenter: parent.verticalCenter
        x: Math.round(root.thumbSize * 0.5 + (root.width - root.thumbSize) * Math.max(0, Math.min(1, root.nominalTick))) - 1
        width: Theme.strokeThick
        height: 10
        radius: Theme.radiusCircular
        color: Theme.stroke1
        opacity: 0.72
    }

    // 20px circular thumb with 1px outer ring, inset bg1 halo, and animated inner brand core
    Rectangle {
        id: thumbOuter
        anchors.verticalCenter: parent.verticalCenter
        width: root.thumbSize
        height: root.thumbSize
        x: Math.round(root.handleCenter - width * 0.5)
        radius: Theme.radiusCircular
        color: Theme.bg1
        border.width: root.activeFocus ? Theme.strokeThick : Theme.strokeThin
        border.color: root.activeFocus ? Theme.strokeFocus : (root.hovered ? Theme.stroke1Hover : Theme.stroke1)

        Rectangle {
            anchors.centerIn: parent
            width: root.pressed ? 8 : (root.hovered ? 12 : 10)
            height: width
            radius: Theme.radiusCircular
            color: root.activeColor

            Behavior on width {
                NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate }
            }
            Behavior on color {
                ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase }
            }
        }
    }

    // Floating value indicator while dragging
    Rectangle {
        readonly property bool bubbleShown: root.showValueBubble && root.pressed && root.valueLabel.length > 0
        visible: opacity > 0.01
        x: Math.max(0, Math.min(root.width - width, Math.round(root.handleCenter - width * 0.5)))
        y: -height - Theme.spaceS
        width: Math.max(38, bubbleTxt.implicitWidth + Theme.spaceL)
        height: 24
        radius: Theme.radiusMedium
        color: Theme.inverseSurface
        opacity: bubbleShown ? 1.0 : 0.0
        scale: bubbleShown ? 1.0 : 0.85
        transformOrigin: Item.Bottom
        z: 10

        Behavior on opacity { NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
        Behavior on scale { NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }

        Text {
            id: bubbleTxt
            anchors.centerIn: parent
            text: root.valueLabel
            color: Theme.fgInverted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeCaption2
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
        onPressed: (m) => root._emitRatio(root._ratioFromX(m.x))
        onPositionChanged: (m) => { if (pressed) root._emitRatio(root._ratioFromX(m.x)); }
        onWheel: (w) => {
            const dy = w.angleDelta.y;
            if (dy === 0) return;
            w.accepted = true;
            const delta = root.stepSize > 0 ? (root.stepSize / root.span) : 0.05;
            root._emitRatio(root.norm + (dy > 0 ? delta : -delta));
        }
    }
}
