import QtQuick
import ".."

// Base UI Circular Progress Indicator
// Draws a track ring with either a sweeping 30°-255° indeterminate arc or a determinate progress arc.
Canvas {
    id: root

    property real value: 0.0
    property bool indeterminate: false
    property int size: 28
    property int strokeWidth: 3
    property color accentColor: Theme.compoundBrandStroke
    property color trackColor: Theme.bg6

    property real _displayValue: value
    property real _cycle: 0.0

    Behavior on _displayValue {
        enabled: !Config.reducedMotion
        NumberAnimation {
            duration: Theme.durationSlow
            easing.type: Theme.easingDecelerate
        }
    }

    Behavior on accentColor {
        enabled: !Config.reducedMotion
        ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase }
    }

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    NumberAnimation on _cycle {
        running: root.indeterminate && root.visible && !Config.reducedMotion
        loops: Animation.Infinite
        from: 0.0
        to: 1.0
        duration: 1500
    }

    on_DisplayValueChanged: requestPaint()
    on_CycleChanged: requestPaint()
    onIndeterminateChanged: requestPaint()
    onAccentColorChanged: requestPaint()
    onTrackColorChanged: requestPaint()
    onStrokeWidthChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()
    Component.onCompleted: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const cx = width * 0.5;
        const cy = height * 0.5;
        const r = Math.max(4, Math.min(cx, cy) - strokeWidth * 0.5 - 1);
        ctx.lineWidth = strokeWidth;
        ctx.lineCap = "round";

        // Track ring
        ctx.beginPath();
        ctx.strokeStyle = root.trackColor;
        ctx.arc(cx, cy, r, 0, Math.PI * 2, false);
        ctx.stroke();

        const startBase = -Math.PI * 0.5;
        if (root.indeterminate) {
            if (Config.reducedMotion) {
                ctx.beginPath();
                ctx.strokeStyle = root.accentColor;
                ctx.arc(cx, cy, r, startBase, startBase + Math.PI * 0.67, false);
                ctx.stroke();
            } else {
                const minSweep = Math.PI / 6;           // 30 deg
                const maxSweep = Math.PI * 255 / 180;   // 255 deg
                const expand = 0.5 - 0.5 * Math.cos(root._cycle * Math.PI * 2);
                const sweep = minSweep + (maxSweep - minSweep) * expand;
                const spin = root._cycle * Math.PI * 2;
                const lead = startBase + spin;
                ctx.beginPath();
                ctx.strokeStyle = root.accentColor;
                ctx.arc(cx, cy, r, lead, lead + sweep, false);
                ctx.stroke();
            }
        } else {
            const norm = Math.max(0.0, Math.min(1.0, Number(root._displayValue) || 0.0));
            if (norm > 0.005) {
                ctx.beginPath();
                ctx.strokeStyle = root.accentColor;
                ctx.arc(cx, cy, r, startBase, startBase + Math.PI * 2 * norm, false);
                ctx.stroke();
            }
        }
    }
}
