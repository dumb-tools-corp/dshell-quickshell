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
        cornerRadius: 0, isDark: true, wallpaperRevision: 0
    })

    function alpha(c, a) {
        return api ? api.alpha(c, a) : c;
    }

    readonly property bool showSeconds: {
        const _r = root._rev;
        return root.api ? root.api.getSetting("showSeconds", true) !== false : true;
    }
    readonly property bool showNumerals: {
        const _r = root._rev;
        return root.api ? root.api.getSetting("showNumerals", true) !== false : true;
    }

    property date now: new Date()

    Timer {
        interval: root.showSeconds ? 1000 : 15000
        running: root.liveActive
        repeat: true
        onTriggered: {
            root.now = new Date();
            clockCanvas.requestPaint();
        }
    }

    onLiveActiveChanged: {
        if (liveActive) {
            root.now = new Date();
            clockCanvas.requestPaint();
        }
    }
    onShowSecondsChanged: clockCanvas.requestPaint()
    onShowNumeralsChanged: clockCanvas.requestPaint()
    onPalChanged: clockCanvas.requestPaint()

    Item {
        anchors.fill: parent
        anchors.margins: 12

        Canvas {
            id: clockCanvas
            anchors.centerIn: parent
            width: Math.max(96, Math.min(parent.width, parent.height))
            height: width

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const cx = width / 2;
                const cy = height / 2;
                const r = width / 2 - 6;
                if (r < 12) return;

                ctx.strokeStyle = String(root.pal.outline_variant);
                ctx.lineWidth = 1.5;
                ctx.beginPath();
                ctx.arc(cx, cy, r, 0, Math.PI * 2);
                ctx.stroke();

                for (let i = 0; i < 60; i++) {
                    const ang = (i / 60) * Math.PI * 2 - Math.PI / 2;
                    const major = (i % 5 === 0);
                    const len = major ? 8 : 3;
                    ctx.strokeStyle = major ? String(root.pal.foreground) : String(root.pal.outline);
                    ctx.lineWidth = major ? 2 : 1;
                    ctx.beginPath();
                    ctx.moveTo(cx + Math.cos(ang) * (r - len), cy + Math.sin(ang) * (r - len));
                    ctx.lineTo(cx + Math.cos(ang) * (r - 1), cy + Math.sin(ang) * (r - 1));
                    ctx.stroke();
                }

                if (root.showNumerals) {
                    ctx.fillStyle = String(root.pal.on_surface_variant);
                    ctx.font = "bold 10px \"" + String(root.pal.fontFamily || "JetBrainsMono Nerd Font Propo") + "\"";
                    ctx.textAlign = "center";
                    ctx.textBaseline = "middle";
                    const nums = [
                        { n: "12", a: -Math.PI / 2 },
                        { n: "3", a: 0 },
                        { n: "6", a: Math.PI / 2 },
                        { n: "9", a: Math.PI }
                    ];
                    for (let i = 0; i < nums.length; i++) {
                        ctx.fillText(nums[i].n, cx + Math.cos(nums[i].a) * (r - 19), cy + Math.sin(nums[i].a) * (r - 19));
                    }
                }

                const h = root.now.getHours() % 12;
                const m = root.now.getMinutes();
                const s = root.now.getSeconds();

                const hAng = ((h + m / 60) / 12) * Math.PI * 2 - Math.PI / 2;
                const mAng = ((m + s / 60) / 60) * Math.PI * 2 - Math.PI / 2;
                const sAng = (s / 60) * Math.PI * 2 - Math.PI / 2;

                ctx.lineCap = "round";
                ctx.strokeStyle = String(root.pal.foreground);
                ctx.lineWidth = 3.2;
                ctx.beginPath();
                ctx.moveTo(cx, cy);
                ctx.lineTo(cx + Math.cos(hAng) * (r * 0.50), cy + Math.sin(hAng) * (r * 0.50));
                ctx.stroke();

                ctx.lineWidth = 2.2;
                ctx.beginPath();
                ctx.moveTo(cx, cy);
                ctx.lineTo(cx + Math.cos(mAng) * (r * 0.74), cy + Math.sin(mAng) * (r * 0.74));
                ctx.stroke();

                if (root.showSeconds) {
                    ctx.strokeStyle = String(root.pal.primary);
                    ctx.lineWidth = 1.4;
                    ctx.beginPath();
                    ctx.moveTo(cx - Math.cos(sAng) * 10, cy - Math.sin(sAng) * 10);
                    ctx.lineTo(cx + Math.cos(sAng) * (r * 0.80), cy + Math.sin(sAng) * (r * 0.80));
                    ctx.stroke();
                }

                ctx.fillStyle = String(root.pal.primary);
                ctx.beginPath();
                ctx.arc(cx, cy, 3.5, 0, Math.PI * 2);
                ctx.fill();
            }

            Component.onCompleted: requestPaint()
        }
    }
}
