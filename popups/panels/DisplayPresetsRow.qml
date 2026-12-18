import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Multi-monitor layout preset buttons and relative placement row
// (extracted from DisplayPanel.qml).
ColumnLayout {
    id: presetsSection

    required property var panel
    readonly property var root: presetsSection.panel

    visible: Display.count >= 2
    Layout.fillWidth: true
    spacing: 6

    SectionLabel {
        title: "LAYOUT PRESET"
        detail: Display.count + " connected"
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: [
                { id: "extend",   glyph: "󰍺", label: "Extend" },
                { id: "mirror",   glyph: "󰍹", label: "Mirror" },
                { id: "external", glyph: "󰔂", label: "External" },
                { id: "internal", glyph: "󰌢", label: "Built-in" }
            ]
            delegate: Rectangle {
                id: presetBtn
                required property var modelData
                readonly property bool isCur: Display.activePreset === modelData.id

                Layout.fillWidth: true
                implicitHeight: 42
                radius: Config.cornerRadius
                color: isCur ? Theme.primary : (prMouse.containsMouse ? Theme.surface_variant : "transparent")
                border.width: 1
                border.color: isCur ? Theme.primary : Theme.outline_variant

                Column {
                    anchors.centerIn: parent
                    spacing: 2
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Theme.icon(presetBtn.modelData.glyph)
                        font.family: Theme.iconFontFor(presetBtn.modelData.glyph); font.pixelSize: Theme.iconPx(presetBtn.modelData.glyph, Theme.fontSize)
                        color: presetBtn.isCur ? Theme.on_primary : Theme.foreground
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: presetBtn.modelData.label
                        font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: presetBtn.isCur
                        color: presetBtn.isCur ? Theme.on_primary : Theme.on_surface_variant
                    }
                }

                MouseArea {
                    id: prMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Display.setPreset(presetBtn.modelData.id)
                }
            }
        }
    }

    // Quick Relative Placement (supports 2, 3+ displays using selected display vs anchor)
    RowLayout {
        id: placeRow
        visible: Display.activePreset === "extend"
        Layout.fillWidth: true
        spacing: 4

        readonly property string targetName: {
            if (Display.count > 2 && presetsSection.root.selectedMonitorName.length > 0)
                return presetsSection.root.selectedMonitorName;
            return Display.externalMonitor ? Display.externalMonitor.name : "";
        }
        readonly property string anchorName: {
            const intr = Display.internalMonitor;
            if (intr && intr.name !== targetName) return intr.name;
            for (let i = 0; i < Display.monitors.length; i++) {
                if (Display.monitors[i].name !== targetName && !Display.monitors[i].disabled)
                    return Display.monitors[i].name;
            }
            return "";
        }

        Text {
            text: placeRow.targetName ? (placeRow.targetName.toUpperCase() + ":") : "PLACE:"
            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
            color: Theme.on_surface_variant
        }

        Repeater {
            model: [
                { id: "left",  label: "Left" },
                { id: "right", label: "Right" },
                { id: "above", label: "Above" },
                { id: "below", label: "Below" }
            ]
            delegate: Rectangle {
                id: plChip
                required property var modelData
                readonly property bool sel: Display.count === 2 && Display.activePlacement === modelData.id
                Layout.fillWidth: true
                implicitHeight: 24
                radius: Config.cornerRadius
                color: sel ? Theme.primary : (plM.containsMouse ? Theme.surface_variant : "transparent")
                border.width: 1
                border.color: sel ? Theme.primary : Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: plChip.modelData.label
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: plChip.sel
                    color: plChip.sel ? Theme.on_primary : Theme.foreground
                }
                MouseArea {
                    id: plM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (placeRow.targetName && placeRow.anchorName) {
                            Display.placeMonitor(placeRow.targetName, plChip.modelData.id, placeRow.anchorName);
                        } else {
                            Display.setRelativePlacement(plChip.modelData.id);
                        }
                    }
                }
            }
        }
    }
}
