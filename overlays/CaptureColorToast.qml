import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

// Sleek bottom-right Color Picker (Eyedropper) result popover.
// Displays the picked swatch, click-to-copy #HEX / rgb() / oklch() values,
// recent swatches history, and a 1-click "Pick Again" trigger.
PanelWindow {
    id: colorWin

    property var targetScreen: null
    property var pickedColor: ({ hex: "#FFFFFF", rgb: "rgb(255, 255, 255)", oklch: "oklch(100% 0 0)" })
    property var recentColors: []

    signal copyRequested(string value, string label)
    signal selectSwatch(var entry)
    signal pickAgainRequested()
    signal dismissed()
    signal hoverChanged(bool hovered)

    screen: targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    anchors { top: true; right: true }
    margins.top: Theme.barHeight + Theme.barMargin + Theme.popupGapTop
    margins.right: Theme.popupGapRight
    implicitWidth: 308
    implicitHeight: col.implicitHeight + 22
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-color-toast"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    HoverHandler {
        onHoveredChanged: colorWin.hoverChanged(hovered)
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: Theme.popupRadius
        color: Theme.alpha(Theme.surface, 0.96)
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor
        opacity: 0
        scale: 0.96

        ParallelAnimation {
            id: toastEnterAnim
            NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: Theme.motionDefaultEffectsDuration; easing.type: Easing.OutCubic }
            NumberAnimation { target: card; property: "scale"; from: 0.95; to: 1.0; duration: Theme.motionDefaultSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionDefaultOvershoot * 0.5 }
        }

        Component.onCompleted: toastEnterAnim.start()

        // Clicking anywhere outside dedicated buttons dismisses the toast.
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: colorWin.dismissed()
        }

        ColumnLayout {
            id: col
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: 11
            spacing: 8

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Row {
                    Layout.fillWidth: true
                    spacing: Theme.spaceXS

                    BaseIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "pipette"
                        size: Theme.sf(13)
                        color: Theme.foreground
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Color Picked"
                        color: Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                    }
                }
                BaseButton {
                    variant: "tonal"
                    size: "xs"
                    icon: "pipette"
                    label: "Pick"
                    accessibleName: "Pick another color"
                    onClicked: colorWin.pickAgainRequested()
                }
                BaseIconButton {
                    icon: "x"
                    variant: "standard"
                    buttonSize: 24
                    iconSize: Theme.sf(13)
                    accessibleName: "Dismiss color picker toast"
                    onClicked: colorWin.dismissed()
                }
            }

            // Large swatch + format rows
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 56
                    Layout.preferredHeight: 82
                    radius: Theme.shapeMedium
                    color: String(colorWin.pickedColor.hex || "#888888")
                    border.width: 1
                    border.color: Theme.outline
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: [
                            { tag: "HEX",   val: String(colorWin.pickedColor.hex || "") },
                            { tag: "RGB",   val: String(colorWin.pickedColor.rgb || "") },
                            { tag: "OKLCH", val: String(colorWin.pickedColor.oklch || "") }
                        ]
                        delegate: Rectangle {
                            id: fmtRow
                            required property var modelData
                            Layout.fillWidth: true
                            height: 24
                            radius: Theme.windowRounding
                            color: fM.containsMouse ? Theme.alpha(Theme.primary, 0.20) : Theme.alpha(Theme.surface_variant, 0.72)
                            border.width: 1
                            border.color: fM.containsMouse ? Theme.primary : Theme.outline_variant

                            Accessible.role: Accessible.Button
                            Accessible.name: "Copy " + modelData.tag + " color value"

                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 7; anchors.rightMargin: 7; spacing: 6
                                Text {
                                    text: fmtRow.modelData.tag
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Theme.fontSizeSmall - 2); font.bold: true
                                    Layout.preferredWidth: 36
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: fmtRow.modelData.val
                                    elide: Text.ElideRight
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1); font.bold: true
                                }
                                Text {
                                    text: Theme.icon("copy")
                                    color: fM.containsMouse ? Theme.primary : Theme.outline
                                    font.family: Theme.iconFontFor("copy"); font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                                }
                            }

                            MouseArea {
                                id: fM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: colorWin.copyRequested(fmtRow.modelData.val, fmtRow.modelData.tag)
                            }
                        }
                    }
                }
            }

            // Recent swatches strip
            ColumnLayout {
                visible: colorWin.recentColors && colorWin.recentColors.length > 0
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: "RECENT SWATCHES"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                }

                Row {
                    spacing: 5
                    Repeater {
                        model: colorWin.recentColors ? colorWin.recentColors.slice(0, 10) : []
                        delegate: Rectangle {
                            id: sw
                            required property var modelData
                            readonly property bool active: String(modelData.hex || "") === String(colorWin.pickedColor.hex || "")
                            width: 22; height: 22; radius: Theme.windowRounding
                            color: String(modelData.hex || "#888888")
                            border.width: active ? 2 : 1
                            border.color: active ? Theme.primary : Theme.outline
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    colorWin.selectSwatch(sw.modelData);
                                    colorWin.copyRequested(String(sw.modelData.hex || ""), "HEX");
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
