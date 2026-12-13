import QtQuick
import QtQuick.Layouts
import "../.."
import "../../popups"

// General settings tab: Desktop, Overlays, Lock Screen, and Wallpaper Slideshow.
ColumnLayout {
    id: tab

    Layout.fillWidth: true
    spacing: 16

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; spacing: 8
            SectionLabel { title: "DESKTOP" }
            SectionCard {
                SettingRow {
                    label: "Desktop widgets"
                    type: "bool"
                    value: Config.desktopWidgetsEnabled
                    onChangedTo: (v) => Config.set("desktopWidgetsEnabled", v)
                }
                Divider { subtle: true }
                SettingRow {
                    label: "Snap widgets to grid"
                    type: "bool"
                    enabled: Config.desktopWidgetsEnabled
                    value: Config.desktopGridSnap
                    onChangedTo: (v) => Config.set("desktopGridSnap", v)
                }
                Divider { subtle: true }
                SettingRow {
                    label: "Auto-color folder names"
                    hint: "Contrast folder text against wallpaper"
                    type: "bool"
                    value: Config.folderSmartContrast
                    onChangedTo: (v) => HyprSettings.setConfig("folderSmartContrast", v, "Folder auto text color")
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; spacing: 8
            SectionLabel { title: "OVERLAYS" }
            SectionCard {
                SettingRow {
                    label: "Native OSD"
                    hint: "Volume, brightness & lock-key pills"
                    type: "bool"
                    value: Config.nativeOsdEnabled
                    onChangedTo: (v) => Config.set("nativeOsdEnabled", v)
                }
                Divider { subtle: true }
                SettingRow {
                    label: "Suppress OSD in fullscreen"
                    type: "bool"
                    enabled: Config.nativeOsdEnabled
                    value: Config.osdSuppressFullscreen
                    onChangedTo: (v) => Config.set("osdSuppressFullscreen", v)
                }
                Divider { subtle: true }
                SettingRow {
                    label: "Window snap overlays"
                    type: "bool"
                    value: Config.floatSnapEnabled
                    onChangedTo: (v) => Config.set("floatSnapEnabled", v)
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; spacing: 8
            SectionLabel { title: "LOCK SCREEN" }
            SectionCard {
                SettingRow {
                    label: "Privacy mode"
                    hint: "Hide events, unread count & media"
                    type: "bool"
                    value: Config.lockScreenPrivacy
                    onChangedTo: (v) => Config.set("lockScreenPrivacy", v)
                }
                Divider { subtle: true }
                SettingRow {
                    label: "Allow power actions"
                    type: "bool"
                    value: Config.lockScreenAllowPowerActions
                    onChangedTo: (v) => Config.set("lockScreenAllowPowerActions", v)
                }
                Divider { subtle: true }
                SettingRow {
                    label: "Lock grace period"
                    type: "int"; unit: "s"; min: 0; max: 300; step: 5
                    value: Config.lockScreenGraceSeconds
                    onChangedTo: (v) => Config.set("lockScreenGraceSeconds", v)
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; spacing: 8
            SectionLabel { title: "WALLPAPER SLIDESHOW" }
            SectionCard {
                SettingRow {
                    label: "Rotation interval"
                    type: "choice"
                    value: Number(Config.wallpaperSlideshowMinutes)
                    choices: [{ val: 0, label: "Off" }, { val: 15, label: "15m" }, { val: 30, label: "30m" }, { val: 60, label: "1h" }]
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
            }
        }
    }
}
