import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."
import "../services/DictationHelper.js" as Helper

// Brutalist floating voice-dictation HUD (WhisperFlow style, powered by TinyASR).
// Non-focus-stealing so the cursor stays inside the user's target editor/browser/terminal.
// Positioned via ShellGeometry so it clears the dock cleanly.
PanelWindow {
    id: hud

    readonly property var targetScreen: ShellState.focusedScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    readonly property string targetScreenName: targetScreen ? String(targetScreen.name || "") : ""
    readonly property int bottomMargin: ShellGeometry.osdBottomMarginFor(targetScreenName)

    readonly property bool isListening: Dictation.state === "listening"
    readonly property bool isLoading: Dictation.state === "loading"
    readonly property bool isProcessing: Dictation.state === "processing"
    readonly property bool isDone: Dictation.state === "done"
    readonly property bool isError: Dictation.state === "error"
    readonly property bool isDownloading: Dictation.downloadingPack.length > 0 && !Dictation.active && !isDone && !isError
    readonly property bool shouldShow: Dictation.overlayVisible && !ShellState.screenLocked
    readonly property bool showTranscript: (isListening || isProcessing) && Dictation.displayText.length > 0

    property real showProgress: shouldShow ? 1.0 : 0.0
    Behavior on showProgress {
        enabled: !Config.reducedMotion
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }

    // Subtle blinking cursor while actively streaming text
    property bool cursorOn: true
    Timer {
        interval: 520
        repeat: true
        running: hud.isListening && hud.showTranscript && !Config.reducedMotion
        onTriggered: hud.cursorOn = !hud.cursorOn
    }

    // Gentle pulse for the recording indicator dot
    property real pulsePhase: 1.0
    SequentialAnimation {
        running: hud.isListening && !Config.reducedMotion
        loops: Animation.Infinite
        NumberAnimation { target: hud; property: "pulsePhase"; to: 0.35; duration: 620; easing.type: Easing.InOutSine }
        NumberAnimation { target: hud; property: "pulsePhase"; to: 1.0; duration: 620; easing.type: Easing.InOutSine }
    }

    screen: targetScreen
    visible: showProgress > 0.01
    anchors.bottom: true
    margins.bottom: bottomMargin
    implicitWidth: showTranscript ? 480 : (isDone ? 380 : 326)
    implicitHeight: cardCol.implicitHeight + 22
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-dictation"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Behavior on implicitWidth {
        enabled: !Config.reducedMotion
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.surface, 0.96)
        border.width: Config.highContrast ? 2 : 1
        border.color: {
            if (hud.isError) return Theme.error;
            if (hud.isListening && Dictation.speechActive) return Theme.primary;
            if (hud.isListening || hud.isProcessing) return Theme.alpha(Theme.primary, 0.65);
            if (hud.isDone) return Theme.primary;
            return Theme.outline_variant;
        }
        opacity: hud.showProgress
        transform: Translate {
            y: Math.round((1.0 - hud.showProgress) * 10)
        }
        Behavior on border.color { ColorAnimation { duration: 120 } }

        ColumnLayout {
            id: cardCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 14
            anchors.rightMargin: 12
            spacing: 8

            // ---- Live streaming transcript area (clean, frameless, generous type) ----
            Item {
                visible: hud.showTranscript
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(76, Math.max(22, transcriptTxt.implicitHeight + 4))
                clip: true

                Text {
                    id: transcriptTxt
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    wrapMode: Text.WordWrap
                    maximumLineCount: 3
                    elide: Text.ElideLeft
                    textFormat: Text.StyledText
                    lineHeight: 1.28
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    color: Theme.foreground
                    text: {
                        const esc = (s) => String(s || "")
                            .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
                        const c = esc(Dictation.liveCommitted);
                        const p = esc(Dictation.livePartial);
                        const cur = (hud.isListening && hud.cursorOn)
                            ? ("<font color=\"" + Theme.primary + "\">▍</font>")
                            : "";
                        if (c && p) return c + " <font color=\"" + Theme.on_surface_variant + "\">" + p + "</font>" + cur;
                        if (c) return c + cur;
                        return "<font color=\"" + Theme.on_surface_variant + "\">" + p + "</font>" + cur;
                    }
                }
            }

            // Hairline divider between transcript and waveform bar
            Rectangle {
                visible: hud.showTranscript
                Layout.fillWidth: true
                height: 1
                color: Theme.alpha(Theme.outline_variant, 0.65)
            }

            // ---- Done state snippet preview ----
            Text {
                visible: hud.isDone && Dictation.lastFinalText.length > 0
                Layout.fillWidth: true
                elide: Text.ElideRight
                maximumLineCount: 1
                text: Dictation.lastFinalText.replace(/\s+/g, " ")
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }

            // ---- Main crisp control & waveform strip ----
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                // Left status glyph / pulsing dot
                Row {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 7

                    Rectangle {
                        visible: hud.isListening
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7
                        height: 7
                        radius: Config.cornerRadius
                        color: Dictation.speechActive ? Theme.primary : Theme.error
                        opacity: Dictation.speechActive ? 1.0 : hud.pulsePhase
                    }

                    M3Icon {
                        visible: !hud.isListening
                        anchors.verticalCenter: parent.verticalCenter
                        icon: {
                            if (hud.isError) return "error";
                            if (hud.isDone) return "check";
                            if (hud.isDownloading) return "download";
                            return "hourglass_top";
                        }
                        size: Theme.sf(15)
                        color: hud.isError ? Theme.error : (hud.isDone ? Theme.primary : Theme.foreground)
                    }

                    Text {
                        visible: hud.isListening || hud.isLoading || hud.isProcessing
                        anchors.verticalCenter: parent.verticalCenter
                        text: Helper.langBadge(Dictation.activeLang)
                        color: hud.isListening ? Theme.foreground : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                        font.letterSpacing: 0.6
                    }
                }

                // Centered 20-bar symmetric reactive waveform (listening centerpiece)
                Item {
                    visible: hud.isListening
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24

                    Row {
                        anchors.centerIn: parent
                        spacing: 3

                        Repeater {
                            model: 20
                            delegate: Rectangle {
                                required property int index
                                // Map 16 engine bars cleanly across 20 symmetric visual bars
                                readonly property int srcIdx: Math.min(15, Math.floor((index * 16) / 20))
                                readonly property real envWeight: 1.0 - Math.abs(index - 9.5) / 13.5
                                readonly property real rawLevel: (Dictation.bars && srcIdx < Dictation.bars.length)
                                    ? Number(Dictation.bars[srcIdx]) || 0.0
                                    : 0.0
                                readonly property real level: Math.max(0.10, Math.min(1.0, rawLevel * (0.78 + 0.32 * envWeight)))
                                anchors.verticalCenter: parent.verticalCenter
                                width: 2
                                height: Math.max(3, Math.round(level * 22))
                                radius: Config.cornerRadius
                                color: Dictation.speechActive
                                    ? Theme.primary
                                    : Theme.alpha(Theme.on_surface_variant, 0.42 + 0.25 * envWeight)
                                Behavior on height {
                                    enabled: !Config.reducedMotion
                                    NumberAnimation { duration: 44; easing.type: Easing.OutQuad }
                                }
                            }
                        }
                    }
                }

                // Non-listening status message
                Text {
                    visible: !hud.isListening
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: hud.isDone || hud.isError
                    color: hud.isError ? Theme.error : Theme.foreground
                    text: {
                        if (hud.isLoading) return "Warming up TinyASR…";
                        if (hud.isProcessing) return "Polishing transcript…";
                        if (hud.isDone) {
                            const modeLbl = Config.dictationInjectMode === "copy" ? "Copied" : "Inserted";
                            return modeLbl + " · " + Dictation.lastWordCount + (Dictation.lastWordCount === 1 ? " word" : " words");
                        }
                        if (hud.isError) return Dictation.lastError || "Dictation error";
                        if (hud.isDownloading) return "Downloading " + Dictation.downloadItem + " · " + Dictation.downloadPct + "%";
                        return "";
                    }
                }

                // Live mono timer
                Text {
                    visible: hud.isListening
                    text: Helper.formatElapsed(Dictation.elapsedMs)
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.bold: true
                }

                // Clean inline action controls (listening / loading)
                Row {
                    visible: hud.isListening || hud.isLoading
                    spacing: 2

                    Rectangle {
                        width: 26
                        height: 24
                        radius: Config.cornerRadius
                        color: stopM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.14)
                        Accessible.role: Accessible.Button
                        Accessible.name: "Finish and insert dictation"

                        M3Icon {
                            anchors.centerIn: parent
                            icon: "check"
                            size: Theme.sf(14)
                            color: stopM.containsMouse ? Theme.on_primary : Theme.primary
                        }
                        MouseArea {
                            id: stopM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Dictation.stop()
                        }
                    }

                    Rectangle {
                        width: 24
                        height: 24
                        radius: Config.cornerRadius
                        color: cancelM.containsMouse ? Theme.alpha(Theme.error, 0.18) : "transparent"
                        Accessible.role: Accessible.Button
                        Accessible.name: "Cancel dictation"

                        M3Icon {
                            anchors.centerIn: parent
                            icon: "close"
                            size: Theme.sf(14)
                            color: cancelM.containsMouse ? Theme.error : Theme.on_surface_variant
                        }
                        MouseArea {
                            id: cancelM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Dictation.cancel()
                        }
                    }
                }

                // Quick Copy button on Done state
                Rectangle {
                    visible: hud.isDone && Dictation.lastFinalText.length > 0
                    width: 26
                    height: 24
                    radius: Config.cornerRadius
                    color: copyM.containsMouse ? Theme.alpha(Theme.primary, 0.18) : "transparent"
                    Accessible.role: Accessible.Button
                    Accessible.name: "Copy last dictation"

                    M3Icon {
                        anchors.centerIn: parent
                        icon: "content_copy"
                        size: Theme.sf(13)
                        color: copyM.containsMouse ? Theme.primary : Theme.on_surface_variant
                    }
                    MouseArea {
                        id: copyM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Dictation.copyText(Dictation.lastFinalText)
                    }
                }
            }

            // Hairline download progress bar
            Rectangle {
                visible: hud.isDownloading
                Layout.fillWidth: true
                height: 3
                color: Theme.surfaceContainerHighest
                Rectangle {
                    height: parent.height
                    width: Math.round(parent.width * Math.max(0.05, Math.min(1.0, Dictation.downloadPct / 100.0)))
                    color: Theme.primary
                    Behavior on width { NumberAnimation { duration: 180 } }
                }
            }
        }
    }
}
