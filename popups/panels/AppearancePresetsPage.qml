import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Sub-page of AppearancePanel: 14 V dtheme visual palette cards + wallpaper matching & accent blend.
ColumnLayout {
    id: pg

    required property var panel

    visible: pg.panel.page === "presets"
    Layout.fillWidth: true
    spacing: 12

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

    SectionLabel {
        title: "PALETTE PRESETS"
        detail: Theme.inspiration
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 8
        rowSpacing: 8

        Repeater {
            model: pg.presetCards
            delegate: Rectangle {
                id: pCard
                required property var modelData
                readonly property bool sel: Theme.inspiration === modelData.id

                Layout.fillWidth: true
                implicitHeight: 74
                radius: Theme.cardRadius
                color: pCard.modelData.bg
                border.width: pCard.sel ? 2 : 1
                border.color: pCard.sel ? Theme.primary : (pcM.containsMouse ? Theme.alpha(Theme.primary, 0.72) : Theme.outline_variant)
                clip: true
                scale: pcM.pressed ? 0.96 : 1.0
                Accessible.role: Accessible.Button
                Accessible.name: pCard.modelData.label + " theme preset"

                Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.motionFastSpatialDuration
                        easing.type: Theme.motionSpatialEasing
                        easing.overshoot: Theme.motionFastOvershoot
                    }
                }

                // Mini UI preview bar
                Rectangle {
                    x: 8; y: 8; width: parent.width - 16; height: 7
                    radius: Theme.isBrutalist ? 0 : 3.5
                    color: pCard.modelData.surf
                    Rectangle { x: 4; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 3; radius: Theme.isBrutalist ? 0 : 1.5; color: pCard.modelData.acc }
                    Rectangle { anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 3; radius: Theme.isBrutalist ? 0 : 1.5; color: Theme.alpha(pCard.modelData.fg, 0.55) }
                }

                // Mini surface & accent swatch pair
                RowLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    anchors.topMargin: 20
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 24
                        radius: Theme.isBrutalist ? 0 : 4
                        color: pCard.modelData.surf
                        Column {
                            x: 6; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                            Rectangle { width: 28; height: 3; radius: Theme.isBrutalist ? 0 : 1.5; color: Theme.alpha(pCard.modelData.fg, 0.86) }
                            Rectangle { width: 20; height: 2.5; radius: Theme.isBrutalist ? 0 : 1; color: Theme.alpha(pCard.modelData.fg, 0.36) }
                        }
                    }

                    Row {
                        spacing: 4
                        Rectangle { width: 18; height: 24; radius: Theme.isBrutalist ? 0 : 4; color: pCard.modelData.acc }
                        Rectangle { width: 18; height: 24; radius: Theme.isBrutalist ? 0 : 4; color: pCard.modelData.acc2 }
                    }
                }

                // Label + active check footer
                RowLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 8
                    anchors.rightMargin: 6
                    anchors.bottomMargin: 5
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
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        radius: Theme.isBrutalist ? 0 : 8
                        color: Theme.primary

                        M3Icon {
                            anchors.centerIn: parent
                            icon: "check"
                            size: Theme.sf(10)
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
    }

    SectionLabel { title: "PALETTE BEHAVIOUR" }

    SectionCard {
        SettingRow {
            label: "Match wallpaper to theme"
            hint: "Switch to closest wallpaper classified under palette"
            type: "bool"
            value: Config.themeMatchWallpaper
            onChangedTo: (v) => HyprSettings.setConfig("themeMatchWallpaper", v, "Match wallpaper to theme")
        }

        Divider { subtle: true }

        SettingRow {
            label: "Accent blend"
            hint: "Balance wallpaper tones with preset palette colors"
            type: "choice"
            value: Theme.accentStrength <= 0.35 ? "wp" : (Theme.accentStrength >= 0.9 ? "preset" : "balanced")
            choices: [
                { val: "wp",       label: "Wallpaper" },
                { val: "balanced", label: "Balanced" },
                { val: "preset",   label: "Preset" }
            ]
            onChangedTo: (v) => Theme.setStrength("accents", v === "wp" ? 0.15 : (v === "preset" ? 1.0 : 0.75))
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 32
        radius: Theme.isExpressive ? 16 : Theme.controlRadius
        color: reapBtnM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainerHigh
        border.width: Theme.isExpressive ? 0 : 1
        border.color: reapBtnM.containsMouse ? Theme.primary : Theme.outline_variant
        Accessible.role: Accessible.Button
        Accessible.name: "Reapply theme palette"

        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

        Row {
            anchors.centerIn: parent
            spacing: 6
            M3Icon {
                anchors.verticalCenter: parent.verticalCenter
                icon: "refresh"
                size: Theme.fontSize
                color: reapBtnM.containsMouse && Theme.isExpressive ? Theme.on_primary_container : Theme.primary
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Reapply Palette"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: reapBtnM.containsMouse && Theme.isExpressive ? Theme.on_primary_container : Theme.foreground
            }
        }

        MouseArea {
            id: reapBtnM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                Theme.reapply();
                Notify.status("Reapplying theme palette…");
            }
        }
    }
}
