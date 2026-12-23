import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// 24-Hour Battery History Bar Chart Card (extracted from BatteryPanel.qml).
M3Card {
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
            Layout.leftMargin: 0
            text: "Battery History"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        Text {
            text: chart.historyHoverText.length > 0 ? chart.historyHoverText : "24h"
            color: chart.historyHoverText.length > 0 ? Theme.primary : Theme.outline
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
        }
    }

    Item {
        Layout.fillWidth: true
        implicitHeight: 54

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
                                       : Theme.alpha(Theme.on_surface_variant, 0.30);
                            }
                            Behavior on height { NumberAnimation { duration: Theme.motionSlowSpatialDuration; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                            Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing } }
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
                               ? Theme.primary
                               : Theme.alpha(Theme.outline_variant, 0.55)
                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: chart.hoveredBarIdx = barSlot.index
                        onExited: {
                            if (chart.hoveredBarIdx === barSlot.index) chart.hoveredBarIdx = -1;
                        }
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: "Screen on"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
            Item { Layout.fillWidth: true }
            Text { text: Battery.detailsLoaded ? Battery.formatDuration(Battery.screenOnSeconds) : "—"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: "Used"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
            Item { Layout.fillWidth: true }
            Text { text: Battery.detailsLoaded ? (Battery.usedPercent + "%") : "—"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground }
        }
    }
}
