import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "goalring"
    title: "GOAL RING"
    icon: "󰓾"
    minWidth: 210; minHeight: 168; maxWidth: 420; maxHeight: 360
    compactWidth: 244; compactHeight: 190; expandedWidth: 310; expandedHeight: 260

    readonly property var cfg: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["goalring_cfg"];
        return (d && typeof d === "object") ? d : ({ label: "Daily Commits", target: 10, step: 1, unit: "done" });
    }
    readonly property string goalLabel: String(cfg.label || "Daily Commits")
    readonly property int targetVal: Math.max(1, parseInt(cfg.target) || 10)
    readonly property int stepVal: Math.max(1, parseInt(cfg.step) || 1)
    readonly property string unitText: String(cfg.unit || "done")

    property int currentVal: Math.max(0, parseInt(Config.getWidgetData("goalring_val", 0)) || 0)
    readonly property real progress: Math.min(1, currentVal / targetVal)

    function adjust(delta) {
        currentVal = Math.max(0, currentVal + delta);
        Config.setWidgetData("goalring_val", currentVal);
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
            color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Shape {
                id: ringShape
                anchors.centerIn: parent
                width: Math.max(64, Math.min(parent.width, parent.height))
                height: width
                readonly property real cx: width / 2
                readonly property real cy: height / 2
                readonly property real r: Math.max(10, width / 2 - 7)

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Theme.outline_variant
                    strokeWidth: 6
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: ringShape.cx; centerY: ringShape.cy
                        radiusX: ringShape.r; radiusY: ringShape.r
                        startAngle: 0; sweepAngle: 360
                    }
                }

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: root.progress > 0 ? (root.progress >= 1 ? Theme.success : Theme.primary) : "transparent"
                    strokeWidth: 6
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: ringShape.cx; centerY: ringShape.cy
                        radiusX: ringShape.r; radiusY: ringShape.r
                        startAngle: -90
                        sweepAngle: Math.min(359.99, 360 * root.progress)
                    }
                }
            }

            Column {
                anchors.centerIn: parent
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.currentVal + "/" + root.targetVal
                    color: root.progress >= 1 ? Theme.success : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: Math.max(13, Math.round(15 * Config.fontScale)); font.bold: true
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Math.round(root.progress * 100) + "% " + root.unitText
                    color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Rectangle {
                Layout.fillWidth: true; height: 24; radius: 4
                color: mBtn.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Accessible.role: Accessible.Button; Accessible.name: "Decrease goal"
                Text { anchors.centerIn: parent; text: "-" + root.stepVal; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale)); font.bold: true }
                MouseArea { id: mBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.adjust(-root.stepVal) }
            }
            Rectangle {
                Layout.fillWidth: true; height: 24; radius: 4
                color: pBtn.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.2)
                border.width: 1; border.color: Theme.primary
                Accessible.role: Accessible.Button; Accessible.name: "Increase goal"
                Text { anchors.centerIn: parent; text: "+" + root.stepVal; color: pBtn.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale)); font.bold: true }
                MouseArea { id: pBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.adjust(root.stepVal) }
            }
            Rectangle {
                width: 28; height: 24; radius: 4
                color: rBtn.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Accessible.role: Accessible.Button; Accessible.name: "Reset goal"
                Text { anchors.centerIn: parent; text: "󰑐"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Math.max(10, Math.round(11 * Config.fontScale)) }
                MouseArea { id: rBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.adjust(-root.currentVal) }
            }
        }
    }
}
