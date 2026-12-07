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
        const g = Math.max(1, Math.min(20, parseInt(widgetApi.getSetting("goal", 8)) || 8));
        waterGoalIn.text = String(g);
    }

    function saveGoal(overrideVal) {
        if (!widgetApi) return;
        const raw = overrideVal !== undefined ? overrideVal : parseInt(waterGoalIn.text);
        const val = Math.max(1, Math.min(20, raw || 8));
        waterGoalIn.text = String(val);
        widgetApi.setSetting("goal", val);
        widgetApi.notify("Hydration goal updated (" + val + " glasses)");
    }

    onWidgetApiChanged: loadFields()
    Component.onCompleted: loadFields()

    Text {
        text: "Daily Hydration Goal (number of 250ml glasses)"
        color: root.th.on_surface_variant
        font.family: root.th.fontFamily
        font.pixelSize: root.th.fontSizeSmall
    }

    RowLayout {
        spacing: 8

        Rectangle {
            Layout.preferredWidth: 100
            implicitHeight: 32
            radius: root.th.cornerRadius
            color: root.th.surface
            border.width: 1
            border.color: waterGoalIn.activeFocus ? root.th.primary : root.th.outline_variant
            TextInput {
                id: waterGoalIn
                anchors.fill: parent
                anchors.margins: 8
                verticalAlignment: Text.AlignVCenter
                color: root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: root.th.fontSize
                selectByMouse: true
                clip: true
                onAccepted: root.saveGoal()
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
                onClicked: root.saveGoal()
            }
        }
    }

    RowLayout {
        spacing: 6
        Repeater {
            model: [6, 8, 10, 12]
            delegate: Rectangle {
                id: presetBtn
                required property int modelData
                implicitWidth: 68
                implicitHeight: 26
                radius: root.th.cornerRadius
                color: presetM.containsMouse ? root.th.surface_variant : root.th.surface
                border.width: 1
                border.color: presetM.containsMouse ? root.th.primary : root.th.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: presetBtn.modelData + " (" + (presetBtn.modelData * 0.25).toFixed(1) + "L)"
                    color: root.th.foreground
                    font.family: root.th.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                }
                MouseArea {
                    id: presetM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.saveGoal(presetBtn.modelData)
                }
            }
        }
    }
}
