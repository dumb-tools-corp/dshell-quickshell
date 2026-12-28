import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

// Quick Sliders (Output Volume, Brightness) and Removable USB Drives strip for SettingsPopup.
ColumnLayout {
    id: slidersRoot

    required property bool keyboardNavActive
    required property var usbDrives
    property Item upSliderTarget: null
    property Item upAudioDetailTarget: null
    property Item downTarget: null

    readonly property alias outputSliderItem: outputSlider
    readonly property alias audioDetailBtnItem: audioDetailBtn

    signal openViewRequested(string name)
    signal clearKeyboardNavRequested()
    signal dismissRequested()
    signal ejectDriveRequested(var drive)

    spacing: 12

    // Quick Sliders Deck: Output Volume (+ Audio detail) & Brightness (+ Display detail)
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: slidersCol.implicitHeight + 16
        radius: Theme.cardRadius
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.outline_variant

        ColumnLayout {
            id: slidersCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 10
            anchors.rightMargin: 6
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                QsSlider {
                    id: outputSlider
                    showFocusRing: slidersRoot.keyboardNavActive
                    accessibleName: "Output volume"
                    glyph: Audio.volumeIcon
                    value: Audio.sinkVolume
                    maxValue: Audio.maxVolume
                    muted: Audio.sinkMuted
                    onGlyphClicked: Audio.toggleNodeMute(Audio.sink)
                    onMoved: (v) => Audio.setNodeVolume(Audio.sink, v)
                    KeyNavigation.up: slidersRoot.upSliderTarget
                    KeyNavigation.down: brightnessSlider.visible ? brightnessSlider : slidersRoot.downTarget
                }

                M3IconButton {
                    id: audioDetailBtn
                    icon: "chevron_right"
                    variant: "standard"
                    buttonSize: 28
                    iconSize: Theme.sf(15)
                    showFocusRing: slidersRoot.keyboardNavActive
                    accessibleName: "Audio settings"
                    KeyNavigation.left: outputSlider
                    KeyNavigation.up: slidersRoot.upAudioDetailTarget
                    KeyNavigation.down: brightnessSlider.visible ? dispDetailBtn : slidersRoot.downTarget
                    onClicked: {
                        slidersRoot.clearKeyboardNavRequested();
                        slidersRoot.openViewRequested("audio");
                    }
                }
            }

            Rectangle {
                visible: Brightness.available
                Layout.fillWidth: true
                Layout.rightMargin: 4
                Layout.preferredHeight: 1
                color: Theme.alpha(Theme.outline_variant, 0.7)
            }

            RowLayout {
                visible: Brightness.available
                Layout.fillWidth: true
                spacing: 4

                QsSlider {
                    id: brightnessSlider
                    showFocusRing: slidersRoot.keyboardNavActive
                    accessibleName: "Display brightness"
                    glyph: Brightness.percent <= 30 ? "󰃞" : (Brightness.percent <= 70 ? "󰃟" : "󰃠")
                    value: Brightness.percent / 100.0
                    onGlyphClicked: Brightness.set(Brightness.percent <= 25 ? 80 : 25)
                    onMoved: (v) => Brightness.set(Math.max(1, Math.round(v * 100)))
                    KeyNavigation.up: outputSlider
                    KeyNavigation.down: slidersRoot.downTarget
                }

                M3IconButton {
                    id: dispDetailBtn
                    icon: "chevron_right"
                    variant: "standard"
                    buttonSize: 28
                    iconSize: Theme.sf(15)
                    showFocusRing: slidersRoot.keyboardNavActive
                    accessibleName: "Display settings"
                    KeyNavigation.left: brightnessSlider
                    KeyNavigation.up: audioDetailBtn
                    KeyNavigation.down: slidersRoot.downTarget
                    onClicked: {
                        slidersRoot.clearKeyboardNavRequested();
                        slidersRoot.openViewRequested("display");
                    }
                }
            }
        }
    }

    // Removable USB Drives strip (shown only when mounted)
    ColumnLayout {
        visible: slidersRoot.usbDrives.length > 0
        Layout.fillWidth: true
        spacing: 6

        Divider {}
        SectionLabel { title: "REMOVABLE DRIVES" }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.listGap

            Repeater {
                model: slidersRoot.usbDrives
                delegate: M3ListItem {
                    id: uRow
                    required property var modelData
                    required property int index
                    readonly property int n: slidersRoot.usbDrives.length
                    position: n <= 1 ? "single" : (index === 0 ? "first" : (index === n - 1 ? "last" : "middle"))
                    padX: 12
                    padY: 8
                    leadingIcon: "usb"
                    headline: uRow.modelData.label
                    supportingText: uRow.modelData.size

                    M3Button {
                        variant: "tonal"
                        size: "xs"
                        label: "Open"
                        accessibleName: "Open " + uRow.modelData.label
                        onClicked: {
                            slidersRoot.clearKeyboardNavRequested();
                            slidersRoot.dismissRequested();
                            Quickshell.execDetached(["xdg-open", uRow.modelData.mount]);
                        }
                    }

                    M3Button {
                        variant: "danger"
                        size: "xs"
                        label: "Eject"
                        accessibleName: "Eject " + uRow.modelData.label
                        onClicked: {
                            slidersRoot.clearKeyboardNavRequested();
                            slidersRoot.ejectDriveRequested(uRow.modelData);
                        }
                    }
                }
            }
        }
    }
}
