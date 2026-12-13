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
    readonly property var digits: [
        Math.floor(now.getHours() / 10), now.getHours() % 10,
        Math.floor(now.getMinutes() / 10), now.getMinutes() % 10,
        Math.floor(now.getSeconds() / 10), now.getSeconds() % 10
    ]

    onLiveActiveChanged: {
        if (liveActive) root.now = new Date();
    }

    Timer {
        interval: 1000
        running: root.liveActive
        repeat: true
        onTriggered: root.now = new Date()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            Repeater {
                model: 6
                delegate: ColumnLayout {
                    id: bCol
                    required property int index
                    readonly property int val: root.digits[index]
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 5

                    Repeater {
                        model: [3, 2, 1, 0]
                        delegate: Rectangle {
                            required property int modelData
                            readonly property bool lit: ((bCol.val >> modelData) & 1) === 1
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                            color: lit
                                ? (bCol.index < 2 ? root.pal.primary : (bCol.index < 4 ? root.pal.color6 : root.pal.secondary))
                                : root.alpha(root.pal.surface_variant, 0.55)
                            border.width: 1
                            border.color: lit ? "transparent" : root.pal.outline_variant
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true

            Text {
                text: "H H · M M · S S"
                color: root.pal.outline
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
            }
            Item { Layout.fillWidth: true }
            Text {
                text: Qt.formatTime(root.now, "HH:mm:ss")
                color: root.pal.foreground
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(11) : 11)
                font.bold: true
            }
        }
    }
}
