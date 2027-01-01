import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Input & Peripherals + Accessibility & Visual Comfort sub-page for GeneralSettingsPanel.
ColumnLayout {
    id: pageRoot

    required property var panel

    visible: panel.page === "input"
    Layout.fillWidth: true
    spacing: 12

    // ---- ACCESSIBILITY & VISUAL COMFORT ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        BaseSectionLabel {
            title: "ACCESSIBILITY & COMFORT"
        }

        SectionCard {
            SettingRow {
                label: "Reduced Motion"
                hint: "Disable shell UI transitions and animations"
                type: "bool"
                value: Config.reducedMotion
                onChangedTo: (v) => Config.set("reducedMotion", v)
            }

            BaseDivider { subtle: true }

            SettingRow {
                label: "High Contrast Borders"
                hint: "Crisp 2px high-contrast outlines on popups and menus"
                type: "bool"
                value: Config.highContrast
                onChangedTo: (v) => Config.set("highContrast", v)
            }

            BaseDivider { subtle: true }

            SettingRow {
                label: "Cursor Zoom"
                hint: HyprSettings.cursorZoomFactor > 1.01
                    ? (HyprSettings.cursorZoomFactor.toFixed(2) + "x magnifier active")
                    : "Magnify screen around pointer"
                type: "choice"
                value: HyprSettings.cursorZoomFactor
                choices: [
                    { val: 1.0, label: "1x" },
                    { val: 1.5, label: "1.5x" },
                    { val: 2.0, label: "2x" },
                    { val: 3.0, label: "3x" }
                ]
                onChangedTo: (v) => HyprSettings.setHypr("cursor.zoom_factor", v, "Cursor zoom")
            }
        }
    }

    // ---- POINTER & TOUCHPAD ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        BaseSectionLabel {
            title: "POINTER & TOUCHPAD"
        }

        SectionCard {
            SettingRow {
                label: "Acceleration Profile"
                hint: "Flat disables pointer acceleration"
                type: "choice"
                value: String(HyprSettings.accelProfile || "")
                choices: [
                    { val: "", label: "Auto" },
                    { val: "flat", label: "Flat" },
                    { val: "adaptive", label: "Adapt" }
                ]
                onChangedTo: (v) => HyprSettings.setHypr("input.accel_profile", v, "Acceleration profile")
            }

            BaseDivider { subtle: true }

            SettingRow {
                label: "Natural Scroll"
                hint: "Invert touchpad two-finger scroll direction"
                type: "bool"
                value: HyprSettings.naturalScroll
                onChangedTo: (v) => HyprSettings.setHypr("input.touchpad.natural_scroll", v, "Natural scroll")
            }

            BaseDivider { subtle: true }

            SettingRow {
                label: "Tap-to-Click"
                hint: "Single tap registers a left click"
                type: "bool"
                value: HyprSettings.tapToClick
                onChangedTo: (v) => HyprSettings.setHypr("input.touchpad.tap_to_click", v, "Tap to click")
            }

            BaseDivider { subtle: true }

            SettingRow {
                label: "Disable While Typing"
                hint: "Ignore palm touches on the touchpad"
                type: "bool"
                value: HyprSettings.disableWhileTyping
                onChangedTo: (v) => HyprSettings.setHypr("input.touchpad.disable_while_typing", v, "Disable while typing")
            }
        }
    }

    // ---- KEYBOARD ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        BaseSectionLabel {
            title: "KEYBOARD"
            detail: String(HyprSettings.kbLayout || "us").toUpperCase()
        }

        SectionCard {
            SettingRow {
                label: "XKB Layout"
                hint: "Quick keyboard layout presets"
                type: "choice"
                value: String(HyprSettings.kbLayout || "us")
                choices: [
                    { val: "us", label: "US" },
                    { val: "gb", label: "GB" },
                    { val: "de", label: "DE" },
                    { val: "fr", label: "FR" }
                ]
                onChangedTo: (v) => HyprSettings.setHypr("input.kb_layout", v, "Keyboard layout")
            }

            BaseDivider { subtle: true }

            SettingRow {
                label: "NumLock by Default"
                hint: "Enable NumLock on session startup"
                type: "bool"
                value: HyprSettings.numlockByDefault
                onChangedTo: (v) => HyprSettings.setHypr("input.numlock_by_default", v, "NumLock by default")
            }
        }
    }

    // Jump straight into unified General Settings in Launcher
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 32
        radius: Theme.controlRadius
        color: hyprOpenM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainerLow
        border.width: 1
        border.color: hyprOpenM.containsMouse ? Theme.primary : Theme.outline_variant

        RowLayout {
            anchors.centerIn: parent
            spacing: 6

            BaseIcon {
                icon: "sliders-horizontal"
                size: Theme.sf(13)
                color: Theme.primary
            }
            Text {
                text: "Open General Settings"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: Theme.foreground
            }
        }

        MouseArea {
            id: hyprOpenM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "open", "input"])
        }
    }
}
