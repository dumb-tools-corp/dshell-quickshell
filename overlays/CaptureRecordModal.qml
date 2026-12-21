import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../popups"
import ".."

// Dedicated 760x520 Recording Studio modal (matching Launcher dimensions).
// Displays a live ScreencopyView screen preview alongside comprehensive recording settings.
Scope {
    id: root

    property bool open: false
    property var targetScreen: null
    property string selectedMonitorName: ""
    property var customRegion: null // null or { x, y, w, h, gx, gy, monName, monW, monH }

    property string audioMode: "none"      // "none" | "system" | "mic" | "custom"
    property string customAudioSource: ""
    property int recordFps: 60             // 60 | 30 | 0 (Auto)
    property string recordFormat: "mp4"    // "mp4" | "mkv" | "gif"
    property string recordQuality: "high"  // "standard" | "high" | "lossless"
    property int countdownSecs: 3          // 0 | 3 | 5
    property bool constantFps: false       // wf-recorder -D (--no-damage)

    signal closed()
    signal pickRegionRequested()
    signal clearCustomRegionRequested()
    signal startRequested()

    property var audioSources: []
    property bool _windowAlive: false

    // Keep PanelWindow alive briefly after hiding ScreencopyView so Qt's render loop
    // frees WlDmaBufferQSGTexture with a current GL context.
    Timer {
        id: teardownTimer
        interval: 90
        repeat: false
        onTriggered: {
            if (!root.open) root._windowAlive = false;
        }
    }

    function _activateModal() {
        teardownTimer.stop();
        if (!selectedMonitorName && targetScreen && targetScreen.name) {
            selectedMonitorName = targetScreen.name;
        }
        _windowAlive = true;
        if (!audioListProc.running) audioListProc.running = true;
    }

    Component.onCompleted: {
        if (open) _activateModal();
    }

    onOpenChanged: {
        if (open) {
            _activateModal();
        } else {
            teardownTimer.restart();
        }
    }

    readonly property var previewScreen: {
        const screens = Quickshell.screens || [];
        if (selectedMonitorName) {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i] && screens[i].name === selectedMonitorName) return screens[i];
            }
        }
        return targetScreen || (screens.length > 0 ? screens[0] : null);
    }

    Process {
        id: audioListProc
        command: [
            "sh", "-c",
            "pactl list sources 2>/dev/null | awk '" +
            "/^[[:space:]]*Name:/ { name=$2 } " +
            "/^[[:space:]]*Description:/ { sub(/^[[:space:]]*Description:[[:space:]]*/, \"\"); " +
            "if (name != \"\") { print name \"\\t\" $0; name=\"\" } }'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = String(text || "");
                const lines = raw.length > 0 ? raw.split("\n") : [];
                const arr = [];
                for (let i = 0; i < lines.length; i++) {
                    const parts = lines[i].split("\t");
                    if (parts.length < 1) continue;
                    const name = parts[0].trim();
                    if (!name) continue;
                    const desc = parts.length >= 2 ? parts[1].trim() : "";
                    const isMon = name.endsWith(".monitor");
                    const fallbackTail = name.replace(/\.monitor$/, "").split(".").pop();
                    const label = desc.length > 0
                        ? (isMon ? desc : ("Mic: " + desc))
                        : ((isMon ? "Monitor: " : "Mic: ") + fallbackTail);
                    arr.push({
                        name: name,
                        label: label,
                        isMonitor: isMon
                    });
                }
                root.audioSources = arr;
                const stillPresent = arr.some(s => s.name === root.customAudioSource);
                if ((!root.customAudioSource || !stillPresent) && arr.length > 0) {
                    root.customAudioSource = String(arr[0].name || "");
                }
            }
        }
    }

    LazyLoader {
        active: root._windowAlive

        PanelWindow {
            id: modalWin
            screen: root.targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-record-modal"
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            mask: Region { item: root.open ? keyScope : null }

            // Scrim backdrop
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, root.open ? 0.42 : 0.0)
                Behavior on color { ColorAnimation { duration: 120 } }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.closed()
                }
            }

            FocusScope {
                id: keyScope
                anchors.fill: parent
                focus: root.open
                Component.onCompleted: if (root.open) Qt.callLater(() => forceActiveFocus())
                Connections {
                    target: root
                    function onOpenChanged() {
                        if (root.open) Qt.callLater(() => keyScope.forceActiveFocus());
                    }
                }
                Keys.onEscapePressed: root.closed()
                Keys.onReturnPressed: root.startRequested()
                Keys.onEnterPressed: root.startRequested()
                Keys.onPressed: (ev) => {
                    if (ev.key === Qt.Key_R && !(ev.modifiers & (Qt.ControlModifier | Qt.AltModifier))) {
                        root.pickRegionRequested();
                        ev.accepted = true;
                    }
                }

                // Centered responsive modal frame (clamped to screen bounds)
                Rectangle {
                    id: frame
                    visible: root.open
                    anchors.centerIn: parent
                    readonly property int maxW: Math.max(420, (modalWin.screen ? modalWin.screen.width : modalWin.width) - 48)
                    readonly property int maxH: Math.max(340, (modalWin.screen ? modalWin.screen.height : modalWin.height) - 48)
                    width: Math.min(760, maxW)
                    height: Math.min(520, maxH)
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.surface, 0.97)
                    border.width: 1
                    border.color: Theme.popupBorderColor
                    clip: true

                    property bool entered: false
                    opacity: entered ? 1.0 : 0.0
                    scale: entered ? 1.0 : 0.96
                    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    Component.onCompleted: Qt.callLater(() => frame.entered = root.open)
                    Connections {
                        target: root
                        function onOpenChanged() { frame.entered = root.open; }
                    }

                    // Absorb clicks inside frame
                    MouseArea { anchors.fill: parent }

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        // ---- Header Bar
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 48
                            color: "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14
                                spacing: 10

                                Rectangle {
                                    width: 10; height: 10; radius: 5
                                    color: Theme.error
                                }

                                Text {
                                    text: "Screen Recorder"
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeLarge
                                    font.bold: true
                                }

                                Rectangle {
                                    implicitWidth: targetBadgeLbl.implicitWidth + 14
                                    height: 22
                                    radius: Config.cornerRadius
                                    color: Theme.alpha(Theme.primary, 0.16)
                                    border.width: 1
                                    border.color: Theme.alpha(Theme.primary, 0.45)
                                    Text {
                                        id: targetBadgeLbl
                                        anchors.centerIn: parent
                                        text: root.customRegion
                                            ? ("Region · " + root.customRegion.w + "×" + root.customRegion.h)
                                            : ("Display · " + (root.previewScreen ? (root.previewScreen.name + " (" + root.previewScreen.width + "×" + root.previewScreen.height + ")") : "Screen"))
                                        color: Theme.primary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(10)
                                        font.bold: true
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    width: 26; height: 26
                                    radius: Config.cornerRadius
                                    color: closeM.containsMouse ? Theme.alpha(Theme.error, 0.20) : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "✕"
                                        color: closeM.containsMouse ? Theme.error : Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(12)
                                        font.bold: true
                                    }
                                    MouseArea {
                                        id: closeM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.closed()
                                    }
                                }
                            }
                        }

                        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

                        // ---- Main 2-Column Body
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 0

                            // LEFT: Live Screen View + Source Selection
                            CaptureRecordPreview {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.margins: 14
                                open: root.open
                                previewScreen: root.previewScreen
                                customRegion: root.customRegion
                                onMonitorSelected: (monName) => {
                                    root.selectedMonitorName = monName;
                                    root.clearCustomRegionRequested();
                                }
                                onPickRegionRequested: root.pickRegionRequested()
                            }

                            Rectangle { Layout.fillHeight: true; width: 1; color: Theme.outline_variant }

                            // RIGHT: Comprehensive Recording Settings Panel
                            CaptureRecordOptions {
                                Layout.preferredWidth: Math.min(318, Math.max(220, Math.round(frame.width * 0.44)))
                                Layout.fillHeight: true
                                audioMode: root.audioMode
                                customAudioSource: root.customAudioSource
                                audioSources: root.audioSources
                                recordFps: root.recordFps
                                recordFormat: root.recordFormat
                                recordQuality: root.recordQuality
                                countdownSecs: root.countdownSecs
                                constantFps: root.constantFps
                                onAudioModeSelected: (mode) => {
                                    root.audioMode = mode;
                                    if (mode === "custom" && !audioListProc.running) audioListProc.running = true;
                                }
                                onCustomAudioSourceSelected: (src) => { root.customAudioSource = src; }
                                onFormatSelected: (fmt) => { root.recordFormat = fmt; }
                                onFpsSelected: (fps) => { root.recordFps = fps; }
                                onQualitySelected: (q) => { root.recordQuality = q; }
                                onCountdownSelected: (secs) => { root.countdownSecs = secs; }
                                onConstantFpsToggled: root.constantFps = !root.constantFps
                            }
                        }

                        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

                        // ---- Footer Action Bar
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 50
                            color: "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 10

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: {
                                        const parts = [root.recordFormat.toUpperCase()];
                                        parts.push(root.recordFps > 0 ? (root.recordFps + "fps") : "Auto fps");
                                        if (root.recordFormat !== "gif") {
                                            parts.push(root.audioMode === "none" ? "Muted" : (root.audioMode === "system" ? "System Audio" : (root.audioMode === "mic" ? "Microphone" : "Custom Audio")));
                                        }
                                        if (root.countdownSecs > 0) parts.push(root.countdownSecs + "s countdown");
                                        return parts.join(" · ");
                                    }
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }

                                Rectangle {
                                    width: 78; height: 32
                                    radius: Config.cornerRadius
                                    activeFocusOnTab: true
                                    color: (cancelBtnM.containsMouse || activeFocus) ? Theme.surface_variant : "transparent"
                                    border.width: activeFocus ? 2 : 1; border.color: activeFocus ? Theme.primary : Theme.outline_variant
                                    Accessible.role: Accessible.Button
                                    Accessible.name: "Cancel recording"
                                    Keys.onReturnPressed: (ev) => { root.closed(); ev.accepted = true; }
                                    Keys.onEnterPressed: (ev) => { root.closed(); ev.accepted = true; }
                                    Keys.onSpacePressed: (ev) => { root.closed(); ev.accepted = true; }
                                    Text {
                                        anchors.centerIn: parent
                                        text: "Cancel"
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                    }
                                    MouseArea {
                                        id: cancelBtnM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.closed()
                                    }
                                }

                                Rectangle {
                                    width: startBtnRow.implicitWidth + 24; height: 32
                                    radius: Config.cornerRadius
                                    activeFocusOnTab: true
                                    color: (startBtnM.containsMouse || activeFocus) ? Qt.lighter(Theme.error, 1.1) : Theme.error
                                    border.width: activeFocus ? 2 : 0
                                    border.color: Theme.foreground
                                    Accessible.role: Accessible.Button
                                    Accessible.name: "Start Recording"
                                    Keys.onReturnPressed: (ev) => { root.startRequested(); ev.accepted = true; }
                                    Keys.onSpacePressed: (ev) => { root.startRequested(); ev.accepted = true; }
                                    Row {
                                        id: startBtnRow
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Text { text: Theme.icon("󰑋"); color: Theme.on_error; font.family: Theme.iconFontFor("󰑋"); font.pixelSize: Theme.fontSize }
                                        Text { text: "Start Recording"; color: Theme.on_error; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true }
                                    }
                                    MouseArea {
                                        id: startBtnM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.startRequested()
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
