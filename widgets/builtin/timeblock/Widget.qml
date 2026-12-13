import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0
    readonly property bool liveActive: api ? !!api.liveActive : false
    readonly property bool isStackTop: api ? !!api.isStackTop : true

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

    readonly property int startH: {
        const _r = _rev;
        const raw = api ? api.getSetting("startHour", 8) : 8;
        const v = (raw !== undefined && raw !== null && raw !== "") ? parseInt(raw) : 8;
        return Math.max(0, Math.min(18, isNaN(v) ? 8 : v));
    }
    readonly property int endH: {
        const _r = _rev;
        const raw = api ? api.getSetting("endHour", 20) : 20;
        const v = (raw !== undefined && raw !== null && raw !== "") ? parseInt(raw) : 20;
        return Math.max(startH + 2, Math.min(23, isNaN(v) ? 20 : v));
    }

    property date now: new Date()
    property var blocks: ({})
    property bool _loaded: false

    readonly property var hours: {
        const arr = [];
        for (let h = startH; h <= endH; h++) arr.push(h);
        return arr;
    }

    function loadSlots() {
        if (!api) return;
        const saved = api.getData("slots", null);
        if (saved && typeof saved === "object") {
            root.blocks = saved;
        } else if (!root._loaded) {
            root.blocks = ({});
        }
        root._loaded = true;
    }

    function toggleSlot(h) {
        const key = Qt.formatDate(now, "yyyy-MM-dd") + "-" + h;
        const next = Object.assign({}, blocks);
        const cur = Number(next[key]) || 0;
        next[key] = (cur + 1) % 3; // 0=Free, 1=Deep Work, 2=Meeting/Break
        blocks = next;
        if (api) api.setData("slots", next);
    }

    function slotState(h) {
        const key = Qt.formatDate(now, "yyyy-MM-dd") + "-" + h;
        return Number(blocks[key]) || 0;
    }

    onWidgetApiChanged: loadSlots()
    on_RevChanged: if (!root._loaded) loadSlots()
    Component.onCompleted: loadSlots()

    Timer {
        interval: 30000
        running: root.liveActive && root.isStackTop
        repeat: true
        onTriggered: root.now = new Date()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "Click slot: Focus / Break"
                color: root.pal.on_surface_variant
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
            }
            Item { Layout.fillWidth: true }
            Text {
                text: Qt.formatTime(root.now, "HH:mm")
                color: root.pal.primary
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                font.bold: true
            }
        }

        ListView {
            id: slotList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: root.hours
            Component.onCompleted: {
                const idx = root.hours.indexOf(root.now.getHours());
                if (idx >= 0) positionViewAtIndex(idx, ListView.Center);
            }
            delegate: Rectangle {
                id: hRow
                required property int modelData
                readonly property int st: root.slotState(hRow.modelData)
                readonly property bool isNow: root.now.getHours() === hRow.modelData

                width: slotList.width
                height: 24
                radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                color: hRow.st === 1 ? root.alpha(root.pal.primary, 0.24)
                     : (hRow.st === 2 ? root.alpha(root.pal.secondary, 0.22) : root.alpha(root.pal.surface_variant, 0.45))
                border.width: 1
                border.color: hRow.isNow ? root.pal.primary : (hRow.st > 0 ? root.pal.outline : root.pal.outline_variant)

                // Live minute progress strip inside the active hour
                Rectangle {
                    visible: hRow.isNow
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    height: 2
                    radius: 1
                    width: parent.width * Math.max(0.04, Math.min(1, root.now.getMinutes() / 60.0))
                    color: root.pal.primary
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8

                    Text {
                        text: String(hRow.modelData).padStart(2, "0") + ":00"
                        color: hRow.isNow ? root.pal.primary : root.pal.on_surface_variant
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                        font.bold: hRow.isNow
                    }
                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 12
                        color: root.pal.outline_variant
                    }
                    Text {
                        Layout.fillWidth: true
                        text: hRow.st === 1 ? "Deep Work" : (hRow.st === 2 ? "Meeting / Break" : "Open")
                        color: hRow.st === 1 ? root.pal.foreground : (hRow.st === 2 ? root.pal.secondary : root.pal.outline)
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                        font.bold: hRow.st === 1
                    }
                    Rectangle {
                        visible: hRow.isNow
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                        color: root.pal.primary
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleSlot(hRow.modelData)
                }
            }
        }
    }
}
