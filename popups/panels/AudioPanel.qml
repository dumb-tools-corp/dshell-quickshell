import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable Audio panel:
// - When `embeddedInSettings` is true (standalone Settings app), merges Output + Output Devices,
//   Input + Input Devices, Audio Effects, and Hardware Profiles inline on one clean page.
// - When `embeddedInSettings` is false (compact bar VolumePopup), renders the compact hub view.
ColumnLayout {
    id: root

    property bool showBack: false
    property bool embeddedInSettings: false
    property bool active: true
    property string page: "" // kept for host compatibility
    readonly property string subPageTitle: ""
    signal backClicked()
    signal requestDismiss()

    readonly property var cardsList: Array.isArray(Audio.audioCards) ? Audio.audioCards : []
    readonly property int fontSizeMicro: Math.max(9, Math.round(10 * Config.fontScale))
    readonly property var eqOptions: [
        { id: "flat",   label: "Flat" },
        { id: "bass",   label: "Bass" },
        { id: "vocal",  label: "Vocal" },
        { id: "treble", label: "Treble" },
        { id: "cinema", label: "Cinema" }
    ]

    spacing: embeddedInSettings ? 18 : 10

    function goBack() {
        root.backClicked();
    }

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
        visible: !root.embeddedInSettings
        showBack: root.showBack
        glyph: Audio.outputDeviceIcon
        title: "Audio"
        subtitle: (Audio.sinkMuted ? "MUTED" : (Math.round(Audio.sinkVolume * 100) + "% · " + Audio.nodeLabel(Audio.sink, "Default Output"))).toUpperCase()
        onBackClicked: root.goBack()
    }

    Divider { visible: !root.embeddedInSettings }

    // =========================================================================
    // MERGED SETTINGS VIEW (all audio settings inline in M3 Expressive sections)
    // =========================================================================
    ColumnLayout {
        visible: root.embeddedInSettings
        Layout.fillWidth: true
        spacing: 20

        // ---- 1. OUTPUT VOLUME + OUTPUT DEVICES ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    text: "Output"
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }

                M3Chip {
                    variant: "filter"
                    chipHeight: 26
                    icon: "megaphone"
                    label: "150% Boost"
                    selected: !!Audio.overAmplification
                    onClicked: Config.set("audioOverAmplification", !Audio.overAmplification)
                }
            }

            M3Card {
                variant: "elevated"
                padding: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    M3Icon {
                        icon: Audio.outputDeviceIcon
                        size: Theme.sf(15)
                        filled: !Audio.sinkMuted
                        color: Audio.sinkMuted ? Theme.outline : Theme.primary
                    }

                    Text {
                        Layout.fillWidth: true
                        text: Audio.nodeLabel(Audio.sink, "Default Output")
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                        color: Theme.foreground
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
            }

            ColumnLayout {
                visible: Audio.outputDevices.length > 0
                Layout.fillWidth: true
                spacing: Theme.listGap

                Repeater {
                    model: Audio.outputDevices
                    delegate: M3ListItem {
                        required property var modelData
                        required property int index
                        readonly property int n: Audio.outputDevices.length
                        readonly property bool isSel: !!(Audio.sink && modelData && Audio.sink.id === modelData.id)
                        position: n <= 1 ? "single" : (index === 0 ? "first" : (index === n - 1 ? "last" : "middle"))
                        showDivider: index < n - 1
                        interactive: true
                        selected: isSel
                        padX: 14
                        padY: 10
                        leadingIcon: Audio.outputIconFor(modelData)
                        headline: Audio.nodeLabel(modelData, "Output")
                        onClicked: Audio.setDefaultOutput(modelData)

                        M3RadioButton {
                            checked: isSel
                            onClicked: Audio.setDefaultOutput(modelData)
                        }
                    }
                }
            }
        }

        // ---- 2. INPUT VOLUME + INPUT DEVICES ----
        ColumnLayout {
            visible: !!Audio.source || Audio.inputDevices.length > 0
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    text: "Input"
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }

                Rectangle {
                    visible: Audio.micInUse
                    implicitWidth: liveTagLbl.implicitWidth + 12
                    implicitHeight: 20
                    radius: Theme.radiusPill
                    color: Theme.primaryContainer

                    Text {
                        id: liveTagLbl
                        anchors.centerIn: parent
                        text: "LIVE"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                        color: Theme.primary
                    }
                }
            }

            M3Card {
                visible: !!Audio.source
                variant: "elevated"
                padding: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    M3Icon {
                        icon: "mic"
                        size: Theme.sf(15)
                        filled: !Audio.sourceMuted
                        color: Audio.sourceMuted ? Theme.outline : (Audio.micInUse ? Theme.primary : Theme.on_surface_variant)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: Audio.nodeLabel(Audio.source, "Default Input")
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                        color: Theme.foreground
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
            }

            ColumnLayout {
                visible: Audio.inputDevices.length > 0
                Layout.fillWidth: true
                spacing: Theme.listGap

                Repeater {
                    model: Audio.inputDevices
                    delegate: M3ListItem {
                        required property var modelData
                        required property int index
                        readonly property int n: Audio.inputDevices.length
                        readonly property bool isSel: !!(Audio.source && modelData && Audio.source.id === modelData.id)
                        position: n <= 1 ? "single" : (index === 0 ? "first" : (index === n - 1 ? "last" : "middle"))
                        showDivider: index < n - 1
                        interactive: true
                        selected: isSel
                        padX: 14
                        padY: 10
                        leadingIcon: "mic"
                        headline: Audio.nodeLabel(modelData, "Input")
                        onClicked: Audio.setDefaultInput(modelData)

                        M3RadioButton {
                            checked: isSel
                            onClicked: Audio.setDefaultInput(modelData)
                        }
                    }
                }
            }
        }

        // ---- 3. AUDIO EFFECTS (VOICE ISOLATION + EQUALIZER PRESET) ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.leftMargin: 4
                text: "Audio Effects"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            M3Card {
                variant: "elevated"
                padding: 14
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    M3Icon {
                        icon: "mic"
                        size: Theme.sf(16)
                        filled: Audio.voiceIsolationEnabled
                        color: Audio.voiceIsolationEnabled ? Theme.primary : Theme.on_surface_variant
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "Voice Isolation (Mic)"
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Medium
                        }
                        Text {
                            Layout.fillWidth: true
                            text: Audio.voiceIsolationStatus
                            elide: Text.ElideRight
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }
                    }

                    ToggleSwitch {
                        checked: Audio.voiceIsolationEnabled
                        Accessible.name: "Toggle microphone voice isolation"
                        onToggled: Audio.toggleVoiceIsolation()
                    }
                }

                Divider {}

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        M3Icon {
                            icon: "tune"
                            size: Theme.sf(15)
                            color: Theme.primary
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Equalizer Preset"
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Medium
                        }

                        Text {
                            text: Audio.eqStatus
                            elide: Text.ElideRight
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                        }
                    }

                    M3ConnectedButtonGroup {
                        Layout.fillWidth: true
                        fillWidth: true
                        buttonHeight: 28
                        horizontalPadding: 8
                        showCheckIcon: false
                        currentValue: Audio.eqPreset
                        options: root.eqOptions
                        onSelected: (v) => Audio.setEqPreset(String(v))
                    }
                }
            }
        }

        // ---- 4. HARDWARE PROFILES (INLINE CARDS + FILTER CHIPS) ----
        ColumnLayout {
            visible: root.cardsList.length > 0
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    text: "Hardware Profiles"
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }

                M3IconButton {
                    icon: "refresh"
                    variant: "standard"
                    buttonSize: 28
                    iconSize: Theme.sf(14)
                    accessibleName: "Refresh audio cards"
                    onClicked: if (typeof Audio.refreshCards === "function") Audio.refreshCards()
                }
            }

            Repeater {
                model: root.cardsList
                delegate: M3Card {
                    id: embCardBox
                    required property var modelData
                    variant: "filled"
                    padding: 14
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: String(embCardBox.modelData.description || embCardBox.modelData.name || "Audio Card")
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                        color: Theme.foreground
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: {
                                const raw = Array.isArray(embCardBox.modelData.profiles) ? embCardBox.modelData.profiles : [];
                                const act = String(embCardBox.modelData.activeProfile || "");
                                return raw.filter(p => p && (p.available !== false || p.name === act));
                            }
                            delegate: M3Chip {
                                id: embProfChip
                                required property var modelData
                                variant: "filter"
                                chipHeight: 28
                                selected: embCardBox.modelData.activeProfile === modelData.name
                                enabled: modelData.available !== false
                                label: String(modelData.description || modelData.name || "")
                                onClicked: {
                                    if (typeof Audio.setCardProfile === "function") {
                                        Audio.setCardProfile(String(embCardBox.modelData.name || ""), String(embProfChip.modelData.name || ""));
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // COMPACT BAR POPUP HUB VIEW (when !embeddedInSettings)
    // =========================================================================
    ColumnLayout {
        visible: !root.embeddedInSettings && root.page === ""
        Layout.fillWidth: true
        spacing: 10

        M3Card {
            variant: "filled"
            padding: 10
            spacing: 7

            Text {
                Layout.fillWidth: true
                text: Audio.nodeLabel(Audio.sink, "Default Output")
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: root.fontSizeMicro
                font.bold: true
                color: Theme.foreground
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
        }

        M3Card {
            visible: !!Audio.source
            variant: "filled"
            padding: 10
            spacing: 7

            Text {
                Layout.fillWidth: true
                text: Audio.nodeLabel(Audio.source, "Default Input")
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: root.fontSizeMicro
                font.bold: true
                color: Theme.foreground
            }

            QsSlider {
                accessibleName: "Microphone volume"
                glyph: Audio.micIcon
                value: Audio.sourceVolume
                muted: Audio.sourceMuted
                onGlyphClicked: Audio.toggleNodeMute(Audio.source)
                onMoved: (v) => Audio.setNodeVolume(Audio.source, v)
            }
        }

        M3ListItem {
            position: "first"
            showDivider: true
            leadingIcon: "mic"
            headline: "Voice Isolation (Mic)"
            supportingText: Audio.voiceIsolationStatus
            ToggleSwitch {
                checked: Audio.voiceIsolationEnabled
                Accessible.name: "Toggle microphone voice isolation"
                onToggled: Audio.toggleVoiceIsolation()
            }
        }

        M3ListItem {
            position: "last"
            leadingIcon: "megaphone"
            headline: "Overamplification (150%)"
            supportingText: "Allow output volume above 100%"
            ToggleSwitch {
                checked: !!Audio.overAmplification
                onToggled: Config.set("audioOverAmplification", !Audio.overAmplification)
            }
        }

        M3Card {
            variant: "filled"
            padding: 10
            spacing: 7

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "EQUALIZER"
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    font.bold: true
                    font.letterSpacing: 0.7
                    color: Theme.primary
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    text: Audio.eqStatus
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    color: Theme.on_surface_variant
                }
            }

            M3ConnectedButtonGroup {
                Layout.fillWidth: true
                fillWidth: true
                buttonHeight: 26
                horizontalPadding: 6
                showCheckIcon: false
                currentValue: Audio.eqPreset
                options: root.eqOptions
                onSelected: (v) => Audio.setEqPreset(String(v))
            }
        }
    }
}
