import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable Audio & Mixer panel:
// - When `embeddedInSettings` is true (standalone Settings app), merges Output + Output Devices,
//   Input + Input Devices, App Mixer, and Hardware Profiles inline on one clean M3 Expressive page.
// - When `embeddedInSettings` is false (compact bar VolumePopup), uses a compact hub + drill-in sub-pages.
ColumnLayout {
    id: root

    property bool showBack: false
    property bool embeddedInSettings: false
    property bool active: true
    property string page: "" // "" | "output" | "apps" | "input" | "profiles" (bar popup only)
    readonly property string subPageTitle: (!embeddedInSettings && page !== "" && pageMeta[page]) ? pageMeta[page].title : ""
    signal backClicked()
    signal requestDismiss()

    readonly property var captureStreams: Array.isArray(Audio.inputStreams) ? Audio.inputStreams : []
    readonly property var cardsList: Array.isArray(Audio.audioCards) ? Audio.audioCards : []
    readonly property int totalStreams: Audio.appStreams.length + captureStreams.length
    readonly property int fontSizeMicro: Math.max(9, Math.round(10 * Config.fontScale))

    property int pageDir: 1
    property real pageAnim: 1.0
    NumberAnimation {
        id: pageTransition
        target: root
        property: "pageAnim"
        from: 0.0
        to: 1.0
        duration: Theme.motionDefaultSpatialDuration
        easing.type: Theme.motionSpatialEasing
        easing.overshoot: Theme.motionDefaultOvershoot * 0.45
    }

    readonly property var pageMeta: ({
        "":       { title: "Audio & Mixer",     glyph: "volume_up", subtitle: "" },
        output:   { title: "Output Devices",    glyph: "speaker",   subtitle: "AUDIO" },
        apps:     { title: "App Mixer",         glyph: "tune",      subtitle: "AUDIO" },
        input:    { title: "Input Devices",     glyph: "mic",       subtitle: "AUDIO" },
        profiles: { title: "Hardware Profiles", glyph: "settings",  subtitle: "AUDIO" }
    })

    readonly property string streamsSummary: {
        const play = Audio.appStreams.length;
        const rec = captureStreams.length;
        if (play > 0 && rec > 0) return play + " playing · " + rec + " recording";
        if (play > 0) return play === 1 ? "1 app playing" : (play + " apps playing");
        if (rec > 0) return rec === 1 ? "1 app recording" : (rec + " apps recording");
        return "No active streams";
    }

    readonly property string primaryProfileSummary: {
        if (cardsList.length === 0) return "No audio cards";
        const c = cardsList[0];
        const act = String(c && c.activeProfile || "");
        const profs = Array.isArray(c && c.profiles) ? c.profiles : [];
        for (let i = 0; i < profs.length; i++) {
            if (profs[i] && profs[i].name === act) {
                return String(profs[i].description || act);
            }
        }
        return act || String(c && (c.description || c.name) || "Audio card");
    }

    spacing: embeddedInSettings ? 18 : 10
    transform: Translate { x: Math.round((1.0 - root.pageAnim) * 16 * root.pageDir) }
    opacity: 0.25 + 0.75 * root.pageAnim

    function navigate(id) {
        if (root.embeddedInSettings || id === root.page) return;
        root.pageDir = (id === "") ? -1 : 1;
        root.page = id;
        if (id === "profiles" && typeof Audio.refreshCards === "function") {
            Audio.refreshCards();
        }
        pageTransition.restart();
    }

    function goBack() {
        if (!root.embeddedInSettings && root.page !== "") root.navigate("");
        else root.backClicked();
    }

    function launchPulsemixer() {
        Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "open", "audio"]);
        root.requestDismiss();
    }

    onActiveChanged: {
        if (active && typeof Audio.refreshCards === "function") {
            Audio.refreshCards();
        }
        if (!active) {
            page = "";
        }
    }
    Component.onCompleted: {
        if (active && typeof Audio.refreshCards === "function") {
            Audio.refreshCards();
        }
    }

    PanelHeader {
        visible: !root.embeddedInSettings
        showBack: root.showBack || root.page !== ""
        glyph: (root.pageMeta[root.page] && root.pageMeta[root.page].glyph) || "volume_up"
        title: (root.pageMeta[root.page] && root.pageMeta[root.page].title) || "Audio & Mixer"
        subtitle: root.page === ""
            ? (Audio.sinkMuted ? "MUTED" : (Math.round(Audio.sinkVolume * 100) + "% · " + Audio.nodeLabel(Audio.sink, "Default Output"))).toUpperCase()
            : ((root.pageMeta[root.page] && root.pageMeta[root.page].subtitle) || "")
        onBackClicked: root.goBack()

        IconButton {
            visible: root.page === "profiles"
            glyph: "refresh"
            accessibleName: "Refresh audio cards"
            onClicked: if (typeof Audio.refreshCards === "function") Audio.refreshCards()
        }

        IconButton {
            visible: root.page === "" && !root.embeddedInSettings
            glyph: "tune"
            accessibleName: "Open Audio Settings"
            onClicked: root.launchPulsemixer()
        }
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
                    icon: "bolt"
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
                        icon: "speaker"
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
                        leadingIcon: "speaker"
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

        // ---- 3. APP MIXER (INLINE PER-APP PLAYBACK & RECORDING STREAMS) ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    text: "App Mixer"
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }

                Text {
                    text: root.streamsSummary
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                }
            }

            M3Card {
                visible: root.totalStreams > 0
                variant: "filled"
                padding: 14
                spacing: 10

                AudioStreamsSection {
                    captureStreams: root.captureStreams
                }
            }

            M3Card {
                visible: root.totalStreams === 0
                variant: "outlined"
                padding: 18
                spacing: 4

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8
                    M3Icon { icon: "volume_off"; size: Theme.sf(16); color: Theme.outline }
                    Text {
                        text: "No active audio streams"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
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

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "OUTPUT"
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    font.bold: true
                    font.letterSpacing: 0.7
                    color: Theme.primary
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

                M3Chip {
                    variant: "filter"
                    chipHeight: 22
                    icon: "bolt"
                    label: "150%"
                    selected: !!Audio.overAmplification
                    onClicked: Config.set("audioOverAmplification", !Audio.overAmplification)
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

        M3Card {
            visible: !!Audio.source
            variant: "filled"
            padding: 10
            spacing: 7

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "INPUT"
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    font.bold: true
                    font.letterSpacing: 0.7
                    color: Theme.primary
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
            Layout.fillWidth: true
            spacing: 4

            SectionLabel { title: "AUDIO SETTINGS" }

            NavRow {
                glyph: "speaker"
                title: "Output Devices"
                subtitle: Audio.nodeLabel(Audio.sink, "Default Output")
                badge: Audio.outputDevices.length > 0 ? String(Audio.outputDevices.length) : ""
                shortcut: "1"
                shortcutActive: root.active && !root.embeddedInSettings && root.page === ""
                onClicked: root.navigate("output")
            }

            NavRow {
                glyph: "tune"
                title: "App Mixer"
                subtitle: root.streamsSummary
                badge: root.totalStreams > 0 ? String(root.totalStreams) : ""
                shortcut: "2"
                shortcutActive: root.active && !root.embeddedInSettings && root.page === ""
                onClicked: root.navigate("apps")
            }

            NavRow {
                visible: !!Audio.source
                glyph: "mic"
                title: "Input Devices"
                subtitle: Audio.nodeLabel(Audio.source, "Default Input")
                badge: Audio.inputDevices.length > 0 ? String(Audio.inputDevices.length) : ""
                shortcut: "3"
                shortcutActive: root.active && !root.embeddedInSettings && root.page === ""
                onClicked: root.navigate("input")
            }

            NavRow {
                visible: root.cardsList.length > 0
                glyph: "settings"
                title: "Hardware Profiles"
                subtitle: root.primaryProfileSummary
                badge: String(root.cardsList.length)
                shortcut: "4"
                shortcutActive: root.active && !root.embeddedInSettings && root.page === ""
                onClicked: root.navigate("profiles")
            }
        }
    }

    // =========================================================================
    // BAR POPUP SUB-PAGES (when !embeddedInSettings)
    // =========================================================================
    ColumnLayout {
        visible: !root.embeddedInSettings && root.page === "output"
        Layout.fillWidth: true
        spacing: 10

        ColumnLayout {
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
                    interactive: true
                    selected: isSel
                    padX: 12
                    padY: 8
                    leadingIcon: "speaker"
                    headline: Audio.nodeLabel(modelData, "Output")
                    onClicked: Audio.setDefaultOutput(modelData)

                    M3RadioButton {
                        checked: isSel
                        onClicked: Audio.setDefaultOutput(modelData)
                    }
                }
            }
        }

        M3ListItem {
            position: "single"
            leadingIcon: "bolt"
            headline: "Overamplification (150%)"
            supportingText: "Allow output volume above 100%"
            ToggleSwitch {
                checked: !!Audio.overAmplification
                onToggled: Config.set("audioOverAmplification", !Audio.overAmplification)
            }
        }
    }

    ColumnLayout {
        visible: !root.embeddedInSettings && root.page === "apps"
        Layout.fillWidth: true
        spacing: 10

        AudioStreamsSection {
            captureStreams: root.captureStreams
        }

        M3Card {
            visible: root.totalStreams === 0
            variant: "outlined"
            padding: 18
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "No active audio streams"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.on_surface_variant
            }
        }
    }

    ColumnLayout {
        visible: !root.embeddedInSettings && root.page === "input"
        Layout.fillWidth: true
        spacing: 10

        ColumnLayout {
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
                    interactive: true
                    selected: isSel
                    padX: 12
                    padY: 8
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

    ColumnLayout {
        visible: !root.embeddedInSettings && root.page === "profiles"
        Layout.fillWidth: true
        spacing: 8

        Repeater {
            model: root.cardsList
            delegate: M3Card {
                id: popCardBox
                required property var modelData
                variant: "filled"
                padding: 10
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: String(popCardBox.modelData.description || popCardBox.modelData.name || "Audio Card")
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
                        model: {
                            const raw = Array.isArray(popCardBox.modelData.profiles) ? popCardBox.modelData.profiles : [];
                            const act = String(popCardBox.modelData.activeProfile || "");
                            return raw.filter(p => p && (p.available !== false || p.name === act));
                        }
                        delegate: M3Chip {
                            id: popProfChip
                            required property var modelData
                            variant: "filter"
                            chipHeight: 26
                            selected: popCardBox.modelData.activeProfile === modelData.name
                            enabled: modelData.available !== false
                            label: String(modelData.description || modelData.name || "")
                            onClicked: {
                                if (typeof Audio.setCardProfile === "function") {
                                    Audio.setCardProfile(String(popCardBox.modelData.name || ""), String(popProfChip.modelData.name || ""));
                                }
                            }
                        }
                    }
                }
            }
        }

        M3Button {
            fillWidth: true
            variant: "tonal"
            size: "sm"
            icon: "tune"
            label: "Open Sound Settings"
            onClicked: root.launchPulsemixer()
        }
    }
}
