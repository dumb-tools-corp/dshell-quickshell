import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: root

    property string widgetId: ""
    property var widgetMeta: null
    property var widgetApi: null

    readonly property var th: (widgetApi && widgetApi.theme) ? widgetApi.theme : ({
        foreground: "#eaeaea",
        surface: "#18181b",
        surface_variant: "#27272a",
        on_surface_variant: "#a1a1aa",
        primary: "#60a5fa",
        on_primary: "#09090b",
        warning: "#f59e0b",
        outline: "#71717a",
        outline_variant: "#3f3f46",
        fontFamily: "monospace",
        fontSize: 12,
        fontSizeSmall: 11,
        cornerRadius: 4
    })

    property string errorText: ""

    spacing: 10

    function loadFields() {
        if (!widgetApi) return;
        const yr = new Date().getFullYear() + 1;
        const saved = widgetApi.getSetting("countdown", null);
        if (saved && typeof saved === "object" && saved.targetIso) {
            cdLabelIn.text = String(saved.label || "");
            cdDateIn.text = String(saved.targetIso || "");
        } else {
            cdLabelIn.text = "New Year " + yr;
            cdDateIn.text = yr + "-01-01";
        }
        root.errorText = "";
    }

    function saveCountdown() {
        if (!widgetApi) return;
        const iso = cdDateIn.text.trim();
        if (!/^\d{4}-\d{2}-\d{2}$/.test(iso)) {
            root.errorText = "Enter target date as YYYY-MM-DD";
            return;
        }
        root.errorText = "";
        const lbl = cdLabelIn.text.trim() || "Target";
        cdLabelIn.text = lbl;
        cdDateIn.text = iso;
        widgetApi.setSetting("countdown", { label: lbl, targetIso: iso });
        widgetApi.notify("Countdown updated");
    }

    onWidgetApiChanged: loadFields()
    Component.onCompleted: loadFields()

    Text {
        text: "Event Title & Target Date (YYYY-MM-DD)"
        color: root.th.on_surface_variant
        font.family: root.th.fontFamily
        font.pixelSize: root.th.fontSizeSmall
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 32
            radius: root.th.cornerRadius
            color: root.th.surface
            border.width: 1
            border.color: cdLabelIn.activeFocus ? root.th.primary : root.th.outline_variant
            TextInput {
                id: cdLabelIn
                anchors.fill: parent
                anchors.margins: 8
                verticalAlignment: Text.AlignVCenter
                color: root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: root.th.fontSize
                selectByMouse: true
                clip: true
                onAccepted: root.saveCountdown()
            }
        }

        Rectangle {
            Layout.preferredWidth: 130
            implicitHeight: 32
            radius: root.th.cornerRadius
            color: root.th.surface
            border.width: 1
            border.color: cdDateIn.activeFocus ? root.th.primary : root.th.outline_variant
            TextInput {
                id: cdDateIn
                anchors.fill: parent
                anchors.margins: 8
                verticalAlignment: Text.AlignVCenter
                color: root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: root.th.fontSize
                selectByMouse: true
                clip: true
                onAccepted: root.saveCountdown()
            }
        }

        Rectangle {
            implicitWidth: 72
            implicitHeight: 32
            radius: root.th.cornerRadius
            color: root.th.primary
            Text {
                anchors.centerIn: parent
                text: "Save"
                color: root.th.on_primary
                font.family: root.th.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                font.bold: true
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.saveCountdown()
            }
        }
    }

    Text {
        visible: root.errorText.length > 0
        text: root.errorText
        color: root.th.warning
        font.family: root.th.fontFamily
        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
    }
}
