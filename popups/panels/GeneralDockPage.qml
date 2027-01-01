import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Dock settings: live interactive dock preview stage, aligned 2x2 placement controls,
// icon size slider, 2x2 feature toggle cards, and compact 2-column pinned apps grid.
ColumnLayout {
    id: pg

    required property var panel

    visible: pg.panel.embeddedInSettings
        ? (pg.panel.activeTab === "dock")
        : (pg.panel.page === "dock")
    Layout.fillWidth: true
    spacing: 14

    readonly property bool advanced: !!pg.panel.advancedVisible
    readonly property bool dockActive: !!Config.showDock
    readonly property string position: {
        const p = String(Config.dockPosition || "bottom").toLowerCase();
        return (p === "left" || p === "right") ? p : "bottom";
    }
    readonly property string dockStyle: String(Config.dockStyle || "panel").toLowerCase() === "floating" ? "floating" : "panel"
    readonly property bool panelMode: pg.dockStyle === "panel"
    readonly property bool verticalDock: pg.position !== "bottom"
    readonly property string alignment: {
        const a = String(Config.dockAlignment || "center").toLowerCase();
        return (a === "left" || a === "right") ? a : "center";
    }
    readonly property var pinnedApps: Array.isArray(Config.dockPinnedApps) ? Config.dockPinnedApps : []
    readonly property var pinnedFiles: Array.isArray(Config.dockPinnedFiles) ? Config.dockPinnedFiles : []

    readonly property string dockVisibilityMode: Config.dockAutoHide
        ? "autohide"
        : (Config.dockDodgeWindows && !Config.dockPinned ? "dodge" : "always")

    function resolveAppLabel(appId) {
        const raw = String(appId || "").trim();
        if (!raw) return "";
        if (typeof DesktopEntries !== "undefined") {
            const entry = DesktopEntries.heuristicLookup(raw);
            if (entry && entry.name) return String(entry.name);
        }
        return raw;
    }

    function resolveAppIcon(appId) {
        const raw = String(appId || "").trim();
        if (!raw) return "";
        if (typeof DesktopEntries !== "undefined") {
            const entry = DesktopEntries.heuristicLookup(raw);
            if (entry && entry.icon) {
                const p = Quickshell.iconPath(entry.icon, true);
                if (p) return p;
            }
        }
        return Quickshell.iconPath(raw, true) || "";
    }

    property int dragPinFrom: -1
    property int dragPinHover: -1

    function reorderPinnedApp(fromIdx, toIdx) {
        const cur = pg.pinnedApps.slice();
        if (fromIdx < 0 || fromIdx >= cur.length || toIdx < 0 || toIdx >= cur.length || fromIdx === toIdx) return;
        const moved = cur.splice(fromIdx, 1)[0];
        cur.splice(toIdx, 0, moved);
        HyprSettings.setConfig("dockPinnedApps", cur, "Reorder pinned dock apps");
    }

    function movePinnedApp(idx, delta) {
        const cur = pg.pinnedApps.slice();
        const next = idx + delta;
        if (idx < 0 || idx >= cur.length || next < 0 || next >= cur.length) return;
        const tmp = cur[idx];
        cur[idx] = cur[next];
        cur[next] = tmp;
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

    function setDockVisibilityMode(mode) {
        if (!pg.dockActive) return;
        const m = String(mode || "always");
        if (m === "autohide") {
            HyprSettings.setConfig("dockAutoHide", true, "Dock visibility: Auto-Hide");
            HyprSettings.setConfig("dockPinned", false, "Dock visibility: Auto-Hide");
            HyprSettings.setConfig("dockDodgeWindows", false, "Dock visibility: Auto-Hide");
        } else if (m === "dodge") {
            HyprSettings.setConfig("dockAutoHide", false, "Dock visibility: Smart Dodge");
            HyprSettings.setConfig("dockPinned", false, "Dock visibility: Smart Dodge");
            HyprSettings.setConfig("dockDodgeWindows", true, "Dock visibility: Smart Dodge");
        } else {
            HyprSettings.setConfig("dockAutoHide", false, "Dock visibility: Always Visible");
            HyprSettings.setConfig("dockDodgeWindows", false, "Dock visibility: Always Visible");
            HyprSettings.setConfig("dockPinned", true, "Dock visibility: Always Visible");
        }
    }

    // =========================================================================
    // 1. DOCK VISIBILITY & PLACEMENT (Clean OS SettingRows, zero fake preview)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        BaseSectionLabel {
            title: "POSITION & BEHAVIOUR"
            detail: !pg.dockActive
                ? "Disabled"
                : (pg.position.toUpperCase() + " · " + (pg.panelMode ? "PANEL" : "FLOATING") + " · " + pg.dockVisibilityMode.toUpperCase())
        }

        SectionCard {
            spacing: 0

            SettingRow {
                objectName: "setting-item:dock_enabled"
                label: "Show Dock"
                hint: "Display the application dock along a screen edge"
                type: "bool"
                value: pg.dockActive
                onChangedTo: (v) => HyprSettings.setConfig("showDock", !!v, v ? "Show dock" : "Hide dock")
            }

            BaseDivider { subtle: true }

            SettingRow {
                objectName: "setting-item:dock_position"
                label: "Position"
                hint: "Screen edge where the dock is anchored"
                type: "choice"
                value: pg.position
                enabled: pg.dockActive
                choices: [
                    { val: "left",   label: "Left" },
                    { val: "bottom", label: "Bottom" },
                    { val: "right",  label: "Right" }
                ]
                onChangedTo: (v) => HyprSettings.setConfig("dockPosition", String(v), "Dock position")
            }

            BaseDivider { subtle: true }

            SettingRow {
                objectName: "setting-item:dock_style"
                label: "Style"
                hint: pg.panelMode ? "Full-length edge panel" : "Floating pill sized to its icons"
                type: "choice"
                value: pg.dockStyle
                enabled: pg.dockActive
                choices: [
                    { val: "panel",    label: "Panel" },
                    { val: "floating", label: "Floating" }
                ]
                onChangedTo: (v) => HyprSettings.setConfig("dockStyle", String(v), "Dock style")
            }

            BaseDivider { subtle: true }

            SettingRow {
                objectName: "setting-item:dock_visibility"
                label: "Visibility"
                hint: pg.dockVisibilityMode === "always"
                    ? "Always visible on screen"
                    : (pg.dockVisibilityMode === "dodge" ? "Hides when windows overlap" : "Reveals when pointer hits screen edge")
                type: "choice"
                value: pg.dockVisibilityMode
                enabled: pg.dockActive
                choices: [
                    { val: "always",   label: "Always" },
                    { val: "dodge",    label: "Dodge" },
                    { val: "autohide", label: "Auto-Hide" }
                ]
                onChangedTo: (v) => pg.setDockVisibilityMode(String(v))
            }

            BaseDivider { subtle: true }

            SettingRow {
                objectName: "setting-item:dock_alignment"
                label: "Alignment"
                hint: "Where icons align along the dock"
                type: "choice"
                value: pg.alignment
                enabled: pg.dockActive
                choices: [
                    { val: "left",   label: pg.verticalDock ? "Top" : "Left" },
                    { val: "center", label: "Center" },
                    { val: "right",  label: pg.verticalDock ? "Bottom" : "Right" }
                ]
                onChangedTo: (v) => HyprSettings.setConfig("dockAlignment", String(v), "Dock item alignment")
            }
        }
    }

    // =========================================================================
    // 2. SIZE & FEATURES (Slider + Clean Working OS Toggle Rows)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        opacity: pg.dockActive ? 1.0 : 0.45

        BaseSectionLabel {
            title: "APPEARANCE & FEATURES"
        }

        SectionCard {
            spacing: 0

            // Icon Size interactive slider row
            ColumnLayout {
                objectName: "setting-item:dock_icon_size"
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 6
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: "Icon size"
                        color: Theme.fg1
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                    }
                    Text {
                        text: Math.round(Number(Config.dockIconSize) || 40) + " px"
                        color: Theme.fg3
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.sf(11)
                    }
                }

                BaseSlider {
                    Layout.fillWidth: true
                    implicitHeight: 24
                    minValue: 28
                    maxValue: 56
                    stepSize: 2
                    value: Math.max(28, Math.min(56, Number(Config.dockIconSize) || 40))
                    interactive: pg.dockActive
                    accessibleName: "Dock icon size"
                    onMoved: (nextValue) => {
                        if (pg.dockActive) {
                            HyprSettings.setConfig("dockIconSize", Math.round(nextValue), "Dock icon size");
                        }
                    }
                }
            }

            BaseDivider { subtle: true }

            SettingRow {
                objectName: "setting-item:dock_previews"
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                label: "Hover Previews"
                hint: "Show live window thumbnails when hovering dock icons"
                type: "bool"
                value: Config.dockShowPreviews
                enabled: pg.dockActive
                onChangedTo: (v) => HyprSettings.setConfig("dockShowPreviews", !!v, "Dock window previews")
            }

            BaseDivider { subtle: true }

            SettingRow {
                objectName: "setting-item:dock_active_box"
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                label: "Opened Item Square"
                hint: "Frame running applications in the dock"
                type: "bool"
                value: Config.dockShowActiveBox
                enabled: pg.dockActive
                onChangedTo: (v) => HyprSettings.setConfig("dockShowActiveBox", !!v, "Dock opened item square")
            }

            BaseDivider { subtle: true }

            SettingRow {
                objectName: "setting-item:dock_tooltips"
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                label: "Hover Tooltips"
                hint: "Display app name labels on hover"
                type: "bool"
                value: Config.dockShowTooltips
                enabled: pg.dockActive
                onChangedTo: (v) => HyprSettings.setConfig("dockShowTooltips", !!v, "Dock hover tooltips")
            }

            BaseDivider { subtle: true }

            SettingRow {
                objectName: "setting-item:dock_transparent"
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                label: "Transparent Surface"
                hint: "Use a clear dock backdrop over the wallpaper"
                type: "bool"
                value: Config.dockTransparent
                enabled: pg.dockActive
                onChangedTo: (v) => HyprSettings.setConfig("dockTransparent", !!v, "Transparent dock")
            }

            BaseDivider {
                visible: !pg.panelMode
                subtle: true
            }

            SettingRow {
                objectName: "setting-item:dock_offset"
                visible: !pg.panelMode
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                label: "Edge Gap Offset"
                hint: "Float slightly inset from the screen edge"
                type: "bool"
                value: Config.dockOffset
                enabled: pg.dockActive && !pg.panelMode
                onChangedTo: (v) => HyprSettings.setConfig("dockOffset", !!v, "Offset dock")
            }
        }
    }

    // =========================================================================
    // 3. PINNED APPS (Compact 2-Column Grid)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        opacity: pg.dockActive ? 1.0 : 0.45

        BaseSectionLabel {
            title: "PINNED APPS"
            detail: pg.pinnedApps.length + (pg.pinnedApps.length === 1 ? " app · Drag to reorder" : " apps · Drag to reorder")
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: pinsWrapCol.implicitHeight + 20
            radius: Theme.cardRadius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                id: pinsWrapCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                Text {
                    visible: pg.pinnedApps.length === 0
                    Layout.fillWidth: true
                    text: "No pinned apps yet. Right-click any running app in the dock to pin it."
                    wrapMode: Text.WordWrap
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    color: Theme.on_surface_variant
                }

                GridLayout {
                    id: pinsGrid
                    visible: pg.pinnedApps.length > 0
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 8

                    Repeater {
                        id: pinsRepeater
                        model: pg.pinnedApps
                        delegate: Rectangle {
                            id: pinCard
                            required property string modelData
                            required property int index
                            readonly property bool isDragged: pg.dragPinFrom === pinCard.index
                            readonly property bool isDropTarget: pg.dragPinFrom >= 0 && pg.dragPinFrom !== pinCard.index && pg.dragPinHover === pinCard.index
                            Layout.fillWidth: true
                            implicitHeight: 40
                            radius: Theme.controlRadius
                            opacity: isDragged ? 0.5 : 1.0
                            color: isDropTarget
                                ? Theme.alpha(Theme.primary, 0.16)
                                : (pinCardHov.hovered ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow)
                            border.width: isDropTarget ? 2 : 1
                            border.color: isDropTarget || isDragged
                                ? Theme.primary
                                : (pinCardHov.hovered ? Theme.alpha(Theme.primary, 0.55) : Theme.outline_variant)

                            HoverHandler { id: pinCardHov }

                            MouseArea {
                                id: pinDragArea
                                anchors.fill: parent
                                anchors.rightMargin: 28
                                enabled: pg.dockActive && pg.pinnedApps.length > 1
                                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                preventStealing: true
                                onPressed: {
                                    pg.dragPinFrom = pinCard.index;
                                    pg.dragPinHover = pinCard.index;
                                }
                                onPositionChanged: (mouse) => {
                                    if (pg.dragPinFrom < 0) return;
                                    const pt = pinCard.mapToItem(pinsGrid, mouse.x, mouse.y);
                                    let hit = -1;
                                    for (let i = 0; i < pinsRepeater.count; i++) {
                                        const it = pinsRepeater.itemAt(i);
                                        if (!it) continue;
                                        if (pt.x >= it.x && pt.x <= it.x + it.width && pt.y >= it.y && pt.y <= it.y + it.height) {
                                            hit = i;
                                            break;
                                        }
                                    }
                                    pg.dragPinHover = hit;
                                }
                                onReleased: {
                                    if (pg.dragPinFrom >= 0 && pg.dragPinHover >= 0 && pg.dragPinHover !== pg.dragPinFrom) {
                                        pg.reorderPinnedApp(pg.dragPinFrom, pg.dragPinHover);
                                    }
                                    pg.dragPinFrom = -1;
                                    pg.dragPinHover = -1;
                                }
                                onCanceled: {
                                    pg.dragPinFrom = -1;
                                    pg.dragPinHover = -1;
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 6
                                spacing: 8

                                BaseIcon {
                                    visible: pg.pinnedApps.length > 1
                                    icon: "grip-vertical"
                                    size: Theme.sf(13)
                                    color: pinCard.isDragged || pinCardHov.hovered ? Theme.primary : Theme.fg3
                                }

                                Item {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22

                                    AppIcon {
                                        id: pinAppImg
                                        readonly property string iconUrl: pg.resolveAppIcon(pinCard.modelData)
                                        visible: ready && iconUrl.length > 0
                                        anchors.fill: parent
                                        size: 22
                                        source: iconUrl
                                    }

                                    Rectangle {
                                        visible: pinAppImg.status !== Image.Ready
                                        anchors.fill: parent
                                        radius: Theme.radiusSm
                                        color: Theme.secondaryContainer
                                        Text {
                                            anchors.centerIn: parent
                                            text: pg.resolveAppLabel(pinCard.modelData).charAt(0).toUpperCase()
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.sf(10)
                                            font.bold: true
                                            color: Theme.on_secondary_container
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: pg.resolveAppLabel(pinCard.modelData)
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.foreground
                                }

                                BaseIconButton {
                                    enabled: pg.dockActive
                                    icon: "x"
                                    variant: "standard"
                                    danger: true
                                    buttonSize: 22
                                    iconSize: Theme.sf(12)
                                    accessibleName: "Unpin app"
                                    onClicked: pg.removePinnedApp(pinCard.index)
                                }
                            }
                        }
                    }
                }

                // Pinned files quick clear footer (shown only when files are pinned)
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

                    BaseButton {
                        variant: "outlined"
                        size: "xs"
                        label: "Clear Files"
                        enabled: pg.dockActive
                        onClicked: pg.clearPinnedFiles()
                    }
                }
            }
        }
    }
}
