import QtQuick
import ".."

// Material 3 Expressive Shape-Morphing Loading Indicator (m3.material.io/components/loading-indicator/overview)
// Smoothly morphs through organic scalloped/clover/squircle polygons while rotating continuously.
Item {
    id: root

    property bool running: true
    property bool contained: false
    property int indicatorSize: 28
    property color color: Theme.primary
    property color containerColor: Theme.primaryContainer

    implicitWidth: contained ? (indicatorSize + 12) : indicatorSize
    implicitHeight: implicitWidth

    Rectangle {
        visible: root.contained
        anchors.fill: parent
        radius: Theme.radiusPill
        color: root.containerColor
    }

    Canvas {
        id: morphCanvas
        anchors.centerIn: parent
        width: root.indicatorSize
        height: root.indicatorSize

        property real phase: 0.0
        NumberAnimation on phase {
            running: root.running && root.visible && !Config.reducedMotion
            loops: Animation.Infinite
            from: 0.0
            to: 1.0
            duration: 2400
        }

        onPhaseChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        Component.onCompleted: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const cx = width * 0.5;
            const cy = height * 0.5;
            const baseR = Math.min(cx, cy) * 0.78;
            const p = morphCanvas.phase;
            const rot = p * Math.PI * 2;

            const r = baseR * 0.85;
            ctx.beginPath();
            const steps = 64;
            for (let i = 0; i <= steps; i++) {
                const a = (i / steps) * Math.PI * 2;
                const x = cx + r * Math.cos(a + rot);
                const y = cy + r * Math.sin(a + rot);
                if (i === 0) ctx.moveTo(x, y);
                else ctx.lineTo(x, y);
            }
            ctx.closePath();
            ctx.fillStyle = root.color;
            ctx.fill();
        }
    }
}
