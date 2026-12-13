import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0
    readonly property bool expanded: api ? !!api.expanded : false
    readonly property bool isTall: api ? !!api.isTall : false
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

    readonly property var cfg: {
        const _r = _rev;
        const yr = new Date().getFullYear() + 1;
        const def = { label: "New Year " + yr, targetIso: yr + "-01-01" };
        if (!api) return def;
        const d = api.getSetting("countdown", null);
        if (d && typeof d === "object" && d.targetIso) return d;
        return def;
    }

    property date now: new Date()

    readonly property real targetMs: {
        const t = Date.parse(String(cfg.targetIso || "") + "T00:00:00");
        return isNaN(t) ? (Date.now() + 86400000) : t;
    }
    readonly property int diffSecs: Math.max(0, Math.floor((targetMs - now.getTime()) / 1000))
    readonly property int days: Math.floor(diffSecs / 86400)
    readonly property int hours: Math.floor((diffSecs % 86400) / 3600)
    readonly property int mins: Math.floor((diffSecs % 3600) / 60)
    readonly property int secs: diffSecs % 60

    readonly property bool _wantsFocus: lblIn.activeFocus || dateIn.activeFocus || targetEditorHover.hovered || dateEditorHover.hovered
    on_WantsFocusChanged: if (api) api.setWantsKeyboardFocus(_wantsFocus)

    function releaseFocus() {
        lblIn.focus = false;
        dateIn.focus = false;
        if (api) api.setWantsKeyboardFocus(false);
    }

    function syncInputsFromCfg() {
        if (!lblIn.activeFocus) lblIn.text = String(root.cfg.label || "");
        if (!dateIn.activeFocus) dateIn.text = String(root.cfg.targetIso || "");
    }

    function saveTarget() {
        if (!api) return;
        const lbl = lblIn.text.trim() || "Target";
        const iso = dateIn.text.trim();
        if (!/^\d{4}-\d{2}-\d{2}$/.test(iso)) return;
        api.setSetting("countdown", { label: lbl, targetIso: iso });
    }

    onCfgChanged: syncInputsFromCfg()
    onWidgetApiChanged: {
        syncInputsFromCfg();
        if (api) api.setWantsKeyboardFocus(_wantsFocus);
    }
    Component.onCompleted: syncInputsFromCfg()

    Timer {
        interval: 1000
        running: root.liveActive
        repeat: true
        onTriggered: root.now = new Date()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text {
            Layout.fillWidth: true
            text: String(root.cfg.label || "Target")
            elide: Text.ElideRight
            color: root.pal.primary
            font.family: root.pal.fontFamily
            font.pixelSize: root.pal.fontSizeSmall
            font.bold: true
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [
                    { v: String(root.days), u: "D" },
                    { v: String(root.hours).padStart(2, "0"), u: "H" },
                    { v: String(root.mins).padStart(2, "0"), u: "M" },
                    { v: String(root.secs).padStart(2, "0"), u: "S" }
                ]
                delegate: Rectangle {
                    id: unitCard
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 46
                    radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                    color: root.alpha(root.pal.surface_variant, 0.72)
                    border.width: 1
                    border.color: root.pal.outline_variant
                    Column {
                        anchors.centerIn: parent
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: unitCard.modelData.v
                            color: root.pal.foreground
                            font.family: root.pal.fontFamily
                            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(18) : 18)
                            font.bold: true
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: unitCard.modelData.u
                            color: root.pal.outline
                            font.family: root.pal.fontFamily
                            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                        }
                    }
                }
            }
        }

        // Inline target editor when expanded
        ColumnLayout {
            visible: root.expanded || root.isTall
            Layout.fillWidth: true
            spacing: 5

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: root.pal.outline_variant
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                    color: root.pal.surface_variant
                    border.width: 1
                    border.color: lblIn.activeFocus ? root.pal.primary : root.pal.outline_variant
                    HoverHandler { id: targetEditorHover }
                    TextInput {
                        id: lblIn
                        anchors.fill: parent
                        anchors.margins: 5
                        verticalAlignment: Text.AlignVCenter
                        color: root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                        selectByMouse: true
                        clip: true
                        onAccepted: root.saveTarget()
                        Keys.onEscapePressed: lblIn.focus = false
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 88
                    Layout.preferredHeight: 24
                    radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                    color: root.pal.surface_variant
                    border.width: 1
                    border.color: dateIn.activeFocus ? root.pal.primary : root.pal.outline_variant
                    HoverHandler { id: dateEditorHover }
                    TextInput {
                        id: dateIn
                        anchors.fill: parent
                        anchors.margins: 5
                        verticalAlignment: Text.AlignVCenter
                        color: root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                        selectByMouse: true
                        clip: true
                        onAccepted: root.saveTarget()
                        Keys.onEscapePressed: dateIn.focus = false
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 24
                    radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                    color: svM.containsMouse ? root.pal.primary : root.pal.surface_variant
                    border.width: 1
                    border.color: root.pal.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: "Set"
                        color: svM.containsMouse ? root.pal.on_primary : root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    }
                    MouseArea {
                        id: svM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.saveTarget()
                    }
                }
            }
        }
    }
}
