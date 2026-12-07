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

    property date now: new Date()
    readonly property real latitude: {
        const _r = root._rev;
        const raw = root.api ? root.api.getSetting("latitude", 30) : 30;
        const n = (raw !== undefined && raw !== null && raw !== "") ? Number(raw) : 30.0;
        return isNaN(n) ? 30.0 : Math.max(-65.0, Math.min(65.0, n));
    }
    readonly property real tzOffsetHrs: -now.getTimezoneOffset() / 60.0
    readonly property real longitude: {
        const _r = root._rev;
        const raw = root.api ? root.api.getSetting("longitude", "") : "";
        const hasLon = raw !== undefined && raw !== null && String(raw).trim() !== "";
        const n = hasLon ? Number(raw) : (tzOffsetHrs * 15.0);
        return isNaN(n) ? (tzOffsetHrs * 15.0) : Math.max(-180.0, Math.min(180.0, n));
    }

    // Solar declination, Equation of Time, longitude + local UTC offset model
    readonly property real dayOfYear: Math.floor((now - new Date(now.getFullYear(), 0, 0)) / 86400000)
    readonly property real bRad: 2.0 * Math.PI * (dayOfYear - 81.0) / 365.0
    readonly property real declRad: (23.44 * Math.PI / 180.0) * Math.sin(bRad)
    readonly property real eqTimeMin: 9.87 * Math.sin(2.0 * bRad) - 7.53 * Math.cos(bRad) - 1.5 * Math.sin(bRad)
    readonly property real solarNoonHr: 12.0 + tzOffsetHrs - (longitude / 15.0) - (eqTimeMin / 60.0)
    readonly property real halfDayHrs: {
        const latRad = latitude * Math.PI / 180.0;
        const zenithElev = -0.833 * Math.PI / 180.0; // standard solar disc + refraction correction
        const denom = Math.max(1e-6, Math.cos(latRad) * Math.cos(declRad));
        const cosH = Math.max(-0.999, Math.min(0.999, (Math.sin(zenithElev) - Math.sin(latRad) * Math.sin(declRad)) / denom));
        return (Math.acos(cosH) * 180.0 / Math.PI) / 15.0;
    }
    readonly property real sunriseHr: Math.max(0, Math.min(24, solarNoonHr - halfDayHrs))
    readonly property real sunsetHr: Math.max(0, Math.min(24, solarNoonHr + halfDayHrs))
    readonly property real curHr: now.getHours() + now.getMinutes() / 60.0
    readonly property real progress: Math.max(0, Math.min(1, (curHr - sunriseHr) / Math.max(0.5, sunsetHr - sunriseHr)))
    readonly property bool isDaytime: curHr >= sunriseHr && curHr <= sunsetHr

    function fmtHr(h) {
        const totalMin = Math.max(0, Math.round(h * 60));
        const hh = Math.floor(totalMin / 60) % 24;
        const mm = totalMin % 60;
        return String(hh).padStart(2, "0") + ":" + String(mm).padStart(2, "0");
    }

    onLatitudeChanged: arcCanvas.requestPaint()
    onLongitudeChanged: arcCanvas.requestPaint()
    onPalChanged: arcCanvas.requestPaint()
    onLiveActiveChanged: {
        if (liveActive) {
            root.now = new Date();
            arcCanvas.requestPaint();
        }
    }

    Timer {
        interval: 60000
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
                ctx.reset();
                const cx = width / 2;
                const cy = height - 10;
                const r = Math.min(width * 0.42, height - 18);
                if (r < 10) return;

                // Horizon line
                ctx.strokeStyle = String(root.pal.outline_variant);
                ctx.lineWidth = 1;
                ctx.beginPath();
                ctx.moveTo(8, cy);
                ctx.lineTo(width - 8, cy);
                ctx.stroke();

                // Full arc track
                ctx.strokeStyle = String(root.pal.outline);
                ctx.lineWidth = 2;
                ctx.beginPath();
                ctx.arc(cx, cy, r, Math.PI, 0, false);
                ctx.stroke();

                // Elapsed sunlit arc
                const endAngle = Math.PI + root.progress * Math.PI;
                ctx.strokeStyle = String(root.pal.warning);
                ctx.lineWidth = 2.6;
                ctx.beginPath();
                ctx.arc(cx, cy, r, Math.PI, endAngle, false);
                ctx.stroke();

                // Sun orb
                const sx = cx + Math.cos(endAngle) * r;
                const sy = cy + Math.sin(endAngle) * r;
                ctx.fillStyle = root.isDaytime ? String(root.pal.warning) : String(root.pal.primary);
                ctx.beginPath();
                ctx.arc(sx, sy, 5.5, 0, Math.PI * 2);
                ctx.fill();
            }

            Component.onCompleted: requestPaint()
        }

        RowLayout {
            Layout.fillWidth: true

            Text {
                text: "󰖜 " + root.fmtHr(root.sunriseHr)
                color: root.pal.warning
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            }
            Item { Layout.fillWidth: true }
            Text {
                text: root.isDaytime ? (Math.round(root.progress * 100) + "% daylight") : "Night"
                color: root.pal.on_surface_variant
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            }
            Item { Layout.fillWidth: true }
            Text {
                text: "󰖛 " + root.fmtHr(root.sunsetHr)
                color: root.pal.secondary
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            }
        }
    }
}
