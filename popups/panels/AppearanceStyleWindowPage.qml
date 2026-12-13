import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Sub-pages of AppearancePanel: Design Style & Motion ("style"), Window & Compositor ("window"),
// and Wallpaper & Slideshow ("wallpaper").
ColumnLayout {
    id: pgs

    required property var panel
    readonly property var root: pgs.panel

    visible: pgs.root.page === "style" || pgs.root.page === "window" || pgs.root.page === "wallpaper"
    Layout.fillWidth: true
    spacing: 12

    readonly property var stylePresets: [
        { id: "brutalist",  label: "Brutalist",             desc: "Sharp 0px geometry & crisp outlines",   cardR: 0,  pillR: 0 },
        { id: "subtle",     label: "Subtle",                desc: "Balanced 6px corners & quiet elevation", cardR: 5,  pillR: 4 },
        { id: "expressive", label: "Material 3 Expressive", desc: "Tonal surfaces, calibrated shape & springs", cardR: 10, pillR: 99 }
    ]

    function applyUiStyle(styleId) {
        const r = styleId === "brutalist" ? 0 : (styleId === "subtle" ? 6 : 12);
        HyprSettings.setConfig("uiStyle", styleId, "UI style");
        HyprSettings.setConfig("cornerRadius", r, "Corner radius");
    }

    // =========================================================================
    // SUB-PAGE: DESIGN STYLE & MOTION
    // =========================================================================
    ColumnLayout {
        visible: pgs.root.page === "style"
        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            SectionLabel {
                title: "DESIGN STYLE"
                detail: Config.uiStyle === "expressive" ? "M3 Expressive" : (Config.uiStyle === "subtle" ? "Subtle" : "Brutalist")
            }

            Repeater {
                model: pgs.stylePresets
                delegate: Rectangle {
                    id: sCard
                    required property var modelData
                    readonly property bool sel: Config.uiStyle === modelData.id

                    Layout.fillWidth: true
                    implicitHeight: 60
                    radius: Theme.cardRadius
                    color: sel ? (Theme.isExpressive ? Theme.primaryContainer : Theme.alpha(Theme.primary, 0.14))
                               : (scM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                    border.width: sel ? 2 : 1
                    border.color: sel ? Theme.primary : (scM.containsMouse ? Theme.alpha(Theme.primary, 0.55) : Theme.outline_variant)
                    scale: scM.pressed ? 0.98 : 1.0
                    Accessible.role: Accessible.RadioButton
                    Accessible.checked: sel
                    Accessible.name: sCard.modelData.label

                    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.motionFastSpatialDuration
                            easing.type: Theme.motionSpatialEasing
                            easing.overshoot: Theme.motionFastOvershoot
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 10

                        // Mini silhouette preview
                        Rectangle {
                            Layout.preferredWidth: 68
                            Layout.fillHeight: true
                            radius: sCard.modelData.cardR
                            color: Theme.background
                            border.width: sCard.modelData.id === "expressive" ? 0 : 1
                            border.color: Theme.outline_variant
                            clip: true

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 6
                                spacing: 4
                                Rectangle {
                                    Layout.preferredWidth: 16
                                    Layout.fillHeight: true
                                    radius: Math.min(sCard.modelData.cardR, 6)
                                    color: Theme.surfaceContainerHigh
                                    border.width: sCard.modelData.id === "brutalist" ? 1 : 0
                                    border.color: Theme.outline_variant
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 4
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 11
                                        radius: Math.min(sCard.modelData.pillR, 6)
                                        color: Theme.primary
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 3
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 10
                                            radius: Math.min(sCard.modelData.pillR, 5)
                                            color: Theme.surfaceContainerHighest
                                        }
                                        Rectangle {
                                            Layout.preferredWidth: 12
                                            Layout.preferredHeight: 10
                                            radius: Math.min(sCard.modelData.pillR, 5)
                                            color: Theme.secondary
                                        }
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                Layout.fillWidth: true
                                text: sCard.modelData.label
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                                color: sCard.sel && Theme.isExpressive ? Theme.on_primary_container : Theme.foreground
                            }
                            Text {
                                Layout.fillWidth: true
                                text: sCard.modelData.desc
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                color: sCard.sel && Theme.isExpressive ? Theme.alpha(Theme.on_primary_container, 0.82) : Theme.on_surface_variant
                            }
                        }

                        Rectangle {
                            visible: sCard.sel
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 20
                            radius: Theme.isBrutalist ? 0 : 10
                            color: Theme.primary

                            M3Icon {
                                anchors.centerIn: parent
                                icon: "check"
                                size: Theme.sf(12)
                                color: Theme.on_primary
                            }
                        }
                    }

                    MouseArea {
                        id: scM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pgs.applyUiStyle(sCard.modelData.id)
                    }
                }
            }
        }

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
                    hint: "Window & shell spring motion"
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
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            SectionLabel { title: "WINDOW GAPS" }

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
            }
        }

        Rectangle {
            visible: Object.keys(HyprSettings.overrides || {}).length > 0
            Layout.fillWidth: true
            implicitHeight: 32
            radius: Theme.isExpressive ? 16 : Theme.controlRadius
            color: rstHyprM.containsMouse ? Theme.alpha(Theme.error, 0.18) : Theme.surfaceContainerHigh
            border.width: Theme.isExpressive ? 0 : 1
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
                radius: Theme.isExpressive ? 17 : Theme.controlRadius
                color: pickWpM.containsMouse ? Theme.primary : Theme.primaryContainer
                border.width: Theme.isExpressive ? 0 : 1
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
                radius: Theme.isExpressive ? 17 : Theme.controlRadius
                color: randWpM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                border.width: Theme.isExpressive ? 0 : 1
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
