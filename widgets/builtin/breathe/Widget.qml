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

    property bool active: false
    property int phase: 0 // 0=Inhale, 1=Hold, 2=Exhale, 3=Hold
    property int secInPhase: 0
    property int cycles: 0
    readonly property var phaseLabels: ["Inhale", "Hold", "Exhale", "Hold"]
    readonly property real ringScale: {
        if (!active) return 0.52;
        if (phase === 0) return 0.96;
        if (phase === 1) return 0.96;
        if (phase === 2) return 0.48;
        return 0.48;
    }

    readonly property string headerBadgeText: root.cycles + " cycles"
    readonly property color headerBadgeColor: root.pal.outline

    Timer {
        interval: 1000
        running: root.liveActive && root.active
        repeat: true
        onTriggered: {
            root.secInPhase++;
            if (root.secInPhase >= 4) {
                root.secInPhase = 0;
                root.phase = (root.phase + 1) % 4;
                if (root.phase === 0) root.cycles++;
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Item {
            id: ringArea
            Layout.fillWidth: true
            Layout.fillHeight: true

            readonly property real maxD: Math.max(54, Math.min(width, height) - 8)

            Rectangle {
                anchors.centerIn: parent
                width: ringArea.maxD
                height: ringArea.maxD
                radius: width / 2
                color: "transparent"
                border.width: 1
                border.color: root.pal.outline_variant
            }

            Rectangle {
                anchors.centerIn: parent
                width: ringArea.maxD * root.ringScale
                height: width
                radius: width / 2
                color: root.alpha(root.pal.primary, 0.2)
                border.width: 2
                border.color: root.pal.primary

                Behavior on width {
                    NumberAnimation {
                        duration: root.active ? 3600 : 350
                        easing.type: Easing.InOutSine
                    }
                }
            }

            Column {
                anchors.centerIn: parent

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.active ? root.phaseLabels[root.phase] : "4-4-4-4"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(12) : 12)
                    font.bold: true
                }
                Text {
                    visible: root.active
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: String(4 - root.secInPhase)
                    color: root.pal.primary
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(11) : 11)
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 26
            radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
            color: bM.containsMouse ? root.pal.primary : root.alpha(root.pal.primary, 0.2)
            border.width: 1
            border.color: root.pal.primary

            Text {
                anchors.centerIn: parent
                text: root.active ? "Stop" : "Start Breathing"
                color: bM.containsMouse ? root.pal.on_primary : root.pal.foreground
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                font.bold: true
            }

            MouseArea {
                id: bM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.active = !root.active;
                    if (root.active) {
                        root.phase = 0;
                        root.secInPhase = 0;
                    }
                }
            }
        }
    }
}
