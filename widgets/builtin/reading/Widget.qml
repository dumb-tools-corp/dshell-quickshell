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

    readonly property string bookTitle: {
        const _r = _rev;
        const v = api ? api.getSetting("title", "Designing Data-Intensive Apps") : "Designing Data-Intensive Apps";
        return String(v || "Current Book");
    }
    readonly property int totalPages: {
        const _r = _rev;
        const v = api ? api.getSetting("pages", 420) : 420;
        return Math.max(10, Math.min(5000, parseInt(v) || 420));
    }

    property int currentPage: 0
    property bool _loaded: false
    readonly property real pct: Math.min(1, currentPage / Math.max(1, totalPages))

    function loadPage() {
        if (!api) return;
        const saved = api.getData("state", 0);
        const raw = (saved && typeof saved === "object") ? saved.page : saved;
        root.currentPage = Math.max(0, Math.min(root.totalPages, parseInt(raw) || 0));
        root._loaded = true;
    }

    function bump(delta) {
        currentPage = Math.max(0, Math.min(totalPages, currentPage + delta));
        if (api) api.setData("state", currentPage);
    }

    onTotalPagesChanged: {
        if (currentPage > totalPages) {
            currentPage = totalPages;
            if (api && root._loaded) api.setData("state", currentPage);
        }
    }
    onWidgetApiChanged: loadPage()
    on_RevChanged: if (!root._loaded) loadPage()
    Component.onCompleted: loadPage()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text {
            Layout.fillWidth: true
            text: root.bookTitle
            elide: Text.ElideRight
            color: root.pal.foreground
            font.family: root.pal.fontFamily
            font.pixelSize: root.pal.fontSizeSmall
            font.bold: true
        }

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "p. " + root.currentPage + " / " + root.totalPages
                color: root.pal.primary
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(16) : 16)
                font.bold: true
            }
            Item { Layout.fillWidth: true }
            Text {
                text: Math.round(root.pct * 100) + "% · " + (root.totalPages - root.currentPage) + " left"
                color: root.pal.on_surface_variant
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 7
            radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
            color: root.pal.surface_variant
            Rectangle {
                width: parent.width * root.pct
                height: parent.height
                radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                color: root.pct >= 1 ? root.pal.success : root.pal.primary
                Behavior on width { NumberAnimation { duration: 180 } }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [{ l: "-10", d: -10 }, { l: "-1", d: -1 }, { l: "+1", d: 1 }, { l: "+10", d: 10 }, { l: "+25", d: 25 }]
                delegate: Rectangle {
                    id: pgB
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                    color: pgM.containsMouse ? root.pal.primary : root.alpha(root.pal.surface_variant, 0.72)
                    border.width: 1
                    border.color: root.pal.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: pgB.modelData.l
                        color: pgM.containsMouse ? root.pal.on_primary : root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                        font.bold: true
                    }
                    MouseArea {
                        id: pgM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.bump(pgB.modelData.d)
                    }
                }
            }
        }
    }
}
