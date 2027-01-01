import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Base UI Multi-monitor layout preset buttons and relative placement row
ColumnLayout {
    id: presetsSection

    required property var panel
    readonly property var root: presetsSection.panel

    visible: Display.count >= 2
    Layout.fillWidth: true
    spacing: 8

    BaseSectionLabel {
        title: "LAYOUT PRESET"
        detail: Display.count + " connected"
    }

    BaseConnectedButtonGroup {
        Layout.fillWidth: true
        fillWidth: true
        buttonHeight: 38
        horizontalPadding: 8
        showCheckIcon: false
        currentValue: Display.activePreset
        options: [
            { id: "extend",   icon: "monitor", label: "Extend" },
            { id: "mirror",   icon: "monitor", label: "Mirror" },
            { id: "external", icon: "tv",      label: "External" },
            { id: "internal", icon: "laptop",  label: "Built-in" }
        ]
        onSelected: (v) => Display.setPreset(String(v))
    }

    // Quick Relative Placement (supports 2, 3+ displays using selected display vs anchor)
    RowLayout {
        id: placeRow
        visible: Display.activePreset === "extend"
        Layout.fillWidth: true
        spacing: 8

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
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(9)
            font.bold: true
            color: Theme.on_surface_variant
        }

        BaseConnectedButtonGroup {
            Layout.fillWidth: true
            fillWidth: true
            buttonHeight: 28
            horizontalPadding: 6
            showCheckIcon: false
            currentValue: Display.count === 2 ? Display.activePlacement : ""
            options: [
                { id: "left",  label: "Left" },
                { id: "right", label: "Right" },
                { id: "above", label: "Above" },
                { id: "below", label: "Below" }
            ]
            onSelected: (v) => {
                const pos = String(v);
                if (placeRow.targetName && placeRow.anchorName) {
                    Display.placeMonitor(placeRow.targetName, pos, placeRow.anchorName);
                } else {
                    Display.setRelativePlacement(pos);
                }
            }
        }
    }
}
