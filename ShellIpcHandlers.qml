import QtQuick
import Quickshell
import Quickshell.Io

// Core shell IPC targets: bar, dock, popup, powermenu, launcher, wallpaper, widgets, nightlight, capture.
Scope {
    id: ipc

    required property var shellRoot
    required property var bars
    required property var docks

    function focusedDock() {
        const focusedScreen = ShellState.focusedScreen;
        const focused = focusedScreen ? focusedScreen.name : "";
        const list = ipc.docks ? ipc.docks.instances : [];
        for (let i = 0; i < list.length; i++) {
            const d = list[i];
            if (d && d.screen && d.screen.name === focused) return d;
        }
        return list.length > 0 ? list[0] : null;
    }

    function activeBarList() {
        return ipc.bars ? ipc.bars.instances : [];
    }

    function focusedBar() {
        const focusedScreen = ShellState.focusedScreen;
        const focused = focusedScreen ? focusedScreen.name : "";
        const list = ipc.activeBarList();
        for (let i = 0; i < list.length; i++) {
            const b = list[i];
            if (b && b.screen && b.screen.name === focused) return b;
        }
        return list.length > 0 ? list[0] : null;
    }

    IpcHandler {
        target: "bar"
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
        target: "dock"
        function peek(): void {
            if (ShellState.screenLocked || !Config.showDock) return;
            const d = ipc.focusedDock();
            if (d && typeof d.peek === "function") d.peek(2600);
        }
        function peekFor(ms: int): void {
            if (ShellState.screenLocked || !Config.showDock) return;
            const d = ipc.focusedDock();
            if (d && typeof d.peek === "function") d.peek(ms);
        }
        function show(): void {
            if (ShellState.screenLocked || !Config.showDock) return;
            const d = ipc.focusedDock();
            if (d && typeof d.peek === "function") d.peek(2600);
        }
        function hide(): void {
            const list = ipc.docks ? ipc.docks.instances : [];
            for (let i = 0; i < list.length; i++) {
                if (list[i] && typeof list[i].dismissPeek === "function") list[i].dismissPeek();
            }
        }
        function toggle(): void {
            if (ShellState.screenLocked || !Config.showDock) return;
            const d = ipc.focusedDock();
            if (d && typeof d.peek === "function") d.peek(2600);
        }
    }

    IpcHandler {
        target: "popup"
        function toggle(name: string): void {
            if (ShellState.screenLocked) return;
            const target = ipc.focusedBar();
            const list = ipc.activeBarList();
            for (let i = 0; i < list.length; i++) {
                const b = list[i];
                if (b === target) b.activePopup = (b.activePopup === name ? "" : name);
                else b.activePopup = "";
            }
        }
        function close(): void {
            const list = ipc.activeBarList();
            for (let i = 0; i < list.length; i++) list[i].activePopup = "";
        }
        function openSettings(view: string, page: string): void {
            if (ShellState.screenLocked) return;
            const v = String(view || "").trim().toLowerCase();
            const p = String(page || "").trim().toLowerCase();
            if (!v || v === "general" || v === "appearance" || v === "launcher"
                    || v === "wifi" || v === "bluetooth" || v === "audio"
                    || v === "display" || v === "battery") {
                let cat = v;
                if (v === "general") {
                    if (p === "desktop") cat = "desktop";
                    else if (p === "dock") cat = "dock";
                    else if (p === "lock") cat = "power";
                    else if (p === "input") cat = "mouse";
                    else cat = "bar";
                } else if (v === "battery") {
                    cat = "power";
                }
                ipc.shellRoot.callSettings("open", cat);
                return;
            }
            ShellHealth.pendingSettingsView = String(view || "");
            ShellHealth.pendingSettingsPage = String(page || "");
            const target = ipc.focusedBar();
            const list = ipc.activeBarList();
            for (let i = 0; i < list.length; i++) {
                const b = list[i];
                if (b === target) {
                    if (b.activePopup === "settings") {
                        b.activePopup = "";
                        Qt.callLater(() => { b.activePopup = "settings"; });
                    } else {
                        b.activePopup = "settings";
                    }
                } else {
                    b.activePopup = "";
                }
            }
        }
    }

    IpcHandler {
        target: "powermenu"
        function _focusedBar() { return ipc.focusedBar(); }
        function toggle(): void {
            if (ShellState.screenLocked) return;
            const target = _focusedBar();
            const list = ipc.activeBarList();
            for (let i = 0; i < list.length; i++) {
                const b = list[i];
                if (b === target) b.activePopup = (b.activePopup === "power" ? "" : "power");
                else b.activePopup = "";
            }
        }
        function open(): void {
            if (ShellState.screenLocked) return;
            const target = _focusedBar();
            const list = ipc.activeBarList();
            for (let i = 0; i < list.length; i++) {
                const b = list[i];
                b.activePopup = (b === target) ? "power" : "";
            }
        }
        function close(): void {
            const list = ipc.activeBarList();
            for (let i = 0; i < list.length; i++) {
                if (list[i].activePopup === "power") list[i].activePopup = "";
            }
        }
    }

    IpcHandler {
        target: "launcher"
        function toggle(mode: string): void {
            const m = String(mode || "").trim().toLowerCase();
            if (m === "settings" || m === "hyprland" || m === "general") {
                ipc.shellRoot.callSettings("toggle", "");
                return;
            }
            ipc.shellRoot.callLauncher("toggle", [mode]);
        }
        function open(mode: string): void {
            const m = String(mode || "").trim().toLowerCase();
            if (m === "settings" || m === "hyprland" || m === "general") {
                ipc.shellRoot.callSettings("open", "");
                return;
            }
            ipc.shellRoot.callLauncher("present", [mode]);
        }
        function close(): void { ipc.shellRoot.closeLauncher(); }
        function dmenu(prompt: string, inPath: string, outPath: string): void {
            ipc.shellRoot.callLauncher("dmenu", [prompt, inPath, outPath]);
        }
        function reindex(): void { ipc.shellRoot.callLauncher("reindex", []); }
        function reloadConfig(): void { ipc.shellRoot.callLauncher("reloadConfig", []); }
    }

    IpcHandler {
        target: "settings"
        function open(category: string): void { ipc.shellRoot.callSettings("open", category || "", ""); }
        function openItem(category: string, item: string): void { ipc.shellRoot.callSettings("open", category || "", item || ""); }
        function toggle(category: string): void { ipc.shellRoot.callSettings("toggle", category || "", ""); }
        function close(): void { ipc.shellRoot.callSettings("close", "", ""); }
    }

    IpcHandler {
        target: "wallpaper"
        function toggle(): void { ipc.shellRoot.callLauncher("toggle", ["wallpapers"]); }
        function open(): void { ipc.shellRoot.callLauncher("present", ["wallpapers"]); }
        function close(): void { ipc.shellRoot.closeLauncher(); }
        function random(): void { ipc.shellRoot.callLauncher("randomWallpaper", []); }
    }

    IpcHandler {
        target: "widgets"
        function picker(): void { ipc.shellRoot.callLauncher("toggle", ["widgets"]); }
        function openPicker(): void { ipc.shellRoot.callLauncher("present", ["widgets"]); }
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
        function toggle(mode: string): void { ipc.shellRoot.callCapture("start", [mode || "smart", true]); }
        function open(mode: string): void { ipc.shellRoot.callCapture("start", [mode || "smart", false]); }
        function region(): void { ipc.shellRoot.callCapture("start", ["region", true]); }
        function window(): void { ipc.shellRoot.callCapture("start", ["window", true]); }
        function fullscreen(): void { ipc.shellRoot.callCapture("start", ["fullscreen", false]); }
        function scroll(): void { ipc.shellRoot.callCapture("start", ["scroll", true]); }
        function record(): void { ipc.shellRoot.callCapture("start", ["record", true]); }
        function color(): void { ipc.shellRoot.callCapture("start", ["color", true]); }
        function colorpicker(): void { ipc.shellRoot.callCapture("start", ["color", true]); }
        function stop(): void { ipc.shellRoot.callCapture("stop", []); }
        function finishScroll(): void { ipc.shellRoot.callCapture("finishScroll", []); }
        function cancel(): void { ipc.shellRoot.callCapture("cancel", []); }
        function pin(path: string): void { ipc.shellRoot.callCapture("pin", [path]); }
        function edit(path: string): void { ipc.shellRoot.callCapture("edit", [path]); }
        function clipboardEdit(): void { ipc.shellRoot.callCapture("clipboardEdit", []); }
    }

    IpcHandler {
        target: "gestures"
        function live(fingers: int, direction: string, phase: string, pct: int): void {
            ShellState.reportLiveGesture(fingers, direction, phase, pct);
        }
    }

    IpcHandler {
        target: "dictation"
        function toggle(): void { Dictation.toggle(); }
        function start(): void { Dictation.start(); }
        function stop(): void { Dictation.stop(); }
        function cancel(): void { Dictation.cancel(); }
        function holdStart(): void { Dictation.holdStart(); }
        function holdStop(): void { Dictation.holdStop(); }
        function status(): string { return Dictation.statusSummaryJson(); }
        function copyLast(): void { Dictation.copyText(Dictation.lastFinalText); }
        function openSettings(): void { ipc.shellRoot.callSettings("open", "dictation", ""); }
    }

    IpcHandler {
        target: "osk"
        function toggle(): void { ipc.shellRoot.callOsk("toggle"); }
        function open(): void { ipc.shellRoot.callOsk("open"); }
        function close(): void { ipc.shellRoot.callOsk("close"); }
    }

    IpcHandler {
        target: "accent"
        function open(baseChar: string): void { ipc.shellRoot.callAccent("open", baseChar || ""); }
        function toggle(): void { ipc.shellRoot.callAccent("toggle", ""); }
        function close(): void { ipc.shellRoot.callAccent("close", ""); }
    }

    IpcHandler {
        target: "accessibility"
        function zoomIn(): void { Accessibility.zoomIn(); }
        function zoomOut(): void { Accessibility.zoomOut(); }
        function zoomReset(): void { Accessibility.zoomReset(); }
        function setFilter(name: string): void { Accessibility.setColorFilter(name || "none"); }
        function toggleMono(): void { Accessibility.toggleMonoAudio(); }
    }

    IpcHandler {
        target: "calendar"
        function sync(): void { CalendarService.syncNow(); }
        function joinNext(): void {
            const ev = CalendarService.activeOrSoonMeeting;
            if (ev && ev.meetingUrl) CalendarService.joinMeeting(ev.meetingUrl);
        }
    }

    IpcHandler {
        target: "privacy"
        function status(): string { return PrivacyMonitor.statusJson(); }
        function refresh(): void { PrivacyMonitor.refresh(); }
    }
}
