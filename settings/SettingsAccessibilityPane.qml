import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import "../popups"

// Accessibility preferences pane (#5, #6): Vision (magnifier, color filters,
// font scale/contrast/motion, cursor), Hearing (mono audio), Motor (key
// repeat via HyprSettings), and Screen Reader (AT-SPI opt-in + Orca).
ColumnLayout {
    id: root

    property string highlightedItemId: ""

    readonly property string orcaStatusText: !Accessibility.orcaInstalled
        ? "Not installed"
        : (Accessibility.orcaRunning ? "Installed · running" : "Installed · stopped")

    spacing: 16

    Component.onCompleted: {
        Accessibility.refreshStatus();
        HyprSettings.refreshAll();
    }

    component ValueChip: Rectangle {
        property string text: ""
        Layout.preferredWidth: Math.max(46, chipLabel.implicitWidth + 16)
        Layout.preferredHeight: 26
        radius: 0
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.outline_variant
        Text {
            id: chipLabel
            anchors.centerIn: parent
            text: parent.text
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
        }
    }

    component SectionHeader: Text {
        property string labelText: ""
        Layout.leftMargin: 4
        text: labelText
        color: Theme.primary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        font.bold: true
        font.letterSpacing: 0.6
    }

    // =========================================================================
    // VISION
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "VISION" }

        M3Card {
            variant: "outlined"
            padding: 16
            spacing: 10

            M3ListItem {
                objectName: "setting-item:zoom"
                position: "first"
                showDivider: true
                headline: "Screen Magnifier"
                supportingText: "Follows the cursor (Hyprland cursor zoom)"
                selected: root.highlightedItemId === "zoom"

                RowLayout {
                    spacing: 8

                    M3Slider {
                        Layout.preferredWidth: 148
                        minValue: 1.0
                        maxValue: 4.0
                        stepSize: 0.25
                        value: Accessibility.zoomFactor
                        showValueBubble: true
                        valueLabel: Number(Accessibility.zoomFactor).toFixed(2) + "×"
                        accessibleName: "Screen magnifier zoom"
                        onMoved: (v) => Accessibility.setZoom(v)
                    }

                    ValueChip { text: Number(Accessibility.zoomFactor).toFixed(2) + "×" }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                M3Button {
                    variant: "outlined"
                    size: "xs"
                    icon: "remove"
                    label: "Zoom Out"
                    onClicked: Accessibility.zoomOut()
                }
                M3Button {
                    variant: "tonal"
                    size: "xs"
                    icon: "add"
                    label: "Zoom In"
                    onClicked: Accessibility.zoomIn()
                }
                M3Button {
                    variant: "outlined"
                    size: "xs"
                    icon: "refresh"
                    label: "Reset"
                    onClicked: Accessibility.zoomReset()
                }
            }

            M3ListItem {
                objectName: "setting-item:color_filter"
                position: "middle"
                showDivider: true
                headline: "Color Filter"
                supportingText: "Screen shader for color-vision deficiencies"
                selected: root.highlightedItemId === "color_filter"
            }

            M3ConnectedButtonGroup {
                Layout.fillWidth: true
                fillWidth: true
                options: [
                    { value: "none", label: "None" },
                    { value: "deuteranopia", label: "Deuter" },
                    { value: "protanopia", label: "Protan" },
                    { value: "tritanopia", label: "Tritan" },
                    { value: "grayscale", label: "Gray" },
                    { value: "invert", label: "Invert" }
                ]
                currentValue: Accessibility.colorFilter
                onSelected: (v) => Accessibility.setColorFilter(v)
            }

            M3ListItem {
                objectName: "setting-item:font_scale"
                position: "middle"
                showDivider: true
                headline: "Font Scale"
                supportingText: "Scales shell text size"
                selected: root.highlightedItemId === "font_scale"

                RowLayout {
                    spacing: 8

                    M3Slider {
                        Layout.preferredWidth: 148
                        minValue: 0.8
                        maxValue: 1.5
                        stepSize: 0.05
                        nominalTick: (1.0 - 0.8) / 0.7
                        value: Number(Config.fontScale) || 1.0
                        showValueBubble: true
                        valueLabel: Math.round((Number(Config.fontScale) || 1.0) * 100) + "%"
                        accessibleName: "Font scale"
                        onMoved: (v) => Config.set("fontScale", v)
                    }

                    ValueChip { text: Math.round((Number(Config.fontScale) || 1.0) * 100) + "%" }
                }
            }

            M3ListItem {
                objectName: "setting-item:high_contrast"
                position: "middle"
                showDivider: true
                headline: "High Contrast"
                supportingText: "Stronger popup borders and focus outlines"
                selected: root.highlightedItemId === "high_contrast"

                ToggleSwitch {
                    checked: Config.highContrast
                    onToggled: Config.set("highContrast", !Config.highContrast)
                }
            }

            M3ListItem {
                objectName: "setting-item:reduced_motion"
                position: "middle"
                showDivider: true
                headline: "Reduced Motion"
                supportingText: "Disables shell animations and transitions"
                selected: root.highlightedItemId === "reduced_motion"

                ToggleSwitch {
                    checked: Config.reducedMotion
                    onToggled: Config.set("reducedMotion", !Config.reducedMotion)
                }
            }

            M3ListItem {
                objectName: "setting-item:cursor_size"
                position: "middle"
                showDivider: true
                headline: "Cursor Size"
                supportingText: "Size of the system cursor"
                selected: root.highlightedItemId === "cursor_size"

                RowLayout {
                    spacing: 8

                    M3Slider {
                        Layout.preferredWidth: 148
                        minValue: 12
                        maxValue: 72
                        stepSize: 4
                        value: Accessibility.cursorSize
                        showValueBubble: true
                        valueLabel: Accessibility.cursorSize + "px"
                        accessibleName: "Cursor size"
                        onMoved: (v) => Accessibility.setCursorSize(v)
                    }

                    ValueChip { text: Accessibility.cursorSize + "px" }
                }
            }

            M3ListItem {
                objectName: "setting-item:shake_cursor"
                position: "last"
                headline: "Shake to Locate Cursor"
                supportingText: "Shake the mouse side-to-side to briefly enlarge the cursor"
                selected: root.highlightedItemId === "shake_cursor"

                ToggleSwitch {
                    checked: Accessibility.shakeCursorEnabled
                    onToggled: Accessibility.toggleShakeCursor()
                }
            }
        }
    }

    // =========================================================================
    // HEARING
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "HEARING" }

        M3Card {
            variant: "outlined"
            padding: 16
            spacing: 10

            M3ListItem {
                objectName: "setting-item:mono_audio"
                position: "first"
                showDivider: true
                headline: "Mono Audio"
                supportingText: "Downmix output to a single channel (dshell_mono sink)"
                selected: root.highlightedItemId === "mono_audio"

                ToggleSwitch {
                    checked: Accessibility.monoAudioEnabled
                    onToggled: Accessibility.toggleMonoAudio()
                }
            }

            M3ListItem {
                objectName: "setting-item:visual_flash"
                position: "last"
                headline: "Visual Flash"
                supportingText: "Notice: browsers and media apps handle their own alert flashes — the shell does not synthesize screen flashes for sounds."
                selected: root.highlightedItemId === "visual_flash"

                ValueChip { text: "Info" }
            }
        }
    }

    // =========================================================================
    // MOTOR
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "MOTOR" }

        M3Card {
            variant: "outlined"
            padding: 16
            spacing: 10

            M3ListItem {
                objectName: "setting-item:repeat_rate"
                position: "first"
                showDivider: true
                headline: "Key Repeat Rate"
                supportingText: "Characters per second when holding a key"
                selected: root.highlightedItemId === "repeat_rate"

                RowLayout {
                    spacing: 8

                    M3Slider {
                        Layout.preferredWidth: 148
                        minValue: 10
                        maxValue: 80
                        stepSize: 5
                        value: Number(HyprSettings.repeatRate) || 25
                        showValueBubble: true
                        valueLabel: Math.round(Number(HyprSettings.repeatRate) || 25) + "/s"
                        accessibleName: "Key repeat rate"
                        onMoved: (v) => HyprSettings.setHypr("input.repeat_rate", Math.round(v), "Repeat Speed")
                    }

                    ValueChip { text: Math.round(Number(HyprSettings.repeatRate) || 25) + "/s" }
                }
            }

            M3ListItem {
                objectName: "setting-item:repeat_delay"
                position: "last"
                headline: "Key Repeat Delay"
                supportingText: "Milliseconds before a held key begins repeating"
                selected: root.highlightedItemId === "repeat_delay"

                RowLayout {
                    spacing: 8

                    M3Slider {
                        Layout.preferredWidth: 148
                        minValue: 150
                        maxValue: 1000
                        stepSize: 50
                        value: Number(HyprSettings.repeatDelay) || 600
                        showValueBubble: true
                        valueLabel: Math.round(Number(HyprSettings.repeatDelay) || 600) + "ms"
                        accessibleName: "Key repeat delay"
                        onMoved: (v) => HyprSettings.setHypr("input.repeat_delay", Math.round(v), "Repeat Delay")
                    }

                    ValueChip { text: Math.round(Number(HyprSettings.repeatDelay) || 600) + "ms" }
                }
            }
        }
    }

    // =========================================================================
    // SCREEN READER
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "SCREEN READER" }

        M3Card {
            variant: "outlined"
            padding: 16
            spacing: 10

            M3ListItem {
                objectName: "setting-item:atspi"
                position: "first"
                showDivider: true
                headline: "AT-SPI Accessibility Bridge"
                supportingText: "Enables assistive technology (NO_AT_BRIDGE=0, QT_ACCESSIBILITY=1). Requires a session restart to take effect."
                selected: root.highlightedItemId === "atspi"

                ToggleSwitch {
                    checked: Accessibility.atSpiEnabled
                    onToggled: Accessibility.setAtSpiEnabled(!Accessibility.atSpiEnabled)
                }
            }

            M3ListItem {
                objectName: "setting-item:orca"
                position: "last"
                headline: "Orca Screen Reader"
                supportingText: root.orcaStatusText
                selected: root.highlightedItemId === "orca"

                M3Button {
                    variant: "tonal"
                    size: "xs"
                    icon: Accessibility.orcaRunning ? "pause_circle" : "play_arrow"
                    label: Accessibility.orcaRunning ? "Stop Orca" : "Launch Orca"
                    enabled: Accessibility.orcaInstalled
                    onClicked: Accessibility.toggleOrca()
                }
            }

            Text {
                visible: !Accessibility.orcaInstalled
                Layout.fillWidth: true
                text: "Orca is not installed. Install it with:  sudo pacman -S orca"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
            }
        }
    }
}
