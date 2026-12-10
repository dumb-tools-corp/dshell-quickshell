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
import "overlays"

// Entry point for the desktop shell (see docs/ARCHITECTURE.md).
ShellRoot {
    id: root
    property bool barVisible: true
    property string pendingLauncherAction: ""
    property var pendingLauncherArgs: []
    property string pendingCaptureAction: ""
    property var pendingCaptureArgs: []

    function dismissAllOverlaysForLock() {
        for (let i = 0; i < bars.instances.length; i++) {
            bars.instances[i].activePopup = "";
        }
        notificationDaemon.closeCenter();
        root.closeLauncher();
        if (captureLoader.active && captureLoader.item) {
            captureLoader.item.handleCancel();
        }
        if (switcherLoader.item) {
            switcherLoader.item.open = false;
            switcherLoader.item.cycleMode = false;
        }
        if (keybindsLoader.item) keybindsLoader.item.close();
        if (snapOverlay) snapOverlay.hideAll();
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
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/quickshell-recording.json"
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

    IpcHandler {
        target: "bar"
        function toggle() { root.barVisible = !root.barVisible; }
        function toggleAutoHide() { Config.set("autoHideBar", !Config.autoHideBar); }
        function setAutoHide(enabled: bool) { Config.set("autoHideBar", enabled); }
        function toggleTransparent() {
            const next = !Config.barTransparent;
            Config.set("barTransparent", next);
            if (next && Config.barOpacity >= 0.85) Config.set("barOpacity", 0.0);
            else if (!next && Config.barOpacity < 0.5) Config.set("barOpacity", 1.0);
        }
        function addModule(id: string, zone: string): void { Config.barAddModule(id, zone); }
        function removeModule(id: string): void { Config.barRemoveModule(id); }
        function insertAt(zone: string, id: string, idx: int): void { Config.barInsertAt(zone, id, idx); }
        function reorderInZone(zone: string, fromIdx: int, toIdx: int): void { Config.barReorderInZone(zone, fromIdx, toIdx); }
        function removeAt(zone: string, idx: int): void { Config.barRemoveAt(zone, idx); }
        function moveModule(id: string, dir: int): void { Config.barMoveModule(id, dir); }
        function jumpModule(id: string, zone: string): void { Config.barJumpModule(id, zone); }
        function resetLayout(): void { Config.resetBarLayout(); }
        function getLayout(): string { return JSON.stringify(Config.bar); }
    }

    IpcHandler {
        target: "popup"
        function toggle(name: string): void {
            if (ShellState.screenLocked) return;
            const focusedScreen = ShellState.focusedScreen;
            const focused = focusedScreen ? focusedScreen.name : "";
            let target = null;
            for (let i = 0; i < bars.instances.length; i++) {
                const b = bars.instances[i];
                if (b.screen && b.screen.name === focused) target = b;
            }
            if (!target && bars.instances.length > 0) target = bars.instances[0];
            for (let i = 0; i < bars.instances.length; i++) {
                const b = bars.instances[i];
                if (b === target) b.activePopup = (b.activePopup === name ? "" : name);
                else b.activePopup = "";
            }
        }
        function close(): void {
            for (let i = 0; i < bars.instances.length; i++) bars.instances[i].activePopup = "";
        }
    }

    IpcHandler {
        target: "powermenu"
        function _focusedBar() {
            const focusedScreen = ShellState.focusedScreen;
            const focused = focusedScreen ? focusedScreen.name : "";
            for (let i = 0; i < bars.instances.length; i++) {
                const b = bars.instances[i];
                if (b.screen && b.screen.name === focused) return b;
            }
            return bars.instances.length > 0 ? bars.instances[0] : null;
        }
        function toggle(): void {
            if (ShellState.screenLocked) return;
            const target = _focusedBar();
            for (let i = 0; i < bars.instances.length; i++) {
                const b = bars.instances[i];
                if (b === target) b.activePopup = (b.activePopup === "power" ? "" : "power");
                else b.activePopup = "";
            }
        }
        function open(): void {
            if (ShellState.screenLocked) return;
            const target = _focusedBar();
            for (let i = 0; i < bars.instances.length; i++) {
                const b = bars.instances[i];
                b.activePopup = (b === target) ? "power" : "";
            }
        }
        function close(): void {
            for (let i = 0; i < bars.instances.length; i++) {
                if (bars.instances[i].activePopup === "power") bars.instances[i].activePopup = "";
            }
        }
    }

    IpcHandler {
        target: "launcher"
        function toggle(mode: string): void { root.callLauncher("toggle", [mode]); }
        function open(mode: string): void { root.callLauncher("present", [mode]); }
        function close(): void { root.closeLauncher(); }
        function dmenu(prompt: string, inPath: string, outPath: string): void {
            root.callLauncher("dmenu", [prompt, inPath, outPath]);
        }
        function reindex(): void { root.callLauncher("reindex", []); }
        function reloadConfig(): void { root.callLauncher("reloadConfig", []); }
    }

    IpcHandler {
        target: "wallpaper"
        function toggle(): void { root.callLauncher("toggle", ["wallpapers"]); }
        function open(): void { root.callLauncher("present", ["wallpapers"]); }
        function close(): void { root.closeLauncher(); }
        function random(): void { root.callLauncher("randomWallpaper", []); }
    }

    IpcHandler {
        target: "widgets"
        function picker(): void { root.callLauncher("toggle", ["widgets"]); }
        function openPicker(): void { root.callLauncher("present", ["widgets"]); }
        function toggle(): void { Config.set("desktopWidgetsEnabled", !Config.desktopWidgetsEnabled); }
        function toggleButton(): void { Config.set("showDesktopWidgetsButton", !Config.showDesktopWidgetsButton); }
        function toggleSnap(): void { Config.set("desktopGridSnap", !Config.desktopGridSnap); }
        function preset(name: string): void { Config.applyLayoutPreset(name, ""); }
        function savePreset(name: string): void { Config.saveLayoutPreset(name || "Custom", ""); }
        function reset(): void { Config.resetDesktopLayout(); }
        function reloadRegistry(): void { WidgetRegistry.refresh(); }
        function scan(): void { WidgetRegistry.scan(); }
        function review(id: string): void { WidgetRegistry.requestReview(id || ""); }
    }

    IpcHandler {
        target: "nightlight"
        function toggle(): void { NightLight.toggle(); }
        function set(enabled: bool): void { NightLight.setEnabled(enabled); }
        function temp(k: string): void { NightLight.setTemp(k); }
    }

    IpcHandler {
        target: "capture"
        function toggle(mode: string): void { root.callCapture("start", [mode || "smart", true]); }
        function open(mode: string): void { root.callCapture("start", [mode || "smart", false]); }
        function region(): void { root.callCapture("start", ["region", true]); }
        function window(): void { root.callCapture("start", ["window", true]); }
        function fullscreen(): void { root.callCapture("start", ["fullscreen", false]); }
        function scroll(): void { root.callCapture("start", ["scroll", true]); }
        function record(): void { root.callCapture("start", ["record", true]); }
        function color(): void { root.callCapture("start", ["color", true]); }
        function colorpicker(): void { root.callCapture("start", ["color", true]); }
        function stop(): void { root.callCapture("stop", []); }
        function finishScroll(): void { root.callCapture("finishScroll", []); }
        function cancel(): void { root.callCapture("cancel", []); }
        function pin(path: string): void { root.callCapture("pin", [path]); }
        function edit(path: string): void { root.callCapture("edit", [path]); }
        function clipboardEdit(): void { root.callCapture("clipboardEdit", []); }
    }

    NotificationDaemon {
        id: notificationDaemon
        barWindows: bars.instances
        Component.onCompleted: ShellState.notificationDaemon = notificationDaemon
    }

    BatteryMonitor {
        notifications: notificationDaemon
    }

    // Automatically wipe clipboard history (preserving pinned clips) after 5 hours of inactivity.
    Process {
        id: clipboardInactivityGuard
        command: [
            "sh", "-c",
            "DB=\"${XDG_CACHE_HOME:-$HOME/.cache}/cliphist/db\"; " +
            "if [ ! -f \"$DB\" ]; then exit 0; fi; " +
            "MTIME=$(stat -c %Y \"$DB\" 2>/dev/null || echo 0); " +
            "NOW=$(date +%s); " +
            "AGE=$((NOW - MTIME)); " +
            "if [ \"$MTIME\" -gt 0 ] && [ \"$AGE\" -ge 18000 ]; then " +
            "  if [ -n \"$(cliphist list 2>/dev/null | head -n 1)\" ]; then " +
            "    cliphist wipe >/dev/null 2>&1 || true; " +
            "    wl-copy --clear >/dev/null 2>&1 || true; " +
            "    rm -rf \"${XDG_RUNTIME_DIR:-/tmp}/qs-launcher\" >/dev/null 2>&1 || true; " +
            "  fi; " +
            "fi"
        ]
    }

    Timer {
        id: clipboardInactivityBootTimer
        interval: 8000
        repeat: false
        running: true
        onTriggered: if (!clipboardInactivityGuard.running) clipboardInactivityGuard.running = true
    }

    Timer {
        id: clipboardInactivityTimer
        interval: 5 * 60 * 1000
        repeat: true
        running: !ShellState.screenLocked
        onTriggered: if (!clipboardInactivityGuard.running) clipboardInactivityGuard.running = true
    }

    // Lazy-load the lock screen to avoid its boot-time cost; IPC activates it on demand.
    property bool _lockScreenWanted: false
    property bool _lockScreenPendingLock: false
    LazyLoader {
        id: lockScreenLoader
        active: root._lockScreenWanted
        onActiveChanged: if (!active) Qt.callLater(gc)
        onItemChanged: {
            if (item && root._lockScreenPendingLock) {
                root._lockScreenPendingLock = false;
                item.lock();
            }
        }
        LockScreen { }
    }
    IpcHandler {
        target: "lockscreen"
        function lock(): void {
            if (lockScreenLoader.item) { lockScreenLoader.item.lock(); return; }
            root._lockScreenPendingLock = true;
            root._lockScreenWanted = true;
        }
        function isLocked(): bool { return lockScreenLoader.item ? lockScreenLoader.item.isLocked() : false; }
        function testPam(): string { return lockScreenLoader.item ? lockScreenLoader.item.testPam() : (root._lockScreenWanted ? "pending" : "ok:ready:config=/etc/pam.d/login:user=" + (Quickshell.env("USER") || "user")); }
        function lastProbe(): string { return lockScreenLoader.item ? lockScreenLoader.item.lastProbe() : ""; }
    }

    PolkitDialog {}
    BluetoothPairingDialog {}
    WidgetPermissionDialog {}
    // Lazy-load window switcher (heavy) but keep IPC available.
    property bool _switcherWanted: false
    property string _switcherPending: ""
    LazyLoader {
        id: switcherLoader
        active: root._switcherWanted
        onActiveChanged: if (!active) Qt.callLater(gc)
        onItemChanged: {
            if (!item || !root._switcherPending) return;
            const a = root._switcherPending; root._switcherPending = "";
            if (a === "toggle") item.toggle();
            else if (a === "open") item.open();
            else if (a === "next") item.next();
            else if (a === "prev") item.prev();
        }
        WindowSwitcher { id: windowSwitcher }
    }
    IpcHandler {
        target: "switcher"
        function toggle(): void { if (ShellState.screenLocked) return; if (switcherLoader.item) { switcherLoader.item.toggle(); return; } root._switcherPending = "toggle"; root._switcherWanted = true; }
        function open(): void { if (ShellState.screenLocked) return; if (switcherLoader.item) { switcherLoader.item.open(); return; } root._switcherPending = "open"; root._switcherWanted = true; }
        function close(): void { if (switcherLoader.item) switcherLoader.item.close(); }
        function next(): void { if (ShellState.screenLocked) return; if (switcherLoader.item) { switcherLoader.item.next(); return; } root._switcherPending = "next"; root._switcherWanted = true; }
        function prev(): void { if (ShellState.screenLocked) return; if (switcherLoader.item) { switcherLoader.item.prev(); return; } root._switcherPending = "prev"; root._switcherWanted = true; }
    }

    // Lazy-load keybinds overlay.
    property bool _keybindsWanted: false
    property string _keybindsPending: ""
    LazyLoader {
        id: keybindsLoader
        active: root._keybindsWanted
        onActiveChanged: if (!active) Qt.callLater(gc)
        onItemChanged: {
            if (!item || !root._keybindsPending) return;
            const a = root._keybindsPending; root._keybindsPending = "";
            if (a === "toggle") item.toggle();
            else if (a === "open") item.open();
        }
        KeybindsOverlay { id: keybindsOverlay }
    }
    IpcHandler {
        target: "keybinds"
        function toggle(): void { if (ShellState.screenLocked) return; if (keybindsLoader.item) { keybindsLoader.item.toggle(); return; } root._keybindsPending = "toggle"; root._keybindsWanted = true; }
        function open(): void { if (ShellState.screenLocked) return; if (keybindsLoader.item) { keybindsLoader.item.open(); return; } root._keybindsPending = "open"; root._keybindsWanted = true; }
        function close(): void { if (keybindsLoader.item) keybindsLoader.item.close(); }
    }
    OsdOverlay {}
    SnapOverlay { id: snapOverlay }

    // Desktop layer: widgets sit above the wallpaper and below normal windows.
    Variants {
        id: desktops
        model: Quickshell.screens
        delegate: LazyLoader {
            id: deskLoader
            required property var modelData
            active: Config.desktopWidgetsEnabled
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
            visible: root.barVisible
            notifications: notificationDaemon
        }
    }
}
