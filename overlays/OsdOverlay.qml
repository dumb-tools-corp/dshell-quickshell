import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

// Native Shell OSD Pill Overlay for Volume, Mic Mute, Touchpad, Brightness, Power Profile,
// Night Light, Caffeine, System Toggles, and Caps/Num Lock.
// Lazy-loaded & non-interactive (click-through).
//
// IPC:
//   quickshell ipc call osd volumeUp | volumeDown | volumeToggle | micToggle
//   quickshell ipc call osd brightnessUp | brightnessDown
//   quickshell ipc call osd display <icon> <label> <percent>
//   quickshell ipc call osd caps <bool> | num <bool> | touchpad <bool>
Scope {
    id: root

    property bool armed: false
    property bool shown: false
    property bool windowLoaded: false
    readonly property bool activeFullscreen: !!ShellState.activeWindowFullscreen
    onShownChanged: {
        ShellState.osdVisible = shown;
        if (shown) {
            unloadTimer.stop();
            root.windowLoaded = true;
        } else if (root.windowLoaded) {
            unloadTimer.restart();
        }
    }
    Component.onDestruction: ShellState.osdVisible = false

    Timer {
        id: unloadTimer
        interval: 180
        repeat: false
        onTriggered: {
            if (!root.shown) root.windowLoaded = false;
        }
    }
    property string osdIcon: "󰕾"
    property string osdLabel: ""
    property int osdPercent: -1       // -1 = status-only pill (no progress bar)
    property color osdAccent: Theme.primary

    property real _lastSinkVol: -1
    property bool _lastSinkMuted: false
    property bool _lastSrcMuted: false
    property int _lastBright: -1
    property string _lastProfile: ""
    property bool _lastNightLight: false
    property string _pendingLockCheck: "" // "" | "init" | "caps" | "num"
    property string _pendingStepKind: ""  // "" | "volume" | "mic" | "brightness"
    property double _lastMicToggleMs: 0

    Timer {
        id: stepSettleTimer
        interval: 45
        repeat: false
        onTriggered: {
            const k = root._pendingStepKind;
            root._pendingStepKind = "";
            if (k === "volume") root.showVolumeNow();
            else if (k === "mic") root.showMicNow();
            else if (k === "brightness") root.showBrightnessNow();
        }
    }

    function scheduleStepShow(kind) {
        root._pendingStepKind = kind;
        stepSettleTimer.restart();
    }

    Timer {
        id: lockReadDelay
        interval: 25
        repeat: false
        onTriggered: ShellState.refreshKeyboardLeds()
    }

    function queryLockState(mode) {
        root._pendingLockCheck = mode;
        lockReadDelay.restart();
    }

    Connections {
        target: ShellState
        ignoreUnknownSignals: true
        function onKeyboardLedsRefreshed(caps, num) {
            const mode = root._pendingLockCheck;
            root._pendingLockCheck = "";
            if (mode === "caps" && !ShellState.screenLocked) {
                root.present("󰪛", caps ? "Caps Lock On" : "Caps Lock Off", -1, caps ? Theme.warning : Theme.on_surface_variant, true);
            } else if (mode === "num" && !ShellState.screenLocked) {
                root.present("󰎠", num ? "Num Lock On" : "Num Lock Off", -1, num ? Theme.primary : Theme.on_surface_variant, true);
            }
        }
        function onActiveWindowFullscreenChanged() {
            if (ShellState.activeWindowFullscreen && Config.osdSuppressFullscreen && root.shown) {
                root.shown = false;
            }
        }
    }

    Component.onCompleted: {
        queryLockState("init");
    }

    readonly property var targetScreen: ShellState.focusedScreen
    readonly property string targetScreenName: root.targetScreen ? String(root.targetScreen.name || "") : ""
    readonly property int dockInset: ShellState.dockInsetFor(root.targetScreenName)

    function toneToColor(tone) {
        const t = String(tone || "").toLowerCase();
        if (t === "error" || t === "danger") return Theme.error;
        if (t === "warning" || t === "warn") return Theme.warning;
        if (t === "success" || t === "ok") return Theme.success;
        if (t === "muted") return Theme.on_surface_variant;
        return Theme.primary;
    }

    function present(icon, label, pct, accentColor, critical) {
        if (!Config.nativeOsdEnabled || ShellState.screenLocked) return;
        if (Config.osdSuppressFullscreen && root.activeFullscreen && !critical) return;
        root.osdIcon = String(icon || "󰕾");
        root.osdLabel = String(label || "");
        root.osdPercent = (pct === undefined || pct === null) ? -1 : Math.round(Number(pct));
        root.osdAccent = accentColor || Theme.primary;
        root.shown = true;
        hideTimer.restart();
    }

    function showVolumeNow() {
        if (root._pendingStepKind === "volume") {
            stepSettleTimer.stop();
            root._pendingStepKind = "";
        }
        const pct = Math.round(Audio.sinkVolume * 100);
        root._lastSinkVol = Audio.sinkVolume;
        root._lastSinkMuted = Audio.sinkMuted;
        root.present(
            Audio.volumeIcon,
            Audio.sinkMuted ? "Audio Muted" : ("Volume " + pct + "%"),
            Audio.sinkMuted ? 0 : Math.min(100, pct),
            Audio.sinkMuted ? Theme.error : (pct > 100 ? Theme.warning : Theme.primary)
        );
    }

    function showMicNow() {
        if (root._pendingStepKind === "mic") {
            stepSettleTimer.stop();
            root._pendingStepKind = "";
        }
        root._lastSrcMuted = Audio.sourceMuted;
        root.present(
            Audio.sourceMuted ? "󰍭" : "󰍬",
            Audio.sourceMuted ? "Microphone Muted" : "Microphone Live",
            -1,
            Audio.sourceMuted ? Theme.error : Theme.success,
            true
        );
    }

    function showBrightnessNow() {
        if (root._pendingStepKind === "brightness") {
            stepSettleTimer.stop();
            root._pendingStepKind = "";
        }
        root._lastBright = Brightness.percent;
        const pct = Math.max(0, Math.min(100, Brightness.percent));
        const ic = pct < 35 ? "󰃞" : (pct < 70 ? "󰃟" : "󰃠");
        root.present(ic, "Brightness " + pct + "%", pct, Theme.warning);
    }

    Timer {
        id: armTimer
        interval: 1800
        repeat: false
        running: true
        onTriggered: {
            root._lastSinkVol = Audio.sinkVolume;
            root._lastSinkMuted = Audio.sinkMuted;
            root._lastSrcMuted = Audio.sourceMuted;
            root._lastBright = Brightness.percent;
            root._lastProfile = String(Battery.powerProfile || "");
            root._lastNightLight = NightLight.enabled;
            root.armed = true;
        }
    }

    Timer {
        id: hideTimer
        interval: 1550
        repeat: false
        onTriggered: root.shown = false
    }

    Connections {
        target: ShellState
        function onOsdRequested(icon, label, percent, tone) {
            const t = String(tone || "").toLowerCase();
            const isCritical = (t === "error" || t === "danger");
            root.present(icon, label, percent, root.toneToColor(tone), isCritical);
        }
    }

    Connections {
        target: Audio
        function onSinkVolumeChanged() {
            if (!root.armed) return;
            if (Math.abs(Audio.sinkVolume - root._lastSinkVol) < 0.005) return;
            root.showVolumeNow();
        }
        function onSinkMutedChanged() {
            if (!root.armed || Audio.sinkMuted === root._lastSinkMuted) return;
            root.showVolumeNow();
        }
        function onSourceMutedChanged() {
            if (!root.armed || Audio.sourceMuted === root._lastSrcMuted) return;
            root.showMicNow();
        }
    }

    Connections {
        target: Brightness
        function onPercentChanged() {
            if (!root.armed || Brightness.percent === root._lastBright || Brightness.percent < 0) return;
            root.showBrightnessNow();
        }
    }

    Connections {
        target: Battery
        function onPowerProfileChanged() {
            const p = String(Battery.powerProfile || "");
            if (!root.armed || !p || p === root._lastProfile) return;
            root._lastProfile = p;
            const ic = p === "performance" ? "󰓅" : (p === "power-saver" ? "󰌪" : "󰾅");
            const col = p === "performance" ? Theme.error : (p === "power-saver" ? Theme.success : Theme.primary);
            root.present(ic, "Power: " + Battery.powerProfileLabel, -1, col);
        }
    }

    Connections {
        target: NightLight
        function onEnabledChanged() {
            if (!root.armed || NightLight.enabled === root._lastNightLight) return;
            root._lastNightLight = NightLight.enabled;
            root.present(
                NightLight.enabled ? "󰖔" : "󰖙",
                NightLight.enabled ? ("Night Light On (" + NightLight.temp + ")") : "Night Light Off",
                -1,
                NightLight.enabled ? Theme.warning : Theme.on_surface_variant
            );
        }
    }

    IpcHandler {
        target: "osd"
        function volumeUp(): void {
            Audio.stepSinkVolume(0.05);
            root.scheduleStepShow("volume");
        }
        function volumeDown(): void {
            Audio.stepSinkVolume(-0.05);
            root.scheduleStepShow("volume");
        }
        function volumeToggle(): void {
            Audio.toggleNodeMute(Audio.sink);
            root.scheduleStepShow("volume");
        }
        function micToggle(): void {
            const now = Date.now();
            if (now - root._lastMicToggleMs < 180) return;
            root._lastMicToggleMs = now;
            if (Audio.source && Audio.source.audio) {
                Audio.toggleNodeMute(Audio.source);
            } else {
                Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]);
            }
            root.scheduleStepShow("mic");
        }
        function brightnessUp(): void {
            Brightness.step(5);
            root.scheduleStepShow("brightness");
        }
        function brightnessDown(): void {
            Brightness.step(-5);
            root.scheduleStepShow("brightness");
        }
        function display(icon: string, label: string, percent: int): void {
            root.present(icon, label, percent, Theme.primary);
        }
        function caps(enabled: bool): void {
            ShellState.capsLockOn = enabled;
            if (!ShellState.screenLocked)
                root.present("󰪛", enabled ? "Caps Lock On" : "Caps Lock Off", -1, enabled ? Theme.warning : Theme.on_surface_variant, true);
        }
        function num(enabled: bool): void {
            ShellState.numLockOn = enabled;
            if (!ShellState.screenLocked)
                root.present("󰎠", enabled ? "Num Lock On" : "Num Lock Off", -1, enabled ? Theme.primary : Theme.on_surface_variant, true);
        }
        function touchpad(enabled: bool): void {
            ShellState.touchpadDisabled = !enabled;
            if (!ShellState.screenLocked)
                root.present(
                    enabled ? "touchpad_mouse" : "touchpad_mouse_off",
                    enabled ? "Touchpad Enabled" : "Touchpad Disabled",
                    -1,
                    enabled ? Theme.success : Theme.warning,
                    true
                );
        }
        function checkCaps(): void {
            root.queryLockState("caps");
        }
        function checkNum(): void {
            root.queryLockState("num");
        }
        function layout(name: string): void {
            const raw = String(name || "dwindle").trim().toLowerCase();
            const k = (raw === "dwindle" || raw === "master" || raw === "scrolling")
                ? raw
                : ((raw === "floating" || raw === "lua:floating") ? "lua:floating" : "dwindle");
            ShellState.activeLayout = k;
            const meta = {
                "dwindle":     { icon: "view_quilt",    label: "Layout: Dwindle",   col: Theme.primary },
                "master":      { icon: "dashboard",     label: "Layout: Master",    col: Theme.success },
                "scrolling":   { icon: "view_carousel", label: "Layout: Scrolling", col: Theme.warning },
                "lua:floating": { icon: "window",       label: "Layout: Floating",  col: Theme.secondary }
            };
            const m = meta[k] || meta.dwindle;
            root.present(m.icon, m.label, -1, m.col);
        }
    }

    LazyLoader {
        active: root.windowLoaded

        PanelWindow {
            id: osdWin
            screen: root.targetScreen
            anchors { bottom: true }
            margins.bottom: 15 + root.dockInset
            implicitWidth: Math.max(210, Math.min(440, pillRow.implicitWidth + 32))
            implicitHeight: root.osdPercent >= 0 ? 52 : 40
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-osd"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            property bool entered: false
            Component.onCompleted: Qt.callLater(() => { osdWin.entered = root.shown; })
            Connections {
                target: root
                function onShownChanged() { osdWin.entered = root.shown; }
            }

            // M3 Expressive Snackbar for status messages (osdPercent < 0); Expressive Pill + M3ProgressBar for volume/brightness
            M3Snackbar {
                visible: root.osdPercent < 0 && Theme.expressive
                anchors.fill: parent
                shown: osdWin.entered
                icon: root.osdIcon
                message: root.osdLabel
            }

            Rectangle {
                visible: root.osdPercent >= 0 || !Theme.expressive
                anchors.fill: parent
                radius: root.osdPercent >= 0 ? Theme.shapeLarge : Theme.osdRadius
                color: Theme.surfaceContainerHigh
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor
                opacity: osdWin.entered ? 1.0 : 0.0
                scale: osdWin.entered ? 1.0 : 0.94
                Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: Theme.motionDefaultEffectsDuration; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    anchors.topMargin: 8
                    anchors.bottomMargin: 8
                    spacing: 6

                    RowLayout {
                        id: pillRow
                        Layout.fillWidth: true
                        spacing: 10

                        M3Icon {
                            icon: root.osdIcon
                            filled: true
                            color: root.osdAccent
                            size: Math.round(16 * Config.fontScale)
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.osdLabel
                            elide: Text.ElideRight
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                        }
                    }

                    M3ProgressBar {
                        visible: root.osdPercent >= 0
                        Layout.fillWidth: true
                        value: Math.max(0, Math.min(1, root.osdPercent / 100.0))
                        accentColor: root.osdAccent
                        trackHeight: Theme.expressive ? 8 : 5
                    }
                }
            }
        }
    }
}
