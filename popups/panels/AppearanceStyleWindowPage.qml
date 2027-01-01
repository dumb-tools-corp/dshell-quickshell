import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Sub-pages of AppearancePanel: Typography & Motion ("style"), Window & Compositor ("window"),
// and Wallpaper & Slideshow ("wallpaper"), built with Base UI list items and controls.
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
        spacing: 6

        BaseSectionLabel { title: "TYPOGRAPHY & MOTION" }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.listGap

            AppearanceSliderRow {
                position: "first"
                showDivider: true
                label: "Font scale"
                unit: "%"
                numericValue: Math.round(Number(Config.fontScale || 1.0) * 100)
                minValue: 80
                maxValue: 140
                stepSize: 5
                onValueMoved: (v) => HyprSettings.setConfig("fontScale", Math.round(v) / 100.0, "Font scale")
            }

            AppearanceSwitchRow {
                position: "last"
                label: "Animations"
                isOn: HyprSettings.animationsEnabled
                onSwitched: HyprSettings.setHypr("animations.enabled", !HyprSettings.animationsEnabled, "Animations")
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

            BaseSectionLabel {
                title: "OPACITY & BLUR"
                detail: "Hyprland"
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.listGap

                AppearanceSliderRow {
                    position: "first"
                    showDivider: true
                    label: "Active opacity"
                    unit: "%"
                    numericValue: Math.round(Number(HyprSettings.activeOpacity) * 100)
                    minValue: 70
                    maxValue: 100
                    stepSize: 2
                    onValueMoved: (v) => HyprSettings.setHypr("decoration.active_opacity", Math.round(v) / 100.0, "Active opacity")
                }

                AppearanceSliderRow {
                    position: "middle"
                    showDivider: true
                    label: "Inactive opacity"
                    unit: "%"
                    numericValue: Math.round(Number(HyprSettings.inactiveOpacity) * 100)
                    minValue: 60
                    maxValue: 100
                    stepSize: 2
                    onValueMoved: (v) => HyprSettings.setHypr("decoration.inactive_opacity", Math.round(v) / 100.0, "Inactive opacity")
                }

                AppearanceSwitchRow {
                    position: "middle"
                    showDivider: true
                    label: "Dim inactive windows"
                    isOn: HyprSettings.dimInactive
                    onSwitched: HyprSettings.setHypr("decoration.dim_inactive", !HyprSettings.dimInactive, "Dim inactive windows")
                }

                AppearanceSliderRow {
                    position: "middle"
                    showDivider: true
                    enabled: HyprSettings.dimInactive
                    label: "Dim strength"
                    unit: "%"
                    numericValue: Math.round(Number(HyprSettings.dimStrength) * 100)
                    minValue: 0
                    maxValue: 50
                    stepSize: 5
                    onValueMoved: (v) => HyprSettings.setHypr("decoration.dim_strength", Math.round(v) / 100.0, "Dim strength")
                }

                AppearanceChoiceRow {
                    position: "middle"
                    showDivider: true
                    label: "Window blur"
                    currentValue: !HyprSettings.blurEnabled ? "off" : (HyprSettings.blurSize >= 10 ? "heavy" : "std")
                    choices: [
                        { value: "off",   label: "Off" },
                        { value: "std",   label: "Standard" },
                        { value: "heavy", label: "Heavy" }
                    ]
                    onChoiceSelected: (v) => {
                        const s = String(v);
                        if (s === "off") {
                            HyprSettings.setHypr("decoration.blur.enabled", false, "Window blur");
                        } else if (s === "std") {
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

                AppearanceSliderRow {
                    position: "middle"
                    showDivider: true
                    enabled: HyprSettings.blurEnabled
                    label: "Blur radius"
                    numericValue: HyprSettings.blurSize
                    minValue: 1
                    maxValue: 20
                    stepSize: 1
                    onValueMoved: (v) => HyprSettings.setHypr("decoration.blur.size", Math.round(v), "Blur radius")
                }

                AppearanceSliderRow {
                    position: "last"
                    enabled: HyprSettings.blurEnabled
                    label: "Blur passes"
                    numericValue: HyprSettings.blurPasses
                    minValue: 1
                    maxValue: 4
                    stepSize: 1
                    onValueMoved: (v) => HyprSettings.setHypr("decoration.blur.passes", Math.round(v), "Blur passes")
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            BaseSectionLabel { title: "GAPS & BORDERS" }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.listGap

                AppearanceSliderRow {
                    position: "first"
                    showDivider: true
                    label: "Inner gaps"
                    unit: "px"
                    numericValue: HyprSettings.gapsIn
                    minValue: 0
                    maxValue: 24
                    stepSize: 1
                    onValueMoved: (v) => HyprSettings.setHypr("general.gaps_in", Math.round(v), "Inner gaps")
                }

                AppearanceSliderRow {
                    position: "middle"
                    showDivider: true
                    label: "Outer gaps"
                    unit: "px"
                    numericValue: HyprSettings.gapsOut
                    minValue: 0
                    maxValue: 36
                    stepSize: 1
                    onValueMoved: (v) => HyprSettings.setHypr("general.gaps_out", Math.round(v), "Outer gaps")
                }

                AppearanceSliderRow {
                    position: "last"
                    showDivider: false
                    label: "Border width"
                    unit: "px"
                    numericValue: HyprSettings.borderSize
                    minValue: 0
                    maxValue: 6
                    stepSize: 1
                    onValueMoved: (v) => HyprSettings.setHypr("general.border_size", Math.round(v), "Border width")
                }

                WindowBorderPicker {
                    Layout.fillWidth: true
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            BaseSectionLabel { title: "LAYOUT & FOCUS" }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.listGap

                AppearanceChoiceRow {
                    position: "first"
                    showDivider: true
                    label: "Window layout"
                    currentValue: {
                        const raw = String(HyprSettings.layout || "lua:floating").trim().toLowerCase();
                        if (raw === "dwindle" || raw === "master" || raw === "scrolling") return raw;
                        if (raw === "floating" || raw === "lua:floating") return "lua:floating";
                        return "dwindle";
                    }
                    choices: [
                        { value: "dwindle",     label: "Dwindle" },
                        { value: "master",      label: "Master" },
                        { value: "scrolling",   label: "Scrolling" },
                        { value: "lua:floating", label: "Floating" }
                    ]
                    onChoiceSelected: (v) => HyprSettings.setHypr("general.layout", v, "Window layout")
                }

                AppearanceChoiceRow {
                    position: "last"
                    label: "Mouse focus"
                    currentValue: Number(HyprSettings.followMouse)
                    choices: [
                        { value: 0, label: "Click" },
                        { value: 1, label: "Follow" },
                        { value: 2, label: "Loose" }
                    ]
                    onChoiceSelected: (v) => HyprSettings.setHypr("input.follow_mouse", Number(v), "Mouse focus")
                }
            }
        }

        BaseButton {
            visible: Object.keys(HyprSettings.overrides || {}).length > 0
            fillWidth: true
            variant: "outlined"
            size: "sm"
            icon: "rotate-ccw"
            label: "Reset Hyprland Overrides"
            accessibleName: "Reset Hyprland overrides"
            onClicked: HyprSettings.resetHyprOverrides()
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
            spacing: 8

            BaseButton {
                fillWidth: true
                variant: "filled"
                size: "sm"
                icon: "image"
                label: "Pick Wallpaper"
                accessibleName: "Open wallpaper picker"
                onClicked: {
                    pgs.root.requestDismiss();
                    Quickshell.execDetached(["quickshell", "ipc", "call", "wallpaper", "open"]);
                }
            }

            BaseButton {
                variant: "tonal"
                size: "sm"
                icon: "shuffle"
                label: "Random"
                accessibleName: "Apply random wallpaper"
                onClicked: Quickshell.execDetached(["quickshell", "ipc", "call", "wallpaper", "random"])
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            BaseSectionLabel {
                title: "SLIDESHOW & SCHEDULE"
                detail: Number(Config.wallpaperSlideshowMinutes) > 0 ? ("Every " + Config.wallpaperSlideshowMinutes + "m") : "Static"
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.listGap

                AppearanceChoiceRow {
                    position: "first"
                    showDivider: true
                    label: "Rotation interval"
                    currentValue: Number(Config.wallpaperSlideshowMinutes)
                    choices: [
                        { value: 0,  label: "Off" },
                        { value: 15, label: "15m" },
                        { value: 30, label: "30m" },
                        { value: 60, label: "1h" }
                    ]
                    onChoiceSelected: (v) => Config.set("wallpaperSlideshowMinutes", Number(v))
                }

                AppearanceSwitchRow {
                    position: "middle"
                    showDivider: true
                    visible: Number(Config.wallpaperSlideshowMinutes) > 0
                    label: "Pause on battery"
                    isOn: Config.wallpaperSlideshowPauseBattery
                    onSwitched: Config.set("wallpaperSlideshowPauseBattery", !Config.wallpaperSlideshowPauseBattery)
                }

                AppearanceSwitchRow {
                    position: "last"
                    label: "Auto day/night schedule"
                    isOn: Config.autoThemeSchedule
                    onSwitched: HyprSettings.setConfig("autoThemeSchedule", !Config.autoThemeSchedule, "Auto day/night schedule")
                }
            }
        }
    }
}
