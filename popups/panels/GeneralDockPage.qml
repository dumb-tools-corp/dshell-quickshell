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
    spacing: 20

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
    // 1. DOCK VISIBILITY & PLACEMENT
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        BaseSectionLabel {
            title: "POSITION & BEHAVIOUR"
            detail: !pg.dockActive
                ? "Disabled"
                : (pg.position.toUpperCase() + " · " + (pg.panelMode ? "PANEL" : "FLOATING") + " · " + pg.dockVisibilityMode.toUpperCase())
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            BaseListItem {
                objectName: "setting-item:dock_enabled"
                position: "first"
                showDivider: true
                headline: "Show Dock"
                supportingText: "Display the application dock along a screen edge"
                BaseSwitch {
                    checked: pg.dockActive
                    Accessible.name: "Show Dock"
                    onToggled: HyprSettings.setConfig("showDock", !pg.dockActive, !pg.dockActive ? "Show dock" : "Hide dock")
                }
            }

            BaseListItem {
                objectName: "setting-item:dock_position"
                position: "middle"
                showDivider: true
                enabled: pg.dockActive
                headline: "Position"
                supportingText: "Screen edge where the dock is anchored"
                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 10
                    showCheckIcon: false
                    enabled: pg.dockActive
                    currentValue: pg.position
                    options: [
                        { value: "left",   label: "Left" },
                        { value: "bottom", label: "Bottom" },
                        { value: "right",  label: "Right" }
                    ]
                    onSelected: (v) => HyprSettings.setConfig("dockPosition", String(v), "Dock position")
                }
            }

            BaseListItem {
                objectName: "setting-item:dock_style"
                position: "middle"
                showDivider: true
                enabled: pg.dockActive
                headline: "Style"
                supportingText: pg.panelMode ? "Full-length edge panel" : "Floating pill sized to its icons"
                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 10
                    showCheckIcon: false
                    enabled: pg.dockActive
                    currentValue: pg.dockStyle
                    options: [
                        { value: "panel",    label: "Panel" },
                        { value: "floating", label: "Floating" }
                    ]
                    onSelected: (v) => HyprSettings.setConfig("dockStyle", String(v), "Dock style")
                }
            }

            BaseListItem {
                objectName: "setting-item:dock_visibility"
                position: "middle"
                showDivider: true
                enabled: pg.dockActive
                headline: "Visibility"
                supportingText: pg.dockVisibilityMode === "always"
                    ? "Always visible on screen"
                    : (pg.dockVisibilityMode === "dodge" ? "Hides when windows overlap" : "Reveals when pointer hits screen edge")
                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 10
                    showCheckIcon: false
                    enabled: pg.dockActive
                    currentValue: pg.dockVisibilityMode
                    options: [
                        { value: "always",   label: "Always" },
                        { value: "dodge",    label: "Dodge" },
                        { value: "autohide", label: "Auto-Hide" }
                    ]
                    onSelected: (v) => pg.setDockVisibilityMode(String(v))
                }
            }

            BaseListItem {
                objectName: "setting-item:dock_alignment"
                position: "last"
                enabled: pg.dockActive
                headline: "Alignment"
                supportingText: "Where icons align along the dock"
                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 10
                    showCheckIcon: false
                    enabled: pg.dockActive
                    currentValue: pg.alignment
                    options: [
                        { value: "left",   label: pg.verticalDock ? "Top" : "Left" },
                        { value: "center", label: "Center" },
                        { value: "right",  label: pg.verticalDock ? "Bottom" : "Right" }
                    ]
                    onSelected: (v) => HyprSettings.setConfig("dockAlignment", String(v), "Dock item alignment")
                }
            }
        }
    }

    // =========================================================================
    // 2. SIZE & FEATURES
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10
        opacity: pg.dockActive ? 1.0 : 0.45

        BaseSectionLabel {
            title: "APPEARANCE & FEATURES"
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            // Icon Size interactive slider row
            Rectangle {
                objectName: "setting-item:dock_icon_size"
                Layout.fillWidth: true
                implicitHeight: iconSizeCol.implicitHeight + 28
                radius: Theme.radiusMedium
                color: Theme.subtleBg

                ColumnLayout {
                    id: iconSizeCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: "Icon size"
                            color: Theme.fg1
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeBody1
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

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    height: Theme.strokeThin
                    color: Theme.stroke3
                }
            }

            BaseListItem {
                objectName: "setting-item:dock_previews"
                position: "middle"
                showDivider: true
                enabled: pg.dockActive
                headline: "Hover Previews"
                supportingText: "Show live window thumbnails when hovering dock icons"
                BaseSwitch {
                    checked: Config.dockShowPreviews
                    interactive: pg.dockActive
                    Accessible.name: "Hover Previews"
                    onToggled: HyprSettings.setConfig("dockShowPreviews", !Config.dockShowPreviews, "Dock window previews")
                }
            }

            BaseListItem {
                objectName: "setting-item:dock_active_box"
                position: "middle"
                showDivider: true
                enabled: pg.dockActive
                headline: "Opened Item Square"
                supportingText: "Frame running applications in the dock"
                BaseSwitch {
                    checked: Config.dockShowActiveBox
                    interactive: pg.dockActive
                    Accessible.name: "Opened Item Square"
                    onToggled: HyprSettings.setConfig("dockShowActiveBox", !Config.dockShowActiveBox, "Dock opened item square")
                }
            }

            BaseListItem {
                objectName: "setting-item:dock_tooltips"
                position: "middle"
                showDivider: true
                enabled: pg.dockActive
                headline: "Hover Tooltips"
                supportingText: "Display app name labels on hover"
                BaseSwitch {
                    checked: Config.dockShowTooltips
                    interactive: pg.dockActive
                    Accessible.name: "Hover Tooltips"
                    onToggled: HyprSettings.setConfig("dockShowTooltips", !Config.dockShowTooltips, "Dock hover tooltips")
                }
            }

            BaseListItem {
                objectName: "setting-item:dock_transparent"
                position: pg.panelMode ? "last" : "middle"
                showDivider: !pg.panelMode
                enabled: pg.dockActive
                headline: "Transparent Surface"
                supportingText: "Use a clear dock backdrop over the wallpaper"
                BaseSwitch {
                    checked: Config.dockTransparent
                    interactive: pg.dockActive
                    Accessible.name: "Transparent Surface"
                    onToggled: HyprSettings.setConfig("dockTransparent", !Config.dockTransparent, "Transparent dock")
                }
            }

            BaseListItem {
                objectName: "setting-item:dock_offset"
                visible: !pg.panelMode
                position: "last"
                enabled: pg.dockActive && !pg.panelMode
                headline: "Edge Gap Offset"
                supportingText: "Float slightly inset from the screen edge"
                BaseSwitch {
                    checked: Config.dockOffset
                    interactive: pg.dockActive && !pg.panelMode
                    Accessible.name: "Edge Gap Offset"
                    onToggled: HyprSettings.setConfig("dockOffset", !Config.dockOffset, "Offset dock")
                }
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
