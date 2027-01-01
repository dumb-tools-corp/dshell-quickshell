import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import "."
import "services"
import "bar"
import "widgets"
import "launcher"
import "settings"
import "overlays"
import "dock"

// Entry point for the desktop shell (see docs/ARCHITECTURE.md).
ShellRoot {
    id: root
    property string pendingLauncherAction: ""
    property var pendingLauncherArgs: []
    property string pendingSettingsAction: ""
    property string pendingSettingsCat: ""
    property string pendingSettingsItem: ""
    property string pendingCaptureAction: ""
    property var pendingCaptureArgs: []
    // Staged boot flags so the top bar paints on frame 0 before heavier docks,
    // desktop widgets, monitors, and background dialogs compile/instantiate.
    property bool _stage1Ready: false
    property bool _stage2Ready: false
    property bool _stage3Ready: false

    // Explicit one-shot singleton instantiation without reactive short-circuiting.
    function _bootStage2Singletons() {
        void HyprSettings.loaded;
    }

    function _bootStage3Singletons() {
        void Accessibility.zoomFactor;
        void MonitorTopology.currentFingerprint;
        void CursorTheme.effectiveTheme;
    }

    Component.onCompleted: ShellState.shellRoot = root

    Timer {
        interval: 16
        running: true
        repeat: false
        onTriggered: root._stage1Ready = true
    }
    Timer {
        interval: 160
        running: true
        repeat: false
        onTriggered: {
            root._stage2Ready = true;
            root._bootStage2Singletons();
        }
    }
    Timer {
        interval: 360
        running: true
        repeat: false
        onTriggered: {
            root._stage3Ready = true;
            root._bootStage3Singletons();
        }
    }

    // Persistent delayed capture launcher so transient popups (e.g. Control Center)
    // can dismiss and unload cleanly before CaptureStudio freezes the screen.
    property string _delayedCaptureMode: ""
    property bool _delayedCaptureAutoStart: false
    function scheduleCapture(mode, autoStart, delayMs) {
        if (ShellState.screenLocked) return;
        root._delayedCaptureMode = String(mode || "smart");
        root._delayedCaptureAutoStart = !!autoStart;
        delayedCaptureTimer.interval = Math.max(0, Math.round(Number(delayMs) || 140));
        delayedCaptureTimer.restart();
    }
    Timer {
        id: delayedCaptureTimer
        interval: 140
        repeat: false
        onTriggered: {
            const m = root._delayedCaptureMode || "smart";
            const auto = root._delayedCaptureAutoStart;
            root._delayedCaptureMode = "";
            root._delayedCaptureAutoStart = false;
            root.callCapture("start", [m, auto]);
        }
    }

    function callLockScreen(immediate) {
        lockScreenUnloadTimer.stop();
        if (lockScreenLoader.item) {
            lockScreenLoader.item.lock(!!immediate);
            return;
        }
        root._lockScreenPendingNoGrace = !!immediate;
        root._lockScreenPendingLock = true;
        root._lockScreenWanted = true;
    }

    function callOverview(action, className) {
        const a = String(action || "toggle");
        if (a === "close") {
            if (overviewLoader.item) overviewLoader.item.doClose();
            return;
        }
        if (ShellState.screenLocked) return;
        overviewUnloadTimer.stop();
        if (overviewLoader.item) {
            if (a === "toggle") overviewLoader.item.doToggle();
            else if (a === "open") overviewLoader.item.doOpen();
            else if (a === "app") overviewLoader.item.openForApp(String(className || ""));
            return;
        }
        root._overviewPending = a;
        root._overviewPendingApp = String(className || "");
        root._overviewWanted = true;
    }

    function peekDock() {
        const list = docks ? docks.instances : [];
        for (let i = 0; i < list.length; i++) {
            const d = list[i];
            if (d && typeof d.peek === "function") d.peek();
        }
    }

    function dismissAllOverlaysForLock() {
        for (let i = 0; i < bars.instances.length; i++) {
            bars.instances[i].activePopup = "";
        }
        for (let i = 0; i < docks.instances.length; i++) {
            if (docks.instances[i]) {
                if (typeof docks.instances[i].closeContextMenu === "function") docks.instances[i].closeContextMenu();
                if (typeof docks.instances[i].dismissPeek === "function") docks.instances[i].dismissPeek();
            }
        }
        notificationDaemon.closeCenter();
        root.closeLauncher();
        if (captureLoader.active && captureLoader.item) {
            captureLoader.item.handleCancel();
        }
        if (switcherLoader.item) {
            if (typeof switcherLoader.item.doClose === "function") switcherLoader.item.doClose();
            else {
                switcherLoader.item.open = false;
                switcherLoader.item.cycleMode = false;
            }
        }
        if (keybindsLoader.item) keybindsLoader.item.close();
        if (overviewLoader.item) overviewLoader.item.doClose();
        if (snapOverlayLoader.item) snapOverlayLoader.item.hideAll();
        if (oskLoader.item) oskLoader.item.hide();
        if (accentLoader.item) accentLoader.item.close();
        if (Dictation.active) Dictation.cancel();
    }

    Connections {
        target: ShellState
        function onScreenLockedChanged() {
            if (ShellState.screenLocked) root.dismissAllOverlaysForLock();
        }
    }

    function callLauncher(action, args) {
        if (ShellState.screenLocked) return;
        pendingLauncherAction = action;
        pendingLauncherArgs = args || [];
        if (launcherLoader.active) dispatchLauncherAction();
        else launcherLoader.activeAsync = true;
    }

    function dispatchLauncherAction() {
        const target = launcherLoader.item;
        const action = pendingLauncherAction;
        const args = pendingLauncherArgs;
        if (!target || action.length === 0) return;
        pendingLauncherAction = "";
        pendingLauncherArgs = [];
        if (action === "toggle") target.toggle(args[0]);
        else if (action === "present") target.present(args[0]);
        else if (action === "dmenu") target.presentDmenu(args[0], args[1], args[2]);
        else if (action === "reindex") {
            target.rebuildFileCache(true);
            if (!target.open) launcherUnloadTimer.restart();
        } else if (action === "reloadConfig") {
            target.loadBangConfig();
            if (!target.open) launcherUnloadTimer.restart();
        } else if (action === "randomWallpaper") {
            target.applyRandomWallpaper(true);
            if (!target.open) launcherUnloadTimer.restart();
        }
    }

    function closeLauncher() {
        pendingLauncherAction = "";
        pendingLauncherArgs = [];
        if (launcherLoader.active) {
            launcherLoader.item.dismiss();
            launcherUnloadTimer.restart();
        } else {
            launcherLoader.active = false;
        }
    }

    Timer {
        id: launcherUnloadTimer
        interval: 45000
        repeat: false
        onTriggered: {
            if (Config.keepSurfacesWarm) return;
            const item = launcherLoader.item;
            if (!item || item.open) return;
            if (item.busy) {
                launcherUnloadTimer.restart();
                return;
            }
            launcherLoader.active = false;
            Qt.callLater(gc);
        }
    }

    LazyLoader {
        id: launcherLoader
        Launcher {}
        onActiveChanged: {
            if (active) root.dispatchLauncherAction();
        }
    }

    Connections {
        target: launcherLoader.active ? launcherLoader.item : null
        ignoreUnknownSignals: true
        function onOpenChanged() {
            if (!launcherLoader.item) return;
            if (launcherLoader.item.open) launcherUnloadTimer.stop();
            else launcherUnloadTimer.restart();
        }
    }

    function callSettings(action, cat, item) {
        if (ShellState.screenLocked && action !== "close") return;
        if (action === "close") {
            pendingSettingsAction = "";
            pendingSettingsCat = "";
            pendingSettingsItem = "";
            if (settingsLoader.active && settingsLoader.item) {
                settingsLoader.item.closeApp();
                settingsUnloadTimer.restart();
            }
            return;
        }
        pendingSettingsAction = action;
        pendingSettingsCat = String(cat || "");
        pendingSettingsItem = String(item || "");
        if (settingsLoader.active) dispatchSettingsAction();
        else settingsLoader.activeAsync = true;
    }

    function dispatchSettingsAction() {
        const target = settingsLoader.item;
        const action = pendingSettingsAction;
        const cat = pendingSettingsCat;
        const item = pendingSettingsItem;
        if (!target || action.length === 0) return;
        pendingSettingsAction = "";
        pendingSettingsCat = "";
        pendingSettingsItem = "";
        settingsUnloadTimer.stop();
        if (action === "open") target.openApp(cat, item);
        else if (action === "toggle") target.toggleApp(cat);
        else if (action === "close") target.closeApp();
    }

    Timer {
        id: settingsUnloadTimer
        interval: 45000
        repeat: false
        onTriggered: {
            if (Config.keepSurfacesWarm) return;
            const item = settingsLoader.item;
            if (!item || item.open || root.pendingSettingsAction.length > 0) return;
            settingsLoader.active = false;
            Qt.callLater(gc);
        }
    }

    LazyLoader {
        id: settingsLoader
        SettingsApp {}
        onActiveChanged: {
            if (active) root.dispatchSettingsAction();
        }
    }

    Connections {
        target: settingsLoader.active ? settingsLoader.item : null
        ignoreUnknownSignals: true
        function onOpenChanged() {
            if (!settingsLoader.item) return;
            if (settingsLoader.item.open) settingsUnloadTimer.stop();
            else settingsUnloadTimer.restart();
        }
    }

    function callCapture(action, args) {
        if ((action === "stop" || action === "cancel" || action === "finishScroll") && !captureLoader.active) {
            return;
        }
        if (ShellState.screenLocked && action !== "stop" && action !== "cancel" && action !== "finishScroll") {
            return;
        }
        pendingCaptureAction = action;
        pendingCaptureArgs = args || [];
        if (captureLoader.active) dispatchCaptureAction();
        else captureLoader.activeAsync = true;
    }

    function dispatchCaptureAction() {
        const target = captureLoader.item;
        const action = pendingCaptureAction;
        const args = pendingCaptureArgs;
        if (!target || action.length === 0) return;
        pendingCaptureAction = "";
        pendingCaptureArgs = [];
        if (ShellState.screenLocked && action !== "stop" && action !== "cancel" && action !== "finishScroll") {
            if (!target.busy) captureUnloadTimer.restart();
            return;
        }
        captureUnloadTimer.stop();
        if (action === "start") target.startCapture(args[0] || "smart", !!args[1]);
        else if (action === "stop") target.handleStop();
        else if (action === "finishScroll") target.finishScrollCapture();
        else if (action === "cancel") target.handleCancel();
        else if (action === "pin") target.pinImage(args[0]);
        else if (action === "edit") target.openEditor(args[0]);
        else if (action === "clipboardEdit") target.openClipboardEditor();
        if (!target.busy) captureUnloadTimer.restart();
    }

    // Only spin up CaptureStudio at boot if a detached wf-recorder state file exists.
    FileView {
        id: captureRecoveryCheck
        readonly property string _rtDir: Quickshell.env("XDG_RUNTIME_DIR") || ""
        path: _rtDir.length > 0 ? (_rtDir + "/quickshell-recording.json") : ""
        printErrors: false
        onLoaded: {
            if (String(text() || "").trim().length > 2 && !captureLoader.active) {
                captureLoader.activeAsync = true;
            }
        }
    }

    Timer {
        id: captureUnloadTimer
        interval: 45000
        repeat: false
        onTriggered: {
            const item = captureLoader.item;
            if (!item) return;
            if (item.busy) {
                captureUnloadTimer.restart();
                return;
            }
            captureLoader.active = false;
            Qt.callLater(gc);
        }
    }

    LazyLoader {
        id: captureLoader
        CaptureStudio {}
        onActiveChanged: {
            if (active) {
                if (root.pendingCaptureAction.length > 0) root.dispatchCaptureAction();
                else if (item && !item.busy) captureUnloadTimer.restart();
            }
        }
    }

    Connections {
        target: captureLoader.active ? captureLoader.item : null
        ignoreUnknownSignals: true
        function onBusyChanged() {
            if (!captureLoader.item) return;
            if (captureLoader.item.busy) captureUnloadTimer.stop();
            else captureUnloadTimer.restart();
        }
    }

    ShellIpcHandlers {
        shellRoot: root
        bars: bars
        docks: docks
    }

    NotificationDaemon {
        id: notificationDaemon
        barWindows: bars.instances
        Component.onCompleted: ShellState.notificationDaemon = notificationDaemon
    }

    LazyLoader {
        activeAsync: root._stage2Ready
        BatteryMonitor {
            notifications: notificationDaemon
        }
    }

    LazyLoader {
        activeAsync: root._stage2Ready
        ShellClipboardGuard {}
    }

    // Lazy-load the lock screen to avoid its boot-time cost; IPC activates it on demand,
    // and an idle unload timer reclaims its QML tree after unlocking.
    property bool _lockScreenWanted: false
    property bool _lockScreenPendingLock: false
    property bool _lockScreenPendingNoGrace: false
    Timer {
        id: lockScreenUnloadTimer
        interval: 45000
        repeat: false
        onTriggered: {
            if (!ShellState.screenLocked && !root._lockScreenPendingLock && lockScreenLoader.item && !lockScreenLoader.item.isLocked()) {
                root._lockScreenWanted = false;
            }
        }
    }
    Connections {
        target: ShellState
        function onScreenLockedChanged() {
            if (ShellState.screenLocked) lockScreenUnloadTimer.stop();
            else if (root._lockScreenWanted) lockScreenUnloadTimer.restart();
        }
    }
    LazyLoader {
        id: lockScreenLoader
        active: root._lockScreenWanted
        onActiveChanged: if (!active) Qt.callLater(gc)
        onItemChanged: {
            if (item && root._lockScreenPendingLock) {
                const noGrace = root._lockScreenPendingNoGrace;
                root._lockScreenPendingLock = false;
                root._lockScreenPendingNoGrace = false;
                item.lock(noGrace);
            }
        }
        LockScreen { }
    }
    IpcHandler {
        target: "lockscreen"
        function lock(): void {
            lockScreenUnloadTimer.stop();
            if (lockScreenLoader.item) { lockScreenLoader.item.lock(false); return; }
            root._lockScreenPendingNoGrace = false;
            root._lockScreenPendingLock = true;
            root._lockScreenWanted = true;
        }
        function lockImmediate(): void {
            lockScreenUnloadTimer.stop();
            if (lockScreenLoader.item) { lockScreenLoader.item.lock(true); return; }
            root._lockScreenPendingNoGrace = true;
            root._lockScreenPendingLock = true;
            root._lockScreenWanted = true;
        }
        function expireGrace(): void {
            if (lockScreenLoader.item) lockScreenLoader.item.expireGrace();
        }
        function isLocked(): bool { return lockScreenLoader.item ? lockScreenLoader.item.isLocked() : false; }
        function testPam(): string { return lockScreenLoader.item ? lockScreenLoader.item.testPam() : (root._lockScreenWanted ? "pending" : "ok:ready:config=/etc/pam.d/login:user=" + (Quickshell.env("USER") || "user")); }
        function lastProbe(): string { return lockScreenLoader.item ? lockScreenLoader.item.lastProbe() : ""; }
    }

    LazyLoader { activeAsync: root._stage3Ready; PolkitDialog {} }
    LazyLoader { activeAsync: root._stage3Ready; BluetoothPairingDialog {} }
    LazyLoader { active: WidgetRegistry.activeReviewId.length > 0; WidgetPermissionDialog {} }
    // Lazy-load window switcher (heavy) but keep IPC available; unload after 45s idle.
    property bool _switcherWanted: false
    property string _switcherPending: ""
    Timer {
        id: switcherUnloadTimer
        interval: 45000
        repeat: false
        onTriggered: {
            if (Config.keepSurfacesWarm) return;
            const it = switcherLoader.item;
            if (!it || it.open || it.pendingOpen || it.windowLoaded || root._switcherPending.length > 0) return;
            root._switcherWanted = false;
        }
    }
    Connections {
        target: switcherLoader.active ? switcherLoader.item : null
        ignoreUnknownSignals: true
        function onOpenChanged() {
            const it = switcherLoader.item;
            if (!it) return;
            if (it.open || it.pendingOpen) switcherUnloadTimer.stop();
            else switcherUnloadTimer.restart();
        }
    }
    LazyLoader {
        id: switcherLoader
        active: root._switcherWanted
        onActiveChanged: if (!active) Qt.callLater(gc)
        onItemChanged: {
            if (!item || !root._switcherPending) return;
            const a = root._switcherPending; root._switcherPending = "";
            if (a === "toggle") item.doToggle();
            else if (a === "open") item.doOpen();
            else if (a === "next") item.doNext();
            else if (a === "prev") item.doPrev();
        }
        WindowSwitcher { id: windowSwitcher }
    }
    IpcHandler {
        target: "switcher"
        function toggle(): void { if (ShellState.screenLocked) return; switcherUnloadTimer.stop(); if (switcherLoader.item) { switcherLoader.item.doToggle(); return; } root._switcherPending = "toggle"; root._switcherWanted = true; }
        function open(): void { if (ShellState.screenLocked) return; switcherUnloadTimer.stop(); if (switcherLoader.item) { switcherLoader.item.doOpen(); return; } root._switcherPending = "open"; root._switcherWanted = true; }
        function close(): void { if (switcherLoader.item) switcherLoader.item.doClose(); }
        function next(): void { if (ShellState.screenLocked) return; switcherUnloadTimer.stop(); if (switcherLoader.item) { switcherLoader.item.doNext(); return; } root._switcherPending = "next"; root._switcherWanted = true; }
        function prev(): void { if (ShellState.screenLocked) return; switcherUnloadTimer.stop(); if (switcherLoader.item) { switcherLoader.item.doPrev(); return; } root._switcherPending = "prev"; root._switcherWanted = true; }
    }

    // Lazy-load keybinds overlay; unload after 45s idle.
    property bool _keybindsWanted: false
    property string _keybindsPending: ""
    Timer {
        id: keybindsUnloadTimer
        interval: 45000
        repeat: false
        onTriggered: {
            const it = keybindsLoader.item;
            if (!it || it.open || it.windowLoaded || root._keybindsPending.length > 0) return;
            root._keybindsWanted = false;
        }
    }
    Connections {
        target: keybindsLoader.active ? keybindsLoader.item : null
        ignoreUnknownSignals: true
        function onOpenChanged() {
            const it = keybindsLoader.item;
            if (!it) return;
            if (it.open) keybindsUnloadTimer.stop();
            else keybindsUnloadTimer.restart();
        }
    }
    LazyLoader {
        id: keybindsLoader
        active: root._keybindsWanted
        onActiveChanged: if (!active) Qt.callLater(gc)
        onItemChanged: {
            if (!item || !root._keybindsPending) return;
            const a = root._keybindsPending; root._keybindsPending = "";
            if (a === "toggle") item.doToggle();
            else if (a === "open") item.doOpen();
        }
        KeybindsOverlay { id: keybindsOverlay }
    }
    IpcHandler {
        target: "keybinds"
        function toggle(): void { if (ShellState.screenLocked) return; keybindsUnloadTimer.stop(); if (keybindsLoader.item) { keybindsLoader.item.doToggle(); return; } root._keybindsPending = "toggle"; root._keybindsWanted = true; }
        function open(): void { if (ShellState.screenLocked) return; keybindsUnloadTimer.stop(); if (keybindsLoader.item) { keybindsLoader.item.doOpen(); return; } root._keybindsPending = "open"; root._keybindsWanted = true; }
        function close(): void { if (keybindsLoader.item) keybindsLoader.item.close(); }
    }
    LazyLoader { activeAsync: root._stage2Ready; OsdOverlay {} }
    LazyLoader { active: Dictation.overlayVisible; DictationOverlay {} }
    LazyLoader { id: snapOverlayLoader; activeAsync: root._stage2Ready; SnapOverlay {} }

    // Lazy-load On-Screen Keyboard & Accent Picker overlays.
    property bool _oskWanted: false
    property string _oskPending: ""
    function callOsk(action) {
        if (ShellState.screenLocked && action !== "close" && action !== "hide") return;
        const a = String(action || "toggle");
        if (oskLoader.item) {
            if (a === "toggle") oskLoader.item.toggle();
            else if (a === "open" || a === "show") oskLoader.item.show();
            else oskLoader.item.hide();
            return;
        }
        if (a === "close" || a === "hide") return;
        root._oskPending = a;
        root._oskWanted = true;
    }
    LazyLoader {
        id: oskLoader
        active: root._oskWanted
        onItemChanged: {
            if (!item || !root._oskPending) return;
            const a = root._oskPending; root._oskPending = "";
            if (a === "toggle") item.toggle();
            else if (a === "open" || a === "show") item.show();
            else item.hide();
        }
        OnScreenKeyboard {}
    }

    property bool _accentWanted: false
    property string _accentPendingAction: ""
    property string _accentPendingChar: ""
    function callAccent(action, baseChar) {
        if (ShellState.screenLocked && action !== "close") return;
        const a = String(action || "toggle");
        const ch = String(baseChar || "");
        if (accentLoader.item) {
            if (a === "open") {
                if (ch.length > 0) accentLoader.item.openForChar(ch);
                else accentLoader.item.openPicker();
            } else if (a === "toggle") accentLoader.item.toggle();
            else accentLoader.item.close();
            return;
        }
        if (a === "close") return;
        root._accentPendingAction = a;
        root._accentPendingChar = ch;
        root._accentWanted = true;
    }
    LazyLoader {
        id: accentLoader
        active: root._accentWanted
        onItemChanged: {
            if (!item || !root._accentPendingAction) return;
            const a = root._accentPendingAction;
            const ch = root._accentPendingChar;
            root._accentPendingAction = "";
            root._accentPendingChar = "";
            if (a === "open") {
                if (ch.length > 0) item.openForChar(ch);
                else item.openPicker();
            } else if (a === "toggle") item.toggle();
            else item.close();
        }
        AccentPickerOverlay {}
    }

    // Lazy-load Mission Control overview; unload after 45s idle (unless keepSurfacesWarm is enabled).
    property bool _overviewWanted: false
    property string _overviewPending: ""
    property string _overviewPendingApp: ""
    Timer {
        id: overviewUnloadTimer
        interval: 45000
        repeat: false
        onTriggered: {
            if (Config.keepSurfacesWarm) return;
            const it = overviewLoader.item;
            if (!it || it.open || it.windowLoaded || root._overviewPending.length > 0) return;
            root._overviewWanted = false;
        }
    }
    Connections {
        target: overviewLoader.active ? overviewLoader.item : null
        ignoreUnknownSignals: true
        function onOpenChanged() {
            const it = overviewLoader.item;
            if (!it) return;
            if (it.open) overviewUnloadTimer.stop();
            else overviewUnloadTimer.restart();
        }
    }
    LazyLoader {
        id: overviewLoader
        active: root._overviewWanted
        onActiveChanged: if (!active) Qt.callLater(gc)
        onItemChanged: {
            if (!item || !root._overviewPending) return;
            const a = root._overviewPending;
            const appCls = root._overviewPendingApp;
            root._overviewPending = "";
            root._overviewPendingApp = "";
            if (a === "toggle") item.doToggle();
            else if (a === "open") item.doOpen();
            else if (a === "app") item.openForApp(appCls);
        }
        WindowOverview {}
    }
    IpcHandler {
        target: "overview"
        function toggle(): void { if (ShellState.screenLocked) return; overviewUnloadTimer.stop(); if (overviewLoader.item) { overviewLoader.item.doToggle(); return; } root._overviewPending = "toggle"; root._overviewWanted = true; }
        function open(): void { if (ShellState.screenLocked) return; overviewUnloadTimer.stop(); if (overviewLoader.item) { overviewLoader.item.doOpen(); return; } root._overviewPending = "open"; root._overviewWanted = true; }
        function app(className: string): void { if (ShellState.screenLocked) return; overviewUnloadTimer.stop(); if (overviewLoader.item) { overviewLoader.item.openForApp(className); return; } root._overviewPending = "app"; root._overviewPendingApp = String(className || ""); root._overviewWanted = true; }
        function close(): void { if (overviewLoader.item) overviewLoader.item.doClose(); }
    }
    Variants {
        id: docks
        model: (Config.showDock && root._stage1Ready) ? Quickshell.screens : []
        Dock {}
    }

    MinimizeOverlay {
        docks: docks
    }

    CornerHotspotsOverlay {
        shellRoot: root
        bars: bars
        docks: docks
    }
    // Desktop layer: widgets sit above the wallpaper and below normal windows.
    Variants {
        id: desktops
        model: Quickshell.screens
        delegate: LazyLoader {
            id: deskLoader
            required property var modelData
            activeAsync: Config.desktopWidgetsEnabled && root._stage1Ready
            onActiveChanged: if (!active) Qt.callLater(gc)

            Desktop {
                modelData: deskLoader.modelData
                onPickerRequested: root.callLauncher("present", ["widgets"])
                onWallpaperRequested: root.callLauncher("present", ["wallpapers"])
            }
        }
    }

    Variants {
        id: bars
        model: Quickshell.screens
        Bar {
            notifications: notificationDaemon
        }
    }
}
