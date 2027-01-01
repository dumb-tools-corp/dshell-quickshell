import QtQuick
import ".."

Item {
    id: root

    property alias source: image.source
    property alias status: image.status
    property alias fillMode: image.fillMode
    property alias asynchronous: image.asynchronous
    property alias cache: image.cache
    property alias sourceSize: image.sourceSize
    property real radius: Theme.windowRounding
    property color maskColor: "transparent"
    onRadiusChanged: mask.requestPaint()
    onMaskColorChanged: mask.requestPaint()

    Image {
        id: image
        anchors.fill: parent
    }

    Canvas {
        id: mask
        anchors.fill: parent
        visible: root.radius > 0 && root.maskColor.a > 0
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            const r = Math.min(root.radius, width / 2, height / 2);
            if (r <= 0) return;
            ctx.fillStyle = root.maskColor;

            ctx.beginPath();
            ctx.moveTo(0, 0);
            ctx.lineTo(r, 0);
            ctx.arc(r, r, r, -Math.PI / 2, -Math.PI, true);
            ctx.lineTo(0, 0);
            ctx.fill();

            ctx.beginPath();
            ctx.moveTo(width, 0);
            ctx.lineTo(width - r, 0);
            ctx.arc(width - r, r, r, -Math.PI / 2, 0, false);
            ctx.lineTo(width, 0);
            ctx.fill();

            ctx.beginPath();
            ctx.moveTo(width, height);
            ctx.lineTo(width, height - r);
            ctx.arc(width - r, height - r, r, 0, Math.PI / 2, false);
            ctx.lineTo(width, height);
            ctx.fill();

            ctx.beginPath();
            ctx.moveTo(0, height);
            ctx.lineTo(r, height);
            ctx.arc(r, height - r, r, Math.PI / 2, Math.PI, false);
            ctx.lineTo(0, height);
            ctx.fill();
        }
    }
}
