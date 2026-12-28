import QtQuick

// Unified adaptive app icon renderer (Original / Square / Rounded / Squircle / Circle).
// Draws the shaped adaptive plate on Canvas and renders the real Qt Image centered
// inside the shape's safe inscribed bounds so image://icon/..., SVG, and PNG icons
// all render reliably on both GPU and QT_QUICK_BACKEND=software.
Item {
    id: root

    property string source: ""
    property int size: 36
    property string shape: (Config["iconShape"] !== undefined ? String(Config["iconShape"]) : "squircle")
    property bool padded: (Config["iconShapePadding"] !== undefined ? !!Config["iconShapePadding"] : true)
    property color plateColor: Theme.surfaceContainerHigh
    property color plateBorderColor: Theme.alpha(Theme.outline_variant, 0.75)
    property string fallbackGlyph: ""

    readonly property int status: srcImg.status
    readonly property bool ready: srcImg.status === Image.Ready

    readonly property string _normalizedShape: {
        const s = String(root.shape || "squircle").toLowerCase();
        if (s === "original" || s === "square" || s === "rounded" || s === "squircle" || s === "circle")
            return s;
        return "squircle";
    }
    readonly property real _contentScale: {
        if (root._normalizedShape === "original") return 1.0;
        if (root.padded) {
            if (root._normalizedShape === "circle") return 0.62;
            if (root._normalizedShape === "squircle") return 0.70;
            if (root._normalizedShape === "rounded") return 0.72;
            return 0.74;
        }
        if (root._normalizedShape === "circle") return 0.68;
        if (root._normalizedShape === "squircle") return 0.80;
        if (root._normalizedShape === "rounded") return 0.82;
        return 0.88;
    }
    readonly property bool _hasImage: root.source.length > 0 && srcImg.status === Image.Ready
    readonly property bool _showFallback: (root.source.length === 0 || srcImg.status === Image.Error) && root.fallbackGlyph.length > 0

    implicitWidth: size
    implicitHeight: size

    function _schedulePaint() {
        if (plateCanvas.available && plateCanvas.width > 0 && plateCanvas.height > 0)
            plateCanvas.requestPaint();
    }

    function _traceShapePath(ctx, w, h, shapeName) {
        const inset = 0.5;
        const rw = Math.max(1, w - inset * 2);
        const rh = Math.max(1, h - inset * 2);
        ctx.beginPath();

        if (shapeName === "square") {
            ctx.rect(inset, inset, rw, rh);
            return;
        }

        if (shapeName === "circle") {
            const radius = Math.max(1, Math.min(w, h) / 2 - inset);
            ctx.arc(w / 2, h / 2, radius, 0, Math.PI * 2);
            ctx.closePath();
            return;
        }

        if (shapeName === "rounded") {
            const r = Math.min(rw, rh) * 0.24;
            const x0 = inset;
            const y0 = inset;
            const x1 = inset + rw;
            const y1 = inset + rh;
            ctx.moveTo(x0 + r, y0);
            ctx.lineTo(x1 - r, y0);
            ctx.arcTo(x1, y0, x1, y0 + r, r);
            ctx.lineTo(x1, y1 - r);
            ctx.arcTo(x1, y1, x1 - r, y1, r);
            ctx.lineTo(x0 + r, y1);
            ctx.arcTo(x0, y1, x0, y1 - r, r);
            ctx.lineTo(x0, y0 + r);
            ctx.arcTo(x0, y0, x0 + r, y0, r);
            ctx.closePath();
            return;
        }

        // Default: mathematical superellipse |x/a|^n + |y/b|^n = 1 (n = 4.2, 64 samples)
        const cx = w / 2;
        const cy = h / 2;
        const a = Math.max(1, w / 2 - inset);
        const b = Math.max(1, h / 2 - inset);
        const exp = 2.0 / 4.2;
        const steps = 64;
        for (let i = 0; i <= steps; i++) {
            const t = (i / steps) * Math.PI * 2;
            const ct = Math.cos(t);
            const st = Math.sin(t);
            const px = cx + (ct < 0 ? -1 : 1) * a * Math.pow(Math.abs(ct), exp);
            const py = cy + (st < 0 ? -1 : 1) * b * Math.pow(Math.abs(st), exp);
            if (i === 0)
                ctx.moveTo(px, py);
            else
                ctx.lineTo(px, py);
        }
        ctx.closePath();
    }

    onShapeChanged: root._schedulePaint()
    onPaddedChanged: root._schedulePaint()
    onPlateColorChanged: root._schedulePaint()
    onPlateBorderColorChanged: root._schedulePaint()
    onSourceChanged: root._schedulePaint()
    onFallbackGlyphChanged: root._schedulePaint()
    onWidthChanged: root._schedulePaint()
    onHeightChanged: root._schedulePaint()

    Canvas {
        id: plateCanvas
        z: 0
        anchors.fill: parent
        visible: (root._normalizedShape !== "original" && root._hasImage) || root._showFallback
        antialiasing: true
        renderTarget: Canvas.Image
        renderStrategy: Canvas.Cooperative

        onVisibleChanged: if (visible) root._schedulePaint()
        onAvailableChanged: root._schedulePaint()
        onWidthChanged: root._schedulePaint()
        onHeightChanged: root._schedulePaint()

        onPaint: {
            const w = width;
            const h = height;
            if (w <= 0 || h <= 0)
                return;

            const ctx = getContext("2d");
            if (!ctx)
                return;

            ctx.clearRect(0, 0, w, h);

            const drawShape = root._normalizedShape === "original" ? "rounded" : root._normalizedShape;

            ctx.save();
            root._traceShapePath(ctx, w, h, drawShape);
            if (root._showFallback || root.padded) {
                ctx.fillStyle = root.plateColor;
                ctx.fill();
            } else {
                ctx.fillStyle = Theme.alpha(root.plateColor, 0.35);
                ctx.fill();
            }
            if (root.plateBorderColor.a > 0.01) {
                ctx.lineWidth = 1;
                ctx.strokeStyle = root.plateBorderColor;
                ctx.stroke();
            }
            ctx.restore();
        }
    }

    Image {
        id: srcImg
        z: 1
        anchors.centerIn: parent
        width: Math.max(8, Math.round((root.width > 0 ? root.width : root.size) * root._contentScale))
        height: Math.max(8, Math.round((root.height > 0 ? root.height : root.size) * root._contentScale))
        visible: root._hasImage
        source: root.source
        sourceSize: Qt.size(
            Math.max(32, Math.round(Math.max(width, root.size) * 2)),
            Math.max(32, Math.round(Math.max(height, root.size) * 2))
        )
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: true
        smooth: true
        mipmap: true

        onStatusChanged: root._schedulePaint()
        onSourceChanged: root._schedulePaint()
    }

    M3Icon {
        z: 2
        visible: root._showFallback
        anchors.centerIn: parent
        icon: root.fallbackGlyph
        size: Math.max(12, Math.round(Math.min(root.width > 0 ? root.width : root.size, root.height > 0 ? root.height : root.size) * 0.52))
        color: Theme.on_surface_variant
    }
}
