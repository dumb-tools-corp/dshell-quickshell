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
        outline: "#71717a",
        outline_variant: "#3f3f46",
        fontFamily: "monospace",
        fontSize: 12,
        fontSizeSmall: 11,
        cornerRadius: 4
    })

    spacing: 10

    function loadFields() {
        if (!widgetApi) return;
        const defaults = ["Hydrate", "Deep Work", "Read", "Exercise", "Stretch"];
        const saved = widgetApi.getSetting("names", defaults);
        if (Array.isArray(saved) && saved.length > 0) {
            habitsIn.text = saved.join(", ");
        } else if (typeof saved === "string" && saved.trim().length > 0) {
            habitsIn.text = saved.trim();
        } else {
            habitsIn.text = defaults.join(", ");
        }
    }

    function saveHabits() {
        if (!widgetApi) return;
        const arr = habitsIn.text.split(",").map(s => s.trim()).filter(s => s.length > 0).slice(0, 6);
        if (arr.length > 0) {
            habitsIn.text = arr.join(", ");
            widgetApi.setSetting("names", arr);
            widgetApi.notify("Habits updated");
        }
    }

    onWidgetApiChanged: loadFields()
    Component.onCompleted: loadFields()

    Text {
        text: "Habit names (comma-separated, up to 6)"
        color: root.th.on_surface_variant
        font.family: root.th.fontFamily
        font.pixelSize: root.th.fontSizeSmall
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 34
        radius: root.th.cornerRadius
        color: root.th.surface
        border.width: 1
        border.color: habitsIn.activeFocus ? root.th.primary : root.th.outline_variant

        TextInput {
            id: habitsIn
            anchors.fill: parent
            anchors.margins: 8
            verticalAlignment: Text.AlignVCenter
            color: root.th.foreground
            font.family: root.th.fontFamily
            font.pixelSize: root.th.fontSize
            selectByMouse: true
            clip: true
            onAccepted: root.saveHabits()
        }
    }

    Rectangle {
        implicitWidth: 108
        implicitHeight: 30
        radius: root.th.cornerRadius
        color: root.th.primary
        Text {
            anchors.centerIn: parent
            text: "Save Habits"
            color: root.th.on_primary
            font.family: root.th.fontFamily
            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            font.bold: true
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.saveHabits()
        }
    }
}
