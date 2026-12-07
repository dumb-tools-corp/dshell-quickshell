pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Lightweight shared reactive bus for live desktop activities
// (screen recording, scrolling capture, focus/pomodoro timers, context modes,
// privacy indicators, XKB keyboard layout, Caps/Num Lock, and window occlusion).
Singleton {
    id: root

    // ---- Screen recording state (driven by CaptureStudio) ----
    property bool recording: false
    property int recordingSeconds: 0
    property string recordingPath: ""
    property bool recordCountdownActive: false
    property int recordCountdownRemaining: 0

    // ---- Scroll capture state (driven by CaptureStudio) ----
    property bool scrollCapturing: false
    property int scrollFrames: 0
    property int scrollHeight: 0
    property string scrollStatus: ""

    // ---- Active Pomodoro / QuickTimer state ----
    property bool timerRunning: false
    property string timerSource: "" // "pomodoro" | "quicktimer" | "focus"
    property string timerLabel: ""
    property int timerRemainingSecs: 0
    property int timerTotalSecs: 0

    // ---- Active Context Mode (driven by FocusModes) ----
    property string activeMode: "" // "" | "focus" | "presentation" | "night"

    // ---- Native XDG Portal File/Folder Picker active (lets overlay windows temporarily yield) ----
    property bool nativePickerActive: false

    // ---- Native OSD Pill visibility (lets NotificationDaemon stack above it without overlap) ----
    property bool osdVisible: false

    // ---- Keyboard lock states, XKB layout, active Hyprland layout & session lock ----
    property bool capsLockOn: false
    property bool numLockOn: false
    property string keyboardLayout: ""
    property string keyboardLayoutFull: ""
    property string _mainKeyboardName: ""
    property bool screenLocked: false
    property int avatarRevision: 0
    property string activeLayout: "dwindle"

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
    property int specialWindowCount: 0
    property string specialWorkspaceName: ""

    function isMonitorOccluded(screenName) {
        const s = String(screenName || "");
        if (!s || !root.occludedMonitors || typeof root.occludedMonitors !== "object") return false;
        return !!root.occludedMonitors[s];
    }

    // ---- Reference to NotificationDaemon (wired by shell.qml) ----
    property var notificationDaemon: null

    // ---- Signals for bar pill click actions ----
    signal stopRecordingRequested()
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
        const s = String(fullName || "").trim();
        if (!s) return "";
        const paren = s.match(/\(([^)]+)\)/);
        if (paren && paren[1]) {
            const inner = paren[1].trim();
            if (/^[A-Za-z]{2,3}$/.test(inner)) return inner.toUpperCase();
        }
        const low = s.toLowerCase();
        if (low.indexOf("english") === 0) {
            if (low.indexOf("uk") >= 0 || low.indexOf("british") >= 0) return "GB";
            if (low.indexOf("dvorak") >= 0) return "DV";
            if (low.indexOf("colemak") >= 0) return "CM";
            return "US";
        }
        if (low.indexOf("german") === 0) return "DE";
        if (low.indexOf("french") === 0) return "FR";
        if (low.indexOf("spanish") === 0) return "ES";
        if (low.indexOf("italian") === 0) return "IT";
        if (low.indexOf("portuguese") === 0) return "PT";
        if (low.indexOf("russian") === 0) return "RU";
        if (low.indexOf("ukrainian") === 0) return "UA";
        if (low.indexOf("polish") === 0) return "PL";
        if (low.indexOf("swedish") === 0) return "SE";
        if (low.indexOf("norwegian") === 0) return "NO";
        if (low.indexOf("danish") === 0) return "DK";
        if (low.indexOf("finnish") === 0) return "FI";
        if (low.indexOf("dutch") === 0) return "NL";
        if (low.indexOf("japanese") === 0) return "JP";
        if (low.indexOf("korean") === 0) return "KR";
        if (low.indexOf("chinese") === 0) return "ZH";
        if (low.indexOf("arabic") === 0) return "AR";
        if (low.indexOf("hebrew") === 0) return "HE";
        if (low.indexOf("greek") === 0) return "GR";
        if (low.indexOf("turkish") === 0) return "TR";
        if (low.indexOf("czech") === 0) return "CZ";
        const letters = s.replace(/[^A-Za-z]/g, "");
        return letters.slice(0, 2).toUpperCase() || s.slice(0, 2).toUpperCase();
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
                    const parsed = JSON.parse(String(text || "{}"));
                    const kbs = Array.isArray(parsed.keyboards) ? parsed.keyboards : [];
                    let chosen = null;
                    let anyCaps = false;
                    let anyNum = false;
                    for (let i = 0; i < kbs.length; i++) {
                        if (!kbs[i]) continue;
                        if (kbs[i].capsLock) anyCaps = true;
                        if (kbs[i].numLock) anyNum = true;
                        if (!chosen && kbs[i].main) chosen = kbs[i];
                    }
                    if (!chosen && kbs.length > 0) chosen = kbs[0];
                    if (chosen) {
                        root._mainKeyboardName = String(chosen.name || "");
                        if (chosen.active_keymap) root._applyKeymap(chosen.active_keymap);
                    }
                    if (kbs.length > 0) {
                        root.capsLockOn = anyCaps;
                        root.numLockOn = anyNum;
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

    function scheduleOcclusionRefresh() {
        if (root.screenLocked) return;
        occlusionDebounce.restart();
    }

    function _splitJsonSequence(raw) {
        const s = String(raw || "");
        const items = [];
        let depth = 0;
        let inStr = false;
        let esc = false;
        let start = -1;
        for (let i = 0; i < s.length; i++) {
            const ch = s[i];
            if (inStr) {
                if (esc) { esc = false; continue; }
                if (ch === "\\") { esc = true; continue; }
                if (ch === "\"") inStr = false;
                continue;
            }
            if (ch === "\"") { inStr = true; continue; }
            if (ch === "{" || ch === "[") {
                if (depth === 0) start = i;
                depth++;
            } else if (ch === "}" || ch === "]") {
                depth--;
                if (depth === 0 && start >= 0) {
                    items.push(s.slice(start, i + 1));
                    start = -1;
                }
            }
        }
        return items;
    }

    function _parseOcclusionBatch(raw) {
        const chunks = _splitJsonSequence(raw);
        if (chunks.length < 2) return;
        try {
            const monitors = JSON.parse(chunks[0]);
            const clients = JSON.parse(chunks[1]);
            const activeWin = chunks.length >= 3 ? JSON.parse(chunks[2]) : ({});

            let actFs = false;
            if (activeWin && typeof activeWin === "object") {
                const fsVal = Number(activeWin.fullscreen);
                const fsClient = Number(activeWin.fullscreenClient);
                actFs = (fsVal > 0) || (fsClient > 0);
            }

            const monByWs = {};
            const nextOccluded = {};
            const tiledAreaByMon = {};
            if (Array.isArray(monitors)) {
                for (let i = 0; i < monitors.length; i++) {
                    const m = monitors[i];
                    if (!m || !m.name) continue;
                    const name = String(m.name);
                    nextOccluded[name] = false;
                    tiledAreaByMon[name] = 0;
                    const scale = Math.max(0.25, Number(m.scale) || 1.0);
                    const tr = Number(m.transform) || 0;
                    const rot = (tr % 2 === 1);
                    const rawW = Number(m.width) || 1920;
                    const rawH = Number(m.height) || 1080;
                    const logW = (rot ? rawH : rawW) / scale;
                    const logH = (rot ? rawW : rawH) / scale;
                    const res = Array.isArray(m.reserved) ? m.reserved : [0, 0, 0, 0];
                    const workW = Math.max(1, logW - (Number(res[0]) || 0) - (Number(res[2]) || 0));
                    const workH = Math.max(1, logH - (Number(res[1]) || 0) - (Number(res[3]) || 0));
                    const wsId = (m.activeWorkspace && m.activeWorkspace.id !== undefined)
                        ? Number(m.activeWorkspace.id)
                        : -999999;
                    monByWs[wsId] = {
                        name: name,
                        workArea: workW * workH,
                        focused: !!m.focused
                    };
                }
            }

            const mappedClients = [];
            let spCount = 0;
            let spName = "";
            if (Array.isArray(clients)) {
                for (let j = 0; j < clients.length; j++) {
                    const c = clients[j];
                    if (!c || c.mapped === false || c.hidden === true) continue;
                    const wsId = (c.workspace && c.workspace.id !== undefined) ? Number(c.workspace.id) : -999998;
                    const wname = c.workspace ? String(c.workspace.name || "") : "";
                    if (c.address && c.address !== "0x0") {
                        if (wsId < 0 || wname.indexOf("special:") === 0) {
                            spCount++;
                            if (!spName && wname.indexOf("special:") === 0) {
                                spName = wname.slice("special:".length);
                            }
                        } else if (wsId > 0) {
                            mappedClients.push({
                                address: String(c.address),
                                title: String(c.title || c.initialTitle || c.class || "Window"),
                                className: String(c.class || ""),
                                wsId: wsId,
                                focusHistoryID: (c.focusHistoryID !== undefined) ? Number(c.focusHistoryID) : 999
                            });
                        }
                    }

                    const mon = monByWs[wsId];
                    if (!mon) continue;

                    const fsVal = Number(c.fullscreen) || 0;
                    const fsClient = Number(c.fullscreenClient) || 0;
                    if (fsVal > 0 || fsClient > 0) {
                        nextOccluded[mon.name] = true;
                        if (mon.focused) actFs = true;
                        continue;
                    }
                    if (!c.floating && Array.isArray(c.size) && c.size.length >= 2) {
                        const cw = Math.max(0, Number(c.size[0]) || 0);
                        const ch = Math.max(0, Number(c.size[1]) || 0);
                        tiledAreaByMon[mon.name] = (tiledAreaByMon[mon.name] || 0) + (cw * ch);
                        if (tiledAreaByMon[mon.name] >= (mon.workArea * 0.85)) {
                            nextOccluded[mon.name] = true;
                        }
                    }
                }
            }
            mappedClients.sort((a, b) => a.focusHistoryID - b.focusHistoryID);

            root.hyprClients = mappedClients;
            root.specialWindowCount = spCount;
            root.specialWorkspaceName = spName;
            root.activeWindowFullscreen = actFs;
            root.occludedMonitors = nextOccluded;
        } catch (e) {
            console.warn("ShellState: failed to parse occlusion batch:", e);
        }
    }

    Process {
        id: occlusionProc
        command: ["hyprctl", "--batch", "j/monitors;j/clients;j/activewindow"]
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
        interval: 120
        repeat: false
        onTriggered: {
            if (occlusionProc.running) {
                root._occlusionPending = true;
                return;
            }
            occlusionProc.running = true;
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
            if (name === "activewindowv2" || name === "workspace" || name === "workspacev2"
                    || name === "activespecial"
                    || name === "focusedmon" || name === "focusedmonv2" || name === "fullscreen"
                    || name === "closewindow" || name === "openwindow" || name === "movewindow"
                    || name === "movewindowv2" || name === "changefloatingmode"
                    || name === "monitoradded" || name === "monitorremoved") {
                root.scheduleOcclusionRefresh();
            }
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
        const s = Math.max(0, Math.floor(Number(secs) || 0));
        const m = Math.floor(s / 60);
        const r = s % 60;
        return String(m).padStart(2, "0") + ":" + String(r).padStart(2, "0");
    }

    readonly property bool hasActivity: recording || recordCountdownActive || scrollCapturing || timerRunning || activeMode.length > 0 || micInUse || cameraInUse || screenShareActive
}
