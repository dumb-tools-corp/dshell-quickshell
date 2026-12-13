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
        color6: "#26b99a",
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

    readonly property color accentColor: root.pal.color6 ? root.pal.color6 : root.pal.primary

    readonly property int goal: {
        const _r = _rev;
        const g = api ? api.getSetting("goal", 8) : 8;
        return Math.max(1, Math.min(20, Math.round(Number(g) || 8)));
    }

    property date currentDate: new Date()
    readonly property string todayKey: Qt.formatDate(currentDate, "yyyy-MM-dd")
    property int glasses: 0
    property bool _loaded: false

    function syncToday() {
        if (!api) return;
        const saved = api.getData("state", null);
        glasses = (saved && typeof saved === "object" && saved.date === todayKey)
            ? Math.max(0, Math.min(20, Number(saved.count) || 0))
            : 0;
        root._loaded = true;
    }

    function setGlasses(n) {
        const next = Math.max(0, Math.min(20, n));
        glasses = next;
        if (api) api.setData("state", { date: todayKey, count: next });
    }

    onTodayKeyChanged: syncToday()
    onWidgetApiChanged: syncToday()
    on_RevChanged: if (!root._loaded) syncToday()
    Component.onCompleted: syncToday()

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
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: "󰖌"
                color: root.accentColor
                font.family: root.pal.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(28) : 28)
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    text: root.glasses + " / " + root.goal + " glasses"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(15) : 15)
                    font.bold: true
                }
                Text {
                    text: (root.glasses * 250) + " ml  ·  " + Math.min(100, Math.round((root.glasses / Math.max(1, root.goal)) * 100)) + "%"
                    color: root.pal.on_surface_variant
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                }
            }
        }

        // Visual fill meter
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 10
            radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
            color: root.pal.surface_variant
            clip: true
            Rectangle {
                width: parent.width * Math.min(1, root.glasses / Math.max(1, root.goal))
                height: parent.height
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: root.glasses >= root.goal ? root.pal.success : root.accentColor
                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 26
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: mM.containsMouse ? root.pal.surface_variant : root.alpha(root.pal.surface_variant, 0.55)
                border.width: 1
                border.color: root.pal.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: "−"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.bold: true
                }
                MouseArea {
                    id: mM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.setGlasses(root.glasses - 1)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: pM.containsMouse ? root.accentColor : root.alpha(root.accentColor, 0.22)
                border.width: 1
                border.color: root.accentColor
                Text {
                    anchors.centerIn: parent
                    text: "+ 1 Glass (250ml)"
                    color: pM.containsMouse ? root.pal.on_primary : root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    font.bold: true
                }
                MouseArea {
                    id: pM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.setGlasses(root.glasses + 1)
                }
            }

            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 26
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: rM.containsMouse ? root.alpha(root.pal.error, 0.2) : "transparent"
                border.width: 1
                border.color: root.pal.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: "󰑐"
                    color: root.pal.on_surface_variant
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(12) : 12)
                }
                MouseArea {
                    id: rM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.setGlasses(0)
                }
            }
        }
    }
}
