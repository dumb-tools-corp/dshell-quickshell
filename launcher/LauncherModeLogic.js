.pragma library

// Mode & presentation logic for Launcher.qml: sigil mode resolution, entering and
// presenting modes, dmenu lifecycle, dismissal, icon resolution, and the
// outside-click auto-dismiss heuristic. All functions take the Launcher root item
// first; the API bundle carries the JS modules and QML singletons that cannot be
// resolved inside a .pragma library script.

function normalizeMode(root, m, api) {
    if (m === "hidden" || m === "dmenu" || m === "widgetdata") return m;
    const order = api.constants.MODE_ORDER;
    return (m && order.indexOf(m) >= 0) ? m : "all";
}

function enterMode(root, m) {
    root.wallpaperSearchActive = false;
    root.navExpanded = false;
    if (m === "clipboard") root.clipboardProviderItem.refresh();
    else if (m === "files") root.fileProviderItem.ensureFileCache();
    else if (m === "emoji") root.emojiSnippetItem.loadEmoji();
    else if (m === "wallpapers") {
        root.wallpaperProviderItem.clearSearch();
        root.wallpaperProviderItem.load(root.mode, root.query);
    }
}

function setMode(root, m, api) {
    const nextMode = normalizeMode(root, m, api);
    if (root.mode === "dmenu" && nextMode !== "dmenu" && root.dmenuOutPath) finishDmenu(root, "");
    const changed = nextMode !== root.mode;
    if (changed) {
        root.previewControllerItem.clear();
        root.query = "";
        root.searchHeaderItem.clearText();
    }
    root.mode = nextMode;
    root.selected = 0;
    root.actionsOpen = false;
    root.widgetDataCtxOpen = false;
    root.confirmKey = "";
    enterMode(root, root.mode);
    if (root.mode === "clipboard") root.clipboardRefreshTimerItem.restart();
    if (root.showPreview && root.current) root.previewControllerItem.schedule();
    root.focusTimerItem.restart();
}

function cycleMode(root, dir, api) {
    if (root.mode === "dmenu") return;
    const order = api.constants.MODE_ORDER;
    const idx = order.indexOf(root.mode);
    setMode(root, idx < 0 ? "all" : order[(idx + dir + order.length) % order.length], api);
}

function present(root, m, api) {
    if (root.mode === "dmenu" && root.dmenuOutPath) finishDmenu(root, "");
    const wasOpen = root.open;
    const focused = api.shellState.focusedScreen;
    if (focused) root.targetScreen = focused;
    root.searchHeaderItem.clearText();
    root.query = "";
    root.mode = normalizeMode(root, m, api);
    root.selected = 0;
    root.actionsOpen = false;
    root.widgetDataCtxOpen = false;
    root.confirmKey = "";
    enterMode(root, root.mode);
    root._everOpened = true;
    root._openedAtMs = Date.now();
    root.open = true;
    if (root.showPreview && root.current) root.previewControllerItem.schedule();
    root.focusTimerItem.restart();
    if (wasOpen) return;
    if (!root.sysActionsItem.syncFromShellState(api.shellState)) {
        root.sysActionsItem.captureActiveWindow();
        root.sysActionsItem.refreshOpenWindows();
    }
}

function presentDmenu(root, prompt, inPath, outPath, api) {
    if (root.dmenuOutPath) finishDmenu(root, "");
    const focused = api.shellState.focusedScreen;
    if (focused) root.targetScreen = focused;
    root.dmenuPrompt = (prompt && prompt.trim().length > 0) ? prompt.trim() : "Select…";
    root.dmenuOutPath = String(outPath || "");
    root.dmenuLines = [];
    root.searchHeaderItem.clearText();
    root.query = "";
    root.mode = "dmenu";
    root.selected = 0;
    root.actionsOpen = false;
    root.widgetDataCtxOpen = false;
    root.confirmKey = "";
    root.sysActionsItem.runCapture([
        "sh", "-c",
        "[ -f \"$1\" ] && [ ! -L \"$1\" ] && head -c 2097152 -- \"$1\"",
        "_", String(inPath || "")
    ], function (raw) {
        root.dmenuLines = String(raw || "").split("\n").filter(l => l.length > 0);
        root._everOpened = true;
        root.open = true;
        root.focusTimerItem.restart();
    });
}

function finishDmenu(root, value) {
    const out = root.dmenuOutPath;
    root.dmenuOutPath = "";
    root.dmenuLines = [];
    if (out) {
        root.sysActionsItem.sh(
            "d=$(dirname -- \"$1\") && mkdir -p -- \"$d\" && tmp=$(mktemp \"$d/.dmenu.XXXXXX\") && trap 'rm -f -- \"$tmp\"' EXIT && printf '%s' \"$2\" > \"$tmp\" && mv -f -- \"$tmp\" \"$1\" && trap - EXIT",
            [out, String(value || "")]
        );
    }
    root.open = false;
    root.actionsOpen = false;
    root.widgetDataCtxOpen = false;
    root.confirmKey = "";
    root.mode = "all";
}

function dismiss(root) {
    root.dsearchItem.abortAll();
    if (root.mode === "dmenu" && root.dmenuOutPath) { finishDmenu(root, ""); return; }
    root.open = false;
    root.actionsOpen = false;
    root.widgetDataCtxOpen = false;
    root.confirmKey = "";
}

function toggle(root, m, api) {
    const nm = normalizeMode(root, m, api);
    if (root.open && root.mode === nm) dismiss(root);
    else present(root, nm, api);
}

function pasteIntoPreviousApp(root, text, skipHistory) {
    if (!root.sysActionsItem.schedulePaste(text, skipHistory)) return;
    root.dismiss();
}

var _iconPathCache = {};
var _iconPathCacheCount = 0;

function _cachedIconPath(quickshell, name) {
    const key = String(name || "");
    if (!key) return "";
    if (_iconPathCache.hasOwnProperty(key)) return _iconPathCache[key];
    const resolved = quickshell.iconPath(key, true);
    if (_iconPathCacheCount >= 512) {
        _iconPathCache = {};
        _iconPathCacheCount = 0;
    }
    _iconPathCache[key] = resolved;
    _iconPathCacheCount++;
    return resolved;
}

function iconSrc(root, name, fallback, api) {
    if (name && name.charAt(0) === "/") return "file://" + name;
    if (name) { const p = _cachedIconPath(api.quickshell, name); if (p !== "") return p; }
    if (fallback) {
        if (fallback.charAt(0) === "/") return "file://" + fallback;
        const fp = _cachedIconPath(api.quickshell, fallback); if (fp !== "") return fp;
    }
    return "";
}

function maybeDismissOutside(root, api) {
    if (!root.open || api.shellState.nativePickerActive) return;
    if ((Date.now() - root._openedAtMs) < 180) return;
    const fw = api.hyprland.focusedWindow;
    const ns = fw ? String(fw.namespace || fw.class || "") : "";
    if (ns.indexOf("quickshell-launcher") !== 0) root.dismiss();
}
