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

    readonly property int wakeH: {
        const _r = root._rev;
        const raw = root.api ? root.api.getSetting("wakeHour", 7) : 7;
        const v = (raw !== undefined && raw !== null && raw !== "") ? parseInt(raw) : 7;
        return Math.max(0, Math.min(14, isNaN(v) ? 7 : v));
    }
    readonly property int sleepH: {
        const _r = root._rev;
        const raw = root.api ? root.api.getSetting("sleepHour", 23) : 23;
        const v = (raw !== undefined && raw !== null && raw !== "") ? parseInt(raw) : 23;
        return Math.max(wakeH + 4, Math.min(24, isNaN(v) ? 23 : v));
    }

    property date now: new Date()
    readonly property real curHour: now.getHours() + now.getMinutes() / 60.0
    readonly property real pct: Math.max(0, Math.min(1, (curHour - wakeH) / (sleepH - wakeH)))
    readonly property int remMinutes: Math.max(0, Math.round((sleepH - curHour) * 60))

    onPctChanged: arcCanvas.requestPaint()
    onPalChanged: arcCanvas.requestPaint()
    onLiveActiveChanged: {
        if (liveActive) {
            root.now = new Date();
            arcCanvas.requestPaint();
        }
    }

    Timer {
        interval: 30000
        running: root.liveActive
        repeat: true
        onTriggered: {
            root.now = new Date();
            arcCanvas.requestPaint();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 6

        Canvas {
            id: arcCanvas
            Layout.fillWidth: true
            Layout.fillHeight: true

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const r = Math.max(28, Math.min(width / 2 - 14, height - 16));
                const cx = width / 2;
                const cy = height - 8;
                if (r < 12) return;

                ctx.lineCap = "round";
                ctx.lineWidth = 7;

                // Full track arc
                ctx.strokeStyle = String(root.pal.outline_variant);
                ctx.beginPath();
                ctx.arc(cx, cy, r, Math.PI, Math.PI * 2, false);
                ctx.stroke();

                // Progress arc
                if (root.pct > 0) {
                    const endAng = Math.PI + Math.PI * root.pct;
                    ctx.strokeStyle = root.pct > 0.85 ? String(root.pal.warning) : String(root.pal.primary);
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, Math.PI, endAng, false);
                    ctx.stroke();
                }

                // Current position dot
                const dotAng = Math.PI + Math.PI * root.pct;
                const dx = cx + Math.cos(dotAng) * r;
                const dy = cy + Math.sin(dotAng) * r;
                ctx.fillStyle = String(root.pal.foreground);
                ctx.beginPath();
                ctx.arc(dx, dy, 4.5, 0, Math.PI * 2);
                ctx.fill();
            }

            Component.onCompleted: requestPaint()
        }

        RowLayout {
            Layout.fillWidth: true

            Text {
                text: String(root.wakeH).padStart(2, "0") + ":00"
                color: root.pal.outline
                font.family: root.pal.fontFamily
                font.pixelSize: Math.max(8, Math.round(9 * root.pal.fontScale))
            }
            Item { Layout.fillWidth: true }
            Text {
                text: root.remMinutes > 0
                    ? (Math.floor(root.remMinutes / 60) + "h " + (root.remMinutes % 60) + "m left (" + Math.round(root.pct * 100) + "%)")
                    : "Wind down"
                color: root.pal.foreground
                font.family: root.pal.fontFamily
                font.pixelSize: Math.max(9, Math.round(10 * root.pal.fontScale))
                font.bold: true
            }
            Item { Layout.fillWidth: true }
            Text {
                text: String(root.sleepH).padStart(2, "0") + ":00"
                color: root.pal.outline
                font.family: root.pal.fontFamily
                font.pixelSize: Math.max(8, Math.round(9 * root.pal.fontScale))
            }
        }
    }
}
