import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0
    readonly property bool expanded: api ? !!api.expanded : false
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

    readonly property string mantra: {
        const _r = _rev;
        const v = api ? api.getSetting("mantra", "Ship small. Think deep.") : "Ship small. Think deep.";
        const s = String(v || "").trim();
        return s.length > 0 ? s : "Ship small. Think deep.";
    }
    readonly property string subtitle: {
        const _r = _rev;
        const v = api ? api.getSetting("subtitle", "ONE THING AT A TIME") : "ONE THING AT A TIME";
        const s = String(v || "").trim();
        return s.length > 0 ? s : "ONE THING AT A TIME";
    }

    property bool pulseHigh: false

    Timer {
        interval: 2800
        running: root.liveActive && root.isStackTop
        repeat: true
        onTriggered: root.pulseHigh = !root.pulseHigh
    }

    Item {
        anchors.fill: parent
        anchors.margins: 14

        Rectangle {
            anchors.fill: parent
            radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
            color: root.alpha(root.pal.primary, root.pulseHigh ? 0.11 : 0.04)
            border.width: 1
            border.color: root.alpha(root.pal.primary, root.pulseHigh ? 0.55 : 0.22)
            Behavior on color { ColorAnimation { duration: 2400; easing.type: Easing.InOutSine } }
            Behavior on border.color { ColorAnimation { duration: 2400; easing.type: Easing.InOutSine } }

            Column {
                anchors.centerIn: parent
                width: parent.width - 24
                spacing: 8

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: root.mantra
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: root.expanded ? 20 : 16
                    font.bold: true
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: root.subtitle
                    color: root.pal.primary
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                    font.bold: true
                    font.letterSpacing: 2.2
                }
            }
        }
    }
}
