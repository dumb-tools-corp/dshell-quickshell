import QtQuick
import QtQuick.Layouts

// Custom external Settings.qml mounted inside the Widget Launcher's Settings tab.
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

    spacing: 10

    function loadFields() {
        if (!widgetApi) return;
        labelField.text = String(widgetApi.getSetting("label", "GitHub Zen"));
        urlField.text = String(widgetApi.getSetting("url", "https://api.github.com/zen"));
    }

    function saveFields() {
        if (!widgetApi) return;
        widgetApi.setSetting("label", labelField.text.trim() || "GitHub Zen");
        widgetApi.setSetting("url", urlField.text.trim() || "https://api.github.com/zen");
        widgetApi.notify("Quick Endpoint Check settings saved");
    }

    onWidgetApiChanged: loadFields()

    Text {
        text: "Display Label"
        color: root.th.on_surface_variant
        font.family: root.th.fontFamily
        font.pixelSize: root.th.fontSizeSmall
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 32
        radius: root.th.cornerRadius
        color: root.th.surface
        border.width: 1
        border.color: labelField.activeFocus ? root.th.primary : root.th.outline_variant

        TextInput {
            id: labelField
            anchors.fill: parent
            anchors.margins: 8
            verticalAlignment: Text.AlignVCenter
            color: root.th.foreground
            font.family: root.th.fontFamily
            font.pixelSize: root.th.fontSize
            selectByMouse: true
            clip: true
            onAccepted: root.saveFields()
        }
    }

    Text {
        text: "HTTPS Endpoint (must match granted network scope: api.github.com, httpbin.org)"
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        color: root.th.on_surface_variant
        font.family: root.th.fontFamily
        font.pixelSize: root.th.fontSizeSmall
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 32
        radius: root.th.cornerRadius
        color: root.th.surface
        border.width: 1
        border.color: urlField.activeFocus ? root.th.primary : root.th.outline_variant

        TextInput {
            id: urlField
            anchors.fill: parent
            anchors.margins: 8
            verticalAlignment: Text.AlignVCenter
            color: root.th.foreground
            font.family: root.th.fontFamily
            font.pixelSize: root.th.fontSize
            selectByMouse: true
            clip: true
            onAccepted: root.saveFields()
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            implicitWidth: 112
            implicitHeight: 30
            radius: root.th.cornerRadius
            color: root.th.primary
            Text {
                anchors.centerIn: parent
                text: "Save Settings"
                color: root.th.on_primary
                font.family: root.th.fontFamily
                font.pixelSize: 10
                font.bold: true
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.saveFields()
            }
        }

        Rectangle {
            implicitWidth: 110
            implicitHeight: 30
            radius: root.th.cornerRadius
            color: root.th.surface_variant
            border.width: 1
            border.color: root.th.outline_variant
            Text {
                anchors.centerIn: parent
                text: "GitHub Zen"
                color: root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: 10
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    labelField.text = "GitHub Zen";
                    urlField.text = "https://api.github.com/zen";
                    root.saveFields();
                }
            }
        }

        Rectangle {
            implicitWidth: 110
            implicitHeight: 30
            radius: root.th.cornerRadius
            color: root.th.surface_variant
            border.width: 1
            border.color: root.th.outline_variant
            Text {
                anchors.centerIn: parent
                text: "httpbin UUID"
                color: root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: 10
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    labelField.text = "httpbin UUID";
                    urlField.text = "https://httpbin.org/uuid";
                    root.saveFields();
                }
            }
        }
    }
}
