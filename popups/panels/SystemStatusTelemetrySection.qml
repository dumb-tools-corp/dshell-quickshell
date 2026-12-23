import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Live CPU, RAM, Disk, per-core utilization, and top processes telemetry card
// (extracted from SystemStatusPanel.qml).
ColumnLayout {
    id: telemetry

    required property var panel
    readonly property var root: telemetry.panel

    function repaintSparkline() {
        if (sparklineCanvas.visible) sparklineCanvas.requestPaint();
    }

    Layout.fillWidth: true
    spacing: 7

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: Theme.icon("󰻠")
            color: Theme.primary
            font.family: Theme.iconFontFor("󰻠")
            font.pixelSize: Theme.fontSize
        }
        SectionLabel { Layout.fillWidth: true; title: "CPU & SYSTEM" }
        Text {
            visible: telemetry.root.tempC > 0
            text: Math.round(telemetry.root.tempC) + "°C"
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
            font.bold: true
            color: telemetry.root.tempC >= 80 ? Theme.error : (telemetry.root.tempC >= 65 ? Theme.warning : Theme.on_surface_variant)
        }
    }

    // M3 Expressive Circular Progress Gauges (CPU / RAM / Disk)
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Repeater {
            model: [
                { label: "CPU",  pct: telemetry.root.cpuPercent,  col: telemetry.root.usageColor(telemetry.root.cpuPercent) },
                { label: "RAM",  pct: telemetry.root.memPercent,  col: telemetry.root.memPercent >= 85 ? Theme.error : Theme.secondary },
                { label: "DISK", pct: telemetry.root.diskPercent, col: telemetry.root.diskPercent >= 90 ? Theme.error : Theme.color6 }
            ]
            delegate: M3Card {
                id: gCard
                required property var modelData
                variant: "filled"
                padding: 8
                spacing: 4

                Item {
                    Layout.alignment: Qt.AlignHCenter
                    width: 44
                    height: 44

                    M3CircularProgress {
                        anchors.centerIn: parent
                        size: 44
                        strokeWidth: 4
                        value: Math.max(0, Math.min(1, Number(gCard.modelData.pct) / 100.0))
                        accentColor: gCard.modelData.col
                    }

                    Text {
                        anchors.centerIn: parent
                        text: Math.round(Number(gCard.modelData.pct) || 0) + "%"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: gCard.modelData.label
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    font.bold: true
                }
            }
        }
    }

    // CPU meter row
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 3

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: Theme.icon("󰻠")
                color: telemetry.root.usageColor(telemetry.root.cpuPercent)
                font.family: Theme.iconFontFor("󰻠")
                font.pixelSize: Theme.fontSize
            }
            Text {
                text: "CPU"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }
            Item { Layout.fillWidth: true }
            Text {
                visible: telemetry.root.loadText !== "—"
                text: "load " + telemetry.root.loadText
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
            }
            Text {
                text: Math.round(telemetry.root.cpuPercent) + "%"
                color: telemetry.root.usageColor(telemetry.root.cpuPercent)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }
        }

        M3ProgressBar {
            Layout.fillWidth: true
            value: Math.max(0, Math.min(1, telemetry.root.cpuPercent / 100.0))
            accentColor: telemetry.root.usageColor(telemetry.root.cpuPercent)
            trackHeight: Theme.expressive ? 6 : 4
        }
    }

    // Live CPU history sparkline
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 44
        radius: Theme.shapeMedium
        color: Theme.alpha(Theme.surface_variant, 0.7)
        border.width: 1
        border.color: Theme.alpha(Theme.outline_variant, 0.7)
        clip: true

        Canvas {
            id: sparklineCanvas
            anchors.fill: parent
            anchors.margins: 2
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const hist = telemetry.root.cpuHistory;
                if (!hist || hist.length < 2) return;
                const w = width;
                const h = height;
                const step = w / Math.max(1, hist.length - 1);
                const pc = Qt.color(Theme.primary);

                ctx.beginPath();
                ctx.moveTo(0, h);
                for (let i = 0; i < hist.length; i++) {
                    const x = i * step;
                    const y = h - (Math.min(100, Math.max(0, hist[i])) / 100) * (h - 2) - 1;
                    ctx.lineTo(x, y);
                }
                ctx.lineTo(w, h);
                ctx.closePath();
                ctx.fillStyle = Qt.rgba(pc.r, pc.g, pc.b, 0.22);
                ctx.fill();

                ctx.beginPath();
                for (let i = 0; i < hist.length; i++) {
                    const x = i * step;
                    const y = h - (Math.min(100, Math.max(0, hist[i])) / 100) * (h - 2) - 1;
                    if (i === 0) ctx.moveTo(x, y);
                    else ctx.lineTo(x, y);
                }
                ctx.strokeStyle = String(Theme.primary);
                ctx.lineWidth = 1.6;
                ctx.stroke();
            }
        }
    }

    // RAM meter row
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 3

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: Theme.icon("󰍛")
                color: Theme.secondary
                font.family: Theme.iconFontFor("󰍛")
                font.pixelSize: Theme.fontSize
            }
            Text {
                text: "RAM"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }
            Item { Layout.fillWidth: true }
            Text {
                text: telemetry.root.memText + " (" + Math.round(telemetry.root.memPercent) + "%)"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
            }
        }

        M3ProgressBar {
            Layout.fillWidth: true
            value: Math.max(0, Math.min(1, telemetry.root.memPercent / 100.0))
            accentColor: telemetry.root.memPercent >= 85 ? Theme.error : Theme.secondary
            trackHeight: Theme.expressive ? 6 : 4
        }
    }

    // Disk / meter row
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 3

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: Theme.icon("󰋊")
                color: Theme.color6
                font.family: Theme.iconFontFor("󰋊")
                font.pixelSize: Theme.fontSize
            }
            Text {
                text: "Disk /"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }
            Item { Layout.fillWidth: true }
            Text {
                text: telemetry.root.diskText + " (" + Math.round(telemetry.root.diskPercent) + "%)"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
            }
        }

        M3ProgressBar {
            Layout.fillWidth: true
            value: Math.max(0, Math.min(1, telemetry.root.diskPercent / 100.0))
            accentColor: telemetry.root.diskPercent >= 90 ? Theme.error : Theme.color6
            trackHeight: Theme.expressive ? 6 : 4
        }
    }

    // Per-core utilization grid
    RowLayout {
        visible: telemetry.root.corePercents.length > 0
        Layout.fillWidth: true
        Layout.topMargin: 2
        spacing: 3
        Layout.preferredHeight: 26

        Repeater {
            model: Math.min(16, telemetry.root.corePercents.length)
            delegate: Rectangle {
                id: coreBar
                required property int index
                readonly property real pct: Number(telemetry.root.corePercents[index]) || 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 2
                color: Theme.surface_variant

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: Math.max(2, parent.height * Math.min(1, coreBar.pct / 100))
                    radius: 2
                    color: telemetry.root.usageColor(coreBar.pct)
                    Behavior on height { NumberAnimation { duration: 250 } }
                }
            }
        }
    }

    // Top processes + uptime
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 2
        Text {
            text: "TOP PROCESSES"
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
            font.bold: true
            font.letterSpacing: 0.6
        }
        Item { Layout.fillWidth: true }
        Text {
            visible: telemetry.root.uptimeText !== "—"
            text: "Up " + telemetry.root.uptimeText
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4

        Repeater {
            model: telemetry.root.topProcs
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 6
                Text {
                    Layout.fillWidth: true
                    text: String(parent.modelData.name || "")
                    elide: Text.ElideRight
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                }
                Text {
                    text: String(parent.modelData.cpu || "0") + "% CPU"
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                }
                Text {
                    text: String(parent.modelData.mem || "0") + "% MEM"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                }
            }
        }
    }
}
