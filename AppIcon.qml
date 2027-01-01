import QtQuick

// Unified adaptive app icon renderer (Original / Square / Rounded / Squircle / Circle).
// Uses a native Rectangle for square/rounded/circle plates and a cached SVG Image for
// the superellipse squircle plate so all icons of the same size/theme share a single
// rasterized texture (zero per-icon Canvas overhead on both Vulkan and software backends).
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
    readonly property bool _showPlate: (root._normalizedShape !== "original" && root._hasImage) || root._showFallback
    readonly property string _drawShape: root._normalizedShape === "original" ? "rounded" : root._normalizedShape
    readonly property bool _useSquircleSvg: root._showPlate && root._drawShape === "squircle"

    readonly property string _squirclePath: "M98.50,50.00L98.30,68.39L97.71,75.48L96.71,80.70L95.29,84.87L93.44,88.29L91.12,91.12L88.29,93.44L84.87,95.29L80.70,96.71L75.48,97.71L68.39,98.30L50.00,98.50L31.61,98.30L24.52,97.71L19.30,96.71L15.13,95.29L11.71,93.44L8.88,91.12L6.56,88.29L4.71,84.87L3.29,80.70L2.29,75.48L1.70,68.39L1.50,50.00L1.70,31.61L2.29,24.52L3.29,19.30L4.71,15.13L6.56,11.71L8.88,8.88L11.71,6.56L15.13,4.71L19.30,3.29L24.52,2.29L31.61,1.70L50.00,1.50L68.39,1.70L75.48,2.29L80.70,3.29L84.87,4.71L88.29,6.56L91.12,8.88L93.44,11.71L95.29,15.13L96.71,19.30L97.71,24.52L98.30,31.61Z"

    function _svgRgb(c) {
        return "rgb(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ")";
    }

    readonly property string _squircleUri: {
        if (!root._useSquircleSvg) return "";
        const fillCol = root._svgRgb(root.plateColor);
        const fillAlpha = ((root._showFallback || root.padded) ? root.plateColor.a : (root.plateColor.a * 0.35)).toFixed(3);
        const hasStroke = root.plateBorderColor.a > 0.01;
        const strokeWidth = (100 / Math.max(16, root.size)).toFixed(2);
        const strokeAttrs = hasStroke
            ? (" stroke='" + root._svgRgb(root.plateBorderColor) + "' stroke-opacity='" + root.plateBorderColor.a.toFixed(3) + "' stroke-width='" + strokeWidth + "'")
            : " stroke='none'";
        const raw = "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100'><path d='"
            + root._squirclePath + "' fill='" + fillCol + "' fill-opacity='" + fillAlpha + "'" + strokeAttrs + "/></svg>";
        return "data:image/svg+xml;utf8," + encodeURIComponent(raw);
    }

    implicitWidth: size
    implicitHeight: size

    // Native Rectangle plate for square / rounded / circle shapes
    Rectangle {
        z: 0
        anchors.fill: parent
        visible: root._showPlate && !root._useSquircleSvg
        radius: root._drawShape === "circle"
            ? Math.min(width, height) / 2
            : (root._drawShape === "rounded" ? Theme.windowRounding : 0)
        color: (root._showFallback || root.padded) ? root.plateColor : Theme.alpha(root.plateColor, 0.35)
        border.width: root.plateBorderColor.a > 0.01 ? 1 : 0
        border.color: root.plateBorderColor
        antialiasing: root._drawShape !== "square"
    }

    // Shared cached SVG squircle plate (rasterized once per size/theme in Qt's image cache)
    Image {
        z: 0
        anchors.fill: parent
        visible: root._useSquircleSvg
        source: root._squircleUri
        sourceSize: Qt.size(
            Math.max(32, Math.round(Math.max(width, root.size) * 2)),
            Math.max(32, Math.round(Math.max(height, root.size) * 2))
        )
        asynchronous: false
        cache: true
        smooth: true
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
    }

    Loader {
        z: 2
        anchors.centerIn: parent
        active: root._showFallback
        sourceComponent: BaseIcon {
            icon: root.fallbackGlyph
            size: Math.max(12, Math.round(Math.min(root.width > 0 ? root.width : root.size, root.height > 0 ? root.height : root.size) * 0.52))
        }
    }
}
