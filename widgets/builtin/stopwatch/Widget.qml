import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0
    readonly property bool liveActive: api ? !!api.liveActive : false
    readonly property bool isCompact: api ? !!api.isCompact : false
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

    property bool running: false
    property real elapsedMs: 0
    property double lastTick: 0
    property var laps: []
    property int lapCount: 0
    property bool _restored: false
    property bool _dirty: false

    function persistState() {
        if (!root.api || (!root._restored && !root._dirty)) return;
        root.api.setData("state", {
            running: root.running,
            elapsedMs: root.elapsedMs,
            savedAtMs: Date.now(),
            laps: root.laps,
            lapCount: root.lapCount
        });
    }

    function restoreState() {
        if (!root.api || root._restored || root._dirty) return;
        const saved = root.api.getData("state", null);
        if (saved && typeof saved === "object") {
            let ms = Math.max(0, Number(saved.elapsedMs) || 0);
            const wasRunning = !!saved.running;
            const savedAt = Number(saved.savedAtMs) || 0;
            if (wasRunning && savedAt > 0) {
                ms += Math.max(0, Date.now() - savedAt);
            }
            root.elapsedMs = ms;
            root.laps = Array.isArray(saved.laps) ? saved.laps : [];
            root.lapCount = Math.max(root.laps.length, Number(saved.lapCount) || 0);
            root.lastTick = Date.now();
            root.running = wasRunning;
            root._restored = true;
        }
    }

    function fmt(ms) {
        const total = Math.max(0, Math.floor(ms));
        const m = Math.floor(total / 60000);
        const s = Math.floor((total % 60000) / 1000);
        const d = Math.floor((total % 1000) / 100);
        return String(m).padStart(2, "0") + ":" + String(s).padStart(2, "0") + "." + d;
    }

    function toggle() {
        root._dirty = true;
        if (running) {
            const now = Date.now();
            elapsedMs += Math.max(0, now - lastTick);
            running = false;
        } else {
            lastTick = Date.now();
            running = true;
        }
        persistState();
    }

    function lap() {
        if (elapsedMs <= 0) return;
        root._dirty = true;
        lapCount++;
        const next = laps.slice();
        next.unshift("#" + lapCount + "   " + fmt(elapsedMs));
        laps = next.slice(0, 12);
        persistState();
    }

    function reset() {
        root._dirty = true;
        running = false;
        elapsedMs = 0;
        laps = [];
        lapCount = 0;
        persistState();
    }

    onWidgetApiChanged: restoreState()
    on_RevChanged: restoreState()
    Component.onCompleted: restoreState()
    Component.onDestruction: persistState()

    onLiveActiveChanged: {
        if (liveActive && root.running) {
            const now = Date.now();
            root.elapsedMs += Math.max(0, now - root.lastTick);
            root.lastTick = now;
        }
    }

    Timer {
        interval: 100
        running: root.liveActive && root.running
        repeat: true
        onTriggered: {
            const now = Date.now();
            root.elapsedMs += Math.max(0, now - root.lastTick);
            root.lastTick = now;
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.fmt(root.elapsedMs)
            color: root.running ? root.pal.primary : root.pal.foreground
            font.family: root.pal.fontFamily
            font.pixelSize: root.isCompact ? 26 : 32
            font.bold: true
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                height: 28
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: stM.containsMouse ? root.pal.primary : root.alpha(root.pal.primary, 0.22)
                border.width: 1
                border.color: root.pal.primary

                Text {
                    anchors.centerIn: parent
                    text: root.running ? "Pause" : "Start"
                    color: stM.containsMouse ? root.pal.on_primary : root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(11) : 11)
                    font.bold: true
                }
                MouseArea {
                    id: stM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggle()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 28
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: lpM.containsMouse ? root.pal.surface_variant : root.alpha(root.pal.surface_variant, 0.6)
                border.width: 1
                border.color: root.pal.outline_variant

                Text {
                    anchors.centerIn: parent
                    text: "Lap"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(11) : 11)
                }
                MouseArea {
                    id: lpM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.lap()
                }
            }

            Rectangle {
                width: 34
                height: 28
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: rsM.containsMouse ? root.alpha(root.pal.error, 0.2) : "transparent"
                border.width: 1
                border.color: root.pal.outline_variant

                Text {
                    anchors.centerIn: parent
                    text: "󰑐"
                    color: root.pal.on_surface_variant
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(13) : 13)
                }
                MouseArea {
                    id: rsM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.reset()
                }
            }
        }

        ListView {
            visible: (root.expanded || root.isTall) && root.laps.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 3
            model: root.laps
            delegate: Text {
                required property string modelData
                text: modelData
                color: root.pal.on_surface_variant
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            }
        }
    }
}
