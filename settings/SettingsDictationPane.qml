import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../services/DictationHelper.js" as Helper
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

    readonly property var activePackLangs: Helper.availableLangsForPack(Dictation.allPacks, Config.dictationModel)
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
                    width: 38
                    height: 38
                    radius: Theme.appControlRadius
                    color: Dictation.active
                        ? Theme.alpha(Theme.primary, 0.18)
                        : Theme.surfaceContainerLow
                    border.width: 1
                    border.color: Dictation.state === "error"
                        ? Theme.error
                        : (Dictation.active ? Theme.primary : Theme.outline_variant)

                    M3Icon {
                        anchors.centerIn: parent
                        icon: Dictation.state === "error" ? "error" : "mic"
                        size: Theme.sf(18)
                        color: Dictation.state === "error"
                            ? Theme.error
                            : (Dictation.active ? Theme.primary : Theme.foreground)
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Text {
                            text: "Voice Dictation"
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLarge
                            font.bold: true
                        }
                        Rectangle {
                            height: 18
                            implicitWidth: engLbl.implicitWidth + 10
                            radius: Theme.appControlRadius
                            color: Theme.alpha(Theme.primary, 0.14)
                            border.width: 1
                            border.color: Theme.alpha(Theme.primary, 0.4)
                            Text {
                                id: engLbl
                                anchors.centerIn: parent
                                text: "TINYASR v" + Dictation.tinyasrVersion
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                font.bold: true
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        color: Dictation.state === "error" ? Theme.error : Theme.on_surface_variant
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
                                return Dictation.lastError || "Engine error";
                            const packLabel = Config.dictationModel || "en-es-it-pt";
                            const warm = Dictation.loadedPack === packLabel ? "warm in RAM" : "ready on-device";
                            return "Local INT4 · " + packLabel + " · " + warm;
                        }
                    }
                }

                M3Button {
                    variant: Dictation.active ? "filled" : "tonal"
                    size: "sm"
                    icon: Dictation.active ? "check" : "mic"
                    label: Dictation.active ? "Stop" : "Test Mic"
                    onClicked: Dictation.toggle()
                }
            }

            // Live waveform & shortcut stage strip
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Dictation.state === "listening"
                    ? Math.max(46, liveStripCol.implicitHeight + 16)
                    : 36
                radius: Theme.appControlRadius
                color: Theme.background
                border.width: 1
                border.color: Dictation.state === "listening" ? Theme.alpha(Theme.primary, 0.55) : Theme.outline_variant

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
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                        Text {
                            text: "Toggle"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }
                    }

                    Rectangle { width: 1; height: 12; color: Theme.outline_variant }

                    Row {
                        spacing: 6
                        Text {
                            text: "Super+Alt+V"
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                        Text {
                            text: "Hold to Talk"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        visible: Dictation.hasVad
                        text: "VAD" + (Dictation.hasPara ? " · PARA" : "") + (Dictation.hasLid ? " · AUTO-ID" : "")
                        color: Theme.primary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                    }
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

    // ---- 2. FLOW PROCESSING & INSERTION ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 2
            text: "FLOW PROCESSING & INSERTION"
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            font.letterSpacing: 0.7
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: procCol.implicitHeight + 24
            radius: Theme.appCardRadius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                id: procCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 12

                // Aligned 2-column segmented mode controls
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 14
                    rowSpacing: 8

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            text: "Text Injection"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                        M3ConnectedButtonGroup {
                            Layout.fillWidth: true
                            fillWidth: true
                            buttonHeight: 30
                            horizontalPadding: 8
                            showCheckIcon: false
                            currentValue: Config.dictationInjectMode
                            options: [
                                { id: "auto",  label: "Auto" },
                                { id: "paste", label: "Paste" },
                                { id: "type",  label: "Type" },
                                { id: "copy",  label: "Copy" }
                            ]
                            onSelected: (v) => Config.set("dictationInjectMode", String(v))
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            text: "Auto-Stop Silence"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                        M3ConnectedButtonGroup {
                            Layout.fillWidth: true
                            fillWidth: true
                            buttonHeight: 30
                            horizontalPadding: 8
                            showCheckIcon: false
                            currentValue: String(Config.dictationAutoStopMs)
                            options: [
                                { id: "0",    label: "Manual" },
                                { id: "2000", label: "2s" },
                                { id: "3000", label: "3s" },
                                { id: "5000", label: "5s" }
                            ]
                            onSelected: (v) => Config.set("dictationAutoStopMs", Number(v) || 0)
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.alpha(Theme.outline_variant, 0.65) }

                // Clean 2-column feature toggle tile grid
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 8

                    DictationFeatureTile {
                        Layout.fillWidth: true
                        icon: "auto_awesome"
                        title: "Clean Fillers & Stutters"
                        subtitle: "Strip um, uh, and repeated words"
                        active: Config.dictationCleanFillers
                        onToggled: Config.set("dictationCleanFillers", !Config.dictationCleanFillers)
                    }

                    DictationFeatureTile {
                        Layout.fillWidth: true
                        icon: "undo"
                        title: "Self-Corrections"
                        subtitle: "Handle \"scratch that\" & \"never mind\""
                        active: Config.dictationSelfCorrections
                        onToggled: Config.set("dictationSelfCorrections", !Config.dictationSelfCorrections)
                    }

                    DictationFeatureTile {
                        Layout.fillWidth: true
                        icon: "edit_note"
                        title: "Voice Punctuation"
                        subtitle: "New line, question mark, bullets"
                        active: Config.dictationVoiceCommands
                        onToggled: Config.set("dictationVoiceCommands", !Config.dictationVoiceCommands)
                    }

                    DictationFeatureTile {
                        Layout.fillWidth: true
                        icon: "text_fields"
                        title: "Auto Paragraphs"
                        subtitle: "Smart paragraph breaks (tinypar)"
                        active: Config.dictationAutoPara
                        onToggled: Config.set("dictationAutoPara", !Config.dictationAutoPara)
                    }

                    DictationFeatureTile {
                        Layout.fillWidth: true
                        icon: "content_paste"
                        title: "Preserve Clipboard"
                        subtitle: "Restore previous clipboard after paste"
                        active: Config.dictationPreserveClipboard
                        onToggled: Config.set("dictationPreserveClipboard", !Config.dictationPreserveClipboard)
                    }

                    DictationFeatureTile {
                        Layout.fillWidth: true
                        icon: "bolt"
                        title: "Keep Model Warm"
                        subtitle: "Instant start (~45 MB RAM)"
                        active: Config.dictationKeepWarm
                        onToggled: {
                            const next = !Config.dictationKeepWarm;
                            Config.set("dictationKeepWarm", next);
                            if (!next) Dictation.unloadModel();
                        }
                    }

                    DictationFeatureTile {
                        Layout.fillWidth: true
                        Layout.columnSpan: 2
                        icon: "pause"
                        title: "Pause Media While Dictating"
                        subtitle: "Automatically pause and resume active playback"
                        active: Config.dictationPauseMedia
                        onToggled: Config.set("dictationPauseMedia", !Config.dictationPauseMedia)
                    }
                }
            }
        }
    }

    // ---- 3. LANGUAGE & TINYASR MODEL PACKS ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 2
                text: "LANGUAGE & MODEL PACKS"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                font.letterSpacing: 0.7
            }
            M3Button {
                variant: "text"
                size: "xs"
                icon: pane.showAllPacks ? "expand_less" : "download"
                label: pane.showAllPacks ? "Installed Only" : ("Browse All (" + (Dictation.allPacks ? Dictation.allPacks.length : 0) + ")")
                onClicked: pane.showAllPacks = !pane.showAllPacks
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: langCol.implicitHeight + 24
            radius: Theme.appCardRadius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                id: langCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 10

                // Active spoken language pills
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "Spoken language"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                    }

                    Item { Layout.fillWidth: true }

                    Flow {
                        spacing: 6

                        M3Chip {
                            visible: Dictation.hasLid && pane.activePackLangs.length > 1
                            label: "Auto"
                            chipHeight: 26
                            selected: String(Config.dictationLang || "").toLowerCase() === "auto"
                            onClicked: Config.set("dictationLang", "auto")
                        }

                        Repeater {
                            model: pane.activePackLangs
                            delegate: M3Chip {
                                required property string modelData
                                label: Helper.langBadge(modelData)
                                chipHeight: 26
                                selected: String(Config.dictationLang || "en").toLowerCase() === modelData.toLowerCase()
                                onClicked: Config.set("dictationLang", modelData)
                            }
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.alpha(Theme.outline_variant, 0.65) }

                // 2-column model pack grid
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 8

                    Repeater {
                        model: Dictation.allPacks || []
                        delegate: Rectangle {
                            id: packCard
                            required property var modelData
                            readonly property bool isInstalled: !!modelData.installed
                            readonly property bool isSelected: String(Config.dictationModel) === String(modelData.id)
                            readonly property bool isDownloading: Dictation.downloadingPack === String(modelData.id)
                            visible: pane.showAllPacks || isInstalled || isSelected
                            Layout.fillWidth: true
                            implicitHeight: 52
                            radius: Theme.appControlRadius
                            color: isSelected ? Theme.alpha(Theme.primary, 0.12) : Theme.surfaceContainerLow
                            border.width: 1
                            border.color: isSelected ? Theme.primary : Theme.outline_variant

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 8

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Text {
                                        text: String(packCard.modelData.label || packCard.modelData.id)
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.bold: packCard.isSelected
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        text: String(packCard.modelData.id) + " · " + String(packCard.modelData.size_mb || 32) + " MiB"
                                        color: Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(9)
                                    }
                                }

                                M3Button {
                                    visible: packCard.isInstalled && !packCard.isSelected
                                    variant: "tonal"
                                    size: "xs"
                                    label: "Use"
                                    onClicked: {
                                        Config.set("dictationModel", String(packCard.modelData.id));
                                        const langs = Array.isArray(packCard.modelData.langs) ? packCard.modelData.langs : [];
                                        if (langs.length > 0 && Config.dictationLang !== "auto" && langs.indexOf(Config.dictationLang) < 0) {
                                            Config.set("dictationLang", String(langs[0]));
                                        }
                                    }
                                }

                                M3Icon {
                                    visible: packCard.isSelected && packCard.isInstalled
                                    icon: "check"
                                    size: Theme.sf(15)
                                    color: Theme.primary
                                }

                                M3Button {
                                    visible: !packCard.isInstalled
                                    variant: "outlined"
                                    size: "xs"
                                    icon: "download"
                                    enabled: Dictation.downloadingPack.length === 0
                                    label: packCard.isDownloading ? (Dictation.downloadPct + "%") : "Get"
                                    onClicked: Dictation.downloadPack(String(packCard.modelData.id))
                                }

                                M3IconButton {
                                    visible: packCard.isInstalled && !packCard.isSelected
                                    icon: "delete"
                                    variant: "standard"
                                    danger: true
                                    buttonSize: 24
                                    iconSize: Theme.sf(13)
                                    accessibleName: "Delete model pack"
                                    onClicked: Dictation.deletePack(String(packCard.modelData.id))
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- 4. PERSONAL DICTIONARY & SNIPPETS ----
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
                    text: "Vocabulary Hotwords (natively biased inside TinyASR)"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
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

                                M3Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "close"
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

                    M3TextField {
                        Layout.fillWidth: true
                        fieldHeight: 34
                        placeholder: "Add hotword (e.g. Quickshell, Hyprland, TypeScript)…"
                        text: pane.newVocabWord
                        onEdited: (v) => pane.newVocabWord = v
                        onAccepted: pane.addVocabWord()
                    }

                    M3Button {
                        variant: "tonal"
                        size: "sm"
                        icon: "add"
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
                    spacing: 6

                    M3TextField {
                        Layout.preferredWidth: 168
                        fieldHeight: 34
                        placeholder: "When I say…"
                        text: pane.newSnipTrigger
                        onEdited: (v) => pane.newSnipTrigger = v
                    }

                    M3TextField {
                        Layout.fillWidth: true
                        fieldHeight: 34
                        placeholder: "Insert text…"
                        text: pane.newSnipValue
                        onEdited: (v) => pane.newSnipValue = v
                        onAccepted: pane.addSnippet()
                    }

                    M3Button {
                        variant: "tonal"
                        size: "sm"
                        icon: "add"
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
                            M3IconButton {
                                icon: "delete"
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

    // ---- 5. RECENT DICTATIONS ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 2
                text: "RECENT DICTATIONS (" + (Array.isArray(Dictation.history) ? Dictation.history.length : 0) + ")"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                font.letterSpacing: 0.7
            }
            M3Button {
                visible: Array.isArray(Dictation.history) && Dictation.history.length > 0
                variant: "text"
                size: "xs"
                icon: "delete"
                label: "Clear All"
                onClicked: Dictation.clearHistory()
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: histWrapCol.implicitHeight + 20
            radius: Theme.appCardRadius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                id: histWrapCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                Text {
                    visible: !Array.isArray(Dictation.history) || Dictation.history.length === 0
                    Layout.fillWidth: true
                    text: "No dictations yet. Press Super+Shift+V or hold Super+Alt+V anywhere to speak."
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.WordWrap
                }

                Repeater {
                    model: Array.isArray(Dictation.history) ? Dictation.history.slice(0, 12) : []
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        implicitHeight: hItemCol.implicitHeight + 14
                        radius: Theme.appControlRadius
                        color: Theme.surfaceContainerLow
                        border.width: 1
                        border.color: Theme.outline_variant

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 6
                            anchors.topMargin: 7
                            anchors.bottomMargin: 7
                            spacing: 8

                            ColumnLayout {
                                id: hItemCol
                                Layout.fillWidth: true
                                spacing: 3

                                Text {
                                    Layout.fillWidth: true
                                    text: String(modelData.text || "")
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: Helper.langBadge(modelData.lang) + " · " + String(modelData.words || 0) + " words · " + Helper.formatElapsed(modelData.durationMs)
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(9)
                                }
                            }

                            M3IconButton {
                                icon: "content_copy"
                                variant: "standard"
                                buttonSize: 26
                                iconSize: Theme.sf(13)
                                accessibleName: "Copy transcript"
                                onClicked: Dictation.copyText(String(modelData.text || ""))
                            }

                            M3IconButton {
                                icon: "delete"
                                variant: "standard"
                                danger: true
                                buttonSize: 26
                                iconSize: Theme.sf(13)
                                accessibleName: "Delete transcript"
                                onClicked: Dictation.deleteHistoryItem(index)
                            }
                        }
                    }
                }
            }
        }
    }
}
