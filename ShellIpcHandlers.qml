import QtQuick
import Quickshell
import Quickshell.Io

// Core shell IPC targets: bar, popup, powermenu, launcher, wallpaper, widgets, nightlight, capture.
Scope {
    id: ipc

    required property var shellRoot
    required property var bars

    function focusedBar() {
        const focusedScreen = ShellState.focusedScreen;
        const focused = focusedScreen ? focusedScreen.name : "";
        const list = ipc.bars ? ipc.bars.instances : [];
        for (let i = 0; i < list.length; i++) {
            const b = list[i];
            if (b.screen && b.screen.name === focused) return b;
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
        target: "popup"
        function toggle(name: string): void {
            if (ShellState.screenLocked) return;
            const target = ipc.focusedBar();
            const list = ipc.bars ? ipc.bars.instances : [];
            for (let i = 0; i < list.length; i++) {
                const b = list[i];
                if (b === target) b.activePopup = (b.activePopup === name ? "" : name);
                else b.activePopup = "";
            }
        }
        function close(): void {
            const list = ipc.bars ? ipc.bars.instances : [];
            for (let i = 0; i < list.length; i++) list[i].activePopup = "";
        }
        function openSettings(view: string, page: string): void {
            if (ShellState.screenLocked) return;
            ShellHealth.pendingSettingsView = String(view || "");
            ShellHealth.pendingSettingsPage = String(page || "");
            const target = ipc.focusedBar();
            const list = ipc.bars ? ipc.bars.instances : [];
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
            const list = ipc.bars ? ipc.bars.instances : [];
            for (let i = 0; i < list.length; i++) {
                const b = list[i];
                if (b === target) b.activePopup = (b.activePopup === "power" ? "" : "power");
                else b.activePopup = "";
            }
        }
        function open(): void {
            if (ShellState.screenLocked) return;
            const target = _focusedBar();
            const list = ipc.bars ? ipc.bars.instances : [];
            for (let i = 0; i < list.length; i++) {
                const b = list[i];
                b.activePopup = (b === target) ? "power" : "";
            }
        }
        function close(): void {
            const list = ipc.bars ? ipc.bars.instances : [];
            for (let i = 0; i < list.length; i++) {
                if (list[i].activePopup === "power") list[i].activePopup = "";
            }
        }
    }

    IpcHandler {
        target: "launcher"
        function toggle(mode: string): void { ipc.shellRoot.callLauncher("toggle", [mode]); }
        function open(mode: string): void { ipc.shellRoot.callLauncher("present", [mode]); }
        function close(): void { ipc.shellRoot.closeLauncher(); }
        function dmenu(prompt: string, inPath: string, outPath: string): void {
            ipc.shellRoot.callLauncher("dmenu", [prompt, inPath, outPath]);
        }
        function reindex(): void { ipc.shellRoot.callLauncher("reindex", []); }
        function reloadConfig(): void { ipc.shellRoot.callLauncher("reloadConfig", []); }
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
}
