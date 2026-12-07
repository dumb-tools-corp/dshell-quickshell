import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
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

    // Synodic month calculation relative to known new moon (2000-01-06 18:14 UTC)
    property date now: new Date()
    readonly property real synodicDays: 29.53058867
    readonly property real cyclePhase: {
        const refMs = Date.UTC(2000, 0, 6, 18, 14, 0);
        const days = (now.getTime() - refMs) / 86400000.0;
        let p = (days % synodicDays) / synodicDays;
        if (p < 0) p += 1;
        return p; // 0=New, 0.5=Full
    }
    readonly property int illumination: Math.round((1 - Math.cos(cyclePhase * Math.PI * 2)) / 2 * 100)
    readonly property int daysToFull: {
        let diff = 0.5 - cyclePhase;
        if (diff < 0) diff += 1;
        return Math.round(diff * synodicDays);
    }
    readonly property string phaseName: {
        const p = cyclePhase;
        if (p < 0.03 || p > 0.97) return "New Moon";
        if (p < 0.22) return "Waxing Crescent";
        if (p < 0.28) return "First Quarter";
        if (p < 0.47) return "Waxing Gibbous";
        if (p < 0.53) return "Full Moon";
        if (p < 0.72) return "Waning Gibbous";
        if (p < 0.78) return "Last Quarter";
        return "Waning Crescent";
    }

    onPalChanged: moonCanvas.requestPaint()
    onLiveActiveChanged: {
        if (liveActive) {
            root.now = new Date();
            moonCanvas.requestPaint();
        }
    }

    Timer {
        interval: 3600000
        running: root.liveActive
        repeat: true
        onTriggered: {
            root.now = new Date();
            moonCanvas.requestPaint();
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 12

        Canvas {
            id: moonCanvas
            Layout.preferredWidth: 82
            Layout.preferredHeight: 82
            Layout.alignment: Qt.AlignVCenter

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const cx = width / 2;
                const cy = height / 2;
                const r = width / 2 - 4;
                const p = root.cyclePhase;

                // Dark disc
                ctx.fillStyle = String(root.pal.surface_variant);
                ctx.beginPath();
                ctx.arc(cx, cy, r, 0, Math.PI * 2);
                ctx.fill();

                // Illuminated half + terminator ellipse
                ctx.save();
                ctx.beginPath();
                ctx.arc(cx, cy, r, 0, Math.PI * 2);
                ctx.clip();

                ctx.fillStyle = String(root.pal.foreground);
                if (p < 0.5) {
                    // Waxing: right side lit
                    ctx.fillRect(cx, cy - r, r, r * 2);
                } else {
                    // Waning: left side lit
                    ctx.fillRect(cx - r, cy - r, r, r * 2);
                }

                const k = Math.cos(p * Math.PI * 2); // +1 new, 0 quarter, -1 full
                ctx.fillStyle = k > 0 ? String(root.pal.surface_variant) : String(root.pal.foreground);
                ctx.beginPath();
                ctx.ellipse(cx - Math.abs(k) * r, cy - r, Math.abs(k) * r * 2, r * 2);
                ctx.fill();
                ctx.restore();

                ctx.strokeStyle = String(root.pal.outline);
                ctx.lineWidth = 1.5;
                ctx.beginPath();
                ctx.arc(cx, cy, r, 0, Math.PI * 2);
                ctx.stroke();
            }

            Component.onCompleted: requestPaint()
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                Layout.fillWidth: true
                text: root.phaseName
                elide: Text.ElideRight
                color: root.pal.foreground
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(13) : 13)
                font.bold: true
            }
            Text {
                text: root.illumination + "% illuminated"
                color: root.pal.primary
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(11) : 11)
                font.bold: true
            }
            Text {
                text: root.daysToFull === 0 ? "Full Moon tonight" : ("Full Moon in " + root.daysToFull + "d")
                color: root.pal.on_surface_variant
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            }
            Text {
                text: "Day " + Math.round(root.cyclePhase * root.synodicDays) + " of 29.5"
                color: root.pal.outline
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
            }
        }
    }
}
