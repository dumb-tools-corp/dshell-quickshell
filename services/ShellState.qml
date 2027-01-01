pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import ".."
import "ShellStateHelper.js" as StateHelper

// Lightweight shared reactive bus for live desktop activities
// (screen recording, scrolling capture, focus/pomodoro timers, context modes,
// privacy indicators, XKB keyboard layout, Caps/Num Lock, and window occlusion).
Singleton {
    id: root

    // ---- Screen recording state (driven by CaptureStudio) ----
    property bool recording: false
    property int recordingSeconds: 0
    property string recordingPath: ""
    property bool recordingPaused: false
    property int recordingMarks: 0
    property bool recordCountdownActive: false
    property int recordCountdownRemaining: 0

    // ---- Scroll capture state (driven by CaptureStudio) ----
    property bool scrollCapturing: false
    property int scrollFrames: 0
    property int scrollHeight: 0
    property string scrollStatus: ""

    // ---- Active Pomodoro / Focus timer state ----
    property bool timerRunning: false
    property string timerSource: "" // "pomodoro" | "focus"
    property string timerLabel: ""
    property int timerRemainingSecs: 0
    property int timerTotalSecs: 0

    // ---- Active Context Mode (driven by FocusModes) ----
    property string activeMode: "" // "" | "focus" | "presentation" | "night"

    // ---- Native XDG Portal File/Folder Picker active (lets overlay windows temporarily yield) ----
    property bool nativePickerActive: false

    // ---- Native OSD Pill visibility (lets NotificationDaemon stack above it without overlap) ----
    property bool osdVisible: false

    // ---- Visible dock bottom inset per screen (lets OSD & toasts stack above the dock) ----
    property var dockInsets: ({})

    function setDockInset(screenName, inset) {
        const key = String(screenName || "");
        if (!key) return;
        const cur = root.dockInsets || ({});
        const val = Math.max(0, Math.round(Number(inset) || 0));
        if (Number(cur[key] || 0) === val) return;
        const next = Object.assign({}, cur);
        if (val > 0) next[key] = val;
        else delete next[key];
        root.dockInsets = next;
    }

    function dockInsetFor(screenName) {
        const key = String(screenName || "");
        if (!key || !root.dockInsets) return 0;
        return Number(root.dockInsets[key] || 0);
    }

    // ---- Keyboard lock states, XKB layout, active Hyprland layout & session lock ----
    property bool capsLockOn: false
    property bool numLockOn: false
    property bool touchpadDisabled: false
    property string keyboardLayout: ""
    property string keyboardLayoutFull: ""
    property string _mainKeyboardName: ""
    property bool screenLocked: false
    property bool filePickerOpen: false
    property int avatarRevision: 0
    property string activeLayout: "lua:floating"
    property int activeWorkspaceId: 1
    property string activeWorkspaceName: "1"

    // ---- Focused Quickshell screen (centralized to avoid duplicating Hyprland.focusedMonitor loops) ----
    readonly property var focusedScreen: {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++) {
                if (Quickshell.screens[i].name === fm.name) return Quickshell.screens[i];
            }
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    // ---- Per-monitor window occlusion, fullscreen state & shared Hyprland client list ----
    property bool activeWindowFullscreen: false
    property var occludedMonitors: ({})
    property var hyprClients: []
    property var dockClients: []
    property string activeWindowAddress: ""

    function isMonitorOccluded(screenName) {
        const s = String(screenName || "");
        if (!s || !root.occludedMonitors || typeof root.occludedMonitors !== "object") return false;
        return !!root.occludedMonitors[s];
    }

    // ---- References wired by shell.qml for direct in-process dispatch ----
    property var shellRoot: null
    property var notificationDaemon: null
    // Geometry & safe-area metrics delegated to ShellGeometry (single source of truth).
    readonly property string effectiveDockPos: ShellGeometry.effectiveDockPos
    readonly property bool dockVisibleOnScreen: ShellGeometry.dockVisibleOnScreen
    readonly property int dockBarThickness: ShellGeometry.dockBarThickness
    readonly property int dockWindowOffset: ShellGeometry.dockWindowOffset
    readonly property int dockReservedBand: ShellGeometry.dockReservedBand
    readonly property bool notificationsAtBottom: ShellGeometry.notificationsAtBottom
    // Updated by PopupBase when an active popup anchors to the bottom edge
    property bool activePopupBottomAnchored: false
    readonly property int notificationTopMargin: ShellGeometry.notificationTopMargin
    readonly property int notificationBottomMargin: ShellGeometry.notificationBottomMargin
    readonly property int notificationRightMargin: ShellGeometry.notificationRightMargin
    readonly property int desktopSafeTop: ShellGeometry.desktopSafeTop
    readonly property int desktopSafeBottom: ShellGeometry.desktopSafeBottom
    readonly property int desktopSafeLeft: ShellGeometry.desktopSafeLeft
    readonly property int desktopSafeRight: ShellGeometry.desktopSafeRight

    // ---- Live touchpad gesture telemetry (from conf/dshell-gestures.lua during recording) ----
    property int liveGestureFingers: 0
    property string liveGestureDirection: ""
    property string liveGesturePhase: ""
    property real liveGestureProgress: 0.0
    property int liveGestureSeq: 0
    signal gestureLiveReceived(int fingers, string direction, string phase, real progress)

    function reportLiveGesture(fingers, direction, phase, pct) {
        root.liveGestureFingers = Math.max(2, Math.min(5, Number(fingers) || 3));
        root.liveGestureDirection = String(direction || "").trim().toLowerCase();
        root.liveGesturePhase = String(phase || "").trim().toLowerCase();
        root.liveGestureProgress = Math.max(0.0, Math.min(1.0, (Number(pct) || 0) / 100.0));
        root.liveGestureSeq++;
        root.gestureLiveReceived(root.liveGestureFingers, root.liveGestureDirection, root.liveGesturePhase, root.liveGestureProgress);
    }

    // ---- Signals for bar pill click actions ----
    signal stopRecordingRequested()
    signal pauseRecordingRequested()
    signal resumeRecordingRequested()
    signal addRecordMarkRequested()
    signal cancelRecordCountdownRequested()
    signal finishScrollRequested()
    signal cancelScrollRequested()
    signal toggleTimerRequested()
    signal exitModeRequested()
    signal osdRequested(string icon, string label, int percent, string tone)

    // ---- Live Privacy (delegated to Audio.qml's single PwObjectTracker) ----
    readonly property var micApps: Audio.micApps
    readonly property var micStreams: Audio.micApps
    readonly property bool micInUse: Audio.micInUse

    readonly property var cameraApps: Audio.cameraApps
    readonly property bool cameraInUse: Audio.cameraInUse

    readonly property var screenShareApps: Audio.screenShareApps
    readonly property bool screenShareActive: Audio.screenShareActive

    // ---- XKB Keyboard Layout & LED Sync ----

    function abbreviateKeymap(fullName) {
        return StateHelper.abbreviateKeymap(fullName);
    }

    function _applyKeymap(fullName) {
        const clean = String(fullName || "").trim();
        if (!clean) return;
        root.keyboardLayoutFull = clean;
        root.keyboardLayout = abbreviateKeymap(clean);
    }

    function switchKeyboardLayout() {
        const dev = root._mainKeyboardName.length > 0 ? root._mainKeyboardName : "current";
        Quickshell.execDetached(["hyprctl", "switchxkblayout", dev, "next"]);
    }

    property bool _ledsFallbackPending: false
    property bool _ledsRefreshQueued: false
    signal keyboardLedsRefreshed(bool capsLock, bool numLock)

    function refreshKeyboardDevices() {
        if (!kbDevicesProc.running) kbDevicesProc.running = true;
    }

    function refreshKeyboardLeds() {
        if (ledsProc.running) {
            root._ledsRefreshQueued = true;
            return;
        }
        ledsProc.running = true;
    }

    Process {
        id: kbDevicesProc
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const info = StateHelper.parseKeyboardsJson(text);
                    if (info.hasChosen) {
                        root._mainKeyboardName = info.mainName;
                        if (info.activeKeymap) root._applyKeymap(info.activeKeymap);
                    }
                    if (info.hasKeyboards) {
                        root.capsLockOn = info.anyCaps;
                        root.numLockOn = info.anyNum;
                    }
                } catch (e) {}
                if (root._ledsFallbackPending) {
                    root._ledsFallbackPending = false;
                    root.keyboardLedsRefreshed(root.capsLockOn, root.numLockOn);
                }
            }
        }
    }

    Process {
        id: ledsProc
        command: [
            "sh", "-c",
            "found=0; c=0; n=0; " +
            "for f in /sys/class/leds/*::capslock/brightness; do [ -r \"$f\" ] && found=1 && [ \"$(cat \"$f\" 2>/dev/null)\" = \"1\" ] && c=1; done; " +
            "for f in /sys/class/leds/*::numlock/brightness; do [ -r \"$f\" ] && found=1 && [ \"$(cat \"$f\" 2>/dev/null)\" = \"1\" ] && n=1; done; " +
            "printf '%d %d %d\\n' \"$found\" \"$c\" \"$n\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = String(text || "").trim().split(/\s+/);
                if (parts.length >= 3 && parts[0] === "1") {
                    root.capsLockOn = parts[1] === "1";
                    root.numLockOn = parts[2] === "1";
                    root.keyboardLedsRefreshed(root.capsLockOn, root.numLockOn);
                } else {
                    root._ledsFallbackPending = true;
                    root.refreshKeyboardDevices();
                }
                if (root._ledsRefreshQueued) {
                    root._ledsRefreshQueued = false;
                    ledsProc.running = true;
                }
            }
        }
    }

    // ---- Debounced Window Occlusion & Fullscreen Tracking ----

    property bool _occlusionPending: false
    property string _lastOcclusionRaw: ""
    property string _lastHyprClientsSig: ""
    property string _lastDockClientsSig: ""

    function scheduleOcclusionRefresh() {
        if (root.screenLocked) return;
        occlusionDebounce.restart();
    }

    function _splitJsonSequence(raw) {
        return StateHelper.splitJsonSequence(raw);
    }

    function _parseOcclusionBatch(raw) {
        const textRaw = String(raw || "");
        if (textRaw === root._lastOcclusionRaw) return;
        try {
            const parsed = StateHelper.parseOcclusionBatch(textRaw);
            if (!parsed) return;
            root._lastOcclusionRaw = textRaw;

            const nextHypr = parsed.hyprClients || [];
            const hyprSig = StateHelper.clientsSignature(nextHypr);
            if (hyprSig !== root._lastHyprClientsSig) {
                root._lastHyprClientsSig = hyprSig;
                root.hyprClients = nextHypr;
            }

            const nextDock = parsed.dockClients || [];
            const dockSig = StateHelper.clientsSignature(nextDock);
            if (dockSig !== root._lastDockClientsSig) {
                root._lastDockClientsSig = dockSig;
                root.dockClients = nextDock;
            }

            const nextAddr = parsed.activeWindowAddress || "";
            if (root.activeWindowAddress !== nextAddr) root.activeWindowAddress = nextAddr;
            if (parsed.activeWorkspaceId && root.activeWorkspaceId !== parsed.activeWorkspaceId) {
                root.activeWorkspaceId = parsed.activeWorkspaceId;
            }
            if (parsed.activeWorkspaceName && root.activeWorkspaceName !== parsed.activeWorkspaceName) {
                root.activeWorkspaceName = parsed.activeWorkspaceName;
            }
            if (parsed.activeLayout && root.activeLayout !== parsed.activeLayout) {
                root.activeLayout = parsed.activeLayout;
            }
            if (root.activeWindowFullscreen !== parsed.activeWindowFullscreen) root.activeWindowFullscreen = parsed.activeWindowFullscreen;
            if (!StateHelper.shallowBoolMapEqual(root.occludedMonitors, parsed.occludedMonitors)) {
                root.occludedMonitors = parsed.occludedMonitors;
            }
        } catch (e) {
            console.warn("ShellState: failed to parse occlusion batch:", e);
        }
    }

    Process {
        id: occlusionProc
        command: ["hyprctl", "--batch", "j/monitors;j/clients;j/activewindow;j/activeworkspace"]
        stdout: StdioCollector {
            onStreamFinished: root._parseOcclusionBatch(text)
        }
        onExited: {
            if (root._occlusionPending) {
                root._occlusionPending = false;
                occlusionDebounce.restart();
            }
        }
    }

    Timer {
        id: occlusionDebounce
        interval: 25
        repeat: false
        onTriggered: {
            if (occlusionProc.running) {
                root._occlusionPending = true;
                return;
            }
            occlusionProc.running = true;
        }
    }

    // Secondary settle refresh after openwindow so Flatpak/GTK4/Electron apps
    // that populate class/mapped slightly after window creation are never missed.
    Timer {
        id: openWindowSettleTimer
        interval: 350
        repeat: false
        onTriggered: root.scheduleOcclusionRefresh()
    }

    // Low-frequency safety net in case Hyprland's event socket drops/restarts.
    // Real-time updates are already event-driven via Hyprland.onRawEvent + onActiveToplevelChanged.
    Timer {
        id: clientSyncSafetyTimer
        interval: 30000
        repeat: true
        running: !root.screenLocked
        onTriggered: {
            if (!occlusionProc.running && !occlusionDebounce.running) {
                occlusionProc.running = true;
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = String(event.name || "");
            if (name === "activelayout") {
                const payload = String(event.data || "");
                const comma = payload.indexOf(",");
                if (comma >= 0) {
                    const kb = payload.slice(0, comma).trim();
                    const layout = payload.slice(comma + 1).trim();
                    if (!root._mainKeyboardName || kb === root._mainKeyboardName) {
                        root._applyKeymap(layout);
                    }
                }
                return;
            }
            if (StateHelper.isOcclusionEvent(name)) {
                root.scheduleOcclusionRefresh();
                if (name === "openwindow") openWindowSettleTimer.restart();
            }
        }
        function onActiveToplevelChanged() {
            root.scheduleOcclusionRefresh();
        }
    }

    // Built-in fallback timer used when Focus Mode starts a Pomodoro without the widget open
    property double focusEndTimeMs: 0
    property bool _focusTimerRestored: false

    function persistFocusTimer(immediate) {
        if (!root._focusTimerRestored) return;
        if (root.timerRunning && root.timerSource === "focus" && root.focusEndTimeMs > 0) {
            RuntimeState.set("focusTimer", {
                running: true,
                label: root.timerLabel,
                totalSecs: root.timerTotalSecs,
                endTimeMs: root.focusEndTimeMs
            }, !!immediate);
        } else {
            RuntimeState.set("focusTimer", null, !!immediate);
        }
    }

    function restoreFocusTimer() {
        if (!RuntimeState.isLoaded || root._focusTimerRestored) return;
        const saved = RuntimeState.get("focusTimer", null);
        if (saved && saved.running && Number(saved.endTimeMs) > 0) {
            const left = Math.ceil((Number(saved.endTimeMs) - Date.now()) / 1000);
            if (left > 0) {
                root.timerSource = "focus";
                root.timerLabel = String(saved.label || "Focus");
                root.timerTotalSecs = Math.max(left, Number(saved.totalSecs) || left);
                root.timerRemainingSecs = left;
                root.focusEndTimeMs = Number(saved.endTimeMs);
                root.timerRunning = true;
            } else {
                RuntimeState.set("focusTimer", null, false);
            }
        }
        root._focusTimerRestored = true;
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded) root.restoreFocusTimer(); }
    }

    Component.onCompleted: {
        root.restoreFocusTimer();
        root.refreshKeyboardDevices();
        root.refreshKeyboardLeds();
        root.scheduleOcclusionRefresh();
    }

    Timer {
        id: internalFocusTimer
        interval: 1000
        repeat: true
        running: root.timerRunning && root.timerSource === "focus"
        onTriggered: {
            const left = root.focusEndTimeMs > 0
                ? Math.max(0, Math.ceil((root.focusEndTimeMs - Date.now()) / 1000))
                : Math.max(0, root.timerRemainingSecs - 1);
            if (left > 0) {
                root.timerRemainingSecs = left;
            } else {
                root.timerRemainingSecs = 0;
                root.focusEndTimeMs = 0;
                root.timerRunning = false;
                root.timerSource = "";
                root.persistFocusTimer(true);
                Notify.status("Focus session complete!");
            }
        }
    }

    function startFocusTimer(mins) {
        const secs = Math.max(60, Math.round((Number(mins) || 25) * 60));
        root.timerSource = "focus";
        root.timerLabel = "Focus";
        root.timerTotalSecs = secs;
        root.timerRemainingSecs = secs;
        root.focusEndTimeMs = Date.now() + secs * 1000;
        root.timerRunning = true;
        root.persistFocusTimer(true);
    }

    function clearTimerIfSource(src) {
        if (root.timerSource === src) {
            root.timerRunning = false;
            root.timerRemainingSecs = 0;
            root.timerTotalSecs = 0;
            root.timerLabel = "";
            root.timerSource = "";
            if (src === "focus") {
                root.focusEndTimeMs = 0;
                root.persistFocusTimer(true);
            }
        }
    }

    function formatMMSS(secs) {
        return StateHelper.formatMMSS(secs);
    }

    readonly property bool hasActivity: recording || recordCountdownActive || scrollCapturing || timerRunning || activeMode.length > 0 || micInUse || cameraInUse || screenShareActive
}
