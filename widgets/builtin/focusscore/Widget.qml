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

    readonly property int dailyGoal: {
        const _r = _rev;
        const raw = api ? api.getSetting("dailyGoal", 120) : 120;
        return Math.max(15, Math.min(720, parseInt(raw) || 120));
    }

    property date currentDate: new Date()
    property bool running: false
    property int sessionSecs: 0
    property var logMap: ({})
    property bool _loaded: false

    function dayKey(offsetDays) {
        const d = new Date(root.currentDate.getTime() + offsetDays * 86400000);
        return Qt.formatDate(d, "yyyy-MM-dd");
    }

    function loadLog() {
        if (!api) return;
        let saved = api.getData("state", null);
        if (!saved || typeof saved !== "object") {
            saved = api.getData("log", null);
        }
        if (saved && typeof saved === "object") {
            root.logMap = (saved.log && typeof saved.log === "object") ? saved.log : saved;
        } else if (!root._loaded) {
            root.logMap = ({});
        }
        root._loaded = true;
    }

    function addMinute() {
        const k = dayKey(0);
        const next = Object.assign({}, logMap);
        next[k] = (Number(next[k]) || 0) + 1;
        logMap = next;
        if (api) api.setData("state", next);
    }

    readonly property int todayMins: Number(logMap[dayKey(0)]) || 0

    onWidgetApiChanged: loadLog()
    on_RevChanged: if (!root._loaded) loadLog()
    Component.onCompleted: loadLog()

    Timer {
        interval: 60000
        running: root.liveActive
        repeat: true
        onTriggered: {
            const d = new Date();
            if (d.getDate() !== root.currentDate.getDate() || d.getMonth() !== root.currentDate.getMonth()) {
                root.currentDate = d;
            }
        }
    }

    Timer {
        interval: 1000
        running: root.liveActive && root.running
        repeat: true
        onTriggered: {
            root.sessionSecs++;
            if (root.sessionSecs % 60 === 0) root.addMinute();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Column {
                Text {
                    text: root.todayMins + "m / " + root.dailyGoal + "m"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(15) : 15)
                    font.bold: true
                }
                Text {
                    text: root.running
                        ? ("Session: " + Math.floor(root.sessionSecs / 60) + "m " + (root.sessionSecs % 60) + "s")
                        : "Today's deep work"
                    color: root.running ? root.pal.primary : root.pal.on_surface_variant
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                }
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                Layout.preferredWidth: 68
                Layout.preferredHeight: 28
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: root.running ? root.alpha(root.pal.error, 0.22) : root.alpha(root.pal.primary, 0.22)
                border.width: 1
                border.color: root.running ? root.pal.error : root.pal.primary
                Text {
                    anchors.centerIn: parent
                    text: root.running ? "Pause" : "Focus"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.running = !root.running
                }
            }
        }

        // 7-day bar chart
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            Repeater {
                model: [-6, -5, -4, -3, -2, -1, 0]
                delegate: ColumnLayout {
                    id: barCol
                    required property int modelData
                    readonly property int mins: Number(root.logMap[root.dayKey(barCol.modelData)]) || 0
                    readonly property real ratio: Math.min(1, mins / Math.max(1, root.dailyGoal))
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 3

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Rectangle {
                            anchors.fill: parent
                            radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                            color: root.alpha(root.pal.surface_variant, 0.55)
                            Rectangle {
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: Math.max(3, parent.height * barCol.ratio)
                                radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                                color: barCol.modelData === 0 ? root.pal.primary : root.alpha(root.pal.primary, 0.55)
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Qt.formatDate(new Date(root.currentDate.getTime() + barCol.modelData * 86400000), "ddd").slice(0, 2)
                        color: barCol.modelData === 0 ? root.pal.primary : root.pal.outline
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                        font.bold: barCol.modelData === 0
                    }
                }
            }
        }
    }
}
