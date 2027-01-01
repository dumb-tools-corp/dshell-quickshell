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
        cornerRadius: 0
    })

    property bool autoBreak: false
    property bool autoFocus: false

    spacing: 12

    function loadFields() {
        if (!widgetApi) return;
        pFocusIn.text = String(Math.max(1, Math.min(180, parseInt(widgetApi.getSetting("focus", 25)) || 25)));
        pShortIn.text = String(Math.max(1, Math.min(60, parseInt(widgetApi.getSetting("shortBreak", 5)) || 5)));
        pLongIn.text = String(Math.max(1, Math.min(90, parseInt(widgetApi.getSetting("longBreak", 15)) || 15)));
        pLongEveryIn.text = String(Math.max(1, Math.min(12, parseInt(widgetApi.getSetting("longBreakInterval", 4)) || 4)));
        root.autoBreak = !!widgetApi.getSetting("autoStartBreak", false);
        root.autoFocus = !!widgetApi.getSetting("autoStartFocus", false);
    }

    function saveSettings(notifyUser) {
        if (!widgetApi) return;
        const cfg = {
            focus: Math.max(1, Math.min(180, parseInt(pFocusIn.text) || 25)),
            shortBreak: Math.max(1, Math.min(60, parseInt(pShortIn.text) || 5)),
            longBreak: Math.max(1, Math.min(90, parseInt(pLongIn.text) || 15)),
            longBreakInterval: Math.max(1, Math.min(12, parseInt(pLongEveryIn.text) || 4)),
            autoStartBreak: !!root.autoBreak,
            autoStartFocus: !!root.autoFocus
        };
        pFocusIn.text = String(cfg.focus);
        pShortIn.text = String(cfg.shortBreak);
        pLongIn.text = String(cfg.longBreak);
        pLongEveryIn.text = String(cfg.longBreakInterval);
        widgetApi.setSettings(cfg);
        if (notifyUser) widgetApi.notify("Pomodoro settings saved");
    }

    onWidgetApiChanged: loadFields()
    Component.onCompleted: loadFields()

    Text {
        text: "Timer durations & long break cycle"
        color: root.th.on_surface_variant
        font.family: root.th.fontFamily
        font.pixelSize: root.th.fontSizeSmall
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                text: "Focus (min)"
                color: root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 32
                radius: root.th.cornerRadius
                color: root.th.surface
                border.width: 1
                border.color: pFocusIn.activeFocus ? root.th.primary : root.th.outline_variant
                TextInput {
                    id: pFocusIn
                    anchors.fill: parent
                    anchors.margins: 8
                    verticalAlignment: Text.AlignVCenter
                    color: root.th.foreground
                    font.family: root.th.fontFamily
                    font.pixelSize: root.th.fontSize
                    selectByMouse: true
                    clip: true
                    onAccepted: root.saveSettings(true)
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                text: "Short Break (min)"
                color: root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 32
                radius: root.th.cornerRadius
                color: root.th.surface
                border.width: 1
                border.color: pShortIn.activeFocus ? root.th.primary : root.th.outline_variant
                TextInput {
                    id: pShortIn
                    anchors.fill: parent
                    anchors.margins: 8
                    verticalAlignment: Text.AlignVCenter
                    color: root.th.foreground
                    font.family: root.th.fontFamily
                    font.pixelSize: root.th.fontSize
                    selectByMouse: true
                    clip: true
                    onAccepted: root.saveSettings(true)
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                text: "Long Break (min)"
                color: root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 32
                radius: root.th.cornerRadius
                color: root.th.surface
                border.width: 1
                border.color: pLongIn.activeFocus ? root.th.primary : root.th.outline_variant
                TextInput {
                    id: pLongIn
                    anchors.fill: parent
                    anchors.margins: 8
                    verticalAlignment: Text.AlignVCenter
                    color: root.th.foreground
                    font.family: root.th.fontFamily
                    font.pixelSize: root.th.fontSize
                    selectByMouse: true
                    clip: true
                    onAccepted: root.saveSettings(true)
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                text: "Long break every"
                color: root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 32
                radius: root.th.cornerRadius
                color: root.th.surface
                border.width: 1
                border.color: pLongEveryIn.activeFocus ? root.th.primary : root.th.outline_variant
                TextInput {
                    id: pLongEveryIn
                    anchors.fill: parent
                    anchors.margins: 8
                    verticalAlignment: Text.AlignVCenter
                    color: root.th.foreground
                    font.family: root.th.fontFamily
                    font.pixelSize: root.th.fontSize
                    selectByMouse: true
                    clip: true
                    onAccepted: root.saveSettings(true)
                }
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: root.th.outline_variant
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Text {
                text: "Auto-start breaks"
                color: root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: root.th.fontSizeSmall
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "Start short or long break automatically when a focus session finishes"
                color: root.th.on_surface_variant
                font.family: root.th.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            }
        }

        Rectangle {
            Layout.preferredWidth: 38
            Layout.preferredHeight: 20
            radius: root.th.cornerRadius
            color: root.autoBreak ? root.th.primary : root.th.surface_variant
            border.width: 1
            border.color: root.autoBreak ? root.th.primary : root.th.outline_variant
            Behavior on color { ColorAnimation { duration: 140 } }

            Rectangle {
                width: 14
                height: 14
                radius: root.th.cornerRadius
                anchors.verticalCenter: parent.verticalCenter
                x: root.autoBreak ? (parent.width - width - 3) : 3
                color: root.autoBreak ? root.th.on_primary : root.th.on_surface_variant
                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.autoBreak = !root.autoBreak;
                    root.saveSettings(false);
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Text {
                text: "Auto-start next focus"
                color: root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: root.th.fontSizeSmall
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "Start the next focus session automatically after a break finishes"
                color: root.th.on_surface_variant
                font.family: root.th.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            }
        }

        Rectangle {
            Layout.preferredWidth: 38
            Layout.preferredHeight: 20
            radius: root.th.cornerRadius
            color: root.autoFocus ? root.th.primary : root.th.surface_variant
            border.width: 1
            border.color: root.autoFocus ? root.th.primary : root.th.outline_variant
            Behavior on color { ColorAnimation { duration: 140 } }

            Rectangle {
                width: 14
                height: 14
                radius: root.th.cornerRadius
                anchors.verticalCenter: parent.verticalCenter
                x: root.autoFocus ? (parent.width - width - 3) : 3
                color: root.autoFocus ? root.th.on_primary : root.th.on_surface_variant
                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.autoFocus = !root.autoFocus;
                    root.saveSettings(false);
                }
            }
        }
    }

    Rectangle {
        implicitWidth: 120
        implicitHeight: 30
        radius: root.th.cornerRadius
        color: root.th.primary
        Text {
            anchors.centerIn: parent
            text: "Save Settings"
            color: root.th.on_primary
            font.family: root.th.fontFamily
            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            font.bold: true
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.saveSettings(true)
        }
    }
}
