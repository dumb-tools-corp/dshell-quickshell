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

    property date now: new Date()
    readonly property var cities: [
        { name: "Local", tz: "", offset: -now.getTimezoneOffset() / 60 },
        { name: "UTC", tz: "UTC", offset: 0 },
        { name: "London", tz: "Europe/London", offset: 0 },
        { name: "NY", tz: "America/New_York", offset: -5 },
        { name: "Tokyo", tz: "Asia/Tokyo", offset: 9 }
    ]

    function cityTime(city) {
        if (!city.tz) {
            return {
                hr: now.getHours(),
                hm: String(now.getHours()).padStart(2, "0") + ":" + String(now.getMinutes()).padStart(2, "0")
            };
        }
        try {
            const hm = new Intl.DateTimeFormat("en-GB", {
                timeZone: city.tz,
                hour: "2-digit",
                minute: "2-digit",
                hour12: false
            }).format(now);
            return { hr: parseInt(hm.split(":")[0]) || 0, hm: hm };
        } catch (e) {
            const utcMs = now.getTime() + now.getTimezoneOffset() * 60000;
            const t = new Date(utcMs + (Number(city.offset) || 0) * 3600000);
            return {
                hr: t.getHours(),
                hm: String(t.getHours()).padStart(2, "0") + ":" + String(t.getMinutes()).padStart(2, "0")
            };
        }
    }

    onLiveActiveChanged: {
        if (liveActive) root.now = new Date();
    }

    Timer {
        interval: 60000
        running: root.liveActive
        repeat: true
        onTriggered: root.now = new Date()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        Repeater {
            model: root.cities
            delegate: RowLayout {
                id: tzRow
                required property var modelData
                readonly property var ct: root.cityTime(modelData)
                readonly property int hr: ct.hr
                readonly property bool workHours: hr >= 9 && hr < 17
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.preferredWidth: 46
                    text: tzRow.modelData.name
                    color: tzRow.workHours ? root.pal.foreground : root.pal.on_surface_variant
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    font.bold: tzRow.workHours
                }

                // 24-hour visual strip (8 blocks of 3h)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Repeater {
                        model: 8
                        delegate: Rectangle {
                            required property int index
                            readonly property int blockStart: index * 3
                            readonly property bool isCur: tzRow.hr >= blockStart && tzRow.hr < blockStart + 3
                            readonly property bool isWork: blockStart >= 9 && blockStart < 18
                            Layout.fillWidth: true
                            height: 12
                            radius: 2
                            color: isCur
                                ? root.pal.primary
                                : (isWork ? root.alpha(root.pal.success, 0.28) : root.alpha(root.pal.surface_variant, 0.6))
                        }
                    }
                }

                Text {
                    Layout.preferredWidth: 36
                    horizontalAlignment: Text.AlignRight
                    text: tzRow.ct.hm
                    color: tzRow.workHours ? root.pal.primary : root.pal.outline
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    font.bold: tzRow.workHours
                }
            }
        }
    }
}
