import QtQuick
import QtQuick.Layouts
import "SettingsCatalog.js" as Cat
import "../popups"
import ".."

// Base UI Segmented List preference row inside a preference group.
// Outer corners of a group use Theme.listOuterRadius; inner corners use Theme.listInnerRadius (4px) w/ 2px gap.
Rectangle {
    id: row

    required property var itemData
    required property var currentValue
    property bool modified: false
    property bool highlighted: false
    property bool showDivider: true
    property string listPosition: "single" // "single" | "first" | "middle" | "last"

    objectName: "setting-item:" + String(row.itemData && row.itemData.id ? row.itemData.id : "")

    signal valueChanged(var newValue)
    signal stepped(int delta)
    signal resetRequested()

    implicitHeight: contentCol.implicitHeight + 24
    radius: Theme.cardRadius
    color: Theme.cardBg
    border.width: row.highlighted ? 2 : 1
    border.color: row.highlighted ? Theme.primary : Theme.stroke2
    clip: true

    // State layer
    Rectangle {
        anchors.fill: parent
        color: row.highlighted
            ? Theme.alpha(Theme.primary, 0.14)
            : (rowHover.hovered ? Theme.subtleBgHover : "transparent")
    }

    HoverHandler { id: rowHover }

    // Bottom hairline separator hidden when segmented list gap is used
    Rectangle {
        visible: false
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        height: 1
        color: Theme.alpha(Theme.outline_variant, 0.7)
    }

    ColumnLayout {
        id: contentCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 14

            // Left: Title + optional modified indicator + supporting description
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: row.itemData.title
                        color: Theme.fg1
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        Layout.fillWidth: !row.modified
                    }

                    Rectangle {
                        visible: row.modified
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: Theme.shapeFull
                        color: Theme.primary
                    }

                    Item {
                        visible: row.modified
                        Layout.fillWidth: true
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: row.itemData.desc
                    color: Theme.fg3
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }

            // Per-row reset button (only when Hyprland override is active)
            BaseIconButton {
                visible: row.modified
                icon: "undo"
                variant: "outlined"
                buttonSize: 28
                iconSize: Theme.sf(13)
                accessibleName: "Reset " + row.itemData.title
                onClicked: row.resetRequested()
            }

            // ---- BOOL CONTROL (Base UI Switch) ----
            BaseSwitch {
                visible: row.itemData.kind === "bool"
                checked: !!row.currentValue
                onToggled: row.valueChanged(!row.currentValue)
            }

            // ---- INT / FLOAT CONTROL (Slider + Monospace Value Readout) ----
            RowLayout {
                visible: row.itemData.kind === "int" || row.itemData.kind === "float"
                spacing: 10

                BaseSlider {
                    Layout.preferredWidth: 136
                    Layout.preferredHeight: 28
                    value: Number(row.currentValue) || 0
                    minValue: Number(row.itemData.min) || 0
                    maxValue: Number(row.itemData.max) || 1
                    stepSize: Number(row.itemData.step) || 1
                    showValueBubble: true
                    valueLabel: Cat.formatValue(row.itemData, row.currentValue)
                    accessibleName: row.itemData.title
                    onMoved: (v) => {
                        const out = row.itemData.kind === "int" ? Math.round(v) : (Math.round(v * 1000) / 1000);
                        row.valueChanged(out);
                    }
                }

                Rectangle {
                    Layout.preferredWidth: Math.max(48, valPillTxt.implicitWidth + 14)
                    Layout.preferredHeight: 26
                    radius: Theme.controlRadius
                    color: Theme.bg6
                    border.width: 1
                    border.color: Theme.stroke2

                    Text {
                        id: valPillTxt
                        anchors.centerIn: parent
                        text: Cat.formatValue(row.itemData, row.currentValue)
                        color: Theme.fg1
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                    }
                }
            }

            // ---- CHOICE DROPDOWN (Base UI Select field for long/option-heavy choices) ----
            BaseDropdown {
                visible: row.itemData.kind === "choice" && !!row.itemData.dropdown
                Layout.preferredWidth: Math.max(150, Math.round(164 * Config.fontScale))
                controlHeight: 30
                options: row.itemData.kind === "choice" ? (row.itemData.choices || []) : []
                currentValue: row.currentValue
                accessibleName: row.itemData.title
                onSelected: (v) => row.valueChanged(v)
            }

            // ---- CHOICE SEGMENTED CONTROL (Base UI Connected Button Group) ----
            BaseConnectedButtonGroup {
                visible: row.itemData.kind === "choice" && !row.itemData.dropdown
                options: row.itemData.kind === "choice" ? row.itemData.choices : []
                currentValue: row.currentValue
                buttonHeight: 30
                horizontalPadding: 12
                onSelected: (v) => row.valueChanged(v)
            }
        }

        // ---- STRING PRESETS (Base UI Filter Chips) + CUSTOM TEXT FIELD (BaseTextField) ----
        RowLayout {
            visible: row.itemData.kind === "string"
            Layout.fillWidth: true
            spacing: 8

            Flow {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: row.itemData.kind === "string" ? (row.itemData.presets || []) : []
                    delegate: BaseChip {
                        required property string modelData
                        variant: "filter"
                        label: modelData.length > 0 ? modelData : "none"
                        selected: String(row.currentValue || "") === modelData
                        chipHeight: 28
                        onClicked: row.valueChanged(modelData)
                    }
                }
            }

            BaseTextField {
                Layout.fillWidth: false
                Layout.preferredWidth: 150
                fieldHeight: 32
                variant: "outlined"
                placeholder: "Custom…"
                text: String(row.currentValue || "")
                onEditingDone: {
                    if (text !== String(row.currentValue || "")) {
                        row.valueChanged(text.trim());
                    }
                }
                onAccepted: {
                    if (text !== String(row.currentValue || "")) {
                        row.valueChanged(text.trim());
                    }
                }
            }
        }
    }
}
