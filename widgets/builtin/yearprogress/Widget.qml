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

    function metrics(d) {
        const dayPct = ((d.getHours() * 3600 + d.getMinutes() * 60 + d.getSeconds()) / 86400) * 100;
        const dow = (d.getDay() + 6) % 7; // Mon=0
        const weekPct = ((dow + dayPct / 100) / 7) * 100;
        const daysInMonth = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate();
        const monthPct = (((d.getDate() - 1) + dayPct / 100) / daysInMonth) * 100;
        const yStart = new Date(d.getFullYear(), 0, 1);
        const yEnd = new Date(d.getFullYear() + 1, 0, 1);
        const yearPct = ((d.getTime() - yStart.getTime()) / (yEnd.getTime() - yStart.getTime())) * 100;
        const daysLeft = Math.ceil((yEnd.getTime() - d.getTime()) / 86400000);
        return {
            daysLeft: daysLeft,
            bars: [
                { label: "Day", pct: dayPct, col: root.pal.primary },
                { label: "Week", pct: weekPct, col: root.pal.secondary },
                { label: "Month", pct: monthPct, col: root.pal.color6 },
                { label: "Year " + d.getFullYear(), pct: yearPct, col: root.pal.success }
            ]
        };
    }

    readonly property var m: metrics(now)

    readonly property string headerBadgeText: root.m.daysLeft + "d left"
    readonly property color headerBadgeColor: root.pal.outline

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
        anchors.margins: 12
        spacing: 7

        Repeater {
            model: root.m.bars
            delegate: ColumnLayout {
                id: barItem
                required property var modelData
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: barItem.modelData.label
                        color: root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: root.pal.fontSizeSmall
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: barItem.modelData.pct.toFixed(1) + "%"
                        color: root.pal.on_surface_variant
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                        font.bold: true
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 5
                    radius: 2.5
                    color: root.pal.surface_variant

                    Rectangle {
                        width: parent.width * Math.max(0.01, Math.min(1, barItem.modelData.pct / 100.0))
                        height: parent.height
                        radius: 2.5
                        color: barItem.modelData.col
                    }
                }
            }
        }
    }
}
