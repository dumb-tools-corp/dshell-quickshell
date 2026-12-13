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

    readonly property int intervalSecs: {
        const _r = _rev;
        const raw = api ? api.getSetting("intervalMin", 20) : 20;
        return Math.max(5, Math.min(120, parseInt(raw) || 20)) * 60;
    }

    property bool active: false
    property bool inBreak: false
    property int secsLeft: 20 * 60
    property int breaksDone: 0
    property double endTimeMs: 0
    property bool _restored: false

    function todayStr() {
        return Qt.formatDate(new Date(), "yyyy-MM-dd");
    }

    function persistState() {
        if (!root._restored || !api) return;
        api.setData("state", {
            day: todayStr(),
            active: root.active,
            inBreak: root.inBreak,
            secsLeft: root.secsLeft,
            breaksDone: root.breaksDone,
            endTimeMs: root.active ? root.endTimeMs : 0
        });
    }

    function restoreState() {
        if (!api || root._restored) return;
        const saved = api.getData("state", null);
        if (saved && typeof saved === "object") {
            const sameDay = String(saved.day || "") === todayStr();
            root.breaksDone = sameDay ? Math.max(0, Number(saved.breaksDone) || 0) : 0;
            root.inBreak = !!saved.inBreak;
            if (saved.active && Number(saved.endTimeMs) > 0) {
                const left = Math.ceil((Number(saved.endTimeMs) - Date.now()) / 1000);
                if (left > 0) {
                    root.secsLeft = left;
                    root.endTimeMs = Number(saved.endTimeMs);
                    root.active = true;
                } else {
                    root.inBreak = false;
                    root.secsLeft = root.intervalSecs;
                    root.endTimeMs = 0;
                    root.active = false;
                }
            } else {
                root.secsLeft = Math.max(1, Number(saved.secsLeft) || root.intervalSecs);
                root.active = false;
            }
        } else {
            root.secsLeft = root.intervalSecs;
        }
        root._restored = true;
    }

    function toggleGuard() {
        if (active) {
            active = false;
            endTimeMs = 0;
        } else {
            endTimeMs = Date.now() + secsLeft * 1000;
            active = true;
        }
        persistState();
    }

    function resetGuard() {
        inBreak = false;
        secsLeft = intervalSecs;
        endTimeMs = active ? (Date.now() + secsLeft * 1000) : 0;
        persistState();
    }

    function syncTickFromClock() {
        if (!root.active) return;
        const left = root.endTimeMs > 0
            ? Math.max(0, Math.ceil((root.endTimeMs - Date.now()) / 1000))
            : Math.max(0, root.secsLeft - 1);
        if (left > 0) {
            root.secsLeft = left;
        } else if (!root.inBreak) {
            root.inBreak = true;
            root.secsLeft = 20;
            root.endTimeMs = Date.now() + 20000;
            if (api) api.notify("20-20-20 Eye Break: look 20ft away for 20s!");
            root.persistState();
        } else {
            root.inBreak = false;
            root.breaksDone++;
            root.secsLeft = root.intervalSecs;
            root.endTimeMs = Date.now() + root.intervalSecs * 1000;
            if (api) api.notify("Eye break complete — back to work!");
            root.persistState();
        }
    }

    onIntervalSecsChanged: if (!active && !inBreak) secsLeft = intervalSecs
    onWidgetApiChanged: restoreState()
    on_RevChanged: if (!root._restored) restoreState()
    onLiveActiveChanged: if (liveActive && root.active) syncTickFromClock()
    Component.onCompleted: restoreState()
    Component.onDestruction: persistState()

    Timer {
        interval: 1000
        running: root.liveActive && root.active
        repeat: true
        onTriggered: root.syncTickFromClock()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Column {
                Text {
                    text: root.inBreak
                        ? (root.secsLeft + "s REST")
                        : (String(Math.floor(root.secsLeft / 60)).padStart(2, "0") + ":" + String(root.secsLeft % 60).padStart(2, "0"))
                    color: root.inBreak ? root.pal.success : root.pal.primary
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(24) : 24)
                    font.bold: true
                }
                Text {
                    text: root.inBreak ? "Look 20 feet away · relax shoulders" : (root.breaksDone + " breaks taken today")
                    color: root.pal.on_surface_variant
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 5
            radius: 2
            color: root.pal.surface_variant
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, root.inBreak ? (root.secsLeft / 20.0) : (root.secsLeft / Math.max(1, root.intervalSecs))))
                height: parent.height
                radius: 2
                color: root.inBreak ? root.pal.success : root.pal.primary
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: root.active ? root.alpha(root.pal.warning, 0.22) : root.alpha(root.pal.primary, 0.22)
                border.width: 1
                border.color: root.active ? root.pal.warning : root.pal.primary
                Text {
                    anchors.centerIn: parent
                    text: root.active ? "Pause" : "Start Guard"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleGuard()
                }
            }

            Rectangle {
                Layout.preferredWidth: 60
                Layout.preferredHeight: 26
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: rstM.containsMouse ? root.pal.surface_variant : "transparent"
                border.width: 1
                border.color: root.pal.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: "Reset"
                    color: root.pal.on_surface_variant
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                }
                MouseArea {
                    id: rstM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.resetGuard()
                }
            }
        }
    }
}
