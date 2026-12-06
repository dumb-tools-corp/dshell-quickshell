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

    readonly property int speedMs: {
        const _r = root._rev;
        const raw = root.api ? root.api.getSetting("speedMs", 85) : 85;
        const v = parseInt(raw);
        return Math.max(45, Math.min(200, isNaN(v) ? 85 : v));
    }

    property bool active: true
    property var drops: []
    readonly property string charset: "01アイウエオカキクケコサシスセソタチツテトナニヌネノ"

    readonly property string headerActionText: root.active ? "󰏤" : "󰐊"
    function onHeaderAction() {
        root.active = !root.active;
    }

    Timer {
        interval: root.speedMs
        running: root.liveActive && root.active
        repeat: true
        onTriggered: rainCanvas.requestPaint()
    }

    Canvas {
        id: rainCanvas
        anchors.fill: parent
        anchors.margins: 8

        onPaint: {
            const ctx = getContext("2d");
            const fontSize = 12;
            const cols = Math.max(4, Math.floor(width / fontSize));
            if (root.drops.length !== cols) {
                const arr = [];
                for (let i = 0; i < cols; i++) arr.push(Math.floor(Math.random() * 20));
                root.drops = arr;
                ctx.fillStyle = String(root.pal.background);
                ctx.fillRect(0, 0, width, height);
            }

            ctx.fillStyle = String(root.alpha(root.pal.background, 0.16));
            ctx.fillRect(0, 0, width, height);
            ctx.font = "bold " + fontSize + "px monospace";

            for (let i = 0; i < cols; i++) {
                const ch = root.charset[Math.floor(Math.random() * root.charset.length)];
                const y = root.drops[i] * fontSize;
                ctx.fillStyle = (Math.random() > 0.85) ? String(root.pal.foreground) : String(root.pal.primary);
                ctx.fillText(ch, i * fontSize, y);
                if (y > height && Math.random() > 0.96) root.drops[i] = 0;
                else root.drops[i]++;
            }
        }
    }
}
