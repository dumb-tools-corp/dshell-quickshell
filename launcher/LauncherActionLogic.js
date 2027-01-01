.pragma library

// Action dispatch & keyboard wiring for Launcher.qml: app launching, action
// usage recording, confirm-to-run, selection movement, and the key handler
// context. Functions take the Launcher root item first; the API bundle carries
// the JS modules and QML singletons that cannot be resolved inside a
// .pragma library script.

function launchApp(root, e) {
    root.launcherStoreItem.bumpApp(e.id);
    const cmd = (e && e.command && e.command.length > 0) ? Array.from(e.command) : null;
    if (cmd) root.sysActionsItem.spawnScoped(e.runInTerminal ? root.sysActionsItem.terminalExecArgs(cmd) : cmd, e.workingDirectory || "");
    else e.execute();
}

function recordActionUsage(root, item, action) {
    if (!item || !item.key) return;
    const k = String(item.key);
    if (k.indexOf("cmd:") === 0 || k.indexOf("file:") === 0) {
        if (!action.keepOpen) root.launcherStoreItem.bumpUsage(k);
    } else if (k.indexOf("bang-cmd:") === 0 || k.indexOf("bang-url:") === 0 || k.indexOf("bang-sh:") === 0) {
        const parts = k.split(":");
        if (parts.length >= 2 && parts[1]) root.launcherStoreItem.bumpUsage("bang:" + parts[1].toLowerCase());
    } else if (k.indexOf("bang-hint:") === 0) {
        const name = k.slice("bang-hint:".length).toLowerCase();
        if (name) root.launcherStoreItem.bumpUsage("bang:" + name);
    }
}

function runAction(root, item, action) {
    if (!item || !action) return;
    const ck = item.key + "|" + action.label;
    if (action.confirm && root.confirmKey !== ck) { root.confirmKey = ck; root.confirmTimerItem.restart(); return; }
    root.confirmKey = "";
    recordActionUsage(root, item, action);
    action.run();
    if (!action.keepOpen) root.dismiss();
}

function confirmPendingAction(root) {
    if (!root.confirmKey) return;
    const split = root.confirmKey.lastIndexOf("|");
    const itemKey = split >= 0 ? root.confirmKey.slice(0, split) : root.confirmKey;
    const actionLabel = split >= 0 ? root.confirmKey.slice(split + 1) : "";
    if (actionLabel.indexOf("Clear All History") === 0) {
        root.confirmKey = "";
        if (root.confirmTimerItem.running) root.confirmTimerItem.stop();
        root.clipboardProviderItem.wipe();
        return;
    }
    let item = null;
    const results = root.results;
    for (let i = 0; i < results.length; i++) if (results[i].key === itemKey) { item = results[i]; break; }
    if (!item) { root.confirmKey = ""; return; }
    const actions = item.actions || [];
    for (let i = 0; i < actions.length; i++) {
        if (actions[i].label !== actionLabel) continue;
        const action = actions[i];
        root.confirmKey = "";
        if (root.confirmTimerItem.running) root.confirmTimerItem.stop();
        recordActionUsage(root, item, action);
        action.run();
        if (!action.keepOpen) root.dismiss();
        return;
    }
    root.confirmKey = "";
}

function move(root, delta) {
    if (root.actionsOpen) {
        if (root.actionsSheetItem && root.actionsSheetItem.submenuOpen) {
            root.actionsSheetItem.moveSubmenu(delta);
            return;
        }
        const n = root.current ? root.current.actions.length : 0;
        if (n > 0) root.actionIndex = (root.actionIndex + delta + n) % n;
        return;
    }
    const n = root.results.length;
    if (n === 0) return;
    if (root.grid || root.wallpaperGrid) root.selected = Math.max(0, Math.min(n - 1, root.selected + delta));
    else root.selected = (root.selected + delta + n) % n;
}

function handleKey(root, ev, api, Q) {
    api.keyHandler.handleKey(ev, {
        confirmKey: root.confirmKey,
        collapsed: root.collapsed,
        mode: root.mode,
        modeOrder: root.modeOrder,
        widgetsMode: root.widgetsMode,
        widgetsViewItem: root.launcherBodyItem.widgetsViewItem,
        widgetDataMode: root.widgetDataMode,
        clearSearchText: () => { root.query = ""; root.searchHeaderItem.clearText(); },
        widgetDataCtxOpen: root.widgetDataCtxOpen,
        widgetDataCtxActions: root.widgetDataCtxActions,
        widgetDataCtxIndex: root.widgetDataCtxIndex,
        widgetDataViewItem: root.launcherBodyItem.widgetDataViewItem,
        wallpaperGrid: root.wallpaperGrid,
        wallpaperSearchActive: root.wallpaperSearchActive,
        actionsOpen: root.actionsOpen,
        actionIndex: root.actionIndex,
        actionsSheetItem: root.actionsSheetItem,
        grid: root.grid,
        gridCols: root.gridCols,
        wallGridCols: root.wallGridCols,
        current: root.current,
        resultsLength: root.results.length,
        clipLinesLength: root.clipboardProviderItem.lines.length,
        searchText: root.searchHeaderItem.text,
        selectedSearchText: root.searchHeaderItem.selectedText,
        confirmPendingAction: root.confirmPendingAction,
        clearConfirmKey: () => { root.confirmKey = ""; },
        expandCollapsed: () => { root.navExpanded = true; },
        cycleMode: root.cycleMode,
        setMode: root.setMode,
        dismiss: root.dismiss,
        closeWidgetDataCtx: () => { root.widgetDataCtxOpen = false; },
        setWidgetDataCtxIndex: (i) => { root.widgetDataCtxIndex = i; },
        toggleTheme: () => api.theme.toggleMode(),
        setWallpaperSearchActive: (v) => { root.wallpaperSearchActive = v; },
        appendSearchText: root.searchHeaderItem.appendText,
        focusSearchInput: root.searchHeaderItem.focusInput,
        move: root.move,
        setSelected: (i) => { root.selected = i; },
        applyRandomWallpaper: root.applyRandomWallpaper,
        runAction: root.runAction,
        setActionsOpen: (v) => { root.actionsOpen = v; },
        toggleActionsOpen: () => { root.actionsOpen = !root.actionsOpen; root.actionIndex = 0; },
        deleteClipboardEntry: (raw) => { root.previewControllerItem.clear(); root.clipboardProviderItem.deleteEntry(raw); },
        clearClipboardHistory: () => root.clipboardProviderItem.wipe(),
        openInNeovim: root.sysActionsItem.openInNeovim,
        ocrImageFile: (p) => root.sysActionsItem.ocrImageFile(p, false),
        isImageName: api.helpers.isImageName,
        togglePinned: root.launcherStoreItem.togglePinned,
        toggleClipboardPin: (info) => root.launcherStoreItem.toggleClipboardPin(info, root.clipboardProviderItem, root.sysActionsItem.sh),
        execDetached: (cmd) => api.quickshell.execDetached(cmd),
        notify: (msg) => api.notify.status(msg)
    }, Q);
}
