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

    readonly property string goalLabel: {
        const _r = _rev;
        const v = api ? api.getSetting("label", "Daily Commits") : "Daily Commits";
        return String(v || "Daily Commits");
    }
    readonly property int targetVal: {
        const _r = _rev;
        const v = api ? api.getSetting("target", 10) : 10;
        return Math.max(1, parseInt(v) || 10);
    }
    readonly property int stepVal: {
        const _r = _rev;
        const v = api ? api.getSetting("step", 1) : 1;
        return Math.max(1, parseInt(v) || 1);
    }
    readonly property string unitText: {
        const _r = _rev;
        const v = api ? api.getSetting("unit", "done") : "done";
        return String(v || "done");
    }

    property int currentVal: 0
    property bool _loaded: false
    readonly property real progress: Math.min(1, currentVal / Math.max(1, targetVal))
    readonly property real fontScale: Number(pal.fontScale) || 1.0

    function loadVal() {
        if (!api) return;
        const saved = api.getData("val", 0);
        root.currentVal = Math.max(0, parseInt(saved) || 0);
        root._loaded = true;
    }

    function adjust(delta) {
        currentVal = Math.max(0, currentVal + delta);
        if (api) api.setData("val", currentVal);
    }

    onWidgetApiChanged: loadVal()
    on_RevChanged: if (!root._loaded) loadVal()
    onProgressChanged: ringCanvas.requestPaint()
    Component.onCompleted: {
        loadVal();
        ringCanvas.requestPaint();
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.goalLabel
            elide: Text.ElideRight
            color: root.pal.foreground
            font.family: root.pal.fontFamily
            font.pixelSize: root.pal.fontSizeSmall
            font.bold: true
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Canvas {
                id: ringCanvas
                anchors.centerIn: parent
                width: Math.max(64, Math.min(parent.width, parent.height))
                height: width

                readonly property color trackColor: root.pal.outline_variant
                readonly property color fillColor: root.progress >= 1 ? root.pal.success : root.pal.primary

                onTrackColorChanged: requestPaint()
                onFillColorChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    const cx = width / 2;
                    const cy = height / 2;
                    const r = Math.max(10, width / 2 - 7);

                    ctx.lineWidth = 6;
                    ctx.lineCap = "round";

                    // Background track
                    ctx.beginPath();
                    ctx.strokeStyle = trackColor;
                    ctx.arc(cx, cy, r, 0, Math.PI * 2, false);
                    ctx.stroke();

                    // Progress arc
                    if (root.progress > 0) {
                        const startA = -Math.PI / 2;
                        const sweepA = Math.min(Math.PI * 2, Math.PI * 2 * root.progress);
                        ctx.beginPath();
                        ctx.strokeStyle = fillColor;
                        ctx.arc(cx, cy, r, startA, startA + sweepA, false);
                        ctx.stroke();
                    }
                }
            }

            Column {
                anchors.centerIn: parent
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.currentVal + "/" + root.targetVal
                    color: root.progress >= 1 ? root.pal.success : root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: Math.max(13, Math.round(15 * root.fontScale))
                    font.bold: true
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Math.round(root.progress * 100) + "% " + root.unitText
                    color: root.pal.on_surface_variant
                    font.family: root.pal.fontFamily
                    font.pixelSize: Math.max(8, Math.round(9 * root.fontScale))
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 24
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: mBtn.containsMouse ? root.pal.surface_variant : "transparent"
                border.width: 1
                border.color: root.pal.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Decrease goal"
                Text {
                    anchors.centerIn: parent
                    text: "-" + root.stepVal
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * root.fontScale))
                    font.bold: true
                }
                MouseArea {
                    id: mBtn
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.adjust(-root.stepVal)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 24
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: pBtn.containsMouse ? root.pal.primary : root.alpha(root.pal.primary, 0.2)
                border.width: 1
                border.color: root.pal.primary
                Accessible.role: Accessible.Button
                Accessible.name: "Increase goal"
                Text {
                    anchors.centerIn: parent
                    text: "+" + root.stepVal
                    color: pBtn.containsMouse ? root.pal.on_primary : root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * root.fontScale))
                    font.bold: true
                }
                MouseArea {
                    id: pBtn
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.adjust(root.stepVal)
                }
            }

            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 24
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: rBtn.containsMouse ? root.pal.surface_variant : "transparent"
                border.width: 1
                border.color: root.pal.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Reset goal"
                Text {
                    anchors.centerIn: parent
                    text: "󰑐"
                    color: root.pal.on_surface_variant
                    font.family: root.pal.fontFamily
                    font.pixelSize: Math.max(10, Math.round(11 * root.fontScale))
                }
                MouseArea {
                    id: rBtn
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.adjust(-root.currentVal)
                }
            }
        }
    }
}
