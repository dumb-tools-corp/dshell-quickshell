import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable Audio & Mixer panel shared by VolumePopup (bar) and SettingsPopup (Control Center).
ColumnLayout {
    id: root

    property bool showBack: false
    property bool active: true
    property bool profilesExpanded: false
    signal backClicked()
    signal requestDismiss()

    readonly property var captureStreams: Array.isArray(Audio.inputStreams) ? Audio.inputStreams : []
    readonly property var cardsList: Array.isArray(Audio.audioCards) ? Audio.audioCards : []

    spacing: 12

    onActiveChanged: {
        if (active && typeof Audio.refreshCards === "function") {
            Audio.refreshCards();
        }
    }
    Component.onCompleted: {
        if (active && typeof Audio.refreshCards === "function") {
            Audio.refreshCards();
        }
    }

    PanelHeader {
        showBack: root.showBack
        glyph: ""
        title: "Audio & Mixer"
        onBackClicked: root.backClicked()
    }

    Divider {}

    // ---- OUTPUT VOLUME + OVER-AMPLIFICATION + DEVICE SWITCHER
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        SectionLabel {
            title: "OUTPUT"
            detail: Audio.nodeLabel(Audio.sink, "Default Output")
        }

        QsSlider {
            accessibleName: "Output volume"
            glyph: Audio.volumeIcon
            value: Audio.sinkVolume
            maxValue: Audio.maxVolume
            muted: Audio.sinkMuted
            onGlyphClicked: Audio.toggleNodeMute(Audio.sink)
            onMoved: (v) => Audio.setNodeVolume(Audio.sink, v)
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: "Over-amplification (150%)"
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Audio.overAmplification ? Theme.foreground : Theme.on_surface_variant
            }

            ToggleSwitch {
                checked: !!Audio.overAmplification
                Accessible.name: "Over-amplification up to 150 percent"
                onToggled: Config.set("audioOverAmplification", !Audio.overAmplification)
            }
        }

        ColumnLayout {
            visible: Audio.outputDevices.length > 1
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: Audio.outputDevices
                delegate: Rectangle {
                    id: sDev
                    required property var modelData
                    readonly property bool isCur: Audio.sink && modelData && Audio.sink.id === modelData.id

                    Layout.fillWidth: true
                    height: 28
                    radius: Config.cornerRadius
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: "Output device " + Audio.nodeLabel(sDev.modelData, "Output")
                    color: isCur ? Theme.alpha(Theme.primary, 0.16) : (sdM.containsMouse ? Theme.surface_variant : "transparent")
                    border.width: 1
                    border.color: isCur ? Theme.primary : Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6
                        Text { text: Theme.icon(sDev.isCur ? "󰄬" : "󰓃"); color: sDev.isCur ? Theme.primary : Theme.outline; font.family: Theme.iconFontFor(sDev.isCur ? "󰄬" : "󰓃"); font.pixelSize: Theme.fontSizeSmall }
                        Text { Layout.fillWidth: true; text: Audio.nodeLabel(sDev.modelData, "Output"); elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale)); font.bold: sDev.isCur }
                    }

                    MouseArea {
                        id: sdM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Audio.setDefaultOutput(sDev.modelData)
                    }
                }
            }
        }
    }

    // ---- PER-APP PLAYBACK MIXER + RECORDING APPS
    AudioStreamsSection {
        captureStreams: root.captureStreams
    }

    Divider { visible: !!Audio.source }

    // ---- INPUT (MICROPHONE) + DEVICE SWITCHER
    ColumnLayout {
        visible: !!Audio.source
        Layout.fillWidth: true
        spacing: 6

        SectionLabel {
            title: "INPUT (MICROPHONE)"
            detail: Audio.nodeLabel(Audio.source, "Default Input")
            maxDetailWidth: 165
        }

        QsSlider {
            accessibleName: "Microphone volume"
            glyph: Audio.micIcon
            value: Audio.sourceVolume
            muted: Audio.sourceMuted
            onGlyphClicked: Audio.toggleNodeMute(Audio.source)
            onMoved: (v) => Audio.setNodeVolume(Audio.source, v)
        }

        ColumnLayout {
            visible: Audio.inputDevices.length > 1
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: Audio.inputDevices
                delegate: Rectangle {
                    id: iDev
                    required property var modelData
                    readonly property bool isCur: Audio.source && modelData && Audio.source.id === modelData.id

                    Layout.fillWidth: true
                    height: 28
                    radius: Config.cornerRadius
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: "Input device " + Audio.nodeLabel(iDev.modelData, "Input")
                    color: isCur ? Theme.alpha(Theme.primary, 0.16) : (idM.containsMouse ? Theme.surface_variant : "transparent")
                    border.width: 1
                    border.color: isCur ? Theme.primary : Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6
                        Text { text: Theme.icon(iDev.isCur ? "󰄬" : "󰍬"); color: iDev.isCur ? Theme.primary : Theme.outline; font.family: Theme.iconFontFor(iDev.isCur ? "󰄬" : "󰍬"); font.pixelSize: Theme.fontSizeSmall }
                        Text { Layout.fillWidth: true; text: Audio.nodeLabel(iDev.modelData, "Input"); elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale)); font.bold: iDev.isCur }
                    }

                    MouseArea {
                        id: idM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Audio.setDefaultInput(iDev.modelData)
                    }
                }
            }
        }
    }

    // ---- AUDIO DEVICE PROFILES (collapsible)
    ColumnLayout {
        visible: root.cardsList.length > 0
        Layout.fillWidth: true
        spacing: 6

        Divider {}

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 24
                radius: Config.cornerRadius
                color: profHdrM.containsMouse ? Theme.surface_variant : "transparent"
                Accessible.role: Accessible.Button
                Accessible.name: (root.profilesExpanded ? "Collapse" : "Expand") + " audio device profiles"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 4
                    anchors.rightMargin: 4
                    spacing: 6

                    Text {
                        text: root.profilesExpanded ? "▾" : "▸"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.primary
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "AUDIO DEVICE PROFILES"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        font.bold: true
                        font.letterSpacing: 0.7
                        color: Theme.on_surface_variant
                    }
                    Text {
                        text: String(root.cardsList.length)
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        color: Theme.outline
                    }
                }

                MouseArea {
                    id: profHdrM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.profilesExpanded = !root.profilesExpanded;
                        if (root.profilesExpanded && typeof Audio.refreshCards === "function") {
                            Audio.refreshCards();
                        }
                    }
                }
            }

            IconButton {
                implicitWidth: 24; implicitHeight: 24
                glyph: "󰑐"
                accessibleName: "Refresh audio cards"
                onClicked: if (typeof Audio.refreshCards === "function") Audio.refreshCards()
            }
        }

        ColumnLayout {
            visible: root.profilesExpanded
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: root.cardsList
                delegate: Rectangle {
                    id: cardBox
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: cardInner.implicitHeight + 14
                    radius: Config.cornerRadius
                    color: Theme.surface_variant
                    border.width: 1
                    border.color: Theme.outline_variant

                    ColumnLayout {
                        id: cardInner
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 7
                        spacing: 5

                        Text {
                            Layout.fillWidth: true
                            text: String(cardBox.modelData.description || cardBox.modelData.name || "Audio Card")
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                            font.bold: true
                            color: Theme.foreground
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: 4

                            Repeater {
                                model: Array.isArray(cardBox.modelData.profiles) ? cardBox.modelData.profiles : []
                                delegate: Rectangle {
                                    id: pChip
                                    required property var modelData
                                    readonly property bool isAct: cardBox.modelData.activeProfile === modelData.name
                                    readonly property bool isAvail: modelData.available !== false
                                    width: Math.min(cardInner.width, pChipLbl.implicitWidth + 12)
                                    height: 22
                                    radius: Config.cornerRadius
                                    opacity: isAvail ? 1.0 : 0.45
                                    color: isAct ? Theme.primary : (pChipM.containsMouse ? Theme.surface : "transparent")
                                    border.width: 1
                                    border.color: isAct ? Theme.primary : Theme.outline_variant
                                    Accessible.role: Accessible.RadioButton
                                    Accessible.name: String(pChip.modelData.description || pChip.modelData.name || "")

                                    Text {
                                        id: pChipLbl
                                        anchors.centerIn: parent
                                        width: Math.min(implicitWidth, parent.width - 8)
                                        elide: Text.ElideRight
                                        text: String(pChip.modelData.description || pChip.modelData.name || "")
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                                        font.bold: pChip.isAct
                                        color: pChip.isAct ? Theme.on_primary : Theme.foreground
                                    }

                                    MouseArea {
                                        id: pChipM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (typeof Audio.setCardProfile === "function") {
                                                Audio.setCardProfile(String(cardBox.modelData.name || ""), String(pChip.modelData.name || ""));
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Divider {}

    FooterButton {
        glyph: "󰓃"
        label: "Open Audio Mixer (pulsemixer)"
        onClicked: {
            const term = String(Config.terminalCmd || "ghostty").trim();
            const base = term.split("/").pop().toLowerCase();
            let cmd;
            if (base === "ghostty") cmd = [term, "--class=floating", "-e", "pulsemixer"];
            else if (base === "kitty" || base === "alacritty") cmd = [term, "--class", "floating", "-e", "pulsemixer"];
            else if (base === "foot") cmd = [term, "--app-id=floating", "-e", "pulsemixer"];
            else if (base === "wezterm") cmd = [term, "start", "--class", "floating", "--", "pulsemixer"];
            else cmd = [term, "-e", "pulsemixer"];
            Quickshell.execDetached(cmd);
            root.requestDismiss();
        }
    }
}
