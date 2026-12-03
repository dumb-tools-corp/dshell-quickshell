import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Modular Top Bar, Desktop Widgets, Stack Rotation & Native OSD Settings panel (lazy-loaded inside SettingsCenter).
ColumnLayout {
    id: root

    property string searchQuery: ""
    readonly property string qLower: String(searchQuery || "").trim().toLowerCase()
    readonly property bool filtering: qLower.length > 0

    spacing: 14

    // Keep barOpacity synchronized whenever barTransparent changes (including Undo/Redo).
    Connections {
        target: Config
        function onBarTransparentChanged() {
            if (Config.barTransparent && Config.barOpacity >= 0.7) {
                Config.set("barOpacity", 0.0);
            } else if (!Config.barTransparent && Config.barOpacity < 0.5) {
                Config.set("barOpacity", 1.0);
            }
            if (!Config.barTransparent && Config.barSmartContrast) {
                Config.set("barSmartContrast", false);
            }
        }
    }

    function matchCard(keywords) {
        if (!filtering) return true;
        return String(keywords || "").toLowerCase().indexOf(qLower) >= 0;
    }

    SettingCard {
        visible: root.matchCard("bar position top bottom height margin auto hide transparent smart contrast readability auto color text icons folder names opacity desktop widgets snap osd fullscreen suppress notification sound audio chime stack rotate focus preset")
        heading: "TOP BAR, DESKTOP & OSD"

        SettingChoiceRow {
            title: "Bar position"
            subtitle: "Anchor the panel and popups along the top or bottom edge"
            currentValue: Config.barPosition
            choices: [
                { label: "Top",    value: "top" },
                { label: "Bottom", value: "bottom" }
            ]
            onPicked: (v) => HyprSettings.setConfig("barPosition", v, "Bar position")
        }
        Divider {}
        SettingChoiceRow {
            title: "Bar height"
            currentValue: Config.barHeight
            choices: [
                { label: "22px", value: 22 },
                { label: "26px", value: 26 },
                { label: "30px", value: 30 },
                { label: "34px", value: 34 }
            ]
            onPicked: (v) => HyprSettings.setConfig("barHeight", v, "Bar height")
        }
        Divider {}
        SettingChoiceRow {
            title: "Bar outer margin"
            currentValue: Config.barMargin
            choices: [
                { label: "0px",  value: 0 },
                { label: "4px",  value: 4 },
                { label: "8px",  value: 8 },
                { label: "11px", value: 11 }
            ]
            onPicked: (v) => HyprSettings.setConfig("barMargin", v, "Bar margin")
        }
        Divider {}
        SettingToggleRow {
            title: "Auto-hide top bar"
            subtitle: "Slide away when idle; reveal on top-edge hover"
            checked: Config.autoHideBar
            onToggled: HyprSettings.setConfig("autoHideBar", !Config.autoHideBar, "Auto-hide bar")
        }
        Divider {}
        SettingToggleRow {
            title: "Transparent top bar"
            subtitle: "Show wallpaper directly behind the top bar"
            checked: Config.barTransparent
            onToggled: {
                const next = !Config.barTransparent;
                HyprSettings.setConfig("barTransparent", next, "Transparent bar");
                if (!next && Config.barSmartContrast) HyprSettings.setConfig("barSmartContrast", false, "Bar auto text color");
            }
        }
        Divider {}
        SettingToggleRow {
            title: "Auto-color bar text & icons"
            subtitle: "Adapt each bar module's color to the wallpaper behind it (turn off to use theme color)"
            checked: Config.barTransparent && Config.barSmartContrast
            interactive: Config.barTransparent
            onToggled: if (Config.barTransparent) HyprSettings.setConfig("barSmartContrast", !Config.barSmartContrast, "Bar auto text color")
        }
        Divider {}
        SettingToggleRow {
            title: "Auto-color desktop folder names"
            subtitle: "Adapt each pinned folder label to the wallpaper behind it (turn off to use theme color)"
            checked: Config.folderSmartContrast
            onToggled: HyprSettings.setConfig("folderSmartContrast", !Config.folderSmartContrast, "Folder auto text color")
        }
        Divider {}
        SettingToggleRow {
            title: "Native shell OSD pill"
            subtitle: "Show bottom-center OSD on volume, mic, brightness & power profile changes"
            checked: Config.nativeOsdEnabled
            onToggled: HyprSettings.setConfig("nativeOsdEnabled", !Config.nativeOsdEnabled, "Native OSD")
        }
        Divider {}
        SettingToggleRow {
            title: "Suppress OSD in fullscreen"
            subtitle: "Hide non-critical OSD overlays while a fullscreen window is active"
            checked: Config.osdSuppressFullscreen
            onToggled: HyprSettings.setConfig("osdSuppressFullscreen", !Config.osdSuppressFullscreen, "Suppress OSD in fullscreen")
        }
        Divider {}
        SettingToggleRow {
            title: "Notification sounds"
            subtitle: "Play a subtle alert sound when incoming notifications arrive"
            checked: Config.notificationSounds
            onToggled: HyprSettings.setConfig("notificationSounds", !Config.notificationSounds, "Notification sounds")
        }
        Divider {}
        SettingToggleRow {
            title: "Desktop widgets surface"
            subtitle: "Show draggable widgets, stacks, and pinned folders on desktop"
            checked: Config.desktopWidgetsEnabled
            onToggled: HyprSettings.setConfig("desktopWidgetsEnabled", !Config.desktopWidgetsEnabled, "Desktop widgets")
        }
        Divider {}
        SettingToggleRow {
            title: "Snap desktop widgets to grid & edges"
            checked: Config.desktopGridSnap
            onToggled: HyprSettings.setConfig("desktopGridSnap", !Config.desktopGridSnap, "Widget snap")
        }
        Divider {}
        SettingChoiceRow {
            title: "Widget stack auto-rotate"
            subtitle: "Periodically cycle through hydrated widgets inside stacks when idle"
            currentValue: Config.stackAutoRotateSeconds
            choices: [
                { label: "Off", value: 0 },
                { label: "20s", value: 20 },
                { label: "45s", value: 45 },
                { label: "90s", value: 90 }
            ]
            onPicked: (v) => HyprSettings.setConfig("stackAutoRotateSeconds", v, "Stack auto-rotate")
        }
        Divider {}
        SettingToggleRow {
            title: "Switch widget layout in Focus Mode"
            subtitle: "Apply the Focus widget preset on Focus Mode and restore on exit"
            checked: Config.autoPresetOnFocusMode
            onToggled: HyprSettings.setConfig("autoPresetOnFocusMode", !Config.autoPresetOnFocusMode, "Focus widget preset")
        }
    }

    SettingCard {
        id: trayCard
        visible: root.matchCard("system tray collapsible hidden apps restore icons bar")
        heading: "SYSTEM TRAY"
        detail: (Array.isArray(Config.trayHiddenApps) && Config.trayHiddenApps.length > 0)
            ? (Config.trayHiddenApps.length + " hidden")
            : "All visible"

        SettingToggleRow {
            title: "Collapsible system tray"
            subtitle: "Collapse tray icons behind a compact chevron toggle in the bar"
            checked: Config.trayCollapsible
            onToggled: HyprSettings.setConfig("trayCollapsible", !Config.trayCollapsible, "Collapsible tray")
        }

        Divider {}

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        text: "Hidden tray apps"
                        color: Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                    }
                    Text {
                        text: (Array.isArray(Config.trayHiddenApps) && Config.trayHiddenApps.length > 0)
                            ? "Click any app below to restore it to the system tray"
                            : "No hidden tray apps. Right-click a tray icon in the bar to hide it."
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
                Rectangle {
                    visible: Array.isArray(Config.trayHiddenApps) && Config.trayHiddenApps.length > 1
                    width: rstAllTrayLbl.implicitWidth + 16; height: 26; radius: Config.cornerRadius
                    color: rstAllTrayM.containsMouse ? Theme.primary : Theme.surface
                    border.width: 1; border.color: rstAllTrayM.containsMouse ? Theme.primary : Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: "Restore all hidden tray apps"
                    Text {
                        id: rstAllTrayLbl; anchors.centerIn: parent; text: "Restore All"
                        color: rstAllTrayM.containsMouse ? Theme.on_primary : Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1); font.bold: true
                    }
                    MouseArea {
                        id: rstAllTrayM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Config.set("trayHiddenApps", []);
                            Notify.status("Restored all hidden tray apps");
                        }
                    }
                }
            }

            Flow {
                visible: Array.isArray(Config.trayHiddenApps) && Config.trayHiddenApps.length > 0
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: Array.isArray(Config.trayHiddenApps) ? Config.trayHiddenApps : []
                    delegate: Rectangle {
                        id: hiddenChip
                        required property string modelData
                        width: hiddenChipRow.implicitWidth + 16
                        height: 26
                        radius: Config.cornerRadius
                        color: hcM.containsMouse ? Theme.alpha(Theme.primary, 0.18) : Theme.surface
                        border.width: 1
                        border.color: hcM.containsMouse ? Theme.primary : Theme.outline_variant
                        Accessible.role: Accessible.Button
                        Accessible.name: "Restore tray app " + modelData

                        Row {
                            id: hiddenChipRow
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                text: hiddenChip.modelData
                                color: Theme.foreground
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                            }
                            Text {
                                text: "↺"
                                color: Theme.primary
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                            }
                        }

                        MouseArea {
                            id: hcM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Config.unhideTrayApp(hiddenChip.modelData);
                                Notify.status("Restored tray app: " + hiddenChip.modelData);
                            }
                        }
                    }
                }
            }
        }
    }

    SettingCard {
        id: lockScreenCard
        visible: root.matchCard("lock screen lockscreen privacy grace period timeout power actions shutdown reboot sleep security")
        heading: "LOCK SCREEN"

        SettingToggleRow {
            title: "Privacy mode on lock screen"
            subtitle: "Hide unread notifications, calendar events & Now Playing media while locked"
            checked: Config.lockScreenPrivacy
            onToggled: HyprSettings.setConfig("lockScreenPrivacy", !Config.lockScreenPrivacy, "Lock screen privacy")
        }
        Divider {}
        SettingChoiceRow {
            title: "Unlock grace period"
            subtitle: "Wake without a password for a short window immediately after locking"
            currentValue: Number(Config.lockScreenGraceSeconds || 0)
            choices: [
                { label: "Off", value: 0 },
                { label: "5s",  value: 5 },
                { label: "10s", value: 10 },
                { label: "15s", value: 15 },
                { label: "30s", value: 30 }
            ]
            onPicked: (v) => HyprSettings.setConfig("lockScreenGraceSeconds", v, "Lock screen grace period")
        }
        Divider {}
        SettingToggleRow {
            title: "Allow power actions on lock screen"
            subtitle: "Show the Sleep / Restart / Shut down menu on the sign-in screen"
            checked: Config.lockScreenAllowPowerActions !== false
            onToggled: HyprSettings.setConfig("lockScreenAllowPowerActions", !(Config.lockScreenAllowPowerActions !== false), "Lock screen power actions")
        }
    }

    SettingCard {
        id: presetsCard
        visible: root.matchCard("desktop layout presets dashboard focus minimal custom save apply delete reset widgets")
        heading: "DESKTOP LAYOUT PRESETS"
        detail: Config.activeLayoutPreset ? ("Active: " + Config.activeLayoutPreset) : "Custom"

        property bool resetConfirmArmed: false

        Timer {
            id: resetConfirmTimer
            interval: 4000
            repeat: false
            onTriggered: presetsCard.resetConfirmArmed = false
        }

        // Built-in + Custom preset chips
        Flow {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: {
                    const _rev = Config.desktopLayoutRevision;
                    return Config.presetNames();
                }
                delegate: Rectangle {
                    id: presetChip
                    required property string modelData
                    readonly property bool isActive: Config.activeLayoutPreset === modelData
                    readonly property bool isCustom: !(Config.builtinPresets && Config.builtinPresets[modelData])
                    width: presetRow.implicitWidth + 18
                    height: 30
                    radius: Config.cornerRadius
                    color: isActive ? Theme.primary : (preM.containsMouse ? Theme.surface_variant : Theme.surface)
                    border.width: 1
                    border.color: isActive ? Theme.primary : Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: "Apply desktop layout preset " + modelData

                    MouseArea {
                        id: preM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (Config.applyLayoutPreset(presetChip.modelData, "")) {
                                Notify.status("Applied desktop preset: " + presetChip.modelData);
                            }
                        }
                    }

                    Row {
                        id: presetRow
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: presetChip.modelData
                            color: presetChip.isActive ? Theme.on_primary : Theme.foreground
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: presetChip.isActive
                        }

                        Text {
                            visible: presetChip.isCustom
                            anchors.verticalCenter: parent.verticalCenter
                            text: "✕"
                            color: presetChip.isActive ? Theme.on_primary : Theme.on_surface_variant
                            font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1); font.bold: true
                            MouseArea {
                                anchors.fill: parent; anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (m) => {
                                    m.accepted = true;
                                    Config.deleteLayoutPreset(presetChip.modelData);
                                    Notify.status("Deleted preset: " + presetChip.modelData);
                                }
                            }
                        }
                    }
                }
            }
        }

        Divider {}

        // Save current layout as a named custom preset + Reset to defaults
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                height: 30
                radius: Config.cornerRadius
                color: Theme.background
                border.width: 1
                border.color: presetNameIn.activeFocus ? Theme.primary : Theme.outline_variant

                TextInput {
                    id: presetNameIn
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    verticalAlignment: Text.AlignVCenter
                    color: Theme.foreground
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                    clip: true
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "New desktop preset name"
                    onAccepted: {
                        const nm = text.trim();
                        if (nm.length > 0 && Config.saveLayoutPreset(nm, "")) {
                            Notify.status("Saved desktop preset: " + nm);
                            text = "";
                        }
                    }

                    Text {
                        visible: presetNameIn.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Save current widget layout as preset…"
                        color: Theme.outline
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                        width: parent.width
                    }
                }
            }

            Rectangle {
                width: savePreLbl.implicitWidth + 18; height: 30; radius: Config.cornerRadius
                opacity: presetNameIn.text.trim().length > 0 ? 1.0 : 0.5
                color: (presetNameIn.text.trim().length > 0 && savePreM.containsMouse) ? Qt.lighter(Theme.primary, 1.1) : Theme.primary
                Accessible.role: Accessible.Button
                Accessible.name: "Save desktop layout preset"
                Text {
                    id: savePreLbl; anchors.centerIn: parent; text: "Save"
                    color: Theme.on_primary
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                }
                MouseArea {
                    id: savePreM; anchors.fill: parent; hoverEnabled: true
                    enabled: presetNameIn.text.trim().length > 0
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        const nm = presetNameIn.text.trim();
                        if (nm.length > 0 && Config.saveLayoutPreset(nm, "")) {
                            Notify.status("Saved desktop preset: " + nm);
                            presetNameIn.text = "";
                        }
                    }
                }
            }

            Rectangle {
                width: rstDeskLbl.implicitWidth + 18; height: 30; radius: Config.cornerRadius
                color: presetsCard.resetConfirmArmed
                    ? Theme.error
                    : (rstDeskM.containsMouse ? Theme.alpha(Theme.error, 0.18) : Theme.surface)
                border.width: 1
                border.color: (presetsCard.resetConfirmArmed || rstDeskM.containsMouse) ? Theme.error : Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: presetsCard.resetConfirmArmed ? "Confirm reset desktop layout" : "Reset desktop layout"
                Text {
                    id: rstDeskLbl; anchors.centerIn: parent
                    text: presetsCard.resetConfirmArmed ? "Confirm Reset" : "Reset Layout"
                    color: presetsCard.resetConfirmArmed ? Theme.on_error : (rstDeskM.containsMouse ? Theme.error : Theme.foreground)
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: presetsCard.resetConfirmArmed
                }
                MouseArea {
                    id: rstDeskM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!presetsCard.resetConfirmArmed) {
                            presetsCard.resetConfirmArmed = true;
                            resetConfirmTimer.restart();
                            return;
                        }
                        presetsCard.resetConfirmArmed = false;
                        resetConfirmTimer.stop();
                        Config.resetDesktopLayout();
                        Notify.status("Desktop layout reset to defaults");
                    }
                }
            }
        }
    }

    SettingCard {
        id: barOrderCard
        visible: root.matchCard("bar editor elements modules order reorder move left right center workspaces layout mode media activity clock tray caffeine wifi bluetooth notifications battery volume")
        heading: "BAR EDITOR"

        BarLayoutEditor {
            Layout.fillWidth: true
            showHeader: true
        }
    }
}
