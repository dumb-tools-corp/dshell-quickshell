import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import ".."

WidgetFrame {
    id: root
    widgetId: "dayarc"
    title: "WAKING DAY"
    icon: "󰖛"
    minWidth: 220; minHeight: 140; maxWidth: 440; maxHeight: 300
    compactWidth: 268; compactHeight: 160; expandedWidth: 344; expandedHeight: 228

    readonly property var cfg: {
        const d = Config.desktopWidgetData && Config.desktopWidgetData["dayarc_cfg"];
        return (d && typeof d === "object") ? d : ({ wakeHour: 7, sleepHour: 23 });
    }
    readonly property int wakeH: {
        const v = (cfg.wakeHour !== undefined && cfg.wakeHour !== null && cfg.wakeHour !== "") ? parseInt(cfg.wakeHour) : 7;
        return Math.max(0, Math.min(14, isNaN(v) ? 7 : v));
    }
    readonly property int sleepH: {
        const v = (cfg.sleepHour !== undefined && cfg.sleepHour !== null && cfg.sleepHour !== "") ? parseInt(cfg.sleepHour) : 23;
        return Math.max(wakeH + 4, Math.min(24, isNaN(v) ? 23 : v));
    }

    property date now: new Date()
    readonly property real curHour: now.getHours() + now.getMinutes() / 60.0
    readonly property real pct: Math.max(0, Math.min(1, (curHour - wakeH) / (sleepH - wakeH)))
    readonly property int remMinutes: Math.max(0, Math.round((sleepH - curHour) * 60))

    Timer { interval: 30000; running: root.visible && root.isStackTop && !ShellState.screenLocked && !root.widgetPaused; repeat: true; onTriggered: root.now = new Date() }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 6

        Item {
            id: arcArea
            Layout.fillWidth: true
            Layout.fillHeight: true
            readonly property real r: Math.max(28, Math.min(width / 2 - 14, height - 16))
            readonly property real cx: width / 2
            readonly property real cy: height - 8
            readonly property real dotAng: Math.PI + Math.PI * root.pct

            Shape {
                anchors.fill: parent

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Theme.outline_variant
                    strokeWidth: 7
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: arcArea.cx; centerY: arcArea.cy
                        radiusX: arcArea.r; radiusY: arcArea.r
                        startAngle: 180; sweepAngle: 180
                    }
                }

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: root.pct > 0 ? (root.pct > 0.85 ? Theme.warning : Theme.primary) : "transparent"
                    strokeWidth: 7
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: arcArea.cx; centerY: arcArea.cy
                        radiusX: arcArea.r; radiusY: arcArea.r
                        startAngle: 180
                        sweepAngle: 180 * root.pct
                    }
                }
            }

            Rectangle {
                width: 9; height: 9; radius: 4.5
                color: Theme.foreground
                x: arcArea.cx + Math.cos(arcArea.dotAng) * arcArea.r - width / 2
                y: arcArea.cy + Math.sin(arcArea.dotAng) * arcArea.r - height / 2
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { text: String(root.wakeH).padStart(2, "0") + ":00"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale)) }
            Item { Layout.fillWidth: true }
            Text {
                text: root.remMinutes > 0
                    ? (Math.floor(root.remMinutes / 60) + "h " + (root.remMinutes % 60) + "m left (" + Math.round(root.pct * 100) + "%)")
                    : "Wind down"
                color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale)); font.bold: true
            }
            Item { Layout.fillWidth: true }
            Text { text: String(root.sleepH).padStart(2, "0") + ":00"; color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale)) }
        }
    }
}
