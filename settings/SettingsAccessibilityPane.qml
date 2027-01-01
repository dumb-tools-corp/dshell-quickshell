import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import "../popups"

// Accessibility preferences pane aligned with dshell Base UI segmented list conventions.
ColumnLayout {
    id: root

    property string highlightedItemId: ""

    readonly property string orcaStatusText: !Accessibility.orcaInstalled
        ? "Not installed (sudo pacman -S orca)"
        : (Accessibility.orcaRunning ? "Running" : "Installed · stopped")

    spacing: 20

    Component.onCompleted: {
        Accessibility.refreshStatus();
        HyprSettings.refreshAll();
    }

    component SectionHeader: Text {
        property string labelText: ""
        Layout.leftMargin: 4
        text: labelText
        color: Theme.primary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        font.bold: true
    }

    // =========================================================================
    // VISION & DISPLAY
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "Vision & Display" }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            // Screen Magnifier (inline slider + step/reset icon controls)
            BaseListItem {
                objectName: "setting-item:zoom"
                position: "first"
                showDivider: true
                leadingIcon: "search"
                headline: "Screen Magnifier"
                supportingText: "Zooms around the pointer in Hyprland (" + Number(Accessibility.zoomFactor).toFixed(2) + "×)"
                selected: root.highlightedItemId === "zoom"

                RowLayout {
                    spacing: 6

                    BaseIconButton {
                        icon: "minus"
                        variant: "tonal"
                        buttonSize: 26
                        iconSize: Theme.sf(13)
                        enabled: Accessibility.zoomFactor > 1.0
                        accessibleName: "Zoom out"
                        onClicked: Accessibility.zoomOut()
                    }

                    BaseSlider {
                        Layout.preferredWidth: 132
                        minValue: 1.0
                        maxValue: 4.0
                        stepSize: 0.25
                        value: Accessibility.zoomFactor
                        showValueBubble: true
                        valueLabel: Number(Accessibility.zoomFactor).toFixed(2) + "×"
                        accessibleName: "Screen magnifier zoom"
                        onMoved: (v) => Accessibility.setZoom(v)
                    }

                    BaseIconButton {
                        icon: "plus"
                        variant: "tonal"
                        buttonSize: 26
                        iconSize: Theme.sf(13)
                        enabled: Accessibility.zoomFactor < 4.0
                        accessibleName: "Zoom in"
                        onClicked: Accessibility.zoomIn()
                    }

                    BaseIconButton {
                        visible: Accessibility.zoomFactor > 1.0
                        icon: "rotate-ccw"
                        variant: "standard"
                        buttonSize: 26
                        iconSize: Theme.sf(13)
                        accessibleName: "Reset magnifier zoom"
                        onClicked: Accessibility.zoomReset()
                    }
                }
            }

            // Color Filter (clean segmented selector with proper "Off" label)
            BaseListItem {
                objectName: "setting-item:color_filter"
                position: "middle"
                showDivider: true
                leadingIcon: "contrast"
                headline: "Color Filter"
                supportingText: "Live GLSL screen shader for color-vision accessibility"
                selected: root.highlightedItemId === "color_filter"

                BaseDropdown {
                    Layout.preferredWidth: 164
                    controlHeight: 30
                    currentValue: Accessibility.colorFilter
                    options: [
                        { id: "none",         label: "Off" },
                        { id: "deuteranopia", label: "Deuteranopia" },
                        { id: "protanopia",   label: "Protanopia" },
                        { id: "tritanopia",   label: "Tritanopia" },
                        { id: "grayscale",    label: "Grayscale" },
                        { id: "invert",       label: "Invert Colors" }
                    ]
                    accessibleName: "Screen color filter"
                    onSelected: (v) => Accessibility.setColorFilter(String(v))
                }
            }

            // Font Scale
            BaseListItem {
                objectName: "setting-item:font_scale"
                position: "middle"
                showDivider: true
                leadingIcon: "eye"
                headline: "Text Scale"
                supportingText: "Scales shell text and control sizing (" + Math.round((Number(Config.fontScale) || 1.0) * 100) + "%)"
                selected: root.highlightedItemId === "font_scale"

                RowLayout {
                    spacing: 8

                    BaseSlider {
                        Layout.preferredWidth: 148
                        minValue: 0.8
                        maxValue: 1.5
                        stepSize: 0.05
                        nominalTick: (1.0 - 0.8) / 0.7
                        value: Number(Config.fontScale) || 1.0
                        showValueBubble: true
                        valueLabel: Math.round((Number(Config.fontScale) || 1.0) * 100) + "%"
                        accessibleName: "Text scale"
                        onMoved: (v) => Config.set("fontScale", v)
                    }

                    BaseIconButton {
                        visible: Math.abs((Number(Config.fontScale) || 1.0) - 1.0) > 0.01
                        icon: "rotate-ccw"
                        variant: "standard"
                        buttonSize: 26
                        iconSize: Theme.sf(13)
                        accessibleName: "Reset text scale to 100%"
                        onClicked: Config.set("fontScale", 1.0)
                    }
                }
            }

            // High Contrast
            BaseListItem {
                objectName: "setting-item:high_contrast"
                position: "middle"
                showDivider: true
                leadingIcon: "sparkles"
                headline: "High Contrast"
                supportingText: "Stronger borders, surfaces, and keyboard focus outlines"
                selected: root.highlightedItemId === "high_contrast"
                interactive: true
                onClicked: Config.set("highContrast", !Config.highContrast)

                BaseSwitch {
                    checked: Config.highContrast
                    onToggled: Config.set("highContrast", !Config.highContrast)
                }
            }

            // Reduced Motion
            BaseListItem {
                objectName: "setting-item:reduced_motion"
                position: "last"
                leadingIcon: "zap"
                headline: "Reduced Motion"
                supportingText: "Disables shell transitions and Hyprland window animations"
                selected: root.highlightedItemId === "reduced_motion"
                interactive: true
                onClicked: Accessibility.setReducedMotion(!Config.reducedMotion)

                BaseSwitch {
                    checked: Config.reducedMotion
                    onToggled: Accessibility.setReducedMotion(!Config.reducedMotion)
                }
            }
        }
    }

    // =========================================================================
    // POINTER & HEARING
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "Pointer & Audio" }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            BaseListItem {
                objectName: "setting-item:cursor_size"
                position: "first"
                showDivider: true
                leadingIcon: "pointer"
                headline: "Cursor Size"
                supportingText: "System pointer size (" + Accessibility.cursorSize + "px)"
                selected: root.highlightedItemId === "cursor_size"

                BaseSlider {
                    Layout.preferredWidth: 156
                    minValue: 16
                    maxValue: 64
                    stepSize: 4
                    value: Accessibility.cursorSize
                    showValueBubble: true
                    valueLabel: Accessibility.cursorSize + "px"
                    accessibleName: "Cursor size"
                    onMoved: (v) => Accessibility.setCursorSize(v)
                }
            }

            BaseListItem {
                objectName: "setting-item:shake_cursor"
                position: "middle"
                showDivider: true
                leadingIcon: "mouse"
                headline: "Shake to Locate Cursor"
                supportingText: "Quickly shake the pointer side-to-side to enlarge it"
                selected: root.highlightedItemId === "shake_cursor"
                interactive: true
                onClicked: Accessibility.toggleShakeCursor()

                BaseSwitch {
                    checked: Accessibility.shakeCursorEnabled
                    onToggled: Accessibility.toggleShakeCursor()
                }
            }

            BaseListItem {
                objectName: "setting-item:mono_audio"
                position: "last"
                leadingIcon: "volume-2"
                headline: "Mono Audio"
                supportingText: "Mix left and right audio channels into one mono output"
                selected: root.highlightedItemId === "mono_audio"
                interactive: true
                onClicked: Accessibility.toggleMonoAudio()

                BaseSwitch {
                    checked: Accessibility.monoAudioEnabled
                    onToggled: Accessibility.toggleMonoAudio()
                }
            }
        }
    }

    // =========================================================================
    // TYPING & SCREEN READER
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "Typing & Screen Reader" }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            BaseListItem {
                objectName: "setting-item:repeat_rate"
                position: "first"
                showDivider: true
                leadingIcon: "keyboard"
                headline: "Key Repeat Rate"
                supportingText: Math.round(Number(HyprSettings.repeatRate) || 25) + " keys per second while held"
                selected: root.highlightedItemId === "repeat_rate"

                BaseSlider {
                    Layout.preferredWidth: 156
                    minValue: 10
                    maxValue: 80
                    stepSize: 5
                    value: Number(HyprSettings.repeatRate) || 25
                    showValueBubble: true
                    valueLabel: Math.round(Number(HyprSettings.repeatRate) || 25) + "/s"
                    accessibleName: "Key repeat rate"
                    onMoved: (v) => HyprSettings.setHypr("input.repeat_rate", Math.round(v), "Repeat Speed")
                }
            }

            BaseListItem {
                objectName: "setting-item:repeat_delay"
                position: "middle"
                showDivider: true
                leadingIcon: "clock"
                headline: "Key Repeat Delay"
                supportingText: Math.round(Number(HyprSettings.repeatDelay) || 600) + " ms before held key repeats"
                selected: root.highlightedItemId === "repeat_delay"

                BaseSlider {
                    Layout.preferredWidth: 156
                    minValue: 150
                    maxValue: 1000
                    stepSize: 50
                    value: Number(HyprSettings.repeatDelay) || 600
                    showValueBubble: true
                    valueLabel: Math.round(Number(HyprSettings.repeatDelay) || 600) + "ms"
                    accessibleName: "Key repeat delay"
                    onMoved: (v) => HyprSettings.setHypr("input.repeat_delay", Math.round(v), "Repeat Delay")
                }
            }

            BaseListItem {
                objectName: "setting-item:atspi"
                position: Accessibility.orcaInstalled ? "middle" : "last"
                showDivider: Accessibility.orcaInstalled
                leadingIcon: "accessibility"
                headline: "AT-SPI Accessibility Bridge"
                supportingText: "Exports assistive tree to screen readers (applies on next login)"
                selected: root.highlightedItemId === "atspi"
                interactive: true
                onClicked: Accessibility.setAtSpiEnabled(!Accessibility.atSpiEnabled)

                BaseSwitch {
                    checked: Accessibility.atSpiEnabled
                    onToggled: Accessibility.setAtSpiEnabled(!Accessibility.atSpiEnabled)
                }
            }

            BaseListItem {
                visible: Accessibility.orcaInstalled
                objectName: "setting-item:orca"
                position: "last"
                leadingIcon: "volume-2"
                headline: "Orca Screen Reader"
                supportingText: root.orcaStatusText
                selected: root.highlightedItemId === "orca"

                BaseButton {
                    variant: Accessibility.orcaRunning ? "filled" : "tonal"
                    size: "xs"
                    icon: Accessibility.orcaRunning ? "circle-pause" : "play"
                    label: Accessibility.orcaRunning ? "Stop Orca" : "Launch Orca"
                    onClicked: Accessibility.toggleOrca()
                }
            }
        }
    }
}
