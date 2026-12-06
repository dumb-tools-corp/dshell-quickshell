import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0
    readonly property bool liveActive: api ? !!api.liveActive : false
    readonly property var pal: api ? api.theme : ({
        foreground: "#eee", surface: "#1e1e2e", surface_variant: "#2a2a3c",
        on_surface_variant: "#aaa", primary: "#89b4fa", on_primary: "#111",
        secondary: "#cba6f7", on_secondary: "#111", warning: "#f9e2af",
        on_warning: "#111", error: "#f38ba8", on_error: "#111",
        success: "#a6e3a1", on_success: "#111", outline: "#6c7086",
        outline_variant: "#45475a", background: "#11111b",
        color0: "#111", color1: "#f38", color2: "#a6e", color3: "#f9e",
        color4: "#89b", color5: "#cba", color6: "#94e2d5", color7: "#cdd",
        color8: "#585", fontFamily: "monospace", fontSize: 12,
        fontSizeSmall: 10, fontSizeLarge: 14, fontScale: 1,
        cornerRadius: 6, isDark: true, wallpaperRevision: 0
    })

    function alpha(c, a) {
        return api ? api.alpha(c, a) : c;
    }

    readonly property real warpSpeed: {
        const _r = root._rev;
        const raw = root.api ? root.api.getSetting("speed", 4) : 4;
        const v = parseInt(raw);
        return Math.max(1, Math.min(10, isNaN(v) ? 4 : v)) * 0.008;
    }

    property bool active: true
    property var stars: []

    readonly property string headerActionText: root.active ? "󰏤" : "󰐊"
    function onHeaderAction() {
        root.active = !root.active;
    }

    function initStars() {
        const arr = [];
        for (let i = 0; i < 65; i++) {
            arr.push({
                x: (Math.random() - 0.5) * 2,
                y: (Math.random() - 0.5) * 2,
                z: Math.random()
            });
        }
        stars = arr;
    }

    Timer {
        interval: 40
        running: root.liveActive && root.active
        repeat: true
        onTriggered: {
            if (root.stars.length === 0) root.initStars();
            for (let i = 0; i < root.stars.length; i++) {
                root.stars[i].z -= root.warpSpeed;
                if (root.stars[i].z <= 0.02) {
                    root.stars[i].x = (Math.random() - 0.5) * 2;
                    root.stars[i].y = (Math.random() - 0.5) * 2;
                    root.stars[i].z = 1.0;
                }
            }
            starCanvas.requestPaint();
        }
    }

    Component.onCompleted: initStars()

    Canvas {
        id: starCanvas
        anchors.fill: parent
        anchors.margins: 8

        onPaint: {
            const ctx = getContext("2d");
            ctx.fillStyle = String(root.alpha(root.pal.background, 0.35));
            ctx.fillRect(0, 0, width, height);
            const cx = width / 2;
            const cy = height / 2;
            for (let i = 0; i < root.stars.length; i++) {
                const s = root.stars[i];
                const sx = cx + (s.x / s.z) * cx;
                const sy = cy + (s.y / s.z) * cy;
                const sz = Math.max(1, (1 - s.z) * 3.2);
                ctx.fillStyle = (i % 3 === 0) ? String(root.pal.primary) : String(root.pal.foreground);
                ctx.fillRect(sx, sy, sz, sz);
            }
        }
    }
}
