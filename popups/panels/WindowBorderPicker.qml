import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable window border customization for Quick Appearance, standalone Appearance
// and Layout & Snap. "Match theme" delegates to Hyprland's colors.lua; custom mode
// persists a chosen active color plus a dimmed inactive border.
ColumnLayout {
    id: root

    readonly property string currentHex: HyprSettings.normalizeHexColor(Config.borderColor, "#7d8e82")
    readonly property string effectiveActiveHex: Config.borderMatchTheme
        ? HyprSettings.normalizeHexColor(String(Theme.color4), "#7d8e82")
        : currentHex
    readonly property string effectiveInactiveHex: Config.borderMatchTheme
        ? HyprSettings.normalizeHexColor(String(Theme.color0), "#0a0a0a")
        : HyprSettings.dimHexColor(currentHex, 0.45)
    readonly property var swatches: [
        "#7d8e82", "#4688df", "#22c55e", "#f5a623",
        "#ef4444", "#e11d48", "#a855f7", "#ec4899",
        "#06b6d4", "#ffffff", "#a1a1aa", "#0a0a0a"
    ]

    Layout.fillWidth: true
    spacing: Theme.listGap

    function applyHexColor(raw) {
        const cleaned = String(raw || "").trim().replace(/^#/, "").replace(/^0x/i, "");
        let hex = "";
        if (/^[0-9a-fA-F]{3}$/.test(cleaned)) {
            hex = "#" + cleaned.charAt(0) + cleaned.charAt(0)
                + cleaned.charAt(1) + cleaned.charAt(1)
                + cleaned.charAt(2) + cleaned.charAt(2);
        } else if (/^[0-9a-fA-F]{6}$/.test(cleaned)) {
            hex = "#" + cleaned;
        } else {
            hexField.text = root.currentHex;
            return;
        }
        hex = hex.toLowerCase();
        hexField.text = hex;
        if (hex !== root.currentHex) {
            HyprSettings.setConfig("borderColor", hex, "Window border color");
        }
    }

    BaseListItem {
        id: matchRow
        position: root.customVisible ? "first" : "single"
        showDivider: root.customVisible
        headline: "Match border color to theme"
        supportingText: Config.borderMatchTheme
            ? "Active and inactive borders follow the current theme colors"
            : "Use a custom active window border color"
        leadingIcon: "pipette"
        interactive: true
        onClicked: HyprSettings.setConfig("borderMatchTheme", !Config.borderMatchTheme, "Match border color to theme")

        BaseSwitch {
            checked: Config.borderMatchTheme
            Accessible.role: Accessible.CheckBox
            Accessible.name: "Match border color to theme"
            onToggled: HyprSettings.setConfig("borderMatchTheme", !Config.borderMatchTheme, "Match border color to theme")
        }
    }

    readonly property bool customVisible: !Config.borderMatchTheme

    BaseCard {
        visible: root.customVisible
        Layout.fillWidth: true
        variant: "outlined"
        padding: 14
        spacing: 12

        // Active / inactive live preview
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 84
                Layout.preferredHeight: 32
                color: Theme.surface
                border.width: 3
                border.color: root.effectiveActiveHex

                Text {
                    anchors.centerIn: parent
                    text: "Active"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.bold: true
                }
            }

            Rectangle {
                Layout.preferredWidth: 84
                Layout.preferredHeight: 32
                color: Theme.surface
                border.width: 3
                border.color: root.effectiveInactiveHex

                Text {
                    anchors.centerIn: parent
                    text: "Inactive"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                }
            }

            Text {
                Layout.fillWidth: true
                text: root.currentHex.toUpperCase()
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
            }
        }

        // Preset color swatches
        Flow {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: root.swatches

                delegate: Rectangle {
                    id: swatch
                    required property string modelData
                    readonly property bool selected: swatch.modelData.toLowerCase() === root.currentHex.toLowerCase()

                    width: 28
                    height: 28
                    radius: Theme.controlRadius
                    color: swatch.modelData
                    border.width: swatch.selected ? 2 : 1
                    border.color: swatch.selected ? Theme.foreground : Theme.outline_variant

                    Rectangle {
                        visible: swatch.selected
                        anchors.centerIn: parent
                        width: 8
                        height: 8
                        color: {
                            const c = Qt.color(swatch.modelData);
                            return (c.r * 0.299 + c.g * 0.587 + c.b * 0.114) > 0.65 ? "#0a0a0a" : "#fafafa";
                        }
                    }

                    MouseArea {
                        id: swatchM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            hexField.text = swatch.modelData;
                            HyprSettings.setConfig("borderColor", swatch.modelData, "Window border color");
                        }
                    }
                }
            }
        }

        // Custom hex field + apply
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            BaseTextField {
                id: hexField
                Layout.fillWidth: true
                fieldHeight: 34
                leadingIcon: "palette"
                placeholder: "#RRGGBB"
                text: root.currentHex
                onEditingDone: root.applyHexColor(hexField.text)
                onAccepted: root.applyHexColor(hexField.text)
            }

            BaseButton {
                variant: "tonal"
                size: "sm"
                label: "Apply"
                onClicked: root.applyHexColor(hexField.text)
            }
        }

        Text {
            Layout.fillWidth: true
            text: "Inactive borders use a dimmed version of this color. Matching the theme lets borders update when the palette changes."
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            wrapMode: Text.WordWrap
        }
    }

    Connections {
        target: root
        function onCurrentHexChanged() {
            if (!hexField.inputItem.activeFocus) hexField.text = root.currentHex;
        }
    }
}
