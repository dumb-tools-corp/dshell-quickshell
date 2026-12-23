import QtQuick
import QtQuick.Layouts
import Quickshell
import "../popups"
import ".."

// Material 3 Expressive Appearance & Color preferences pane for the standalone Settings app.
ColumnLayout {
    id: root

    readonly property string modeValue: Config.autoThemeSchedule ? "auto" : (Theme.isDark ? "dark" : "light")
    readonly property bool isMaterialYou3: Theme.designLevel === "full"

    function applyMaterialYou3() {
        HyprSettings.setConfig("designLevel", "full", "Material You 3 shape level");
        HyprSettings.setConfig("reducedMotion", false, "Material You 3 spring motion");
        HyprSettings.setHypr("animations.enabled", true, "Compositor animations");
        HyprSettings.setHypr("decoration.blur.enabled", true, "Backdrop blur");
        HyprSettings.setHypr("decoration.shadow.enabled", true, "Drop shadows");
        Theme.setStrength("accents", 0.15);
        Notify.status("Material You 3 enabled");
    }

    function applyBrutalist() {
        HyprSettings.setConfig("designLevel", "brutalist", "Brutalist sharp corners");
        Theme.setStrength("accents", 0.75);
        Notify.status("Switched to Brutalist");
    }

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

    spacing: 20

    // =========================================================================
    // 0. DESIGN LANGUAGE ONE-CLICK PRESET (Material You 3 Expressive vs Brutalist)
    // =========================================================================
    M3Card {
        variant: "elevated"
        padding: 16
        spacing: 12
        color: root.isMaterialYou3 ? Theme.primaryContainer : Theme.surfaceContainerHigh

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: Theme.radiusPill
                color: root.isMaterialYou3 ? Theme.primary : Theme.surfaceContainerHighest

                M3Icon {
                    anchors.centerIn: parent
                    icon: "palette"
                    size: Theme.sf(18)
                    filled: true
                    color: root.isMaterialYou3 ? Theme.on_primary : Theme.primary
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: root.isMaterialYou3 ? "Material You 3 Active" : "Material You 3"
                    color: root.isMaterialYou3 ? Theme.on_primary_container : Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold: true
                }

                Text {
                    Layout.fillWidth: true
                    text: "Full Material 3 Expressive shape scale, dynamic wallpaper accents, spring motion, blur, and drop shadows"
                    color: root.isMaterialYou3 ? Theme.alpha(Theme.on_primary_container, 0.85) : Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    wrapMode: Text.WordWrap
                }
            }

            ToggleSwitch {
                checked: root.isMaterialYou3
                Accessible.role: Accessible.CheckBox
                Accessible.name: "Toggle Material You 3"
                onToggled: {
                    if (root.isMaterialYou3) root.applyBrutalist();
                    else root.applyMaterialYou3();
                }
            }
        }
    }

    // =========================================================================
    // 1. COLOR MODE (M3 Expressive Connected Button Group inside M3Card)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "Style"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        M3Card {
            variant: "elevated"
            padding: 16
            spacing: 12

            M3ConnectedButtonGroup {
                Layout.fillWidth: true
                fillWidth: true
                buttonHeight: 38
                showCheckIcon: false
                currentValue: root.modeValue
                options: [
                    { id: "light", label: "Light", icon: "light_mode" },
                    { id: "dark",  label: "Dark",  icon: "dark_mode" },
                    { id: "auto",  label: "Auto",  icon: "schedule" }
                ]
                onSelected: (v) => {
                    const s = String(v);
                    if (s === "auto") {
                        HyprSettings.setConfig("autoThemeSchedule", true, "Auto day/night schedule");
                    } else {
                        HyprSettings.setConfig("autoThemeSchedule", false, "Auto day/night schedule");
                        Theme.setMode(s);
                    }
                }
            }

            RowLayout {
                visible: Config.autoThemeSchedule
                Layout.fillWidth: true
                spacing: 14

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: "Day / Night Schedule Hours"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "Scroll or click to pick Light (" + Config.dayThemeHour + ":00) and Dark (" + Config.nightThemeHour + ":00) switch times."
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        wrapMode: Text.WordWrap
                    }
                }

                M3ScrollField {
                    label: "Day hour"
                    fieldWidth: 74
                    fieldHeight: 74
                    currentValue: Config.dayThemeHour
                    values: [5, 6, 7, 8, 9, 10, 11].map(h => ({ value: h, label: h + ":00" }))
                    onValueSelected: (h) => HyprSettings.setConfig("dayThemeHour", Number(h), "Day theme hour")
                }

                M3ScrollField {
                    label: "Night hour"
                    fieldWidth: 74
                    fieldHeight: 74
                    currentValue: Config.nightThemeHour
                    values: [16, 17, 18, 19, 20, 21, 22, 23].map(h => ({ value: h, label: h + ":00" }))
                    onValueSelected: (h) => HyprSettings.setConfig("nightThemeHour", Number(h), "Night theme hour")
                }
            }
        }
    }

    // =========================================================================
    // 2. THEME PALETTE PRESETS (M3 Expressive Carousel + Segmented List Options)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: "Color Palette"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            M3Button {
                variant: "tonal"
                size: "xs"
                icon: "refresh"
                label: "Reapply Palette"
                onClicked: {
                    Theme.reapply();
                    Notify.status("Reapplying theme palette…");
                }
            }
        }

        // M3 Expressive Horizontal Preset Carousel (scroll wheel or drag to browse)
        M3Carousel {
            carouselHeight: 92
            itemSpacing: 10
            model: root.presetCards
            delegate: Rectangle {
                id: pCard
                required property var modelData
                readonly property bool sel: Theme.inspiration === modelData.id

                width: sel ? 184 : 156
                height: 88
                radius: pcM.pressed ? Theme.shapeMedium : Theme.shapeExtraLarge
                color: pCard.modelData.bg
                border.width: pCard.sel ? 2 : 1
                border.color: pCard.sel ? Theme.primary : (pcM.containsMouse ? Theme.alpha(Theme.primary, 0.72) : Theme.outline_variant)
                clip: true

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.motionDefaultSpatialDuration
                        easing.type: Theme.motionSpatialEasing
                        easing.overshoot: Theme.motionDefaultOvershoot * 0.45
                    }
                }
                Behavior on radius {
                    NumberAnimation {
                        duration: Theme.motionFastSpatialDuration
                        easing.type: Theme.motionSpatialEasing
                        easing.overshoot: Theme.motionFastOvershoot
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: Theme.stateLayer(Qt.color(pCard.modelData.fg), pcM.containsMouse, pcM.pressed, false)
                }

                Rectangle {
                    x: 10; y: 10; width: parent.width - 20; height: 7
                    radius: Theme.iconMicroRadius
                    color: pCard.modelData.surf
                    Rectangle { x: 4; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 3; radius: Theme.shapeFull; color: pCard.modelData.acc }
                    Rectangle { anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 3; radius: Theme.shapeFull; color: Theme.alpha(Qt.color(pCard.modelData.fg), 0.55) }
                }

                RowLayout {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.leftMargin: 10; anchors.rightMargin: 10; anchors.topMargin: 24
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 24
                        radius: Theme.shapeExtraSmall
                        color: pCard.modelData.surf
                        Column {
                            x: 6; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                            Rectangle { width: 26; height: 3; radius: Theme.shapeFull; color: Theme.alpha(Qt.color(pCard.modelData.fg), 0.86) }
                            Rectangle { width: 18; height: 2.5; radius: Theme.shapeFull; color: Theme.alpha(Qt.color(pCard.modelData.fg), 0.36) }
                        }
                    }

                    Row {
                        spacing: 4
                        Rectangle { width: 18; height: 24; radius: Theme.shapeExtraSmall; color: pCard.modelData.acc }
                        Rectangle { width: 18; height: 24; radius: Theme.shapeExtraSmall; color: pCard.modelData.acc2 }
                    }
                }

                RowLayout {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    anchors.leftMargin: 10; anchors.rightMargin: 8; anchors.bottomMargin: 8
                    spacing: 4

                    Text {
                        Layout.fillWidth: true
                        text: pCard.modelData.label
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                        color: pCard.modelData.fg
                    }

                    Rectangle {
                        visible: pCard.sel
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        radius: Theme.radiusPill
                        color: Theme.primary
                        M3Icon {
                            anchors.centerIn: parent
                            icon: "check"
                            size: Theme.sf(11)
                            weight: 600
                            color: Theme.on_primary
                        }
                    }
                }

                MouseArea {
                    id: pcM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Theme.setPreset(pCard.modelData.id, Config.themeMatchWallpaper);
                        Notify.status(Config.themeMatchWallpaper
                            ? ("Theme: " + pCard.modelData.label + " + matched wallpaper")
                            : ("Theme: " + pCard.modelData.label));
                    }
                }
            }
        }

        // Material 3 Expressive Segmented List for Palette & Wallpaper Behavior
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.listGap

            M3ListItem {
                position: "first"
                showDivider: true
                headline: "Match Wallpaper to Palette"
                supportingText: "Automatically switch to a wallpaper matching the selected preset"
                ToggleSwitch {
                    checked: Config.themeMatchWallpaper
                    onToggled: HyprSettings.setConfig("themeMatchWallpaper", !Config.themeMatchWallpaper, "Match wallpaper to theme")
                }
            }

            M3ListItem {
                position: "middle"
                showDivider: true
                headline: "Accent Color Source"
                supportingText: "Balance extracted wallpaper colors with preset accents"
                M3ConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 10
                    showCheckIcon: false
                    currentValue: Theme.accentStrength <= 0.35 ? "wp" : (Theme.accentStrength >= 0.9 ? "preset" : "balanced")
                    options: [
                        { id: "wp",       label: "Wallpaper" },
                        { id: "balanced", label: "Balanced" },
                        { id: "preset",   label: "Preset" }
                    ]
                    onSelected: (v) => {
                        const s = String(v);
                        Theme.setStrength("accents", s === "wp" ? 0.15 : (s === "preset" ? 1.0 : 0.75));
                    }
                }
            }

            M3ListItem {
                position: "last"
                headline: "Desktop Wallpaper"
                supportingText: Number(Config.wallpaperSlideshowMinutes) > 0
                    ? ("Auto-rotating every " + Config.wallpaperSlideshowMinutes + " min")
                    : "Choose a static background or enable rotation"
                M3ConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 8
                    showCheckIcon: false
                    currentValue: Number(Config.wallpaperSlideshowMinutes)
                    options: [
                        { value: 0,  label: "Static" },
                        { value: 15, label: "15m" },
                        { value: 30, label: "30m" },
                        { value: 60, label: "1h" }
                    ]
                    onSelected: (v) => Config.set("wallpaperSlideshowMinutes", Number(v))
                }
                M3Button {
                    variant: "tonal"
                    size: "xs"
                    icon: "wallpaper"
                    label: "Browse…"
                    onClicked: Quickshell.execDetached(["quickshell", "ipc", "call", "wallpaper", "open"])
                }
            }
        }
    }
}
