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

    readonly property var moods: [
        { score: 5, glyph: "󰱫", label: "Great", c: root.pal.success },
        { score: 4, glyph: "󰞅", label: "Good", c: root.pal.color6 },
        { score: 3, glyph: "󰀨", label: "Okay", c: root.pal.primary },
        { score: 2, glyph: "󰞌", label: "Low", c: root.pal.warning },
        { score: 1, glyph: "󰱶", label: "Rough", c: root.pal.error }
    ]

    property date currentDate: new Date()
    property var logMap: ({})
    property bool _restored: false
    property bool _userEdited: false

    function restoreState() {
        if (!root.api || root._restored || root._userEdited) return;
        const saved = root.api.getData("log", null) || root.api.getData("state", null);
        if (saved && typeof saved === "object" && !Array.isArray(saved)) {
            root.logMap = saved;
            root._restored = true;
        }
    }

    onWidgetApiChanged: restoreState()
    on_RevChanged: restoreState()
    Component.onCompleted: restoreState()

    function dayKey(offset) {
        return Qt.formatDate(new Date(root.currentDate.getTime() + offset * 86400000), "yyyy-MM-dd");
    }

    onLiveActiveChanged: {
        if (liveActive) {
            const d = new Date();
            if (d.getDate() !== root.currentDate.getDate() || d.getMonth() !== root.currentDate.getMonth() || d.getFullYear() !== root.currentDate.getFullYear()) {
                root.currentDate = d;
            }
        }
    }

    Timer {
        interval: 60000
        running: root.liveActive
        repeat: true
        onTriggered: {
            const d = new Date();
            if (d.getDate() !== root.currentDate.getDate() || d.getMonth() !== root.currentDate.getMonth() || d.getFullYear() !== root.currentDate.getFullYear()) {
                root.currentDate = d;
            }
        }
    }

    readonly property int todayScore: Number(logMap[dayKey(0)]) || 0

    function pickMood(score) {
        root._userEdited = true;
        const next = Object.assign({}, logMap);
        next[dayKey(0)] = score;
        logMap = next;
        if (root.api) {
            root.api.setData("log", next);
        }
    }

    function colorFor(score) {
        for (let i = 0; i < moods.length; i++) {
            if (moods[i].score === score) return moods[i].c;
        }
        return root.alpha(root.pal.outline_variant, 0.65);
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: root.moods
                delegate: Rectangle {
                    id: mBtn
                    required property var modelData
                    readonly property bool sel: root.todayScore === modelData.score
                    Layout.fillWidth: true
                    height: 42
                    radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                    color: sel ? root.alpha(modelData.c, 0.25) : root.alpha(root.pal.surface_variant, 0.6)
                    border.width: 1
                    border.color: sel ? modelData.c : root.pal.outline_variant

                    Column {
                        anchors.centerIn: parent
                        spacing: 2

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: mBtn.modelData.glyph
                            color: mBtn.sel ? mBtn.modelData.c : root.pal.foreground
                            font.family: root.pal.fontFamily
                            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(16) : 16)
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: mBtn.modelData.label
                            color: mBtn.sel ? mBtn.modelData.c : root.pal.outline
                            font.family: root.pal.fontFamily
                            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(8) : 8)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.pickMood(mBtn.modelData.score)
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: "LAST 14 DAYS"
                color: root.pal.on_surface_variant
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                font.bold: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: 14
                    delegate: Rectangle {
                        required property int index
                        readonly property int score: Number(root.logMap[root.dayKey(index - 13)]) || 0
                        Layout.fillWidth: true
                        height: 16
                        radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                        color: root.colorFor(score)
                    }
                }
            }
        }
    }
}
