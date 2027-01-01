import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."

// Dedicated Recording Studio modal.
// Displays a live ScreencopyView screen preview alongside recording settings.
Scope {
    id: root

    property bool open: false
    property var targetScreen: null
    property string selectedMonitorName: ""
    property var customRegion: null // null or { x, y, w, h, gx, gy, monName, monW, monH }

    property string audioMode: "system"    // "system" | "mic" | "custom" | "none"
    property string customAudioSource: ""
    property int recordFps: 30             // 30 | 60 | 0 (Auto)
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
    property bool monitorDialogOpen: false

    readonly property bool isDefaultMonitor: {
        const def = targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        if (!def || !previewScreen) return true;
        return String(def.name || "") === String(previewScreen.name || "");
    }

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
            monitorDialogOpen = false;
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
                color: Qt.rgba(0, 0, 0, root.open ? 0.44 : 0.0)
                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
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
                Keys.onEscapePressed: {
                    if (root.monitorDialogOpen) root.monitorDialogOpen = false;
                    else root.closed();
                }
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
                    readonly property int maxW: Math.max(460, (modalWin.screen ? modalWin.screen.width : modalWin.width) - 48)
                    readonly property int maxH: Math.max(360, (modalWin.screen ? modalWin.screen.height : modalWin.height) - 48)
                    width: Math.min(820, maxW)
                    height: Math.min(540, maxH)
                    radius: Theme.dialogRadius
                    color: Theme.alpha(Theme.surfaceContainer, 0.98)
                    border.width: 1
                    border.color: Theme.alpha(Theme.outline_variant, 0.5)
                    clip: true

                    property bool entered: false
                    opacity: entered ? 1.0 : 0.0
                    scale: entered ? 1.0 : 0.96
                    Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.motionDefaultSpatialDuration
                            easing.type: Theme.motionSpatialEasing
                            easing.overshoot: Theme.motionDefaultOvershoot
                        }
                    }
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
                            Layout.preferredHeight: 56
                            color: "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 22
                                anchors.rightMargin: 14
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: Theme.windowRounding
                                    color: Theme.alpha(Theme.error, 0.16)
                                    BaseIcon {
                                        anchors.centerIn: parent
                                        icon: "disc"
                                        size: Theme.sf(16)
                                        color: Theme.error
                                    }
                                }

                                Text {
                                    text: "Screen Recorder"
                                    color: Theme.on_surface
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeLarge
                                    font.weight: Font.DemiBold
                                }

                                Item { Layout.fillWidth: true }

                                BaseIconButton {
                                    variant: "standard"
                                    icon: "x"
                                    buttonSize: 36
                                    iconSize: Theme.sf(16)
                                    accessibleName: "Close screen recorder"
                                    onClicked: root.closed()
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 1
                            color: Theme.alpha(Theme.outline_variant, 0.4)
                        }

                        // ---- Main 2-Column Body
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 0

                            // LEFT: Live Screen View
                            CaptureRecordPreview {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.margins: 16
                                open: root.open
                                targetScreen: root.targetScreen
                                previewScreen: root.previewScreen
                                customRegion: root.customRegion
                                surfaceMaskColor: Theme.surfaceContainer
                            }

                            Rectangle {
                                Layout.fillHeight: true
                                width: 1
                                color: Theme.alpha(Theme.outline_variant, 0.65)
                            }

                            // RIGHT: Recording Settings Panel
                            CaptureRecordOptions {
                                Layout.preferredWidth: Math.min(352, Math.max(260, Math.round(frame.width * 0.45)))
                                Layout.fillHeight: true
                                previewScreen: root.previewScreen
                                customRegion: root.customRegion
                                isDefaultMonitor: root.isDefaultMonitor
                                monitorDialogOpen: root.monitorDialogOpen
                                audioMode: root.audioMode
                                customAudioSource: root.customAudioSource
                                audioSources: root.audioSources
                                recordFps: root.recordFps
                                recordFormat: root.recordFormat
                                recordQuality: root.recordQuality
                                countdownSecs: root.countdownSecs
                                constantFps: root.constantFps
                                onSelectMonitorRequested: root.monitorDialogOpen = !root.monitorDialogOpen
                                onPickRegionRequested: {
                                    root.monitorDialogOpen = false;
                                    root.pickRegionRequested();
                                }
                                onAudioModeSelected: (mode) => {
                                    root.audioMode = mode;
                                    if (mode === "custom" && !audioListProc.running) audioListProc.running = true;
                                }
                                onCustomAudioSourceSelected: (src) => { root.customAudioSource = src; }
                                onFormatSelected: (fmt) => { root.recordFormat = fmt; }
                                onFramerateModeSelected: (fps, isConstant) => {
                                    root.recordFps = fps;
                                    root.constantFps = isConstant;
                                }
                                onQualitySelected: (q) => { root.recordQuality = q; }
                                onCountdownSelected: (secs) => { root.countdownSecs = secs; }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 1
                            color: Theme.alpha(Theme.outline_variant, 0.4)
                        }

                        // ---- Footer Action Bar
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 64
                            color: Theme.surfaceContainerLow

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 22
                                anchors.rightMargin: 18
                                spacing: 10

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: {
                                        const parts = [root.recordFormat.toUpperCase()];
                                        if (root.constantFps) {
                                            parts.push("Constant " + (root.recordFps > 0 ? (root.recordFps + " fps") : "fps"));
                                        } else {
                                            parts.push(root.recordFps > 0 ? (root.recordFps + " fps") : "Auto fps");
                                        }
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

                                BaseButton {
                                    variant: "elevated"
                                    size: "md"
                                    label: "Cancel"
                                    accessibleName: "Cancel recording"
                                    onClicked: root.closed()
                                }

                                BaseButton {
                                    variant: "danger"
                                    size: "md"
                                    icon: "disc"
                                    iconFilled: true
                                    label: "Start Recording"
                                    accessibleName: "Start Recording"
                                    onClicked: root.startRequested()
                                }
                            }
                        }
                    }

                    // Select Monitor Dialog overlay (opens when "Recording default monitor" is pressed)
                    Rectangle {
                        visible: root.monitorDialogOpen
                        anchors.fill: parent
                        color: Qt.rgba(0, 0, 0, 0.56)
                        z: 20

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.monitorDialogOpen = false
                        }

                        Rectangle {
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 48, 340)
                            height: Math.min(parent.height - 48, monDlgCol.implicitHeight + 36)
                            radius: Theme.dialogRadius
                            color: Theme.surfaceContainer
                            border.width: 1
                            border.color: Theme.alpha(Theme.outline_variant, 0.5)

                            MouseArea { anchors.fill: parent }

                            ColumnLayout {
                                id: monDlgCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 18
                                spacing: 8

                                Text {
                                    text: "Select Monitor"
                                    color: Theme.on_surface
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeLarge
                                    font.weight: Font.DemiBold
                                }

                                Repeater {
                                    model: Quickshell.screens
                                    delegate: Rectangle {
                                        id: monOpt
                                        required property var modelData
                                        readonly property string monName: String(modelData && modelData.name || "")
                                        readonly property bool isDefault: {
                                            const def = root.targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
                                            return !!def && String(def.name || "") === monName;
                                        }
                                        readonly property bool isSel: !root.customRegion && !!root.previewScreen && root.previewScreen.name === monName
                                        Layout.fillWidth: true
                                        implicitHeight: 44
                                        radius: Theme.windowRounding
                                        color: isSel
                                            ? Theme.primary
                                            : (monOptM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                                        Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }
                                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 14
                                            anchors.rightMargin: 14
                                            spacing: 10

                                            BaseIcon {
                                                icon: "monitor"
                                                size: Theme.sf(15)
                                                color: monOpt.isSel ? Theme.on_primary : Theme.on_surface_variant
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1
                                                Text {
                                                    text: monOpt.isDefault ? ("Default Monitor (" + monOpt.monName + ")") : monOpt.monName
                                                    color: monOpt.isSel ? Theme.on_primary : Theme.on_surface
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fontSizeSmall
                                                    font.weight: monOpt.isSel ? Font.DemiBold : Font.Medium
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                Text {
                                                    text: (monOpt.modelData ? (monOpt.modelData.width + "×" + monOpt.modelData.height) : "")
                                                    color: monOpt.isSel ? Theme.alpha(Theme.on_primary, 0.8) : Theme.on_surface_variant
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Math.max(9, Theme.fontSizeSmall - 2)
                                                }
                                            }

                                            BaseIcon {
                                                visible: monOpt.isSel
                                                icon: "check"
                                                size: Theme.sf(15)
                                                color: Theme.on_primary
                                            }
                                        }

                                        MouseArea {
                                            id: monOptM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.selectedMonitorName = monOpt.monName;
                                                root.clearCustomRegionRequested();
                                                root.monitorDialogOpen = false;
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
}
