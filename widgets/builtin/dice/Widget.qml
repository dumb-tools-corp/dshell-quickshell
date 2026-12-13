import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property bool expanded: api ? !!api.expanded : false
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

    property string lastRoll: "Ready"
    property string lastDie: ""
    property var history: []

    readonly property var dice: [
        { label: "Coin", sides: 2 },
        { label: "d4", sides: 4 },
        { label: "d6", sides: 6 },
        { label: "d8", sides: 8 },
        { label: "d12", sides: 12 },
        { label: "d20", sides: 20 },
        { label: "d100", sides: 100 }
    ]

    function roll(d) {
        const val = d.sides === 2
            ? (Math.random() < 0.5 ? "Heads" : "Tails")
            : String(1 + Math.floor(Math.random() * d.sides));
        lastDie = d.label;
        lastRoll = val;
        const h = history.slice();
        h.unshift(d.label + " → " + val);
        history = h.slice(0, 8);
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true

            Text {
                text: root.lastRoll
                color: root.pal.primary
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(28) : 28)
                font.bold: true
            }
            Item { Layout.fillWidth: true }
            Text {
                text: root.lastDie.length > 0 ? ("Last: " + root.lastDie) : "Pick a die"
                color: root.pal.on_surface_variant
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: root.dice
                delegate: Rectangle {
                    id: dieBtn
                    required property var modelData
                    width: dLbl.implicitWidth + 14
                    height: 24
                    radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                    color: dM.containsMouse ? root.pal.primary : root.alpha(root.pal.surface_variant, 0.75)
                    border.width: 1
                    border.color: dM.containsMouse ? root.pal.primary : root.pal.outline_variant

                    Text {
                        id: dLbl
                        anchors.centerIn: parent
                        text: dieBtn.modelData.label
                        color: dM.containsMouse ? root.pal.on_primary : root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                        font.bold: true
                    }

                    MouseArea {
                        id: dM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.roll(dieBtn.modelData)
                    }
                }
            }
        }

        Text {
            visible: (root.expanded || root.isTall) && root.history.length > 0
            Layout.fillWidth: true
            text: root.history.join("  ·  ")
            wrapMode: Text.Wrap
            color: root.pal.outline
            font.family: root.pal.fontFamily
            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
        }
    }
}
