import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0
    readonly property bool expanded: api ? !!api.expanded : false
    readonly property bool isWide: api ? !!api.isWide : false
    readonly property bool liveActive: api ? !!api.liveActive : false
    readonly property real contentWidth: api ? Number(api.contentWidth || api.width || root.width) : root.width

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

    readonly property var habitNames: {
        const _r = _rev;
        const defaults = ["Hydrate", "Deep Work", "Read", "Exercise", "Stretch"];
        if (!api) return defaults;
        const saved = api.getSetting("names", defaults);
        if (Array.isArray(saved) && saved.length > 0) {
            const clean = saved.map(s => String(s || "").trim()).filter(s => s.length > 0).slice(0, 6);
            return clean.length > 0 ? clean : defaults;
        }
        if (typeof saved === "string" && saved.trim().length > 0) {
            const clean = saved.split(",").map(s => s.trim()).filter(s => s.length > 0).slice(0, 6);
            return clean.length > 0 ? clean : defaults;
        }
        return defaults;
    }

    property date currentDate: new Date()
    property var log: ({})
    property bool _loaded: false

    function dayKey(offsetDays) {
        const d = new Date(root.currentDate.getTime() + offsetDays * 86400000);
        return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
    }

    function loadLog() {
        if (!api) return;
        let saved = api.getData("state", null);
        if (!saved || typeof saved !== "object") {
            saved = api.getData("log", null);
        }
        if (saved && typeof saved === "object") {
            root.log = saved;
        } else if (!root._loaded) {
            root.log = ({});
        }
        root._loaded = true;
    }

    function isChecked(habit, key) {
        return !!(log[habit] && log[habit][key]);
    }

    function toggleToday(habit) {
        const k = dayKey(0);
        const next = Object.assign({}, log);
        const row = Object.assign({}, next[habit] || {});
        row[k] = !row[k];
        next[habit] = row;
        log = next;
        if (api) api.setData("state", next);
    }

    function streak(habit) {
        let s = 0;
        for (let i = 0; i < 30; i++) {
            if (isChecked(habit, dayKey(-i))) s++;
            else break;
        }
        return s;
    }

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

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        Repeater {
            model: root.habitNames
            delegate: Rectangle {
                id: hRow
                required property string modelData
                readonly property bool todayDone: root.isChecked(hRow.modelData, root.dayKey(0))
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                color: hRow.todayDone ? root.alpha(root.pal.success, 0.14) : root.alpha(root.pal.surface_variant, 0.55)
                border.width: 1
                border.color: hRow.todayDone ? root.alpha(root.pal.success, 0.55) : root.pal.outline_variant

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8

                    Text {
                        text: hRow.todayDone ? "󰄲" : "󰄱"
                        color: hRow.todayDone ? root.pal.success : root.pal.on_surface_variant
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(14) : 14)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: hRow.modelData
                        color: root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: root.pal.fontSizeSmall
                        elide: Text.ElideRight
                    }

                    // Last 7 days dot trail
                    Row {
                        visible: root.contentWidth >= 245
                        spacing: 3
                        Repeater {
                            model: [-6, -5, -4, -3, -2, -1, 0]
                            delegate: Rectangle {
                                id: dotItem
                                required property int modelData
                                readonly property bool hit: root.isChecked(hRow.modelData, root.dayKey(dotItem.modelData))
                                width: 7
                                height: 7
                                radius: 3.5
                                color: dotItem.hit ? root.pal.success : root.pal.outline_variant
                            }
                        }
                    }

                    Text {
                        visible: root.expanded || root.isWide
                        text: root.streak(hRow.modelData) + "d"
                        color: root.pal.primary
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                        font.bold: true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleToday(hRow.modelData)
                }
            }
        }
    }
}
