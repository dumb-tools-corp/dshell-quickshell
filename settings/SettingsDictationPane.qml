import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../services/DictationHelper.js" as Helper
import "../popups"
import ".."

// Settings > Keyboard > Dictation: Local WhisperFlow control center powered by Telegram TinyASR.
ColumnLayout {
    id: pane

    property string highlightedItemId: ""
    property bool showAllPacks: false
    property string newVocabWord: ""
    property string newSnipTrigger: ""
    property string newSnipValue: ""

    spacing: 14

    Component.onCompleted: Dictation.refreshStatus()

    readonly property var vocabList: Helper.parseVocabulary(Config.dictationVocabulary)
    readonly property var snippetList: Helper.normalizeSnippets(Config.dictationSnippets)

    function addVocabWord() {
        const w = pane.newVocabWord.trim();
        if (!w) return;
        const next = Helper.parseVocabulary(pane.vocabList.concat(Helper.parseVocabulary(w)));
        Config.set("dictationVocabulary", next);
        pane.newVocabWord = "";
    }

    function removeVocabWord(idx) {
        const next = pane.vocabList.slice();
        if (idx < 0 || idx >= next.length) return;
        next.splice(idx, 1);
        Config.set("dictationVocabulary", next);
    }

    function addSnippet() {
        const trig = pane.newSnipTrigger.trim();
        const val = pane.newSnipValue;
        if (!trig || !val) return;
        const next = pane.snippetList.slice();
        next.push({ trigger: trig, value: val });
        Config.set("dictationSnippets", next);
        pane.newSnipTrigger = "";
        pane.newSnipValue = "";
    }

    // ---- 1. LIVE VOICE STAGE & ENGINE STATUS ----
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: heroCol.implicitHeight + 24
        radius: Theme.appCardRadius
        color: Theme.surfaceContainer
        border.width: 1
        border.color: Dictation.active ? Theme.primary : Theme.outline_variant
        Behavior on border.color { ColorAnimation { duration: 140 } }

        ColumnLayout {
            id: heroCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.appControlRadius
                    color: Dictation.state === "error"
                        ? Theme.alpha(Theme.error, 0.16)
                        : Theme.alpha(Theme.primary, Dictation.active ? 0.20 : 0.13)

                    BaseIcon {
                        anchors.centerIn: parent
                        icon: Dictation.state === "error" ? "circle-alert" : "mic"
                        size: Theme.sf(18)
                        color: Dictation.state === "error" ? Theme.error : Theme.primary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "Voice Dictation"
                        color: Theme.fg1
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeLarge
                        font.weight: Font.DemiBold
                    }

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        color: Dictation.state === "error" ? Theme.error : Theme.fg3
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        text: {
                            if (Dictation.downloadingPack.length > 0)
                                return "Downloading " + Dictation.downloadItem + " (" + Dictation.downloadPct + "%)…";
                            if (Dictation.state === "listening")
                                return "Listening (" + Helper.langBadge(Dictation.activeLang) + ") · " + Helper.formatElapsed(Dictation.elapsedMs);
                            if (Dictation.state === "processing")
                                return "Polishing transcript…";
                            if (Dictation.state === "error")
                                return Dictation.lastError || "Dictation error";
                            const packLabel = Config.dictationModel || "en-es-it-pt";
                            return Dictation.loadedPack === packLabel ? "On-device · Warm in memory" : "On-device · Ready";
                        }
                    }
                }

                BaseButton {
                    variant: Dictation.active ? "filled" : "elevated"
                    size: "sm"
                    icon: Dictation.active ? "square" : "mic"
                    label: Dictation.active ? "Stop" : "Test Mic"
                    onClicked: Dictation.toggle()
                }
            }

            // Live waveform & shortcut stage strip
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Dictation.state === "listening"
                    ? Math.max(46, liveStripCol.implicitHeight + 16)
                    : 34
                radius: Theme.appControlRadius
                color: Theme.bg2

                // Idle shortcut hints
                RowLayout {
                    visible: Dictation.state !== "listening"
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 12

                    Row {
                        spacing: 6
                        Text {
                            text: "Super+Shift+V"
                            color: Theme.fg1
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.sf(10)
                            font.weight: Font.Medium
                        }
                        Text {
                            text: "Toggle"
                            color: Theme.fg3
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }
                    }

                    Rectangle { width: 1; height: 12; color: Theme.stroke2 }

                    Row {
                        spacing: 6
                        Text {
                            text: "Super+Alt+V"
                            color: Theme.fg1
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.sf(10)
                            font.weight: Font.Medium
                        }
                        Text {
                            text: "Hold to Talk"
                            color: Theme.fg3
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }
                    }

                    Item { Layout.fillWidth: true }
                }

                // Live listening visualizer inside Settings when testing
                ColumnLayout {
                    id: liveStripCol
                    visible: Dictation.state === "listening"
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 6

                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 3
                        Repeater {
                            model: 24
                            delegate: Rectangle {
                                required property int index
                                readonly property int srcIdx: Math.min(15, Math.floor((index * 16) / 24))
                                readonly property real lvl: (Dictation.bars && srcIdx < Dictation.bars.length)
                                    ? Math.max(0.12, Math.min(1.0, Number(Dictation.bars[srcIdx]) || 0.12))
                                    : 0.12
                                anchors.verticalCenter: parent.verticalCenter
                                width: 3
                                height: Math.max(4, Math.round(lvl * 22))
                                color: Dictation.speechActive ? Theme.primary : Theme.outline
                                Behavior on height {
                                    enabled: !Config.reducedMotion
                                    NumberAnimation { duration: 48 }
                                }
                            }
                        }
                    }

                    Text {
                        visible: Dictation.displayText.length > 0
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideLeft
                        text: Dictation.displayText
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }
            }
        }
    }

    // ---- 2. PROCESSING & INSERTION ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        BaseSectionLabel {
            title: "PROCESSING & INSERTION"
        }

        SectionCard {
            spacing: 0

            SettingRow {
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                label: "Text Injection"
                hint: "How dictated text is inserted into the focused app"
                type: "choice"
                value: Config.dictationInjectMode
                choices: [
                    { val: "auto",  label: "Auto" },
                    { val: "paste", label: "Paste" },
                    { val: "type",  label: "Type" },
                    { val: "copy",  label: "Copy" }
                ]
                onChangedTo: (v) => Config.set("dictationInjectMode", String(v))
            }

            BaseDivider { subtle: true }

            SettingRow {
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                label: "Auto-Stop Silence"
                hint: "Stop listening automatically after a pause"
                type: "choice"
                value: String(Config.dictationAutoStopMs)
                choices: [
                    { val: "0",    label: "Manual" },
                    { val: "2000", label: "2s" },
                    { val: "3000", label: "3s" },
                    { val: "5000", label: "5s" }
                ]
                onChangedTo: (v) => Config.set("dictationAutoStopMs", Number(v) || 0)
            }

            BaseDivider { subtle: true }

            SettingRow {
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                label: "Clean Fillers & Stutters"
                hint: "Strip um, uh, and repeated words"
                type: "bool"
                value: Config.dictationCleanFillers
                onChangedTo: (v) => Config.set("dictationCleanFillers", !!v)
            }

            BaseDivider { subtle: true }

            SettingRow {
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                label: "Self-Corrections"
                hint: "Handle \"scratch that\" and \"never mind\""
                type: "bool"
                value: Config.dictationSelfCorrections
                onChangedTo: (v) => Config.set("dictationSelfCorrections", !!v)
            }

            BaseDivider { subtle: true }

            SettingRow {
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                label: "Voice Punctuation"
                hint: "New line, question mark, bullets"
                type: "bool"
                value: Config.dictationVoiceCommands
                onChangedTo: (v) => Config.set("dictationVoiceCommands", !!v)
            }

            BaseDivider { subtle: true }

            SettingRow {
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                label: "Auto Paragraphs"
                hint: "Insert smart paragraph breaks while dictating"
                type: "bool"
                value: Config.dictationAutoPara
                onChangedTo: (v) => Config.set("dictationAutoPara", !!v)
            }

            BaseDivider { subtle: true }

            SettingRow {
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                label: "Preserve Clipboard"
                hint: "Restore previous clipboard after pasting (off keeps dictation #1)"
                type: "bool"
                value: Config.dictationPreserveClipboard
                onChangedTo: (v) => Config.set("dictationPreserveClipboard", !!v)
            }

            BaseDivider { subtle: true }

            SettingRow {
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                label: "Keep Model Warm"
                hint: "Instant start (~45 MB RAM)"
                type: "bool"
                value: Config.dictationKeepWarm
                onChangedTo: (v) => {
                    Config.set("dictationKeepWarm", !!v);
                    if (!v) Dictation.unloadModel();
                }
            }

            BaseDivider { subtle: true }

            SettingRow {
                Layout.topMargin: 4
                Layout.bottomMargin: 2
                label: "Pause Media While Dictating"
                hint: "Automatically pause and resume active playback"
                type: "bool"
                value: Config.dictationPauseMedia
                onChangedTo: (v) => Config.set("dictationPauseMedia", !!v)
            }
        }
    }

    // ---- 3. PERSONAL DICTIONARY & SNIPPETS ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 2
            text: "PERSONAL DICTIONARY & SNIPPETS"
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            font.letterSpacing: 0.7
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: dictCol.implicitHeight + 24
            radius: Theme.appCardRadius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                id: dictCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 10

                Text {
                    text: "Vocabulary Hotwords"
                    color: Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.DemiBold
                }

                // Tag chip list for hotwords
                Flow {
                    visible: pane.vocabList.length > 0
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: pane.vocabList
                        delegate: Rectangle {
                            required property string modelData
                            required property int index
                            height: 26
                            implicitWidth: tagRow.implicitWidth + 14
                            radius: Theme.appControlRadius
                            color: Theme.surfaceContainerLow
                            border.width: 1
                            border.color: Theme.outline_variant

                            Row {
                                id: tagRow
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                }

                                BaseIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "x"
                                    size: Theme.sf(11)
                                    color: tagRmM.containsMouse ? Theme.error : Theme.on_surface_variant
                                    MouseArea {
                                        id: tagRmM
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: pane.removeVocabWord(index)
                                    }
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    BaseTextField {
                        Layout.fillWidth: true
                        fieldHeight: 34
                        placeholder: "Add hotword (e.g. Quickshell, Hyprland, TypeScript)…"
                        text: pane.newVocabWord
                        onEdited: (v) => pane.newVocabWord = v
                        onAccepted: pane.addVocabWord()
                    }

                    BaseButton {
                        variant: "tonal"
                        size: "sm"
                        icon: "plus"
                        label: "Add"
                        enabled: pane.newVocabWord.trim().length > 0
                        onClicked: pane.addVocabWord()
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.alpha(Theme.outline_variant, 0.65) }

                Text {
                    text: "Voice Snippets"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    BaseTextField {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        fieldHeight: 34
                        placeholder: "When I say…"
                        text: pane.newSnipTrigger
                        onEdited: (v) => pane.newSnipTrigger = v
                    }

                    BaseTextField {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 2
                        fieldHeight: 34
                        placeholder: "Insert text…"
                        text: pane.newSnipValue
                        onEdited: (v) => pane.newSnipValue = v
                        onAccepted: pane.addSnippet()
                    }

                    BaseButton {
                        variant: "elevated"
                        size: "sm"
                        icon: "plus"
                        label: "Add"
                        enabled: pane.newSnipTrigger.trim().length > 0 && pane.newSnipValue.length > 0
                        onClicked: pane.addSnippet()
                    }
                }

                Repeater {
                    model: pane.snippetList
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        implicitHeight: 34
                        radius: Theme.appControlRadius
                        color: Theme.surfaceContainerLow
                        border.width: 1
                        border.color: Theme.outline_variant

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 6
                            spacing: 8

                            Text {
                                text: String(modelData.trigger)
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                            }
                            Text {
                                text: "→"
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: String(modelData.value)
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                            }
                            BaseIconButton {
                                icon: "trash-2"
                                variant: "standard"
                                danger: true
                                buttonSize: 24
                                iconSize: Theme.sf(13)
                                accessibleName: "Remove snippet"
                                onClicked: {
                                    const list = pane.snippetList.slice();
                                    list.splice(index, 1);
                                    Config.set("dictationSnippets", list);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
