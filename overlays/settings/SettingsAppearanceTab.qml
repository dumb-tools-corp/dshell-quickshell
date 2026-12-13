import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import "../../popups"

// Appearance tab for SettingsCenter: Theme Mode (Light / Dark / Auto cleanly ordered),
// 14 V dtheme visual preset cards + wallpaper matching, Design Style (Brutalist / Subtle / M3 Expressive),
// Typography & Motion, and live Hyprland Window & Compositor settings.
ColumnLayout {
    id: tab

    signal requestClose()
    Layout.fillWidth: true
    spacing: 16

    readonly property var presetCards: [
        { id: "vercel-black", label: "Vercel",      bg: "#050505", surf: "#141414", fg: "#ededed", acc: "#4688df", acc2: "#df8957" },
        { id: "catppuccin",   label: "Catppuccin",  bg: "#1e1e2e", surf: "#313244", fg: "#cdd6f4", acc: "#cba6f7", acc2: "#f5c2e7" },
        { id: "nord",         label: "Nord",        bg: "#2e3440", surf: "#3b4252", fg: "#eceff4", acc: "#88c0d0", acc2: "#81a1c1" },
        { id: "tokyo-night",  label: "Tokyo Night", bg: "#1a1b26", surf: "#24283b", fg: "#c0caf5", acc: "#7aa2f7", acc2: "#bb9af7" },
        { id: "gruvbox",      label: "Gruvbox",     bg: "#282828", surf: "#3c3836", fg: "#ebdbb2", acc: "#fabd2f", acc2: "#fe8019" },
        { id: "rose-pine",    label: "Rosé Pine",   bg: "#191724", surf: "#26233a", fg: "#e0def4", acc: "#ebbcba", acc2: "#c4a7e7" },
        { id: "dracula",      label: "Dracula",     bg: "#282a36", surf: "#44475a", fg: "#f8f8f2", acc: "#bd93f9", acc2: "#ff79c6" },
        { id: "kanagawa",     label: "Kanagawa",    bg: "#1f1f28", surf: "#2a2a37", fg: "#dcd7ba", acc: "#7e9cd8", acc2: "#957fb8" },
        { id: "everforest",   label: "Everforest",  bg: "#2d353b", surf: "#3d484d", fg: "#d3c6aa", acc: "#a7c080", acc2: "#83c092" },
        { id: "one-dark",     label: "One Dark",    bg: "#282c34", surf: "#353b45", fg: "#abb2bf", acc: "#61afef", acc2: "#c678dd" },
        { id: "solarized",    label: "Solarized",   bg: "#002b36", surf: "#073642", fg: "#eee8d5", acc: "#268bd2", acc2: "#2aa198" },
        { id: "monokai",      label: "Monokai",     bg: "#272822", surf: "#3e3d32", fg: "#f8f8f2", acc: "#a6e22e", acc2: "#f92672" },
        { id: "ayu",          label: "Ayu",         bg: "#0b0e14", surf: "#131721", fg: "#bfbdb6", acc: "#e6b450", acc2: "#59c2ff" },
        { id: "oxocarbon",    label: "Oxocarbon",   bg: "#161616", surf: "#262626", fg: "#f2f4f8", acc: "#ff7eb6", acc2: "#3ddbd9" }
    ]

    readonly property var stylePresets: [
        { id: "brutalist",  label: "Brutalist",             desc: "Sharp 0px geometry",      radius: 0,  cardR: 0,  pillR: 0 },
        { id: "subtle",     label: "Subtle",                desc: "Balanced 6px corners",    radius: 6,  cardR: 5,  pillR: 4 },
        { id: "expressive", label: "Material 3 Expressive", desc: "Tonal surfaces & springs", radius: 12, cardR: 10, pillR: 99 }
    ]

    function applyUiStyle(styleId) {
        const r = styleId === "brutalist" ? 0 : (styleId === "subtle" ? 6 : 12);
        HyprSettings.setConfig("uiStyle", styleId, "UI style");
        HyprSettings.setConfig("cornerRadius", r, "Corner radius");
        HyprSettings.setHypr("decoration.rounding", r, "Window rounding");
    }

    // ---- THEME & WALLPAPER MATCHING ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionLabel {
            title: "THEME & PALETTE"
            detail: Theme.inspiration + " · " + (Config.autoThemeSchedule ? "Auto" : (Theme.isDark ? "Dark" : "Light"))
        }

        SectionCard {
            // Properly ordered inside the Theme section: Light | Dark | Auto
            SettingRow {
                label: "Appearance mode"
                hint: Config.autoThemeSchedule
                    ? ("Auto schedule · Light " + Config.dayThemeHour + ":00 · Dark " + Config.nightThemeHour + ":00")
                    : "Choose Light, Dark, or time-based Auto switching"
                type: "choice"
                value: Config.autoThemeSchedule ? "auto" : (Theme.isDark ? "dark" : "light")
                choices: [
                    { val: "light", label: "Light" },
                    { val: "dark",  label: "Dark" },
                    { val: "auto",  label: "Auto" }
                ]
                onChangedTo: (v) => {
                    if (v === "auto") {
                        HyprSettings.setConfig("autoThemeSchedule", true, "Auto day/night schedule");
                    } else {
                        HyprSettings.setConfig("autoThemeSchedule", false, "Auto day/night schedule");
                        Theme.setMode(v);
                    }
                }
            }

            Divider { subtle: true }

            // Horizontal visual preset card carousel (all 14 V dtheme presets)
            Item {
                Layout.fillWidth: true
                implicitHeight: 92

                Flickable {
                    id: themeStrip
                    anchors.fill: parent
                    contentWidth: themeCardsRow.implicitWidth
                    contentHeight: height
                    flickableDirection: Flickable.HorizontalFlick
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Behavior on contentX { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }

                    Row {
                        id: themeCardsRow
                        spacing: 10

                        Repeater {
                            model: tab.presetCards
                            delegate: Column {
                                id: pCard
                                required property var modelData
                                readonly property bool sel: Theme.inspiration === modelData.id
                                spacing: 5

                                Rectangle {
                                    width: 110; height: 68
                                    radius: Theme.isBrutalist ? 0 : Theme.cardRadius
                                    color: pCard.modelData.bg
                                    border.width: pCard.sel ? 2 : 1
                                    border.color: pCard.sel ? Theme.primary : (pcM.containsMouse ? Theme.alpha(Theme.primary, 0.7) : Theme.outline_variant)
                                    clip: true
                                    scale: pcM.pressed ? 0.96 : 1.0
                                    Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                                    Behavior on scale { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }

                                    Rectangle {
                                        x: 8; y: 8; width: parent.width - 16; height: 8
                                        radius: Theme.isBrutalist ? 0 : 4
                                        color: pCard.modelData.surf
                                        Rectangle { x: 4; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 3; radius: Theme.isBrutalist ? 0 : 1.5; color: pCard.modelData.acc }
                                        Rectangle { anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter; width: 8; height: 3; radius: Theme.isBrutalist ? 0 : 1.5; color: Theme.alpha(pCard.modelData.fg, 0.55) }
                                    }

                                    Row {
                                        x: 8; y: 22; spacing: 6
                                        Rectangle {
                                            width: 44; height: 36; radius: Theme.isBrutalist ? 0 : 5; color: pCard.modelData.surf
                                            Column {
                                                x: 6; y: 8; spacing: 4
                                                Rectangle { width: 24; height: 3; radius: Theme.isBrutalist ? 0 : 1.5; color: Theme.alpha(pCard.modelData.fg, 0.85) }
                                                Rectangle { width: 30; height: 2.5; radius: Theme.isBrutalist ? 0 : 1; color: Theme.alpha(pCard.modelData.fg, 0.35) }
                                                Rectangle { width: 18; height: 6; radius: Theme.isBrutalist ? 0 : 3; color: pCard.modelData.acc }
                                            }
                                        }
                                        Column {
                                            spacing: 6
                                            Rectangle { width: 44; height: 15; radius: Theme.isBrutalist ? 0 : 4; color: pCard.modelData.acc }
                                            Rectangle { width: 44; height: 15; radius: Theme.isBrutalist ? 0 : 4; color: pCard.modelData.acc2 }
                                        }
                                    }

                                    Rectangle {
                                        visible: pCard.sel
                                        anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 5
                                        width: 18; height: 18; radius: Theme.isBrutalist ? 0 : 9; color: Theme.primary
                                        M3Icon { anchors.centerIn: parent; icon: "check"; size: Theme.sf(11); color: Theme.on_primary }
                                    }

                                    MouseArea {
                                        id: pcM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Theme.setPreset(pCard.modelData.id, Config.themeMatchWallpaper);
                                            Notify.status(Config.themeMatchWallpaper
                                                ? ("Theme: " + pCard.modelData.label + " + matched wallpaper")
                                                : ("Theme: " + pCard.modelData.label));
                                        }
                                    }
                                }

                                Text {
                                    width: 110; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                                    text: pCard.modelData.label
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: pCard.sel
                                    color: pCard.sel ? Theme.primary : Theme.on_surface_variant
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    visible: themeStrip.contentX > 4
                    anchors.left: parent.left; anchors.leftMargin: 2; anchors.top: parent.top; anchors.topMargin: 21
                    width: 26; height: 26; radius: Theme.isBrutalist ? 0 : 13
                    color: Theme.alpha(Theme.surfaceContainerHighest, 0.94); border.width: 1; border.color: Theme.outline_variant
                    M3Icon { anchors.centerIn: parent; icon: "chevron_left"; size: Theme.sf(14); color: Theme.foreground }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: themeStrip.contentX = Math.max(0, themeStrip.contentX - 240) }
                }
                Rectangle {
                    visible: themeStrip.contentX < themeStrip.contentWidth - themeStrip.width - 4
                    anchors.right: parent.right; anchors.rightMargin: 2; anchors.top: parent.top; anchors.topMargin: 21
                    width: 26; height: 26; radius: Theme.isBrutalist ? 0 : 13
                    color: Theme.alpha(Theme.surfaceContainerHighest, 0.94); border.width: 1; border.color: Theme.outline_variant
                    M3Icon { anchors.centerIn: parent; icon: "chevron_right"; size: Theme.sf(14); color: Theme.foreground }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: themeStrip.contentX = Math.min(themeStrip.contentWidth - themeStrip.width, themeStrip.contentX + 240) }
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Match wallpaper to theme"
                hint: "Switch to the closest wallpaper classified under the chosen palette"
                type: "bool"
                value: Config.themeMatchWallpaper
                onChangedTo: (v) => HyprSettings.setConfig("themeMatchWallpaper", v, "Match wallpaper to theme")
            }

            Divider { subtle: true }

            SettingRow {
                label: "Palette accent blend"
                hint: "Balance between wallpaper tones and preset palette colors"
                type: "choice"
                value: Theme.accentStrength <= 0.35 ? "wp" : (Theme.accentStrength >= 0.9 ? "preset" : "balanced")
                choices: [
                    { val: "wp",       label: "Wallpaper" },
                    { val: "balanced", label: "Balanced" },
                    { val: "preset",   label: "Preset" }
                ]
                onChangedTo: (v) => Theme.setStrength("accents", v === "wp" ? 0.15 : (v === "preset" ? 1.0 : 0.75))
            }

            Divider { subtle: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ActionPill {
                    Layout.fillWidth: true
                    iconName: "wallpaper"
                    label: "Pick Wallpaper"
                    primary: true
                    onClicked: { tab.requestClose(); Quickshell.execDetached(["quickshell", "ipc", "call", "wallpaper", "open"]); }
                }
                ActionPill {
                    Layout.fillWidth: true
                    iconName: "refresh"
                    label: "Reapply Palette"
                    onClicked: { Theme.reapply(); Notify.status("Reapplying theme palette…"); }
                }
            }
        }
    }

    // ---- DESIGN STYLE & SHAPE ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionLabel {
            title: "DESIGN STYLE & SHAPE"
            detail: Config.uiStyle === "expressive" ? "Material 3 Expressive" : (Config.uiStyle === "subtle" ? "Subtle" : "Brutalist")
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Repeater {
                model: tab.stylePresets
                delegate: Rectangle {
                    id: sCard
                    required property var modelData
                    readonly property bool sel: Config.uiStyle === modelData.id

                    Layout.fillWidth: true
                    implicitHeight: 112
                    radius: Theme.cardRadius
                    color: sel ? (Theme.isExpressive ? Theme.primaryContainer : Theme.alpha(Theme.primary, 0.14))
                               : (scM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                    border.width: sel ? 2 : 1
                    border.color: sel ? Theme.primary : (scM.containsMouse ? Theme.alpha(Theme.primary, 0.55) : Theme.outline_variant)
                    scale: scM.pressed ? 0.97 : 1.0
                    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                    Behavior on scale { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }

                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 8
                        Rectangle {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            radius: sCard.modelData.cardR; color: Theme.background
                            border.width: sCard.modelData.id === "expressive" ? 0 : 1; border.color: Theme.outline_variant; clip: true
                            RowLayout {
                                anchors.fill: parent; anchors.margins: 8; spacing: 6
                                Rectangle { Layout.preferredWidth: 34; Layout.fillHeight: true; radius: Math.min(sCard.modelData.cardR, 8); color: Theme.surfaceContainerHigh; border.width: sCard.modelData.id === "brutalist" ? 1 : 0; border.color: Theme.outline_variant }
                                ColumnLayout {
                                    Layout.fillWidth: true; Layout.fillHeight: true; spacing: 5
                                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 14; radius: Math.min(sCard.modelData.pillR, 7); color: Theme.primary }
                                    RowLayout {
                                        Layout.fillWidth: true; spacing: 4
                                        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 12; radius: Math.min(sCard.modelData.pillR, 6); color: Theme.surfaceContainerHighest }
                                        Rectangle { Layout.preferredWidth: 24; Layout.preferredHeight: 12; radius: Math.min(sCard.modelData.pillR, 6); color: Theme.secondary }
                                    }
                                }
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 1
                            Text { Layout.fillWidth: true; text: sCard.modelData.label; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(11); font.bold: true; color: sCard.sel && Theme.isExpressive ? Theme.onPrimaryContainer : Theme.foreground }
                            Text { Layout.fillWidth: true; text: sCard.modelData.desc; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); color: sCard.sel && Theme.isExpressive ? Theme.alpha(Theme.onPrimaryContainer, 0.8) : Theme.on_surface_variant }
                        }
                    }

                    MouseArea { id: scM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tab.applyUiStyle(sCard.modelData.id) }
                }
            }
        }
    }

    // ---- TYPOGRAPHY & COMPOSITOR (2-column grid leveraging expanded 920px width!) ----
    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; spacing: 8
            SectionLabel { title: "TYPOGRAPHY & MOTION" }
            SectionCard {
                SettingRow {
                    label: "Font scale"; type: "int"; unit: "%"; min: 80; max: 140; step: 5
                    value: Math.round(Number(Config.fontScale || 1.0) * 100)
                    onChangedTo: (v) => HyprSettings.setConfig("fontScale", Math.round(v) / 100.0, "Font scale")
                }
                Divider { subtle: true }
                SettingRow {
                    label: "Animations"; hint: "Window & shell spring motion"; type: "bool"
                    value: HyprSettings.animationsEnabled
                    onChangedTo: (v) => HyprSettings.setHypr("animations.enabled", v, "Animations")
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; spacing: 8
            SectionLabel { title: "WINDOW & COMPOSITOR" }
            SectionCard {
                SettingRow {
                    label: "Active opacity"; type: "int"; unit: "%"; min: 70; max: 100; step: 2
                    value: Math.round(Number(HyprSettings.activeOpacity || 0.98) * 100)
                    onChangedTo: (v) => HyprSettings.setHypr("decoration.active_opacity", Math.round(v) / 100.0, "Active opacity")
                }
                Divider { subtle: true }
                SettingRow {
                    label: "Blur"; type: "choice"
                    value: !HyprSettings.blurEnabled ? "off" : (HyprSettings.blurSize >= 10 ? "heavy" : "std")
                    choices: [{ val: "off", label: "Off" }, { val: "std", label: "Standard" }, { val: "heavy", label: "Heavy" }]
                    onChangedTo: (v) => {
                        if (v === "off") HyprSettings.setHypr("decoration.blur.enabled", false, "Window blur");
                        else if (v === "std") { HyprSettings.setHypr("decoration.blur.enabled", true, "Window blur"); HyprSettings.setHypr("decoration.blur.size", 6, "Blur size"); HyprSettings.setHypr("decoration.blur.passes", 1, "Blur passes"); }
                        else { HyprSettings.setHypr("decoration.blur.enabled", true, "Window blur"); HyprSettings.setHypr("decoration.blur.size", 12, "Blur size"); HyprSettings.setHypr("decoration.blur.passes", 3, "Blur passes"); }
                    }
                }
                Divider { subtle: true }
                SettingRow {
                    label: "Gaps (inner / outer)"; type: "int"; unit: "px"; min: 0; max: 24; step: 1
                    value: HyprSettings.gapsIn
                    onChangedTo: (v) => { HyprSettings.setHypr("general.gaps_in", v, "Inner gaps"); HyprSettings.setHypr("general.gaps_out", Math.round(v * 2), "Outer gaps"); }
                }
            }
        }
    }

    component ActionPill: Rectangle {
        id: ap
        property string iconName: ""
        property string label: ""
        property bool primary: false
        signal clicked()
        implicitHeight: 34; radius: Theme.isExpressive ? 17 : Theme.controlRadius
        color: primary ? (apM.containsMouse ? Theme.primary : Theme.primaryContainer)
                       : (apM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
        border.width: Theme.isExpressive ? 0 : 1
        border.color: primary ? Theme.primary : (apM.containsMouse ? Theme.primary : Theme.outline_variant)
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
        Row {
            anchors.centerIn: parent; spacing: 7
            M3Icon { anchors.verticalCenter: parent.verticalCenter; icon: ap.iconName; size: Theme.fontSize; color: ap.primary ? (apM.containsMouse ? Theme.on_primary : Theme.onPrimaryContainer) : Theme.primary }
            Text { anchors.verticalCenter: parent.verticalCenter; text: ap.label; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: ap.primary ? (apM.containsMouse ? Theme.on_primary : Theme.onPrimaryContainer) : Theme.foreground }
        }
        MouseArea { id: apM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ap.clicked() }
    }
}
