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

    // Quick Sliders: Output Volume (+ Audio detail), Brightness (+ Display detail)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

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

            Rectangle {
                id: audioDetailBtn
                readonly property bool focusRing: activeFocus && slidersRoot.keyboardNavActive
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: "Audio settings"
                width: 24
                height: 30
                radius: Config.cornerRadius
                color: (audioDetailMouse.containsMouse || focusRing) ? Theme.surface_variant : "transparent"
                border.width: focusRing ? 2 : 0
                border.color: Theme.primary

                Keys.onReturnPressed: slidersRoot.openViewRequested("audio")
                Keys.onSpacePressed: slidersRoot.openViewRequested("audio")
                KeyNavigation.left: outputSlider
                KeyNavigation.up: slidersRoot.upAudioDetailTarget
                KeyNavigation.down: brightnessSlider.visible ? dispDetailBtn : slidersRoot.downTarget

                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("󰅂")
                    font.family: Theme.iconFontFor("󰅂")
                    font.pixelSize: Theme.fontSize
                    color: audioDetailBtn.focusRing ? Theme.primary : Theme.on_surface_variant
                }
                MouseArea {
                    id: audioDetailMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        slidersRoot.clearKeyboardNavRequested();
                        slidersRoot.openViewRequested("audio");
                    }
                }
            }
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

            Rectangle {
                id: dispDetailBtn
                readonly property bool focusRing: activeFocus && slidersRoot.keyboardNavActive
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: "Display settings"
                width: 24
                height: 30
                radius: Config.cornerRadius
                color: (dispDetailMouse.containsMouse || focusRing) ? Theme.surface_variant : "transparent"
                border.width: focusRing ? 2 : 0
                border.color: Theme.primary

                Keys.onReturnPressed: slidersRoot.openViewRequested("display")
                Keys.onSpacePressed: slidersRoot.openViewRequested("display")
                KeyNavigation.left: brightnessSlider
                KeyNavigation.up: audioDetailBtn
                KeyNavigation.down: slidersRoot.downTarget

                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("󰅂")
                    font.family: Theme.iconFontFor("󰅂")
                    font.pixelSize: Theme.fontSize
                    color: dispDetailBtn.focusRing ? Theme.primary : Theme.on_surface_variant
                }
                MouseArea {
                    id: dispDetailMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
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

        Repeater {
            model: slidersRoot.usbDrives
            delegate: Rectangle {
                id: uRow
                required property var modelData
                Layout.fillWidth: true
                height: 36
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.surface_variant, 0.65)
                border.width: 1
                border.color: Theme.outline_variant

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 6
                    spacing: 8

                    Text { text: Theme.icon("󱊟"); color: Theme.primary; font.family: Theme.iconFontFor("󱊟"); font.pixelSize: Math.max(11, Math.round(14 * Config.fontScale)) }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text { Layout.fillWidth: true; text: uRow.modelData.label; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale)); font.bold: true }
                        Text { text: uRow.modelData.size; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale)) }
                    }
                    Rectangle {
                        id: usbOpenBtn
                        readonly property bool focusRing: activeFocus && slidersRoot.keyboardNavActive
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: "Open " + uRow.modelData.label
                        width: 44; height: 22; radius: Config.cornerRadius
                        color: (opM.containsMouse || focusRing) ? Theme.surface : "transparent"
                        border.width: focusRing ? 2 : 1; border.color: focusRing ? Theme.primary : Theme.outline_variant
                        Keys.onReturnPressed: { slidersRoot.dismissRequested(); Quickshell.execDetached(["xdg-open", uRow.modelData.mount]); }
                        Keys.onSpacePressed: { slidersRoot.dismissRequested(); Quickshell.execDetached(["xdg-open", uRow.modelData.mount]); }
                        KeyNavigation.right: usbEjectBtn
                        Text { anchors.centerIn: parent; text: "Open"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale)) }
                        MouseArea { id: opM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { slidersRoot.clearKeyboardNavRequested(); slidersRoot.dismissRequested(); Quickshell.execDetached(["xdg-open", uRow.modelData.mount]); } }
                    }
                    Rectangle {
                        id: usbEjectBtn
                        readonly property bool focusRing: activeFocus && slidersRoot.keyboardNavActive
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: "Eject " + uRow.modelData.label
                        width: 46; height: 22; radius: Config.cornerRadius
                        color: (ejM.containsMouse || focusRing) ? Theme.error : Theme.alpha(Theme.error, 0.16)
                        border.width: focusRing ? 2 : 1; border.color: focusRing ? Theme.primary : Theme.alpha(Theme.error, 0.5)
                        Keys.onReturnPressed: slidersRoot.ejectDriveRequested(uRow.modelData)
                        Keys.onSpacePressed: slidersRoot.ejectDriveRequested(uRow.modelData)
                        KeyNavigation.left: usbOpenBtn
                        Text { anchors.centerIn: parent; text: "Eject"; color: (ejM.containsMouse || usbEjectBtn.focusRing) ? Theme.on_error : Theme.error; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale)); font.bold: true }
                        MouseArea { id: ejM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { slidersRoot.clearKeyboardNavRequested(); slidersRoot.ejectDriveRequested(uRow.modelData); } }
                    }
                }
            }
        }
    }
}
