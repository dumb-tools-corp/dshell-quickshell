import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0
    readonly property bool liveActive: api ? !!api.liveActive : false

    readonly property var pal: (api && api.theme) ? api.theme : ({
        foreground: "#eaeaea",
        surface: "#18181b",
        surface_variant: "#27272a",
        on_surface_variant: "#a1a1aa",
        primary: "#60a5fa",
        on_primary: "#09090b",
        secondary: "#818cf8",
        warning: "#f59e0b",
        error: "#ef4444",
        success: "#22c55e",
        outline: "#71717a",
        outline_variant: "#3f3f46",
        fontFamily: "monospace",
        fontSize: 12,
        fontSizeSmall: 11,
        fontScale: 1.0,
        cornerRadius: 4
    })

    function alpha(c, a) {
        return api ? api.alpha(c, a) : c;
    }

    readonly property var presetMins: {
        const _r = _rev;
        const raw = api ? String(api.getSetting("presets", "3, 5, 10, 15, 30, 45") || "3, 5, 10, 15, 30, 45") : "3, 5, 10, 15, 30, 45";
        const arr = raw.split(",").map(s => Math.max(1, parseInt(s.trim()) || 0)).filter(n => n > 0).slice(0, 6);
        return arr.length > 0 ? arr : [3, 5, 10, 15, 30, 45];
    }

    property int totalSecs: 300
    property int leftSecs: 0
    property double endTimeMs: 0
    property bool active: false
    property bool _restored: false

    function persistState() {
        if (!root._restored || !api) return;
        api.setData("state", {
            active: root.active,
            totalSecs: root.totalSecs,
            leftSecs: root.leftSecs,
            endTimeMs: root.active ? root.endTimeMs : 0
        });
    }

    function syncShellTimer() {
        if (!api) return;
        if (root.active && root.leftSecs > 0) {
            api.syncBarTimer("quicktimer", true, "Timer", root.leftSecs, root.totalSecs);
        } else {
            api.clearBarTimer("quicktimer");
        }
    }

    function onBarTimerToggle(src) {
        if (src === "quicktimer") toggleActive();
    }

    function restoreState() {
        if (!api || root._restored) return;
        const saved = api.getData("state", null);
        if (saved && typeof saved === "object") {
            root.totalSecs = Math.max(1, Number(saved.totalSecs) || 300);
            if (saved.active && Number(saved.endTimeMs) > 0) {
                const left = Math.ceil((Number(saved.endTimeMs) - Date.now()) / 1000);
                if (left > 0) {
                    root.leftSecs = left;
                    root.endTimeMs = Number(saved.endTimeMs);
                    root.active = true;
                } else {
                    root.leftSecs = 0;
                    root.endTimeMs = 0;
                    root.active = false;
                }
            } else {
                root.leftSecs = Math.max(0, Number(saved.leftSecs) || 0);
                root.endTimeMs = 0;
                root.active = false;
            }
        }
        root._restored = true;
        root.syncShellTimer();
    }

    function startPreset(mins) {
        totalSecs = mins * 60;
        leftSecs = totalSecs;
        endTimeMs = Date.now() + totalSecs * 1000;
        active = true;
        syncShellTimer();
        persistState();
    }

    function toggleActive() {
        if (root.active) {
            root.active = false;
            root.endTimeMs = 0;
        } else if (root.leftSecs > 0) {
            root.endTimeMs = Date.now() + root.leftSecs * 1000;
            root.active = true;
        }
        syncShellTimer();
        persistState();
    }

    function clearTimer() {
        root.active = false;
        root.leftSecs = 0;
        root.endTimeMs = 0;
        persistState();
        if (api) api.clearBarTimer("quicktimer");
    }

    function syncTickFromClock() {
        if (!root.active) return;
        const left = root.endTimeMs > 0
            ? Math.max(0, Math.ceil((root.endTimeMs - Date.now()) / 1000))
            : Math.max(0, root.leftSecs - 1);
        if (left > 0) {
            root.leftSecs = left;
            if (api) api.syncBarTimer("quicktimer", true, "Timer", left, root.totalSecs);
        } else {
            root.leftSecs = 0;
            root.endTimeMs = 0;
            root.active = false;
            root.syncShellTimer();
            root.persistState();
            if (api) api.notify("Quick timer finished!");
        }
    }

    onActiveChanged: syncShellTimer()
    onWidgetApiChanged: restoreState()
    on_RevChanged: if (!root._restored) restoreState()
    onLiveActiveChanged: if (liveActive && root.active) syncTickFromClock()
    Component.onCompleted: restoreState()
    Component.onDestruction: {
        persistState();
        if (api) api.clearBarTimer("quicktimer");
    }

    Timer {
        interval: 1000
        running: root.active
        repeat: true
        onTriggered: root.syncTickFromClock()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                readonly property int m: Math.floor(root.leftSecs / 60)
                readonly property int s: root.leftSecs % 60
                text: String(m).padStart(2, "0") + ":" + String(s).padStart(2, "0")
                color: root.active ? root.pal.primary : root.pal.foreground
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(26) : 26)
                font.bold: true
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                visible: root.leftSecs > 0
                Layout.preferredWidth: 58
                Layout.preferredHeight: 26
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: root.active ? root.alpha(root.pal.warning, 0.22) : root.alpha(root.pal.primary, 0.22)
                border.width: 1
                border.color: root.active ? root.pal.warning : root.pal.primary
                Text {
                    anchors.centerIn: parent
                    text: root.active ? "Pause" : "Resume"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleActive()
                }
            }
            Rectangle {
                visible: root.leftSecs > 0
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: clrM.containsMouse ? root.alpha(root.pal.error, 0.22) : "transparent"
                border.width: 1
                border.color: clrM.containsMouse ? root.pal.error : root.pal.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: "󰑐"
                    color: clrM.containsMouse ? root.pal.error : root.pal.on_surface_variant
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(12) : 12)
                }
                MouseArea {
                    id: clrM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.clearTimer()
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 5
            radius: 2
            color: root.pal.surface_variant
            Rectangle {
                width: root.totalSecs > 0 ? parent.width * Math.max(0, Math.min(1, root.leftSecs / root.totalSecs)) : 0
                height: parent.height
                radius: 2
                color: root.pal.primary
            }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 3
            columnSpacing: 6
            rowSpacing: 6

            Repeater {
                model: root.presetMins
                delegate: Rectangle {
                    id: pTile
                    required property int modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                    color: ptM.containsMouse ? root.pal.primary : root.alpha(root.pal.surface_variant, 0.72)
                    border.width: 1
                    border.color: root.pal.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: pTile.modelData + "m"
                        color: ptM.containsMouse ? root.pal.on_primary : root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(11) : 11)
                        font.bold: true
                    }
                    MouseArea {
                        id: ptM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.startPreset(pTile.modelData)
                    }
                }
            }
        }
    }
}
