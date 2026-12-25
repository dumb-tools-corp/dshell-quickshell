import QtQuick
import QtQuick.Layouts
import "SettingsCatalog.js" as Cat
import "../popups"
import ".."

// Material 3 Expressive Segmented List preference row inside a preference group.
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

    readonly property int _outerR: Theme.listOuterRadius
    readonly property int _innerR: Theme.listInnerRadius
    readonly property int _topR: (listPosition === "single" || listPosition === "first") ? _outerR : _innerR
    readonly property int _botR: (listPosition === "single" || listPosition === "last") ? _outerR : _innerR

    implicitHeight: contentCol.implicitHeight + 24
    topLeftRadius: _topR
    topRightRadius: _topR
    bottomLeftRadius: _botR
    bottomRightRadius: _botR
    color: Theme.surfaceContainer
    border.width: row.highlighted ? 2 : (Theme.expressive ? 0 : 1)
    border.color: row.highlighted ? Theme.primary : Theme.outline_variant
    clip: true

    Behavior on topLeftRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }
    Behavior on topRightRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }
    Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }
    Behavior on bottomRightRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }

    // M3 State layer
    Rectangle {
        anchors.fill: parent
        topLeftRadius: parent.topLeftRadius
        topRightRadius: parent.topRightRadius
        bottomLeftRadius: parent.bottomLeftRadius
        bottomRightRadius: parent.bottomRightRadius
        color: row.highlighted
            ? Theme.alpha(Theme.primary, 0.14)
            : Theme.stateLayer(Theme.foreground, rowHover.hovered, false, false)
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }

    HoverHandler { id: rowHover }

    // Bottom hairline separator ONLY in 0px Brutalist mode
    Rectangle {
        visible: row.showDivider && !Theme.expressive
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
                        color: Theme.foreground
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
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }

            // Per-row reset button (only when Hyprland override is active)
            M3IconButton {
                visible: row.modified
                icon: "undo"
                variant: "outlined"
                buttonSize: 28
                iconSize: Theme.sf(13)
                accessibleName: "Reset " + row.itemData.title
                onClicked: row.resetRequested()
            }

            // ---- BOOL CONTROL (M3 Expressive Switch) ----
            ToggleSwitch {
                visible: row.itemData.kind === "bool"
                checked: !!row.currentValue
                onToggled: row.valueChanged(!row.currentValue)
            }

            // ---- INT / FLOAT CONTROL (M3 Expressive Slider + Value Pill + Stepper Icon Buttons) ----
            RowLayout {
                visible: row.itemData.kind === "int" || row.itemData.kind === "float"
                spacing: 6

                M3IconButton {
                    icon: "remove"
                    variant: "tonal"
                    buttonSize: 28
                    iconSize: Theme.sf(14)
                    accessibleName: "Decrease " + row.itemData.title
                    onClicked: row.stepped(-1)
                }

                M3Slider {
                    Layout.preferredWidth: Theme.expressive ? 104 : 92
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
                    Layout.preferredWidth: Math.max(46, valPillTxt.implicitWidth + 14)
                    Layout.preferredHeight: 26
                    radius: Theme.radiusPill
                    color: Theme.surfaceContainerHigh
                    border.width: Theme.expressive ? 0 : 1
                    border.color: Theme.outline_variant

                    Text {
                        id: valPillTxt
                        anchors.centerIn: parent
                        text: Cat.formatValue(row.itemData, row.currentValue)
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                    }
                }

                M3IconButton {
                    icon: "add"
                    variant: "tonal"
                    buttonSize: 28
                    iconSize: Theme.sf(14)
                    accessibleName: "Increase " + row.itemData.title
                    onClicked: row.stepped(1)
                }
            }

            // ---- CHOICE DROPDOWN (M3 Select field for long/option-heavy choices) ----
            M3Dropdown {
                visible: row.itemData.kind === "choice" && !!row.itemData.dropdown
                Layout.preferredWidth: Math.max(150, Math.round(164 * Config.fontScale))
                controlHeight: 30
                options: row.itemData.kind === "choice" ? (row.itemData.choices || []) : []
                currentValue: row.currentValue
                accessibleName: row.itemData.title
                onSelected: (v) => row.valueChanged(v)
            }

            // ---- CHOICE SEGMENTED CONTROL (M3 Expressive Connected Button Group) ----
            M3ConnectedButtonGroup {
                visible: row.itemData.kind === "choice" && !row.itemData.dropdown
                options: row.itemData.kind === "choice" ? row.itemData.choices : []
                currentValue: row.currentValue
                buttonHeight: 30
                horizontalPadding: 12
                onSelected: (v) => row.valueChanged(v)
            }
        }

        // ---- STRING PRESETS (M3 Filter Chips) + CUSTOM TEXT FIELD (M3TextField) ----
        RowLayout {
            visible: row.itemData.kind === "string"
            Layout.fillWidth: true
            spacing: 8

            Flow {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: row.itemData.kind === "string" ? (row.itemData.presets || []) : []
                    delegate: M3Chip {
                        required property string modelData
                        variant: "filter"
                        label: modelData.length > 0 ? modelData : "none"
                        selected: String(row.currentValue || "") === modelData
                        chipHeight: 28
                        onClicked: row.valueChanged(modelData)
                    }
                }
            }

            M3TextField {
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
