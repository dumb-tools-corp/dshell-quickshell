import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Sub-page of GeneralSettingsPanel: dock visibility, edge-to-edge mode, position,
// item alignment, auto-hide, and window displacement / overlay behaviour.
ColumnLayout {
    id: pg

    required property var panel

    visible: pg.panel.page === "dock"
    Layout.fillWidth: true
    spacing: 12

    readonly property string position: {
        const p = String(Config.dockPosition || "bottom").toLowerCase();
        return (p === "left" || p === "right") ? p : "bottom";
    }
    readonly property bool verticalDock: !Config.dockEdgeToEdge && pg.position !== "bottom"
    readonly property int gapSetting: pg.verticalDock
        ? (pg.position === "left" ? Theme.windowGapLeft : Theme.windowGapRight)
        : Theme.windowGapBottom
    // Mirrors the dock's derived offset (gap + border, with a sensible floor).
    readonly property int derivedOffset: Math.max(12, pg.gapSetting + Theme.windowBorderSize * 2, Config.floatSnapGap)
    readonly property int effectiveOffset: Config.dockEdgeToEdge ? 0 : pg.derivedOffset

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        SectionLabel { title: "DOCK" }

        SectionCard {
            SettingRow {
                label: "Show dock"
                hint: "Display the dock on every monitor"
                type: "bool"
                value: Config.showDock
                onChangedTo: (v) => HyprSettings.setConfig("showDock", v, "Show dock")
            }

            Divider { subtle: true }

            SettingRow {
                label: "Edge-to-edge dock"
                hint: Config.dockEdgeToEdge
                    ? "Full-width dock flush with the bottom edge; no gap offset"
                    : "Full-width dock flush with the bottom edge, with no offset and alignable items"
                type: "bool"
                enabled: Config.showDock
                value: Config.dockEdgeToEdge
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockEdgeToEdge", v, "Edge-to-edge dock");
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Dock position"
                hint: Config.dockEdgeToEdge
                    ? "Edge-to-edge docks always sit along the bottom edge"
                    : "Screen edge for the offset dock (offset follows the window gap)"
                type: "choice"
                enabled: Config.showDock && !Config.dockEdgeToEdge
                value: pg.position
                choices: [
                    { val: "bottom", label: "Bottom" },
                    { val: "left", label: "Left" },
                    { val: "right", label: "Right" }
                ]
                onChangedTo: (v) => {
                    if (Config.showDock && !Config.dockEdgeToEdge) {
                        HyprSettings.setConfig("dockPosition", v, "Dock position");
                    }
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Item alignment"
                hint: Config.dockEdgeToEdge
                    ? "Align dock items within the full-width bar"
                    : (pg.verticalDock
                        ? "Align the dock rail along the vertical screen edge"
                        : "Align the floating dock pill horizontally")
                type: "choice"
                enabled: Config.showDock
                value: Config.dockAlignment
                choices: [
                    { val: "left", label: pg.verticalDock ? "Top" : "Left" },
                    { val: "center", label: "Center" },
                    { val: "right", label: pg.verticalDock ? "Bottom" : "Right" }
                ]
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockAlignment", v, "Dock item alignment");
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Auto-hide dock"
                hint: Config.dockEdgeToEdge
                    ? "Hide the dock until the pointer reaches the bottom edge"
                    : (pg.verticalDock
                        ? ("Hide the dock until the pointer reaches the " + pg.position + " edge")
                        : "Hide the dock until the pointer reaches the bottom edge")
                type: "bool"
                enabled: Config.showDock
                value: Config.dockAutoHide
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockAutoHide", v, "Auto-hide dock");
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        SectionLabel { title: "BEHAVIOUR" }

        SectionCard {
            SettingRow {
                label: "Displace windows"
                hint: Config.dockAutoHide
                    ? "Unavailable while auto-hide is on; the dock stays an overlay"
                    : "Reserve space and shift tiled windows away from the dock; off floats over windows as an overlay"
                type: "bool"
                enabled: Config.showDock && !Config.dockAutoHide
                value: Config.dockDisplaceWindows
                onChangedTo: (v) => {
                    if (Config.showDock && !Config.dockAutoHide) {
                        HyprSettings.setConfig("dockDisplaceWindows", v, "Displace windows for dock");
                    }
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Window gap offset"
                hint: Config.dockEdgeToEdge
                    ? "Edge-to-edge mode removes the gap offset"
                    : "Derived automatically from Hyprland outer gaps (gaps_out = " + pg.gapSetting + "px); not editable here"
                type: "custom"
                enabled: Config.showDock

                Rectangle {
                    implicitWidth: offsetLabel.implicitWidth + 18
                    implicitHeight: Theme.sf(26)
                    radius: Theme.radiusPill
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.outline_variant

                    Text {
                        id: offsetLabel
                        anchors.centerIn: parent
                        text: pg.effectiveOffset + " px"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                        color: Theme.foreground
                    }
                }
            }
        }
    }
}
