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
    // 1. LIVE INTERACTIVE DOCK STAGE + PLACEMENT MATRIX
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        opacity: pg.dockActive ? 1.0 : 0.45

        SectionLabel {
            title: "POSITION & BEHAVIOUR"
            detail: !pg.dockActive
                ? "Disabled (Bar Only)"
                : (pg.position.toUpperCase() + " · " + (pg.panelMode ? "PANEL" : "FLOATING") + " · " + pg.dockVisibilityMode.toUpperCase())
        }

        Rectangle {
            objectName: "setting-item:dock_position"
            Layout.fillWidth: true
            implicitHeight: stageCol.implicitHeight + 24
            radius: Theme.cardRadius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                id: stageCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 12

                // Interactive live desktop preview canvas (click Left / Bottom / Right edges directly)
                Rectangle {
                    id: stageCanvas
                    Layout.fillWidth: true
                    Layout.preferredHeight: 124
                    radius: Theme.controlRadius
                    color: Theme.background
                    border.width: 1
                    border.color: Theme.outline_variant
                    clip: true

                    readonly property real iconScale: Math.max(0.72, Math.min(1.25, (Number(Config.dockIconSize) || 40) / 40.0))
                    readonly property int miniIcon: Math.round(11 * iconScale)
                    readonly property int miniDockThick: miniIcon + 7
                    readonly property int miniOffset: (!pg.panelMode && Config.dockOffset) ? 5 : 0

                    // Top bar in preview
                    Rectangle {
                        id: miniTopBar
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 12
                        color: Theme.surfaceContainerHighest
                        border.width: 0

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            Repeater {
                                model: 4
                                Rectangle {
                                    width: index === 0 ? 12 : 6
                                    height: 3
                                    color: index === 0 ? Theme.primary : Theme.outline
                                }
                            }
                        }
                        Row {
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            Rectangle { width: 8; height: 3; color: Theme.on_surface_variant }
                            Rectangle { width: 14; height: 3; color: Theme.on_surface_variant }
                        }
                    }

                    // Mock desktop workspace window
                    Rectangle {
                        anchors.top: miniTopBar.bottom
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.topMargin: 8
                        anchors.bottomMargin: (pg.position === "bottom" && pg.dockVisibilityMode === "always") ? (stageCanvas.miniDockThick + stageCanvas.miniOffset + 8) : 10
                        anchors.leftMargin: (pg.position === "left" && pg.dockVisibilityMode === "always") ? (stageCanvas.miniDockThick + stageCanvas.miniOffset + 8) : 18
                        anchors.rightMargin: (pg.position === "right" && pg.dockVisibilityMode === "always") ? (stageCanvas.miniDockThick + stageCanvas.miniOffset + 8) : 18
                        color: Theme.alpha(Theme.surfaceContainerHigh, 0.52)
                        border.width: 1
                        border.color: Theme.alpha(Theme.outline_variant, 0.7)

                        Text {
                            anchors.centerIn: parent
                            text: "Click Left, Bottom, or Right edge to place dock"
                            color: Theme.alpha(Theme.on_surface_variant, 0.72)
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }
                    }

                    // Clickable Left edge hit zone
                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: miniTopBar.bottom
                        anchors.bottom: parent.bottom
                        width: 28
                        color: leftZoneM.containsMouse && pg.position !== "left"
                            ? Theme.alpha(Theme.primary, 0.14)
                            : "transparent"
                        MouseArea {
                            id: leftZoneM
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: pg.dockActive
                            cursorShape: Qt.PointingHandCursor
                            onClicked: HyprSettings.setConfig("dockPosition", "left", "Dock position")
                        }
                    }

                    // Clickable Right edge hit zone
                    Rectangle {
                        anchors.right: parent.right
                        anchors.top: miniTopBar.bottom
                        anchors.bottom: parent.bottom
                        width: 28
                        color: rightZoneM.containsMouse && pg.position !== "right"
                            ? Theme.alpha(Theme.primary, 0.14)
                            : "transparent"
                        MouseArea {
                            id: rightZoneM
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: pg.dockActive
                            cursorShape: Qt.PointingHandCursor
                            onClicked: HyprSettings.setConfig("dockPosition", "right", "Dock position")
                        }
                    }

                    // Clickable Bottom edge hit zone
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 30
                        anchors.rightMargin: 30
                        anchors.bottom: parent.bottom
                        height: 28
                        color: bottomZoneM.containsMouse && pg.position !== "bottom"
                            ? Theme.alpha(Theme.primary, 0.14)
                            : "transparent"
                        MouseArea {
                            id: bottomZoneM
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: pg.dockActive
                            cursorShape: Qt.PointingHandCursor
                            onClicked: HyprSettings.setConfig("dockPosition", "bottom", "Dock position")
                        }
                    }

                    // Live miniature dock representation (Bottom)
                    Rectangle {
                        visible: !pg.verticalDock
                        height: stageCanvas.miniDockThick
                        width: pg.panelMode ? parent.width : (miniBottomIcons.implicitWidth + 14)
                        y: parent.height - height - stageCanvas.miniOffset
                        x: {
                            if (pg.panelMode) return 0;
                            if (pg.alignment === "left") return stageCanvas.miniOffset + 6;
                            if (pg.alignment === "right") return parent.width - width - stageCanvas.miniOffset - 6;
                            return Math.round((parent.width - width) / 2);
                        }
                        color: Config.dockTransparent ? "transparent" : Theme.alpha(Theme.surfaceContainerHighest, 0.96)
                        border.width: Config.dockTransparent ? 1 : 1
                        border.color: Config.dockTransparent ? Theme.alpha(Theme.primary, 0.45) : Theme.primary
                        opacity: pg.dockVisibilityMode === "autohide" ? 0.55 : 1.0

                        Row {
                            id: miniBottomIcons
                            anchors.verticalCenter: parent.verticalCenter
                            x: {
                                if (!pg.panelMode) return Math.round((parent.width - implicitWidth) / 2);
                                if (pg.alignment === "left") return 8;
                                if (pg.alignment === "right") return parent.width - implicitWidth - 8;
                                return Math.round((parent.width - implicitWidth) / 2);
                            }
                            spacing: 4
                            Repeater {
                                model: 5
                                Rectangle {
                                    width: stageCanvas.miniIcon
                                    height: stageCanvas.miniIcon
                                    color: (index === 1 && Config.dockShowActiveBox)
                                        ? Theme.primary
                                        : Theme.alpha(Theme.foreground, index < 3 ? 0.85 : 0.42)
                                    Rectangle {
                                        visible: index < 3
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.top: parent.bottom
                                        anchors.topMargin: 1
                                        width: index === 1 ? 6 : 3
                                        height: 2
                                        color: Theme.primary
                                    }
                                }
                            }
                        }
                    }

                    // Live miniature dock representation (Left / Right)
                    Rectangle {
                        visible: pg.verticalDock
                        width: stageCanvas.miniDockThick
                        height: pg.panelMode ? (parent.height - miniTopBar.height) : (miniVertIcons.implicitHeight + 14)
                        x: pg.position === "left"
                            ? stageCanvas.miniOffset
                            : (parent.width - width - stageCanvas.miniOffset)
                        y: {
                            const topY = miniTopBar.height;
                            const avail = parent.height - topY;
                            if (pg.panelMode) return topY;
                            if (pg.alignment === "left") return topY + stageCanvas.miniOffset + 4;
                            if (pg.alignment === "right") return parent.height - height - stageCanvas.miniOffset - 4;
                            return topY + Math.round((avail - height) / 2);
                        }
                        color: Config.dockTransparent ? "transparent" : Theme.alpha(Theme.surfaceContainerHighest, 0.96)
                        border.width: 1
                        border.color: Config.dockTransparent ? Theme.alpha(Theme.primary, 0.45) : Theme.primary
                        opacity: pg.dockVisibilityMode === "autohide" ? 0.55 : 1.0

                        Column {
                            id: miniVertIcons
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: {
                                if (!pg.panelMode) return Math.round((parent.height - implicitHeight) / 2);
                                if (pg.alignment === "left") return 6;
                                if (pg.alignment === "right") return parent.height - implicitHeight - 6;
                                return Math.round((parent.height - implicitHeight) / 2);
                            }
                            spacing: 4
                            Repeater {
                                model: 4
                                Rectangle {
                                    width: stageCanvas.miniIcon
                                    height: stageCanvas.miniIcon
                                    color: (index === 1 && Config.dockShowActiveBox)
                                        ? Theme.primary
                                        : Theme.alpha(Theme.foreground, index < 3 ? 0.85 : 0.42)
                                    Rectangle {
                                        visible: index < 3
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.right: parent.left
                                        anchors.rightMargin: 1
                                        width: 2
                                        height: index === 1 ? 6 : 3
                                        color: Theme.primary
                                    }
                                }
                            }
                        }
                    }
                }

                // Balanced 2x2 segmented control grid (Position, Style, Visibility, Alignment)
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 14
                    rowSpacing: 10

                    // Position
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            text: "Position"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                        M3ConnectedButtonGroup {
                            Layout.fillWidth: true
                            fillWidth: true
                            enabled: pg.dockActive
                            buttonHeight: 30
                            horizontalPadding: 8
                            showCheckIcon: false
                            currentValue: pg.position
                            options: [
                                { id: "left",   label: "Left" },
                                { id: "bottom", label: "Bottom" },
                                { id: "right",  label: "Right" }
                            ]
                            onSelected: (v) => {
                                if (pg.dockActive) HyprSettings.setConfig("dockPosition", String(v), "Dock position");
                            }
                        }
                    }

                    // Style
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            text: "Style"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                        M3ConnectedButtonGroup {
                            objectName: "setting-item:dock_style"
                            Layout.fillWidth: true
                            fillWidth: true
                            enabled: pg.dockActive
                            buttonHeight: 30
                            horizontalPadding: 8
                            showCheckIcon: false
                            currentValue: pg.dockStyle
                            options: [
                                { id: "panel",    label: "Panel" },
                                { id: "floating", label: "Floating" }
                            ]
                            onSelected: (v) => {
                                if (pg.dockActive) HyprSettings.setConfig("dockStyle", String(v), "Dock style");
                            }
                        }
                    }

                    // Visibility
                    ColumnLayout {
                        objectName: "setting-item:dock_visibility"
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            text: "Visibility"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                        M3ConnectedButtonGroup {
                            Layout.fillWidth: true
                            fillWidth: true
                            enabled: pg.dockActive
                            buttonHeight: 30
                            horizontalPadding: 8
                            showCheckIcon: false
                            currentValue: pg.dockVisibilityMode
                            options: [
                                { id: "always",   label: "Always" },
                                { id: "dodge",    label: "Dodge" },
                                { id: "autohide", label: "Auto-Hide" }
                            ]
                            onSelected: (v) => pg.setDockVisibilityMode(String(v))
                        }
                    }

                    // Alignment
                    ColumnLayout {
                        objectName: "setting-item:dock_alignment"
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            text: "Alignment"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                        M3ConnectedButtonGroup {
                            Layout.fillWidth: true
                            fillWidth: true
                            enabled: pg.dockActive
                            buttonHeight: 30
                            horizontalPadding: 8
                            showCheckIcon: false
                            currentValue: pg.alignment
                            options: [
                                { id: "left",   label: pg.verticalDock ? "Top" : "Left" },
                                { id: "center", label: "Center" },
                                { id: "right",  label: pg.verticalDock ? "Bottom" : "Right" }
                            ]
                            onSelected: (v) => {
                                if (pg.dockActive) HyprSettings.setConfig("dockAlignment", String(v), "Dock item alignment");
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 2. SIZE & FEATURES (Slider + Clean 2x2 Feature Toggle Cards)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        opacity: pg.dockActive ? 1.0 : 0.45

        SectionLabel {
            title: "APPEARANCE & FEATURES"
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: featCol.implicitHeight + 24
            radius: Theme.cardRadius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                id: featCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 12

                // Icon Size interactive slider row
                ColumnLayout {
                    objectName: "setting-item:dock_icon_size"
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: "Icon size"
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                        }
                        Rectangle {
                            height: 22
                            implicitWidth: szLbl.implicitWidth + 12
                            radius: Theme.controlRadius
                            color: Theme.alpha(Theme.primary, 0.14)
                            border.width: 1
                            border.color: Theme.alpha(Theme.primary, 0.45)
                            Text {
                                id: szLbl
                                anchors.centerIn: parent
                                text: Math.round(Number(Config.dockIconSize) || 40) + " px"
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.bold: true
                            }
                        }
                    }

                    M3Slider {
                        Layout.fillWidth: true
                        implicitHeight: 26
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

                Divider { subtle: true }

                // Clean 2x2 Feature Toggle Tiles
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 8

                    DockFeatureTile {
                        objectName: "setting-item:dock_previews"
                        Layout.fillWidth: true
                        icon: "window"
                        title: "Hover Previews"
                        subtitle: "Live window thumbnails"
                        active: Config.dockShowPreviews
                        enabled: pg.dockActive
                        onToggled: HyprSettings.setConfig("dockShowPreviews", !Config.dockShowPreviews, "Dock window previews")
                    }

                    DockFeatureTile {
                        objectName: "setting-item:dock_active_box"
                        Layout.fillWidth: true
                        icon: "crop_square"
                        title: "Opened Item Square"
                        subtitle: "Frame running apps"
                        active: Config.dockShowActiveBox
                        enabled: pg.dockActive
                        onToggled: HyprSettings.setConfig("dockShowActiveBox", !Config.dockShowActiveBox, "Dock opened item square")
                    }

                    DockFeatureTile {
                        objectName: "setting-item:dock_tooltips"
                        Layout.fillWidth: true
                        icon: "info"
                        title: "Hover Tooltips"
                        subtitle: "App name labels"
                        active: Config.dockShowTooltips
                        enabled: pg.dockActive
                        onToggled: HyprSettings.setConfig("dockShowTooltips", !Config.dockShowTooltips, "Dock hover tooltips")
                    }

                    DockFeatureTile {
                        objectName: "setting-item:dock_transparent"
                        Layout.fillWidth: true
                        icon: "contrast"
                        title: "Transparent Surface"
                        subtitle: "Clear dock backdrop"
                        active: Config.dockTransparent
                        enabled: pg.dockActive
                        onToggled: HyprSettings.setConfig("dockTransparent", !Config.dockTransparent, "Transparent dock")
                    }

                    DockFeatureTile {
                        objectName: "setting-item:dock_offset"
                        visible: !pg.panelMode
                        Layout.fillWidth: true
                        Layout.columnSpan: 2
                        icon: "dock_to_bottom"
                        title: "Edge Gap Offset"
                        subtitle: "Float slightly inset from screen edge"
                        active: Config.dockOffset
                        enabled: pg.dockActive && !pg.panelMode
                        onToggled: HyprSettings.setConfig("dockOffset", !Config.dockOffset, "Offset dock")
                    }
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

        SectionLabel {
            title: "PINNED APPS"
            detail: pg.pinnedApps.length + (pg.pinnedApps.length === 1 ? " app" : " apps")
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
                    visible: pg.pinnedApps.length > 0
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 8

                    Repeater {
                        model: pg.pinnedApps
                        delegate: Rectangle {
                            id: pinCard
                            required property string modelData
                            required property int index
                            Layout.fillWidth: true
                            implicitHeight: 40
                            radius: Theme.controlRadius
                            color: pinCardHov.hovered ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow
                            border.width: 1
                            border.color: pinCardHov.hovered ? Theme.alpha(Theme.primary, 0.55) : Theme.outline_variant

                            HoverHandler { id: pinCardHov }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 6
                                spacing: 8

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

                                Row {
                                    spacing: 2

                                    M3IconButton {
                                        visible: pg.pinnedApps.length > 1
                                        enabled: pg.dockActive && pinCard.index > 0
                                        icon: "chevron_left"
                                        variant: "standard"
                                        buttonSize: 22
                                        iconSize: Theme.sf(12)
                                        accessibleName: "Move pinned app earlier"
                                        onClicked: pg.movePinnedApp(pinCard.index, -1)
                                    }

                                    M3IconButton {
                                        visible: pg.pinnedApps.length > 1
                                        enabled: pg.dockActive && pinCard.index < pg.pinnedApps.length - 1
                                        icon: "chevron_right"
                                        variant: "standard"
                                        buttonSize: 22
                                        iconSize: Theme.sf(12)
                                        accessibleName: "Move pinned app later"
                                        onClicked: pg.movePinnedApp(pinCard.index, 1)
                                    }

                                    M3IconButton {
                                        enabled: pg.dockActive
                                        icon: "close"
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

                    M3Button {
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
