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

    readonly property int settingBpm: {
        const _r = root._rev;
        const raw = root.api ? root.api.getSetting("bpm", 100) : 100;
        const v = parseInt(raw);
        return Math.max(40, Math.min(220, isNaN(v) ? 100 : v));
    }
    property int localBpm: settingBpm
    onSettingBpmChanged: localBpm = settingBpm
    readonly property int bpm: localBpm
    readonly property int beatsPerBar: {
        const _r = root._rev;
        const raw = root.api ? root.api.getSetting("beats", "4") : "4";
        const v = parseInt(raw);
        return Math.max(2, Math.min(8, isNaN(v) ? 4 : v));
    }

    property bool active: false
    property int beat: 0
    property double lastTapMs: 0

    function setBpm(next) {
        const clamped = Math.max(40, Math.min(220, Math.round(next)));
        root.localBpm = clamped;
        if (root.api) {
            root.api.setSetting("bpm", clamped);
        }
    }

    function tapTempo() {
        const now = Date.now();
        if (lastTapMs > 0 && (now - lastTapMs) < 2000 && (now - lastTapMs) > 220) {
            setBpm(60000 / (now - lastTapMs));
        }
        lastTapMs = now;
    }

    Timer {
        interval: Math.max(250, Math.round(60000 / root.bpm))
        running: root.liveActive && root.active
        repeat: true
        onTriggered: root.beat = (root.beat + 1) % root.beatsPerBar
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        RowLayout {
            Layout.fillWidth: true

            Text {
                text: root.bpm + " BPM"
                color: root.pal.foreground
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(20) : 20)
                font.bold: true
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                width: 24
                height: 24
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: mM.containsMouse ? root.pal.surface_variant : "transparent"
                border.width: 1
                border.color: root.pal.outline_variant

                Text {
                    anchors.centerIn: parent
                    text: "-"
                    color: root.pal.foreground
                    font.bold: true
                }
                MouseArea {
                    id: mM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.setBpm(root.bpm - 5)
                }
            }
            Rectangle {
                width: 24
                height: 24
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: pM.containsMouse ? root.pal.surface_variant : "transparent"
                border.width: 1
                border.color: root.pal.outline_variant

                Text {
                    anchors.centerIn: parent
                    text: "+"
                    color: root.pal.foreground
                    font.bold: true
                }
                MouseArea {
                    id: pM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.setBpm(root.bpm + 5)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            Repeater {
                model: root.beatsPerBar
                delegate: Rectangle {
                    required property int index
                    readonly property bool lit: root.active && root.beat === index
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: 14
                    color: lit
                        ? (index === 0 ? root.pal.primary : root.pal.secondary)
                        : root.alpha(root.pal.surface_variant, 0.7)
                    border.width: 1
                    border.color: lit ? "transparent" : root.pal.outline_variant

                    Behavior on color { ColorAnimation { duration: 70 } }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                height: 26
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: root.active ? root.alpha(root.pal.error, 0.22) : root.alpha(root.pal.primary, 0.22)
                border.width: 1
                border.color: root.active ? root.pal.error : root.pal.primary

                Text {
                    anchors.centerIn: parent
                    text: root.active ? "Stop" : "Start"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.active = !root.active;
                        root.beat = 0;
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 26
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: tapM.containsMouse ? root.pal.surface_variant : "transparent"
                border.width: 1
                border.color: root.pal.outline_variant

                Text {
                    anchors.centerIn: parent
                    text: "Tap Tempo"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                }
                MouseArea {
                    id: tapM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.tapTempo()
                }
            }
        }
    }
}
