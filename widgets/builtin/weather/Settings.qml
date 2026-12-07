import QtQuick
import QtQuick.Layouts

// Custom Weather Settings panel mounted inside the Widget Launcher's Settings tab.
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
        outline_variant: "#3f3f46",
        fontFamily: "monospace",
        fontSize: 12,
        fontSizeSmall: 11,
        cornerRadius: 4
    })

    readonly property int _rev: widgetApi ? widgetApi.revision : 0
    readonly property string currentUnits: {
        const _r = _rev;
        return widgetApi ? String(widgetApi.getSetting("units", "c") || "c").toLowerCase() : "c";
    }

    spacing: 10

    function loadFields() {
        if (!widgetApi) return;
        cityField.text = String(widgetApi.getSetting("city", "") || "");
    }

    function saveCity() {
        if (!widgetApi) return;
        widgetApi.setSetting("city", cityField.text.trim());
        widgetApi.notify("Weather location updated");
    }

    function setUnits(u) {
        if (!widgetApi) return;
        widgetApi.setSetting("units", u);
        widgetApi.notify("Weather units set to " + (u === "f" ? "Fahrenheit (°F)" : "Celsius (°C)"));
    }

    onWidgetApiChanged: loadFields()

    Text {
        text: "City / Location (leave blank for automatic IP detection)"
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
            border.color: cityField.activeFocus ? root.th.primary : root.th.outline_variant

            TextInput {
                id: cityField
                anchors.fill: parent
                anchors.margins: 8
                verticalAlignment: Text.AlignVCenter
                color: root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: root.th.fontSize
                selectByMouse: true
                clip: true
                onAccepted: root.saveCity()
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
                onClicked: root.saveCity()
            }
        }
    }

    Text {
        text: "Temperature Units"
        color: root.th.on_surface_variant
        font.family: root.th.fontFamily
        font.pixelSize: root.th.fontSizeSmall
    }

    RowLayout {
        spacing: 8

        Rectangle {
            implicitWidth: 112
            implicitHeight: 30
            radius: root.th.cornerRadius
            color: root.currentUnits !== "f" ? root.th.primary : root.th.surface
            border.width: 1
            border.color: root.currentUnits !== "f" ? root.th.primary : root.th.outline_variant
            Text {
                anchors.centerIn: parent
                text: "Celsius (°C)"
                color: root.currentUnits !== "f" ? root.th.on_primary : root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                font.bold: root.currentUnits !== "f"
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.setUnits("c")
            }
        }

        Rectangle {
            implicitWidth: 124
            implicitHeight: 30
            radius: root.th.cornerRadius
            color: root.currentUnits === "f" ? root.th.primary : root.th.surface
            border.width: 1
            border.color: root.currentUnits === "f" ? root.th.primary : root.th.outline_variant
            Text {
                anchors.centerIn: parent
                text: "Fahrenheit (°F)"
                color: root.currentUnits === "f" ? root.th.on_primary : root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                font.bold: root.currentUnits === "f"
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.setUnits("f")
            }
        }
    }
}
