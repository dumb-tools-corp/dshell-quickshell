import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Sub-page of GeneralSettingsPanel: dock appearance, layout, behaviour,
// window filtering, indicators, and pinned app management.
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
    readonly property bool verticalDock: pg.position !== "bottom"
    readonly property bool dynamicOpacityLocked: Config.dockTransparent && Config.dockDynamicOpacity
    readonly property real displayedDockOpacity: dynamicOpacityLocked
        ? Number(ShellState.dockDynamicOpacity)
        : Number(Config.dockOpacity)
    readonly property var pinnedApps: Array.isArray(Config.dockPinnedApps) ? Config.dockPinnedApps : []
    readonly property var pinnedFiles: Array.isArray(Config.dockPinnedFiles) ? Config.dockPinnedFiles : []

    function resolveAppLabel(appId) {
        const raw = String(appId || "").trim();
        if (!raw) return "";
        if (typeof DesktopEntries !== "undefined") {
            const entry = DesktopEntries.heuristicLookup(raw);
            if (entry && entry.name) return String(entry.name);
        }
        return raw;
    }

    function movePinnedApp(fromIdx, toIdx) {
        const cur = pg.pinnedApps.slice();
        if (fromIdx < 0 || toIdx < 0 || fromIdx >= cur.length || toIdx >= cur.length || fromIdx === toIdx) return;
        const moved = cur.splice(fromIdx, 1)[0];
        cur.splice(toIdx, 0, moved);
        HyprSettings.setConfig("dockPinnedApps", cur, "Reorder pinned dock apps");
    }

    function removePinnedApp(idx) {
        const cur = pg.pinnedApps.slice();
        if (idx < 0 || idx >= cur.length) return;
        cur.splice(idx, 1);
        HyprSettings.setConfig("dockPinnedApps", cur, "Unpin dock app");
    }

    function clearPinnedFiles() {
        HyprSettings.setConfig("dockPinnedFiles", [], "Clear pinned dock files");
    }

    // =========================================================================
    // APPEARANCE & LAYOUT
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        SectionLabel { title: "APPEARANCE & LAYOUT" }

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
                label: "Dock position"
                hint: "Screen edge for the dock"
                type: "choice"
                enabled: Config.showDock
                value: pg.position
                choices: [
                    { val: "bottom", label: "Bottom" },
                    { val: "left", label: "Left" },
                    { val: "right", label: "Right" }
                ]
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockPosition", v, "Dock position");
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Item alignment"
                hint: pg.verticalDock
                    ? "Align the vertical dock along the screen edge"
                    : "Align the dock horizontally"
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
                label: "Icon size"
                hint: "Base size of dock icons"
                type: "int"
                unit: "px"
                min: 28; max: 56; step: 2
                enabled: Config.showDock
                value: Config.dockIconSize
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockIconSize", v, "Dock icon size");
                }
                onEditFocusChanged: (ed, a) => pg.panel.setEditing(ed, a)
            }

            Divider { subtle: true }

            SettingRow {
                label: "Offset dock"
                hint: "Float the dock from the screen edge using your window gap"
                type: "bool"
                enabled: Config.showDock
                value: Config.dockOffset
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockOffset", v, "Offset dock");
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Transparent dock"
                type: "bool"
                enabled: Config.showDock
                value: Config.dockTransparent
                onChangedTo: (next) => {
                    if (!Config.showDock) return;
                    HyprSettings.setConfig("dockTransparent", next, "Transparent dock");
                    if (next && Config.dockOpacity >= 0.7) HyprSettings.setConfig("dockOpacity", 0.0, "Dock opacity");
                    else if (!next && Config.dockOpacity < 0.99) HyprSettings.setConfig("dockOpacity", 1.0, "Dock opacity");
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Dynamic dock opacity"
                type: "bool"
                enabled: Config.showDock && Config.dockTransparent
                value: Config.dockTransparent && Config.dockDynamicOpacity
                onChangedTo: (v) => {
                    if (Config.showDock && Config.dockTransparent) HyprSettings.setConfig("dockDynamicOpacity", v, "Dynamic dock opacity");
                }
            }

            Divider { subtle: true }

            OpacityStepsRow {
                label: "Dock opacity"
                enabled: Config.showDock
                displayedOpacity: pg.displayedDockOpacity
                locked: pg.dynamicOpacityLocked
                onSelectedOpacity: (v) => {
                    if (!Config.showDock) return;
                    const wantTrans = v < 0.99;
                    Config.set("dockOpacity", v);
                    if (Config.dockTransparent !== wantTrans) Config.set("dockTransparent", wantTrans);
                }
            }
        }
    }

    // =========================================================================
    // BEHAVIOUR
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        SectionLabel { title: "BEHAVIOUR" }

        SectionCard {
            SettingRow {
                label: "Auto-hide dock"
                hint: pg.verticalDock
                    ? ("Always hide until the pointer reaches the " + pg.position + " edge")
                    : "Always hide until the pointer reaches the bottom edge"
                type: "bool"
                enabled: Config.showDock
                value: Config.dockAutoHide
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockAutoHide", v, "Auto-hide dock");
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Dodge windows"
                hint: "Automatically hide when a window overlaps the dock"
                type: "bool"
                enabled: Config.showDock && !Config.dockAutoHide
                value: Config.dockDodgeWindows
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockDodgeWindows", v, "Dock dodge windows");
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Hover tooltips"
                hint: "Display application names when hovering dock icons"
                type: "bool"
                enabled: Config.showDock
                value: Config.dockShowTooltips
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockShowTooltips", v, "Dock hover tooltips");
                }
            }
        }
    }

    // =========================================================================
    // PINNED APPS & FILES
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        opacity: Config.showDock ? 1.0 : 0.45

        SectionLabel {
            title: "PINNED APPS"
            detail: String(pg.pinnedApps.length)
        }

        SectionCard {
            Text {
                visible: pg.pinnedApps.length === 0
                Layout.fillWidth: true
                text: "No pinned apps. Right-click any running app in the dock to pin it."
                wrapMode: Text.WordWrap
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                color: Theme.on_surface_variant
            }

            Repeater {
                model: pg.pinnedApps
                delegate: ColumnLayout {
                    id: pinWrap
                    required property string modelData
                    required property int index
                    Layout.fillWidth: true
                    spacing: 8

                    Divider { subtle: true; visible: index > 0 }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: pg.resolveAppLabel(pinWrap.modelData)
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.foreground
                        }

                        Rectangle {
                            readonly property bool canUp: Config.showDock && pinWrap.index > 0
                            implicitWidth: 24
                            implicitHeight: 24
                            radius: Theme.radiusPill
                            color: (upM.containsMouse && canUp) ? Theme.surfaceContainerHighest : Theme.surface
                            border.width: 1
                            border.color: Theme.outline_variant
                            opacity: canUp ? 1.0 : 0.4

                            M3Icon {
                                anchors.centerIn: parent
                                icon: "arrow_upward"
                                size: Theme.sf(12)
                                color: Theme.foreground
                            }

                            MouseArea {
                                id: upM
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: parent.canUp
                                cursorShape: parent.canUp ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: pg.movePinnedApp(pinWrap.index, pinWrap.index - 1)
                            }
                        }

                        Rectangle {
                            readonly property bool canDown: Config.showDock && pinWrap.index < (pg.pinnedApps.length - 1)
                            implicitWidth: 24
                            implicitHeight: 24
                            radius: Theme.radiusPill
                            color: (downM.containsMouse && canDown) ? Theme.surfaceContainerHighest : Theme.surface
                            border.width: 1
                            border.color: Theme.outline_variant
                            opacity: canDown ? 1.0 : 0.4

                            M3Icon {
                                anchors.centerIn: parent
                                icon: "arrow_downward"
                                size: Theme.sf(12)
                                color: Theme.foreground
                            }

                            MouseArea {
                                id: downM
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: parent.canDown
                                cursorShape: parent.canDown ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: pg.movePinnedApp(pinWrap.index, pinWrap.index + 1)
                            }
                        }

                        Rectangle {
                            implicitWidth: 24
                            implicitHeight: 24
                            radius: Theme.radiusPill
                            color: (rmM.containsMouse && Config.showDock) ? Theme.error : Theme.surface
                            border.width: 1
                            border.color: (rmM.containsMouse && Config.showDock) ? Theme.error : Theme.outline_variant

                            M3Icon {
                                anchors.centerIn: parent
                                icon: "close"
                                size: Theme.sf(12)
                                color: (rmM.containsMouse && Config.showDock) ? Theme.on_error : Theme.foreground
                            }

                            MouseArea {
                                id: rmM
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: Config.showDock
                                cursorShape: Config.showDock ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: pg.removePinnedApp(pinWrap.index)
                            }
                        }
                    }
                }
            }

            Divider { subtle: true; visible: pg.pinnedFiles.length > 0 }

            RowLayout {
                visible: pg.pinnedFiles.length > 0
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: pg.pinnedFiles.length + " pinned file" + (pg.pinnedFiles.length === 1 ? "" : "s")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    color: Theme.on_surface_variant
                }

                Rectangle {
                    implicitWidth: clearLbl.implicitWidth + 16
                    implicitHeight: 24
                    radius: Theme.radiusPill
                    color: (clrM.containsMouse && Config.showDock) ? Theme.primary : Theme.surface
                    border.width: 1
                    border.color: (clrM.containsMouse && Config.showDock) ? Theme.primary : Theme.outline_variant

                    Text {
                        id: clearLbl
                        anchors.centerIn: parent
                        text: "Clear files"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                        color: (clrM.containsMouse && Config.showDock) ? Theme.on_primary : Theme.foreground
                    }

                    MouseArea {
                        id: clrM
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: Config.showDock
                        cursorShape: Config.showDock ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: pg.clearPinnedFiles()
                    }
                }
            }
        }
    }
}
