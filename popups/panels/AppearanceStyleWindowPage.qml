import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Sub-pages of AppearancePanel: Typography & Motion ("style"), Window & Compositor ("window"),
// and Wallpaper & Slideshow ("wallpaper").
ColumnLayout {
    id: pgs

    required property var panel
    readonly property var root: pgs.panel

    visible: pgs.root.page === "style" || pgs.root.page === "window" || pgs.root.page === "wallpaper"
    Layout.fillWidth: true
    spacing: 12

    // =========================================================================
    // SUB-PAGE: TYPOGRAPHY & MOTION
    // =========================================================================
    ColumnLayout {
        visible: pgs.root.page === "style"
        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            SectionLabel { title: "TYPOGRAPHY & MOTION" }

            SectionCard {
                SettingRow {
                    label: "Font scale"
                    type: "int"
                    unit: "%"
                    min: 80; max: 140; step: 5
                    value: Math.round(Number(Config.fontScale || 1.0) * 100)
                    onChangedTo: (v) => HyprSettings.setConfig("fontScale", Math.round(v) / 100.0, "Font scale")
                    onEditFocusChanged: (ed, a) => pgs.root.setEditing(ed, a)
                }

                Divider { subtle: true }

                SettingRow {
                    label: "Animations"
                    hint: "Window & shell motion"
                    type: "bool"
                    value: HyprSettings.animationsEnabled
                    onChangedTo: (v) => HyprSettings.setHypr("animations.enabled", v, "Animations")
                }
            }
        }
    }

    // =========================================================================
    // SUB-PAGE: WINDOW & COMPOSITOR (LIVE HYPRLAND)
    // =========================================================================
    ColumnLayout {
        visible: pgs.root.page === "window"
        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            SectionLabel {
                title: "OPACITY & BLUR"
                detail: "Hyprland"
            }

            SectionCard {
                SettingRow {
                    label: "Active opacity"
                    type: "int"
                    unit: "%"
                    min: 70; max: 100; step: 2
                    value: Math.round(Number(HyprSettings.activeOpacity || 0.98) * 100)
                    onChangedTo: (v) => HyprSettings.setHypr("decoration.active_opacity", Math.round(v) / 100.0, "Active opacity")
                    onEditFocusChanged: (ed, a) => pgs.root.setEditing(ed, a)
                }

                Divider { subtle: true }

                SettingRow {
                    label: "Inactive opacity"
                    type: "int"
                    unit: "%"
                    min: 60; max: 100; step: 2
                    value: Math.round(Number(HyprSettings.inactiveOpacity || 0.93) * 100)
                    onChangedTo: (v) => HyprSettings.setHypr("decoration.inactive_opacity", Math.round(v) / 100.0, "Inactive opacity")
                    onEditFocusChanged: (ed, a) => pgs.root.setEditing(ed, a)
                }

                Divider { subtle: true }

                SettingRow {
                    label: "Dim inactive windows"
                    type: "bool"
                    value: HyprSettings.dimInactive
                    onChangedTo: (v) => HyprSettings.setHypr("decoration.dim_inactive", v, "Dim inactive windows")
                }

                Divider { subtle: true }

                SettingRow {
                    label: "Dim strength"
                    type: "int"
                    unit: "%"
                    min: 0; max: 50; step: 5
                    enabled: HyprSettings.dimInactive
                    value: Math.round(Number(HyprSettings.dimStrength || 0.05) * 100)
                    onChangedTo: (v) => HyprSettings.setHypr("decoration.dim_strength", Math.round(v) / 100.0, "Dim strength")
                    onEditFocusChanged: (ed, a) => pgs.root.setEditing(ed, a)
                }

                Divider { subtle: true }

                SettingRow {
                    label: "Window blur"
                    type: "choice"
                    value: !HyprSettings.blurEnabled ? "off" : (HyprSettings.blurSize >= 10 ? "heavy" : "std")
                    choices: [
                        { val: "off",   label: "Off" },
                        { val: "std",   label: "Standard" },
                        { val: "heavy", label: "Heavy" }
                    ]
                    onChangedTo: (v) => {
                        if (v === "off") {
                            HyprSettings.setHypr("decoration.blur.enabled", false, "Window blur");
                        } else if (v === "std") {
                            HyprSettings.setHypr("decoration.blur.enabled", true, "Window blur");
                            HyprSettings.setHypr("decoration.blur.size", 6, "Blur size");
                            HyprSettings.setHypr("decoration.blur.passes", 1, "Blur passes");
                        } else {
                            HyprSettings.setHypr("decoration.blur.enabled", true, "Window blur");
                            HyprSettings.setHypr("decoration.blur.size", 12, "Blur size");
                            HyprSettings.setHypr("decoration.blur.passes", 3, "Blur passes");
                        }
                    }
                }

                Divider { subtle: true }

                SettingRow {
                    label: "Blur radius"
                    type: "int"
                    min: 1; max: 20; step: 1
                    enabled: HyprSettings.blurEnabled
                    value: HyprSettings.blurSize
                    onChangedTo: (v) => HyprSettings.setHypr("decoration.blur.size", v, "Blur radius")
                    onEditFocusChanged: (ed, a) => pgs.root.setEditing(ed, a)
                }

                Divider { subtle: true }

                SettingRow {
                    label: "Blur passes"
                    type: "int"
                    min: 1; max: 4; step: 1
                    enabled: HyprSettings.blurEnabled
                    value: HyprSettings.blurPasses
                    onChangedTo: (v) => HyprSettings.setHypr("decoration.blur.passes", v, "Blur passes")
                    onEditFocusChanged: (ed, a) => pgs.root.setEditing(ed, a)
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            SectionLabel { title: "GAPS & BORDERS" }

            SectionCard {
                SettingRow {
                    label: "Inner gaps"
                    type: "int"
                    unit: "px"
                    min: 0; max: 24; step: 1
                    value: HyprSettings.gapsIn
                    onChangedTo: (v) => HyprSettings.setHypr("general.gaps_in", v, "Inner gaps")
                    onEditFocusChanged: (ed, a) => pgs.root.setEditing(ed, a)
                }

                Divider { subtle: true }

                SettingRow {
                    label: "Outer gaps"
                    type: "int"
                    unit: "px"
                    min: 0; max: 36; step: 1
                    value: HyprSettings.gapsOut
                    onChangedTo: (v) => HyprSettings.setHypr("general.gaps_out", v, "Outer gaps")
                    onEditFocusChanged: (ed, a) => pgs.root.setEditing(ed, a)
                }

                Divider { subtle: true }

                SettingRow {
                    label: "Border width"
                    type: "int"
                    unit: "px"
                    min: 0; max: 6; step: 1
                    value: HyprSettings.borderSize
                    onChangedTo: (v) => HyprSettings.setHypr("general.border_size", v, "Border width")
                    onEditFocusChanged: (ed, a) => pgs.root.setEditing(ed, a)
                }

                Divider { subtle: true }

                SettingRow {
                    label: "Window rounding"
                    type: "int"
                    unit: "px"
                    min: 0; max: 20; step: 1
                    value: HyprSettings.rounding
                    onChangedTo: (v) => HyprSettings.setHypr("decoration.rounding", v, "Window rounding")
                    onEditFocusChanged: (ed, a) => pgs.root.setEditing(ed, a)
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            SectionLabel { title: "LAYOUT & FOCUS" }

            SectionCard {
                SettingRow {
                    label: "Window layout"
                    type: "choice"
                    value: String(HyprSettings.layout || "scrolling") === "lua:floating" ? "lua:floating" : "scrolling"
                    choices: [
                        { val: "lua:floating", label: "Floating" },
                        { val: "scrolling",    label: "Scrolling" }
                    ]
                    onChangedTo: (v) => HyprSettings.setHypr("general.layout", v, "Window layout")
                }

                Divider { subtle: true }

                SettingRow {
                    label: "Mouse focus"
                    hint: "How pointer movement changes focused window"
                    type: "choice"
                    value: Number(HyprSettings.followMouse)
                    choices: [
                        { val: 0, label: "Click" },
                        { val: 1, label: "Follow" },
                        { val: 2, label: "Loose" }
                    ]
                    onChangedTo: (v) => HyprSettings.setHypr("input.follow_mouse", v, "Mouse focus")
                }
            }
        }

        Rectangle {
            visible: Object.keys(HyprSettings.overrides || {}).length > 0
            Layout.fillWidth: true
            implicitHeight: 32
            radius: Theme.controlRadius
            color: rstHyprM.containsMouse ? Theme.alpha(Theme.error, 0.18) : Theme.surfaceContainerHigh
            border.width: 1
            border.color: rstHyprM.containsMouse ? Theme.error : Theme.outline_variant
            Accessible.role: Accessible.Button
            Accessible.name: "Reset Hyprland overrides"

            Row {
                anchors.centerIn: parent
                spacing: 6
                M3Icon { anchors.verticalCenter: parent.verticalCenter; icon: "restart_alt"; size: Theme.fontSize; color: rstHyprM.containsMouse ? Theme.error : Theme.on_surface_variant }
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Reset Hyprland Overrides"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: rstHyprM.containsMouse ? Theme.error : Theme.foreground }
            }

            MouseArea {
                id: rstHyprM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: HyprSettings.resetHyprOverrides()
            }
        }
    }

    // =========================================================================
    // SUB-PAGE: WALLPAPER & SCHEDULE
    // =========================================================================
    ColumnLayout {
        visible: pgs.root.page === "wallpaper"
        Layout.fillWidth: true
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 34
                radius: Theme.controlRadius
                color: pickWpM.containsMouse ? Theme.primary : Theme.primaryContainer
                border.width: 1
                border.color: Theme.primary
                Accessible.role: Accessible.Button
                Accessible.name: "Open wallpaper picker"

                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    M3Icon { anchors.verticalCenter: parent.verticalCenter; icon: "wallpaper"; size: Theme.fontSize; color: pickWpM.containsMouse ? Theme.on_primary : Theme.on_primary_container }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Pick Wallpaper"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: pickWpM.containsMouse ? Theme.on_primary : Theme.on_primary_container }
                }

                MouseArea {
                    id: pickWpM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        pgs.root.requestDismiss();
                        Quickshell.execDetached(["quickshell", "ipc", "call", "wallpaper", "open"]);
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 104
                implicitHeight: 34
                radius: Theme.controlRadius
                color: randWpM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                border.width: 1
                border.color: randWpM.containsMouse ? Theme.primary : Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Apply random wallpaper"

                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    M3Icon { anchors.verticalCenter: parent.verticalCenter; icon: "shuffle"; size: Theme.fontSize; color: Theme.primary }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Random"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground }
                }

                MouseArea {
                    id: randWpM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached(["quickshell", "ipc", "call", "wallpaper", "random"])
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            SectionLabel {
                title: "SLIDESHOW & SCHEDULE"
                detail: Config.wallpaperSlideshowMinutes > 0 ? ("Every " + Config.wallpaperSlideshowMinutes + "m") : "Static"
            }

            SectionCard {
                SettingRow {
                    label: "Rotation interval"
                    type: "choice"
                    value: Number(Config.wallpaperSlideshowMinutes)
                    choices: [
                        { val: 0,  label: "Off" },
                        { val: 15, label: "15m" },
                        { val: 30, label: "30m" },
                        { val: 60, label: "1h" }
                    ]
                    onChangedTo: (v) => Config.set("wallpaperSlideshowMinutes", v)
                }

                Divider { subtle: true; visible: Number(Config.wallpaperSlideshowMinutes) > 0 }

                SettingRow {
                    visible: Number(Config.wallpaperSlideshowMinutes) > 0
                    label: "Pause on battery"
                    type: "bool"
                    value: Config.wallpaperSlideshowPauseBattery
                    onChangedTo: (v) => Config.set("wallpaperSlideshowPauseBattery", v)
                }

                Divider { subtle: true }

                SettingRow {
                    label: "Auto day/night schedule"
                    hint: "Light at " + Config.dayThemeHour + ":00 · Dark at " + Config.nightThemeHour + ":00"
                    type: "bool"
                    value: Config.autoThemeSchedule
                    onChangedTo: (v) => HyprSettings.setConfig("autoThemeSchedule", v, "Auto day/night schedule")
                }
            }
        }
    }
}
