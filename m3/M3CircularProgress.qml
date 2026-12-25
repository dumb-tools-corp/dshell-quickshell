import QtQuick
import ".."

// Material 3 Expressive Circular Progress Indicator (m3.material.io/components/progress-indicators/overview)
Canvas {
    id: root

    property real value: 0.0
    property real _displayValue: value
    property bool indeterminate: false
    property int size: 28
    property int strokeWidth: 3
    property color accentColor: Theme.primary
    property color trackColor: Theme.surfaceContainerHighest

    property real _angle: 0.0

    Behavior on _displayValue {
        enabled: !Config.reducedMotion
        NumberAnimation {
            duration: 320
            easing.type: Easing.OutCubic
        }
    }

    Behavior on accentColor {
        enabled: !Config.reducedMotion
        ColorAnimation { duration: Theme.motionFastEffectsDuration }
    }

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    NumberAnimation on _angle {
        running: root.indeterminate && root.visible && !Config.reducedMotion
        loops: Animation.Infinite
        from: 0.0
        to: Math.PI * 2
        duration: 1200
    }

    on_DisplayValueChanged: requestPaint()
    on_AngleChanged: requestPaint()
    onAccentColorChanged: requestPaint()
    onTrackColorChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const cx = width * 0.5;
        const cy = height * 0.5;
        const r = Math.max(4, Math.min(cx, cy) - strokeWidth * 0.5 - 1);
        ctx.lineWidth = strokeWidth;
        ctx.lineCap = Theme.expressive ? "round" : "butt";

        const startBase = -Math.PI * 0.5;
        if (root.indeterminate) {
            // Track circle
            ctx.beginPath();
            ctx.strokeStyle = root.trackColor;
            ctx.arc(cx, cy, r, 0, Math.PI * 2, false);
            ctx.stroke();

            // Sweeping expressive arc
            const sweep = Math.PI * 0.75 + Math.sin(root._angle * 2.0) * 0.45;
            ctx.beginPath();
            ctx.strokeStyle = root.accentColor;
            ctx.arc(cx, cy, r, startBase + root._angle, startBase + root._angle + sweep, false);
            ctx.stroke();
        } else {
            const norm = Math.max(0.0, Math.min(1.0, Number(root._displayValue) || 0.0));
            const gapRad = (Theme.expressive && norm > 0.02 && norm < 0.98) ? (strokeWidth * 1.4 / r) : 0;
            const activeEnd = startBase + Math.PI * 2 * norm;

            // Inactive track arc
            if (norm < 0.99) {
                ctx.beginPath();
                ctx.strokeStyle = root.trackColor;
                ctx.arc(cx, cy, r, activeEnd + gapRad, startBase + Math.PI * 2 - gapRad, false);
                ctx.stroke();
            }
            // Active arc
            if (norm > 0.005) {
                ctx.beginPath();
                ctx.strokeStyle = root.accentColor;
                ctx.arc(cx, cy, r, startBase, activeEnd, false);
                ctx.stroke();
            }
        }
    }
}
