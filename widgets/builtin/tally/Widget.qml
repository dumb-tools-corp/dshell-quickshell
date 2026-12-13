import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0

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

    readonly property string headerActionText: "󰑐"
    function onHeaderAction() {
        resetAll();
    }

    readonly property var names: {
        const _r = _rev;
        const raw = api ? String(api.getSetting("names", "Coffees, Pull-ups, Bugs Fixed") || "Coffees, Pull-ups, Bugs Fixed") : "Coffees, Pull-ups, Bugs Fixed";
        const arr = raw.split(",").map(s => s.trim()).filter(s => s.length > 0);
        return [arr[0] || "Counter 1", arr[1] || "Counter 2", arr[2] || "Counter 3"];
    }

    property var counts: [0, 0, 0]
    property bool _loaded: false

    function loadCounts() {
        if (!api) return;
        let saved = api.getData("val", null);
        if (!Array.isArray(saved) || saved.length !== 3) {
            saved = api.getData("vals", null);
        }
        if (Array.isArray(saved) && saved.length === 3) {
            root.counts = [
                Math.max(0, Number(saved[0]) || 0),
                Math.max(0, Number(saved[1]) || 0),
                Math.max(0, Number(saved[2]) || 0)
            ];
        } else if (!root._loaded) {
            root.counts = [0, 0, 0];
        }
        root._loaded = true;
    }

    function bump(idx, delta) {
        const next = counts.slice();
        next[idx] = Math.max(0, (Number(next[idx]) || 0) + delta);
        counts = next;
        if (api) api.setData("val", next);
    }

    function resetAll() {
        counts = [0, 0, 0];
        if (api) api.setData("val", [0, 0, 0]);
    }

    onWidgetApiChanged: loadCounts()
    on_RevChanged: if (!root._loaded) loadCounts()
    Component.onCompleted: loadCounts()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        Repeater {
            model: 3
            delegate: Rectangle {
                id: tRow
                required property int index
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: root.alpha(root.pal.surface_variant, 0.58)
                border.width: 1
                border.color: root.pal.outline_variant

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: root.names[tRow.index]
                        elide: Text.ElideRight
                        color: root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(11) : 11)
                        font.bold: true
                    }

                    Rectangle {
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24
                        radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                        color: mM.containsMouse ? root.pal.surface_variant : root.pal.surface
                        border.width: 1
                        border.color: root.pal.outline_variant
                        Text {
                            anchors.centerIn: parent
                            text: "-"
                            color: root.pal.foreground
                            font.family: root.pal.fontFamily
                            font.bold: true
                        }
                        MouseArea {
                            id: mM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.bump(tRow.index, -1)
                        }
                    }

                    Text {
                        Layout.preferredWidth: 32
                        horizontalAlignment: Text.AlignHCenter
                        text: String(root.counts[tRow.index] || 0)
                        color: root.pal.primary
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(14) : 14)
                        font.bold: true
                    }

                    Rectangle {
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24
                        radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                        color: pM.containsMouse ? root.pal.primary : root.alpha(root.pal.primary, 0.22)
                        border.width: 1
                        border.color: root.pal.primary
                        Text {
                            anchors.centerIn: parent
                            text: "+"
                            color: pM.containsMouse ? root.pal.on_primary : root.pal.foreground
                            font.family: root.pal.fontFamily
                            font.bold: true
                        }
                        MouseArea {
                            id: pM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.bump(tRow.index, 1)
                        }
                    }
                }
            }
        }
    }
}
