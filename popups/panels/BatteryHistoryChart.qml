import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// 24-Hour Battery History Bar Chart Card (extracted from BatteryPanel.qml).
BaseCard {
    id: chart

    property int hoveredBarIdx: -1

    readonly property string historyHoverText: {
        const bars = Battery.historyBars;
        if (hoveredBarIdx < 0 || !bars || hoveredBarIdx >= bars.length) return "";
        const b = bars[hoveredBarIdx];
        if (!b || !b.hasData) return b ? (b.hour + " · No data") : "";
        const stateTag = b.charging ? " · Charging" : (!b.active ? " · Idle" : "");
        return b.hour + " · " + b.level + "%" + stateTag;
    }

    visible: Battery.hasBattery
    variant: "elevated"
    padding: 14
    spacing: 10

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            text: "BATTERY HISTORY"
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            font.letterSpacing: 1.0
        }

        Rectangle {
            implicitWidth: hoverLbl.implicitWidth + 12
            implicitHeight: 20
            radius: Theme.radiusSm
            color: chart.historyHoverText.length > 0
                ? Theme.alpha(Theme.primary, 0.16)
                : "transparent"
            border.width: chart.historyHoverText.length > 0 ? 1 : 0
            border.color: Theme.alpha(Theme.primary, 0.45)

            Text {
                id: hoverLbl
                anchors.centerIn: parent
                text: chart.historyHoverText.length > 0 ? chart.historyHoverText : "Hover bars for hourly details"
                color: chart.historyHoverText.length > 0 ? Theme.primary : Theme.outline
                font.family: chart.historyHoverText.length > 0 ? Theme.monoFontFamily : Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: chart.historyHoverText.length > 0
            }
        }
    }

    // Chart area with Y-axis percentage labels + reference gridlines + 24 hourly bars
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        // Y-axis percentage ticks (100%, 50%, 0%)
        ColumnLayout {
            Layout.preferredHeight: 68
            Layout.bottomMargin: 6
            spacing: 0

            Text {
                text: "100%"
                color: Theme.outline
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.sf(8)
                Layout.alignment: Qt.AlignRight
            }
            Item { Layout.fillHeight: true }
            Text {
                text: "50%"
                color: Theme.outline
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.sf(8)
                Layout.alignment: Qt.AlignRight
            }
            Item { Layout.fillHeight: true }
            Text {
                text: "0%"
                color: Theme.outline
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.sf(8)
                Layout.alignment: Qt.AlignRight
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Item {
                Layout.fillWidth: true
                implicitHeight: 68

                // Subtle horizontal reference gridlines at 100%, 50%, 0%
                Repeater {
                    model: [0.0, 0.5, 1.0]
                    delegate: Rectangle {
                        required property real modelData
                        anchors.left: parent.left
                        anchors.right: parent.right
                        y: Math.round((parent.height - 7) * modelData)
                        height: 1
                        color: Theme.alpha(Theme.outline_variant, 0.45)
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    spacing: 3

                    Repeater {
                        model: 24
                        delegate: Item {
                            id: barSlot
                            required property int index
                            readonly property var entry: (Battery.historyBars && Battery.historyBars.length === 24)
                                                         ? Battery.historyBars[index]
                                                         : ({ hour: "", level: 0, active: false, charging: false, hasData: false })
                            readonly property bool hovered: chart.hoveredBarIdx === index

                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Item {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.bottom: chargeStrip.top
                                anchors.bottomMargin: 4

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: barSlot.entry.hasData
                                            ? Math.max(3, Math.round(parent.height * (barSlot.entry.level / 100.0)))
                                            : 3
                                    radius: Theme.iconMicroRadius
                                    color: {
                                        if (!barSlot.entry.hasData) return Theme.alpha(Theme.outline_variant, 0.35);
                                        if (barSlot.hovered) return Qt.lighter(Theme.primary, 1.15);
                                        return barSlot.entry.active
                                               ? Theme.primary
                                               : Theme.alpha(Theme.on_surface_variant, 0.35);
                                    }
                                    Behavior on height { NumberAnimation { duration: Theme.durationFast; easing.type: Easing.OutCubic } }
                                    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                                }
                            }

                            Rectangle {
                                id: chargeStrip
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 3
                                radius: Theme.shapeFull
                                color: barSlot.entry.charging
                                       ? Theme.success
                                       : Theme.alpha(Theme.outline_variant, 0.45)
                                Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: chart.hoveredBarIdx = barSlot.index
                                onExited: {
                                    if (chart.hoveredBarIdx === barSlot.index) chart.hoveredBarIdx = -1;
                                }
                            }
                        }
                    }
                }
            }

            // X-axis timestamps
            RowLayout {
                Layout.fillWidth: true
                spacing: 0

                Repeater {
                    model: ["-24h", "-18h", "-12h", "-6h", "Now"]
                    delegate: Text {
                        required property string modelData
                        required property int index
                        Layout.fillWidth: index < 4
                        text: modelData
                        color: Theme.outline
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.sf(8)
                    }
                }
            }
        }
    }

    // Legend explaining bar colors + charging strip
    RowLayout {
        Layout.fillWidth: true
        spacing: 14

        Row {
            spacing: 5
            Rectangle {
                width: 8; height: 8; radius: Theme.windowRounding
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.primary
            }
            Text {
                text: "Screen on"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                color: Theme.on_surface_variant
            }
        }

        Row {
            spacing: 5
            Rectangle {
                width: 8; height: 8; radius: Theme.windowRounding
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.alpha(Theme.on_surface_variant, 0.35)
            }
            Text {
                text: "Idle / Sleep"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                color: Theme.on_surface_variant
            }
        }

        Row {
            spacing: 5
            Rectangle {
                width: 10; height: 3; radius: Theme.windowRounding
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.success
            }
            Text {
                text: "Charging"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                color: Theme.on_surface_variant
            }
        }

        Item { Layout.fillWidth: true }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: "Screen on"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
            Item { Layout.fillWidth: true }
            Text { text: Battery.detailsLoaded ? Battery.formatDuration(Battery.screenOnSeconds) : "—"; font.family: Theme.monoFontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: "Used"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
            Item { Layout.fillWidth: true }
            Text { text: Battery.detailsLoaded ? (Battery.usedPercent + "%") : "—"; font.family: Theme.monoFontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground }
        }
    }
}
