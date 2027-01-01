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

    spacing: Theme.spaceM

    // Quick Sliders Deck: Output Volume (+ Audio detail) & Brightness (+ Display detail)
    BaseCard {
        Layout.fillWidth: true
        padding: Theme.spaceMNudge
        spacing: Theme.spaceSNudge

        ColumnLayout {
            id: slidersCol
            Layout.fillWidth: true
            spacing: Theme.spaceSNudge

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spaceXS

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

                BaseIconButton {
                    id: audioDetailBtn
                    icon: "chevron-right"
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

            BaseDivider {
                visible: Brightness.available
                Layout.fillWidth: true
                Layout.rightMargin: Theme.spaceXS
                subtle: true
            }

            RowLayout {
                visible: Brightness.available
                Layout.fillWidth: true
                spacing: Theme.spaceXS

                QsSlider {
                    id: brightnessSlider
                    showFocusRing: slidersRoot.keyboardNavActive
                    accessibleName: "Display brightness"
                    glyph: Brightness.percent <= 30 ? "sun-dim" : (Brightness.percent <= 70 ? "sun-medium" : "sun")
                    value: Brightness.percent / 100.0
                    onGlyphClicked: Brightness.set(Brightness.percent <= 25 ? 80 : 25)
                    onMoved: (v) => Brightness.set(Math.max(1, Math.round(v * 100)))
                    KeyNavigation.up: outputSlider
                    KeyNavigation.down: slidersRoot.downTarget
                }

                BaseIconButton {
                    id: dispDetailBtn
                    icon: "chevron-right"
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
        spacing: Theme.spaceSNudge

        BaseDivider {}
        BaseSectionLabel { title: "REMOVABLE DRIVES" }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.listGap

            Repeater {
                model: slidersRoot.usbDrives
                delegate: BaseListItem {
                    id: uRow
                    required property var modelData
                    required property int index
                    readonly property int n: slidersRoot.usbDrives.length
                    position: n <= 1 ? "single" : (index === 0 ? "first" : (index === n - 1 ? "last" : "middle"))
                    padX: Theme.spaceM
                    padY: Theme.spaceS
                    leadingIcon: "usb"
                    headline: uRow.modelData.label
                    supportingText: uRow.modelData.size

                    BaseButton {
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

                    BaseButton {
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
