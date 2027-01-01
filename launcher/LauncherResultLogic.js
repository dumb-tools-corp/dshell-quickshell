.pragma library

// Result computation for Launcher.qml: provider context wiring (_fileCtx /
// _itemCtx) and the per-mode result lists. Functions take the Launcher root
// item first; the API bundle carries the JS modules and QML singletons that
// cannot be resolved inside a .pragma library script.

function _normAppId(raw) {
    return String(raw || "").trim().toLowerCase().replace(/\.desktop$/, "");
}

function _isDockApp(api, appId) {
    const key = _normAppId(appId);
    const list = (api.config && api.config.dockPinnedApps) ? api.config.dockPinnedApps : [];
    return list.some(x => _normAppId(x) === key);
}

function _toggleDockApp(root, api, appId) {
    const key = _normAppId(appId);
    if (!key || !api.config) return;
    const cur = (api.config.dockPinnedApps || []).slice();
    const idx = cur.findIndex(x => _normAppId(x) === key);
    if (idx >= 0) { cur.splice(idx, 1); api.notify.status("Unpinned from Dock"); }
    else { cur.push(appId); api.notify.status("Pinned to Dock"); }
    api.config.set("dockPinnedApps", cur);
    root.providerRevision++;
}

function _isDockFile(api, path) {
    const list = (api.config && api.config.dockPinnedFiles) ? api.config.dockPinnedFiles : [];
    return list.indexOf(String(path || "").trim()) >= 0;
}

function _toggleDockFile(root, api, path) {
    const p = String(path || "").trim();
    if (!p || !api.config) return;
    const cur = (api.config.dockPinnedFiles || []).slice();
    const idx = cur.indexOf(p);
    if (idx >= 0) { cur.splice(idx, 1); api.notify.status("Unpinned from Dock"); }
    else { cur.push(p); api.notify.status("Pinned to Dock"); }
    api.config.set("dockPinnedFiles", cur);
    root.providerRevision++;
}

function _normFsPath(raw, homeDir) {
    let p = String(raw || "").trim();
    if (!p) return "";
    if (p === "~" && homeDir) p = homeDir;
    else if (p.indexOf("~/") === 0 && homeDir) p = homeDir + p.slice(1);
    while (p.length > 1 && p.charAt(p.length - 1) === "/") p = p.slice(0, -1);
    return p;
}

function _findDesktopEntryByPath(api, path, homeDir) {
    const norm = _normFsPath(path, homeDir);
    if (!norm || !api.config) return null;
    const list = api.config.desktopFolders || [];
    for (let i = 0; i < list.length; i++) {
        const f = list[i];
        if (!f || f.enabled === false) continue;
        if (_normFsPath(f.path, homeDir) === norm) return f;
    }
    return null;
}

function _isDesktopFile(root, api, path) {
    return !!_findDesktopEntryByPath(api, path, root.homeDir || "");
}

function _toggleDesktopFile(root, api, path, isDir) {
    const p = String(path || "").trim();
    if (!p || !api.config) return;
    const existing = _findDesktopEntryByPath(api, p, root.homeDir || "");
    if (existing) {
        api.config.removeDesktopFolder(existing.id);
    } else {
        if (!api.config.desktopWidgetsEnabled) api.config.set("desktopWidgetsEnabled", true);
        const screenName = root.targetScreen ? String(root.targetScreen.name || "") : "";
        api.config.addDesktopFolder(p, "", "", "", undefined, undefined, !isDir, screenName);
    }
    root.providerRevision++;
}

function _findDesktopEntryForApp(api, appId) {
    const key = _normAppId(appId);
    if (!key || !api.config) return null;
    const list = api.config.desktopFolders || [];
    for (let i = 0; i < list.length; i++) {
        const f = list[i];
        if (!f || f.enabled === false) continue;
        const fp = String(f.path || "").trim();
        if (!fp.toLowerCase().endsWith(".desktop")) continue;
        const slash = fp.lastIndexOf("/");
        const base = slash >= 0 ? fp.slice(slash + 1) : fp;
        if (_normAppId(base) === key) return f;
    }
    return null;
}

function _isDesktopApp(api, appId) {
    return !!_findDesktopEntryForApp(api, appId);
}

function _toggleDesktopApp(root, api, entry) {
    const appId = (entry && entry.id) ? String(entry.id) : String(entry || "");
    const key = _normAppId(appId);
    if (!key || !api.config) return;
    const existing = _findDesktopEntryForApp(api, appId);
    if (existing) {
        api.config.removeDesktopFolder(existing.id);
        root.providerRevision++;
        return;
    }
    const screenName = root.targetScreen ? String(root.targetScreen.name || "") : "";
    root.sysActionsItem.resolveDesktopPath(appId, function (desktopPath) {
        const resolved = String(desktopPath || "").trim();
        if (!resolved) return;
        if (!api.config.desktopWidgetsEnabled) api.config.set("desktopWidgetsEnabled", true);
        api.config.addDesktopFolder(resolved, "", "", "", undefined, undefined, true, screenName);
        root.providerRevision++;
    });
}

function fileCtx(root, api) {
    return {
        helpers: api.helpers,
        dsearchBin: root.dsearchBin,
        dsearchResults: root.dsearchItem.results,
        dsearchActiveFilter: root.dsearchItem.activeFilter,
        semanticSearchEnabled: root.dsearchItem.semanticSearchEnabled,
        cachedFiles: root.fileProviderItem.cachedFiles,
        excludedExtensions: api.config.launcherExcludedExtensions,
        allowedExtensions: api.config.launcherAllowedExtensions,
        tilde: root.tilde,
        frecencyBoost: root.launcherStoreItem.frecencyBoost,
        openAtMatch: root.sysActionsItem.openAtMatch,
        openFile: root.sysActionsItem.openFile,
        openUrl: root.sysActionsItem.openUrl,
        ocrImageFile: root.sysActionsItem.ocrImageFile,
        requestImageSearch: (p) => root.fileProviderItem.requestImageSearch(p, root.query),
        showInFolder: root.sysActionsItem.showInFolder,
        spawnScoped: root.sysActionsItem.spawnScoped,
        terminalDirArgs: root.sysActionsItem.terminalDirArgs,
        execDetached: (cmd) => api.quickshell.execDetached(cmd),
        notify: (msg) => api.notify.status(msg),
        isDockFile: (p) => _isDockFile(api, p),
        toggleDockFile: (p) => _toggleDockFile(root, api, p),
        isDesktopFile: (p) => _isDesktopFile(root, api, p),
        toggleDesktopFile: (p, isDir) => _toggleDesktopFile(root, api, p, isDir)
    };
}

function _buildDockAppSet(api) {
    const set = {};
    const list = (api.config && api.config.dockPinnedApps) ? api.config.dockPinnedApps : [];
    for (let i = 0; i < list.length; i++) {
        const k = _normAppId(list[i]);
        if (k) set[k] = true;
    }
    return set;
}

function _buildDesktopAppSet(api) {
    const set = {};
    const list = (api.config && api.config.desktopFolders) ? api.config.desktopFolders : [];
    for (let i = 0; i < list.length; i++) {
        const f = list[i];
        if (!f || f.enabled === false) continue;
        const fp = String(f.path || "").trim();
        if (!fp.toLowerCase().endsWith(".desktop")) continue;
        const slash = fp.lastIndexOf("/");
        const base = slash >= 0 ? fp.slice(slash + 1) : fp;
        const k = _normAppId(base);
        if (k) set[k] = true;
    }
    return set;
}

function itemCtx(root, api, terms) {
    let _fCtx = null;
    const getFileCtx = () => _fCtx || (_fCtx = fileCtx(root, api));
    const dockAppSet = _buildDockAppSet(api);
    const desktopAppSet = _buildDesktopAppSet(api);
    const hasTerms = Array.isArray(terms) && terms.length > 0;
    return {
        helpers: api.helpers,
        searchUrl: root.searchUrl,
        desktopEntries: api.desktopEntries.applications.values,
        store: root.launcherStoreItem.store,
        sysCommands: root.sysCommands,
        settingsCatalog: root.settingsCatalog,
        openSettings: (view, page, item, cat, subTab) => {
            const v = String(view || "").trim().toLowerCase();
            const p = String(page || "").trim().toLowerCase();
            let targetCat = String(cat || "").trim().toLowerCase();
            let targetSub = String(subTab || "").trim().toLowerCase();
            if (targetCat.length === 0) {
                targetCat = v;
                if (v === "general") {
                    if (p === "desktop") targetCat = "desktop";
                    else if (p === "dock") targetCat = "dock";
                    else if (p === "lock") targetCat = "power";
                    else if (p === "input") targetCat = "mouse";
                    else targetCat = "bar";
                } else if (v === "battery") {
                    targetCat = "power";
                } else if (v === "status") {
                    targetCat = "backup";
                }
            }
            const rawItem = String(item || "").trim();
            const targetItem = targetSub.length > 0 ? (targetSub + ":" + rawItem) : rawItem;
            if (targetItem.length > 0) {
                api.quickshell.execDetached(["quickshell", "ipc", "call", "settings", "openItem", targetCat, targetItem]);
            } else {
                api.quickshell.execDetached(["quickshell", "ipc", "call", "settings", "open", targetCat]);
            }
        },
        openWindows: hasTerms ? root.sysActionsItem.openWindows : [],
        dmenuLines: root.dmenuLines,
        dmenuPrompt: root.dmenuPrompt,
        isAppHidden: root.launcherStoreItem.isAppHidden,
        setAppHidden: root.launcherStoreItem.setAppHidden,
        isPinned: root.launcherStoreItem.isPinned,
        togglePinned: root.launcherStoreItem.togglePinned,
        isDockApp: (id) => !!dockAppSet[_normAppId(id)],
        toggleDockApp: (id) => _toggleDockApp(root, api, id),
        isDesktopApp: (id) => !!desktopAppSet[_normAppId(id)],
        toggleDesktopApp: (e) => _toggleDesktopApp(root, api, e),
        frecencyBoost: root.launcherStoreItem.frecencyBoost,
        bumpApp: root.launcherStoreItem.bumpApp,
        launchApp: root.launchApp,
        openUrl: root.sysActionsItem.openUrl,
        spawnScoped: root.sysActionsItem.spawnScoped,
        terminalExecArgs: root.sysActionsItem.terminalExecArgs,
        copyDesktopPath: root.sysActionsItem.copyDesktopPath,
        focusWindow: root.sysActionsItem.focusWindow,
        closeWindow: root.sysActionsItem.closeWindow,
        setMode: root.setMode,
        finishDmenu: root.finishDmenu,
        execDetached: (cmd) => api.quickshell.execDetached(cmd),
        calcItem: root.bangCalcItem.calcItem,
        baseItem: root.bangCalcItem.baseItem,
        unitItem: root.bangCalcItem.unitItem,
        runItem: (q) => root.bangCalcItem.runItem(q, root.sysActionsItem.terminalExecArgs),
        fileItemsFromCache: (t, limit) => api.fileItems.fileItemsFromCache(t, limit, getFileCtx()),
        bangItems: (q) => root.bangCalcItem.bangItems(q, {
            dsearch: root.dsearchItem,
            dsearchBin: root.dsearchBin,
            frecencyBoost: root.launcherStoreItem.frecencyBoost,
            setSearchText: root.searchHeaderItem.setTextAndFocus,
            openUrl: root.sysActionsItem.openUrl,
            openInNeovim: root.sysActionsItem.openInNeovim,
            dsearchHitToItem: (cr, t, sec) => api.fileItems.dsearchHitToItem(cr, t, sec, getFileCtx()),
            terminalExecArgs: root.sysActionsItem.terminalExecArgs
        }),
        commandHandlers: {
            "theme": () => api.theme.toggleMode(),
            "caf": () => api.caffeine.toggle(),
            "mode-foc": () => api.focusModes.toggleMode("focus"),
            "mode-pre": () => api.focusModes.toggleMode("presentation"),
            "mode-ngt": () => api.focusModes.toggleMode("night"),
            "reidx": () => root.fileProviderItem.rebuildFileCache(true),
            "reidx-img": () => root.fileProviderItem.rebuildImageIndex(),
            "semantic": () => root.fileProviderItem.buildSemanticIndex(),
            "semantic-off": () => root.fileProviderItem.disableSemanticSearch()
        }
    };
}

function computeResults(root, api) {
    const _rev = root.providerRevision;
    if (!root._everOpened && !root.visible) return [];
    const q = root.query.trim();
    const terms = q.toLowerCase().split(/\s+/).filter(t => t.length > 0);
    if (root.mode === "dmenu") return api.itemsBuilder.dmenuItems(terms, itemCtx(root, api, terms));
    if (root.mode === "hidden") return api.itemsBuilder.appItems(terms, true, itemCtx(root, api, terms));
    if (root.mode === "clipboard") {
        return root.clipboardProviderItem.buildItems(terms, {
            pinnedClips: root.launcherStoreItem.store.pinnedClips || [],
            openUrl: root.sysActionsItem.openUrl,
            onDelete: (rawLine) => { if (!rawLine) return; root.previewControllerItem.clear(); root.clipboardProviderItem.deleteEntry(rawLine); },
            onWipe: () => root.clipboardProviderItem.wipe(),
            onTogglePin: (info) => root.launcherStoreItem.toggleClipboardPin(info, root.clipboardProviderItem, root.sysActionsItem.sh),
            getPasteTarget: () => ({ address: root.sysActionsItem.previousWindowAddress, className: root.sysActionsItem.previousWindowClass })
        });
    }
    if (root.mode === "files") return api.fileItems.fileItemsFromCache(terms, 80, fileCtx(root, api));
    if (root.mode === "emoji") return root.emojiSnippetItem.emojiItems(terms, root.launcherStoreItem.store.emoji, root.launcherStoreItem.bumpEmoji, (txt) => root.pasteIntoPreviousApp(txt, true));
    if (root.mode === "wallpapers") return root.wallpaperProviderItem.buildItems(terms, root.tilde);
    if (root.mode === "widgets" || root.mode === "widgetdata") return [];
    return api.itemsBuilder.rootItems(q, terms, itemCtx(root, api, terms));
}

function emptyText(root, api) {
    return api.constants.emptyText({
        mode: root.mode,
        dsearchError: root.dsearchItem.lastError,
        fileIndexing: root.fileProviderItem.fileIndexing,
        emojiCount: root.emojiSnippetItem.emojiData.length,
        wallpaperLoading: root.wallpaperProviderItem.loading,
        wallpaperDirTilde: root.tilde(api.config.wallpaperDir || "~/Pictures/Wallpapers")
    });
}
