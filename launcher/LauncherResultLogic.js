.pragma library

// Result computation for Launcher.qml: provider context wiring (_fileCtx /
// _itemCtx) and the per-mode result lists. Functions take the Launcher root
// item first; the API bundle carries the JS modules and QML singletons that
// cannot be resolved inside a .pragma library script.

function fileCtx(root, api) {
    return {
        helpers: api.helpers,
        dsearchBin: root.dsearchBin,
        dsearchResults: root.dsearch.results,
        dsearchActiveFilter: root.dsearch.activeFilter,
        semanticSearchEnabled: root.dsearch.semanticSearchEnabled,
        cachedFiles: root.fileProvider.cachedFiles,
        excludedExtensions: api.config.launcherExcludedExtensions,
        allowedExtensions: api.config.launcherAllowedExtensions,
        tilde: root.tilde,
        frecencyBoost: root.launcherStore.frecencyBoost,
        openAtMatch: root.sysActions.openAtMatch,
        openFile: root.sysActions.openFile,
        openUrl: root.sysActions.openUrl,
        ocrImageFile: root.sysActions.ocrImageFile,
        requestImageSearch: (p) => root.fileProvider.requestImageSearch(p, root.query),
        showInFolder: root.sysActions.showInFolder,
        spawnScoped: root.sysActions.spawnScoped,
        terminalDirArgs: root.sysActions.terminalDirArgs,
        execDetached: (cmd) => api.quickshell.execDetached(cmd),
        notify: (msg) => api.notify.status(msg)
    };
}

function itemCtx(root, api) {
    const fCtx = fileCtx(root, api);
    return {
        helpers: api.helpers,
        searchUrl: root.searchUrl,
        desktopEntries: api.desktopEntries.applications.values,
        store: root.launcherStore.store,
        sysCommands: root.sysCommands,
        openWindows: root.sysActions.openWindows,
        dmenuLines: root.dmenuLines,
        dmenuPrompt: root.dmenuPrompt,
        isAppHidden: root.launcherStore.isAppHidden,
        setAppHidden: root.launcherStore.setAppHidden,
        isPinned: root.launcherStore.isPinned,
        togglePinned: root.launcherStore.togglePinned,
        frecencyBoost: root.launcherStore.frecencyBoost,
        bumpApp: root.launcherStore.bumpApp,
        launchApp: root.launchApp,
        openUrl: root.sysActions.openUrl,
        spawnScoped: root.sysActions.spawnScoped,
        terminalExecArgs: root.sysActions.terminalExecArgs,
        copyDesktopPath: root.sysActions.copyDesktopPath,
        focusWindow: root.sysActions.focusWindow,
        closeWindow: root.sysActions.closeWindow,
        setMode: root.setMode,
        finishDmenu: root.finishDmenu,
        execDetached: (cmd) => api.quickshell.execDetached(cmd),
        calcItem: root.bangCalc.calcItem,
        baseItem: root.bangCalc.baseItem,
        unitItem: root.bangCalc.unitItem,
        runItem: (q) => root.bangCalc.runItem(q, root.sysActions.terminalExecArgs),
        fileItemsFromCache: (terms, limit) => api.fileItems.fileItemsFromCache(terms, limit, fCtx),
        bangItems: (q) => root.bangCalc.bangItems(q, {
            dsearch: root.dsearch,
            dsearchBin: root.dsearchBin,
            frecencyBoost: root.launcherStore.frecencyBoost,
            setSearchText: root.searchHeaderItem.setTextAndFocus,
            openUrl: root.sysActions.openUrl,
            openInNeovim: root.sysActions.openInNeovim,
            dsearchHitToItem: (cr, t, sec) => api.fileItems.dsearchHitToItem(cr, t, sec, fCtx),
            terminalExecArgs: root.sysActions.terminalExecArgs
        }),
        commandHandlers: {
            "theme": () => api.theme.toggleMode(),
            "caf": () => api.caffeine.toggle(),
            "mode-foc": () => api.focusModes.toggleMode("focus"),
            "mode-pre": () => api.focusModes.toggleMode("presentation"),
            "mode-ngt": () => api.focusModes.toggleMode("night"),
            "reidx": () => root.fileProvider.rebuildFileCache(true),
            "reidx-img": () => root.fileProvider.rebuildImageIndex(),
            "semantic": () => root.fileProvider.buildSemanticIndex(),
            "semantic-off": () => root.fileProvider.disableSemanticSearch()
        }
    };
}

function computeResults(root, api) {
    const _rev = root.providerRevision;
    if (!root.visible) return [];
    const q = root.query.trim();
    const terms = q.toLowerCase().split(/\s+/).filter(t => t.length > 0);
    if (root.mode === "dmenu") return api.itemsBuilder.dmenuItems(terms, itemCtx(root, api));
    if (root.mode === "hidden") return api.itemsBuilder.appItems(terms, true, itemCtx(root, api));
    if (root.mode === "clipboard") {
        return root.clipboardProvider.buildItems(terms, {
            pinnedClips: root.launcherStore.store.pinnedClips || [],
            openUrl: root.sysActions.openUrl,
            onDelete: (rawLine) => { if (!rawLine) return; root.previewController.clear(); root.clipboardProvider.deleteEntry(rawLine); },
            onWipe: () => root.clipboardProvider.wipe(),
            onTogglePin: (info) => root.launcherStore.toggleClipboardPin(info, root.clipboardProvider, root.sysActions.sh),
            getPasteTarget: () => ({ address: root.sysActions.previousWindowAddress, className: root.sysActions.previousWindowClass })
        });
    }
    if (root.mode === "files") return api.fileItems.fileItemsFromCache(terms, 80, fileCtx(root, api));
    if (root.mode === "emoji") return root.emojiSnippet.emojiItems(terms, root.launcherStore.store.emoji, root.launcherStore.bumpEmoji, (txt) => root.pasteIntoPreviousApp(txt, true));
    if (root.mode === "wallpapers") return root.wallpaperProvider.buildItems(terms, root.tilde);
    if (root.mode === "widgets" || root.mode === "widgetdata") return [];
    return api.itemsBuilder.rootItems(q, terms, itemCtx(root, api));
}

function emptyText(root, api) {
    return api.constants.emptyText({
        mode: root.mode,
        dsearchError: root.dsearch.lastError,
        fileIndexing: root.fileProvider.fileIndexing,
        emojiCount: root.emojiSnippet.emojiData.length,
        wallpaperLoading: root.wallpaperProvider.loading,
        wallpaperDirTilde: root.tilde(api.config.wallpaperDir || "~/Pictures/Wallpapers")
    });
}
