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

    readonly property string waveMode: {
        const _r = root._rev;
        const m = root.api ? String(root.api.getSetting("mode", "Harmonic") || "") : "Harmonic";
        return m.length > 0 ? m : "Harmonic";
    }
    onWaveModeChanged: waveCanvas.requestPaint()
    onPalChanged: waveCanvas.requestPaint()

    property bool active: true
    property real phase: 0

    readonly property string headerActionText: root.active ? "󰏤" : "󰐊"
    function onHeaderAction() {
        root.active = !root.active;
    }

    Timer {
        interval: 45
        running: root.liveActive && root.active
        repeat: true
        onTriggered: {
            root.phase += 0.09;
            waveCanvas.requestPaint();
        }
    }

    Canvas {
        id: waveCanvas
        anchors.fill: parent
        anchors.margins: 10

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            const mid = height / 2;

            if (root.waveMode === "Lissajous") {
                const rx = width * 0.42;
                const ry = height * 0.42;
                ctx.strokeStyle = String(root.pal.primary);
                ctx.lineWidth = 2;
                ctx.beginPath();
                for (let i = 0; i <= 240; i++) {
                    const t = (i / 240) * Math.PI * 2;
                    const x = width / 2 + Math.sin(3 * t + root.phase) * rx;
                    const y = mid + Math.sin(2 * t) * ry;
                    if (i === 0) ctx.moveTo(x, y);
                    else ctx.lineTo(x, y);
                }
                ctx.stroke();
                return;
            }

            if (root.waveMode === "Pulse") {
                const bars = 24;
                const bw = width / bars;
                for (let i = 0; i < bars; i++) {
                    const amp = Math.abs(Math.sin(root.phase + i * 0.42) * Math.cos(root.phase * 0.6 - i * 0.2));
                    const bh = Math.max(4, amp * (height - 12));
                    ctx.fillStyle = (i % 2 === 0) ? String(root.pal.primary) : String(root.pal.secondary);
                    ctx.fillRect(i * bw + 2, mid - bh / 2, Math.max(2, bw - 4), bh);
                }
                return;
            }

            // Harmonic multi-wave
            const cols = [String(root.pal.primary), String(root.pal.secondary), String(root.pal.color6)];
            for (let w = 0; w < 3; w++) {
                ctx.strokeStyle = cols[w];
                ctx.lineWidth = w === 0 ? 2.2 : 1.3;
                ctx.beginPath();
                for (let x = 0; x <= width; x += 3) {
                    const nx = x / Math.max(1, width);
                    const env = Math.sin(nx * Math.PI);
                    const y = mid + Math.sin(nx * (6 + w * 3) + root.phase * (1 + w * 0.35)) * (height * 0.34) * env;
                    if (x === 0) ctx.moveTo(x, y);
                    else ctx.lineTo(x, y);
                }
                ctx.stroke();
            }
        }

        Component.onCompleted: requestPaint()
    }
}
