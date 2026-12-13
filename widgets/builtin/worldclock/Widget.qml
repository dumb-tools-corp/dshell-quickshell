import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0
    readonly property bool liveActive: api ? !!api.liveActive : false
    readonly property bool expanded: api ? !!api.expanded : false
    readonly property bool isWide: api ? !!api.isWide : false
    readonly property bool isTall: api ? !!api.isTall : false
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

    readonly property string defaultZones: "UTC|UTC, London|Europe/London, New York|America/New_York, Tokyo|Asia/Tokyo, Sydney|Australia/Sydney, San Fran|America/Los_Angeles"
    property date now: new Date()

    readonly property var zones: {
        const _r = root._rev;
        const settingVal = root.api ? String(root.api.getSetting("zones", root.defaultZones) || "").trim() : "";
        const raw = settingVal.length > 0 ? settingVal : root.defaultZones;
        const fallbacks = {
            "UTC": 0,
            "Europe/London": 0,
            "America/New_York": -5,
            "Asia/Tokyo": 9,
            "Australia/Sydney": 10,
            "America/Los_Angeles": -8
        };
        return raw.split(",").map(function(s) { return s.trim(); }).filter(function(s) { return s.length > 0; }).slice(0, 6).map(function(item) {
            const p = item.split("|");
            const city = (p[0] || "").trim();
            const tz = (p[1] || city).trim();
            return { city: city || tz, tz: tz, offset: fallbacks[tz] !== undefined ? fallbacks[tz] : 0 };
        });
    }

    function timeInZone(d, zone) {
        try {
            const fmt = new Intl.DateTimeFormat("en-GB", {
                timeZone: zone.tz,
                hour: "2-digit",
                minute: "2-digit",
                hour12: false
            });
            const hm = fmt.format(d);
            const parts = hm.split(":");
            const hr = parseInt(parts[0]) || 0;
            let offLbl = "";
            try {
                const tzFmt = new Intl.DateTimeFormat("en-GB", { timeZone: zone.tz, timeZoneName: "shortOffset" });
                const tzParts = tzFmt.formatToParts(d);
                for (let i = 0; i < tzParts.length; i++) {
                    if (tzParts[i].type === "timeZoneName") {
                        offLbl = String(tzParts[i].value || "").replace("GMT", "UTC");
                        break;
                    }
                }
            } catch (e2) {}
            return { hm: hm, isDay: hr >= 6 && hr < 19, off: offLbl || zone.tz };
        } catch (e) {
            const utcMs = d.getTime() + d.getTimezoneOffset() * 60000;
            const hrs = Number(zone.offset) || 0;
            const t = new Date(utcMs + hrs * 3600000);
            return {
                hm: String(t.getHours()).padStart(2, "0") + ":" + String(t.getMinutes()).padStart(2, "0"),
                isDay: t.getHours() >= 6 && t.getHours() < 19,
                off: "UTC" + (hrs >= 0 ? "+" : "") + hrs
            };
        }
    }

    onLiveActiveChanged: {
        if (liveActive) root.now = new Date();
    }

    Timer {
        interval: 15000
        running: root.liveActive
        repeat: true
        onTriggered: root.now = new Date()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 5

        Repeater {
            model: root.zones.slice(0, (root.expanded || root.isTall) ? 6 : 3)
            delegate: Rectangle {
                id: zCard
                required property var modelData
                readonly property var info: root.timeInZone(root.now, modelData)
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                color: root.alpha(root.pal.surface_variant, 0.58)
                border.width: 1
                border.color: root.alpha(root.pal.outline_variant, 0.7)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    Text {
                        text: zCard.info.isDay ? "󰖙" : "󰖔"
                        color: zCard.info.isDay ? root.pal.warning : root.pal.primary
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(13) : 13)
                    }
                    Text {
                        Layout.fillWidth: true
                        text: zCard.modelData.city
                        color: root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: root.pal.fontSizeSmall
                    }
                    Text {
                        visible: root.isWide
                        text: zCard.info.off
                        color: root.pal.outline
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                    }
                    Text {
                        text: zCard.info.hm
                        color: root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: root.pal.fontSize
                        font.bold: true
                    }
                }
            }
        }
    }
}
