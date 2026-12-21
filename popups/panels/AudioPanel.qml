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
    readonly property int fontSizeMicro: Math.max(9, Math.round(10 * Config.fontScale))

    spacing: 10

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
        glyph: "volume_up"
        title: "Audio & Mixer"
        onBackClicked: root.backClicked()
    }

    Divider {}

    // ---- OUTPUT CARD (master volume + inline 150% boost toggle + device switcher)
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: outCardCol.implicitHeight + 20
        radius: Config.cornerRadius
        color: Theme.surface_variant
        border.width: 1
        border.color: Audio.sinkMuted ? Theme.outline_variant : Theme.alpha(Theme.primary, 0.45)

        ColumnLayout {
            id: outCardCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    implicitWidth: 6
                    implicitHeight: 6
                    radius: Config.cornerRadius
                    color: Audio.sinkMuted ? Theme.outline : Theme.primary
                }

                Text {
                    text: "OUTPUT"
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    font.bold: true
                    font.letterSpacing: 0.7
                    color: Theme.on_surface_variant
                }

                Text {
                    Layout.fillWidth: true
                    text: Audio.nodeLabel(Audio.sink, "Default Output")
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    font.bold: true
                    color: Theme.foreground
                }

                // Compact inline Overamplification (150%) toggle chip
                Rectangle {
                    id: boostChip
                    implicitWidth: boostRow.implicitWidth + 10
                    implicitHeight: 20
                    radius: Config.cornerRadius
                    color: Audio.overAmplification
                        ? Theme.alpha(Theme.primary, 0.2)
                        : (boostM.containsMouse ? Theme.surface : "transparent")
                    border.width: 1
                    border.color: Audio.overAmplification ? Theme.primary : Theme.outline_variant
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Overamplification up to 150 percent"
                    Accessible.checked: !!Audio.overAmplification

                    RowLayout {
                        id: boostRow
                        anchors.centerIn: parent
                        spacing: 3

                        M3Icon {
                            icon: "bolt"
                            size: Theme.sf(11)
                            color: Audio.overAmplification ? Theme.primary : Theme.outline
                        }
                        Text {
                            text: "Overamplification"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(8, root.fontSizeMicro - 1)
                            font.bold: !!Audio.overAmplification
                            color: Audio.overAmplification ? Theme.primary : Theme.on_surface_variant
                        }
                    }

                    MouseArea {
                        id: boostM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Config.set("audioOverAmplification", !Audio.overAmplification)
                    }
                }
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

            // Compact output device switcher
            ColumnLayout {
                visible: Audio.outputDevices.length > 1
                Layout.fillWidth: true
                spacing: 4

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Theme.alpha(Theme.outline_variant, 0.5)
                }

                Repeater {
                    model: Audio.outputDevices
                    delegate: Rectangle {
                        id: sDev
                        required property var modelData
                        readonly property bool isCur: Audio.sink && modelData && Audio.sink.id === modelData.id

                        Layout.fillWidth: true
                        implicitHeight: 26
                        radius: Config.cornerRadius
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: "Output device " + Audio.nodeLabel(sDev.modelData, "Output")
                        color: isCur ? Theme.alpha(Theme.primary, 0.16) : (sdM.containsMouse ? Theme.surface : "transparent")
                        border.width: 1
                        border.color: isCur ? Theme.primary : Theme.outline_variant

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            M3Icon {
                                icon: sDev.isCur ? "check" : "speaker"
                                size: Theme.sf(13)
                                color: sDev.isCur ? Theme.primary : Theme.outline
                            }
                            Text {
                                Layout.fillWidth: true
                                text: Audio.nodeLabel(sDev.modelData, "Output")
                                elide: Text.ElideRight
                                color: sDev.isCur ? Theme.foreground : Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: root.fontSizeMicro
                                font.bold: sDev.isCur
                            }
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
    }

    // ---- PER-APP PLAYBACK MIXER + RECORDING APPS
    AudioStreamsSection {
        captureStreams: root.captureStreams
    }

    // ---- INPUT (MICROPHONE) CARD
    Rectangle {
        visible: !!Audio.source
        Layout.fillWidth: true
        implicitHeight: inCardCol.implicitHeight + 20
        radius: Config.cornerRadius
        color: Theme.surface_variant
        border.width: 1
        border.color: Audio.micInUse ? Theme.alpha(Theme.primary, 0.5) : Theme.outline_variant

        ColumnLayout {
            id: inCardCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    implicitWidth: 6
                    implicitHeight: 6
                    radius: Config.cornerRadius
                    color: Audio.sourceMuted ? Theme.outline : (Audio.micInUse ? Theme.primary : Theme.on_surface_variant)
                }

                Text {
                    text: "INPUT"
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    font.bold: true
                    font.letterSpacing: 0.7
                    color: Theme.on_surface_variant
                }

                Text {
                    Layout.fillWidth: true
                    text: Audio.nodeLabel(Audio.source, "Default Input")
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    font.bold: true
                    color: Theme.foreground
                }

                Rectangle {
                    visible: Audio.micInUse
                    implicitWidth: micLiveLbl.implicitWidth + 8
                    implicitHeight: 17
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.primary, 0.18)
                    border.width: 1
                    border.color: Theme.alpha(Theme.primary, 0.55)

                    Text {
                        id: micLiveLbl
                        anchors.centerIn: parent
                        text: "LIVE"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(8, root.fontSizeMicro - 2)
                        font.bold: true
                        font.letterSpacing: 0.6
                        color: Theme.primary
                    }
                }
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

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Theme.alpha(Theme.outline_variant, 0.5)
                }

                Repeater {
                    model: Audio.inputDevices
                    delegate: Rectangle {
                        id: iDev
                        required property var modelData
                        readonly property bool isCur: Audio.source && modelData && Audio.source.id === modelData.id

                        Layout.fillWidth: true
                        implicitHeight: 26
                        radius: Config.cornerRadius
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: "Input device " + Audio.nodeLabel(iDev.modelData, "Input")
                        color: isCur ? Theme.alpha(Theme.primary, 0.16) : (idM.containsMouse ? Theme.surface : "transparent")
                        border.width: 1
                        border.color: isCur ? Theme.primary : Theme.outline_variant

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            M3Icon {
                                icon: iDev.isCur ? "check" : "mic"
                                size: Theme.sf(13)
                                color: iDev.isCur ? Theme.primary : Theme.outline
                            }
                            Text {
                                Layout.fillWidth: true
                                text: Audio.nodeLabel(iDev.modelData, "Input")
                                elide: Text.ElideRight
                                color: iDev.isCur ? Theme.foreground : Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: root.fontSizeMicro
                                font.bold: iDev.isCur
                            }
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
    }

    // ---- COLLAPSIBLE AUDIO DEVICE PROFILES DRAWER
    ColumnLayout {
        visible: root.profilesExpanded && root.cardsList.length > 0
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: root.cardsList
            delegate: Rectangle {
                id: cardBox
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: cardInner.implicitHeight + 16
                radius: Config.cornerRadius
                color: Theme.surface_variant
                border.width: 1
                border.color: Theme.outline_variant

                ColumnLayout {
                    id: cardInner
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: String(cardBox.modelData.description || cardBox.modelData.name || "Audio Card")
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: root.fontSizeMicro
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

    // ---- COMPACT FOOTER TOOLBAR (Profiles toggle + Refresh + Pulsemixer)
    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Rectangle {
            visible: root.cardsList.length > 0
            Layout.fillWidth: true
            implicitHeight: 28
            radius: Config.cornerRadius
            color: root.profilesExpanded
                ? Theme.alpha(Theme.primary, 0.16)
                : (profBtnM.containsMouse ? Theme.surface_variant : Theme.surface)
            border.width: 1
            border.color: root.profilesExpanded ? Theme.primary : Theme.outline_variant
            Accessible.role: Accessible.Button
            Accessible.name: (root.profilesExpanded ? "Collapse" : "Expand") + " audio device profiles"

            RowLayout {
                anchors.centerIn: parent
                spacing: 5

                M3Icon {
                    icon: root.profilesExpanded ? "expand_less" : "tune"
                    size: Theme.sf(13)
                    color: root.profilesExpanded ? Theme.primary : Theme.on_surface_variant
                }
                Text {
                    text: "Profiles (" + root.cardsList.length + ")"
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    font.bold: root.profilesExpanded
                    color: root.profilesExpanded ? Theme.primary : Theme.foreground
                }
            }

            MouseArea {
                id: profBtnM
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

        Rectangle {
            visible: root.cardsList.length > 0 && root.profilesExpanded
            implicitWidth: 28
            implicitHeight: 28
            radius: Config.cornerRadius
            color: profRefM.containsMouse ? Theme.surface_variant : Theme.surface
            border.width: 1
            border.color: Theme.outline_variant
            Accessible.role: Accessible.Button
            Accessible.name: "Refresh audio cards"

            M3Icon {
                anchors.centerIn: parent
                icon: "refresh"
                size: Theme.sf(14)
                color: Theme.foreground
            }

            MouseArea {
                id: profRefM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (typeof Audio.refreshCards === "function") Audio.refreshCards()
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 28
            radius: Config.cornerRadius
            color: mixerBtnM.containsMouse ? Theme.surface_variant : Theme.surface
            border.width: 1
            border.color: mixerBtnM.containsMouse ? Theme.primary : Theme.outline_variant
            Accessible.role: Accessible.Button
            Accessible.name: "Open Pulsemixer"

            RowLayout {
                anchors.centerIn: parent
                spacing: 5

                M3Icon {
                    icon: "equalizer"
                    size: Theme.sf(13)
                    color: Theme.primary
                }
                Text {
                    text: "Pulsemixer"
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    font.bold: true
                    color: Theme.foreground
                }
            }

            MouseArea {
                id: mixerBtnM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const term = String(Config.terminalCmd || "").trim() || "ghostty";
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
    }
}
