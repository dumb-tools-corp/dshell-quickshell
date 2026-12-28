.pragma library
.import "BarLayoutConfig.js" as BarLayout
.import "DesktopLayoutConfig.js" as DesktopLayout
.import "ConfigDesktopHelper.js" as DesktopHelper

// Settings persistence, batch-free bar delegation, tray/notification and startup
// helpers for Config.qml. Every function takes the Config singleton (`root`) as
// its first argument; QML-only objects (RuntimeState, Quickshell, timers) are
// passed in by their thin wrappers.

function serializeSettings(root) {
    const st = DesktopHelper.desktopState(root);
    const compactGlobal = DesktopLayout.compactWidgetMap(root.desktopWidgets, st);
    const compactByMon = {};
    const rawByMon = (root.desktopWidgetsByMonitor && typeof root.desktopWidgetsByMonitor === "object")
        ? root.desktopWidgetsByMonitor
        : {};
    const monKeys = Object.keys(rawByMon);
    for (let m = 0; m < monKeys.length; m++) {
        const mk = monKeys[m];
        const cm = DesktopLayout.compactMonitorWidgetMap(rawByMon[mk], compactGlobal, st);
        if (Object.keys(cm).length > 0) compactByMon[mk] = cm;
    }
    const out = {};
    for (let i = 0; i < root.persistedKeys.length; i++) {
        const k = root.persistedKeys[i];
        if (k === "desktopWidgets") out[k] = compactGlobal;
        else if (k === "desktopWidgetsByMonitor") out[k] = compactByMon;
        else out[k] = root[k];
    }
    return JSON.stringify(out, null, 2);
}

function _buildFloatingSnapLua(root) {
    const safeSide = String(root.floatSnapSideMode || "halves").replace(/[^a-z0-9_]/g, "");
    const safeTop = String(root.floatSnapTopAction || "layouts").replace(/[^a-z0-9_]/g, "");
    const edge = Math.max(8, Math.min(80, Math.round(Number(root.floatSnapEdgeThreshold) || 24)));
    const gap = Math.max(0, Math.min(32, Math.round(Number(root.floatSnapGap) || 8)));
    const autoMs = Math.max(0, Math.min(6000, Math.round(Number(root.floatSnapAutoCommitMs) || 0)));
    return "if hypr_floating_layout and hypr_floating_layout.configure_snap then hypr_floating_layout.configure_snap({"
        + "enabled=" + (root.floatSnapEnabled ? "true" : "false")
        + ",top_bar=" + (root.floatSnapTopBar ? "true" : "false")
        + ",directional=" + (root.floatSnapDirectional ? "true" : "false")
        + ",assist=" + (root.floatSnapAssist ? "true" : "false")
        + ",unsnap_on_drag=" + (root.floatSnapUnsnapOnDrag ? "true" : "false")
        + ",side_mode='" + safeSide + "'"
        + ",top_action='" + safeTop + "'"
        + ",edge_threshold=" + edge
        + ",gap=" + gap
        + ",auto_commit_ms=" + autoMs
        + "}) end; " + _buildFocusPolicyLua(root);
}

function _safeFocusMode(v, fallback) {
    const s = String(v || "");
    return (s === "hover" || s === "loose" || s === "click") ? s : fallback;
}

function _buildFocusPolicyLua(root) {
    return "if hypr_floating_layout and hypr_floating_layout.configure_focus then hypr_floating_layout.configure_focus({"
        + "tiled='" + _safeFocusMode(root.focusTiled, "hover") + "'"
        + ",floating_tiled='" + _safeFocusMode(root.focusFloatingTiled, "hover") + "'"
        + ",floating_free='" + _safeFocusMode(root.focusFloatingFree, "loose") + "'"
        + "}) end";
}

function syncFloatingSnapToHypr(root, quickshell) {
    quickshell.execDetached(["hyprctl", "eval", _buildFloatingSnapLua(root)]);
}

function resyncFloatingAfterStartup(root, quickshell) {
    const lua = "if hypr_floating_layout and hypr_floating_layout.resync_after_shell_restart then hypr_floating_layout.resync_after_shell_restart() end; "
        + _buildFloatingSnapLua(root);
    quickshell.execDetached(["hyprctl", "eval", lua]);
}

function set(root, key, value) {
    const k = String(key || "");
    if (!k || root.persistedKeys.indexOf(k) < 0) {
        console.warn("Config.set: rejected unknown key:", k);
        return;
    }
    if (k === "barDynamicOpacity" && value && !root.barTransparent) return;
    if (k === "workspaceCount") {
        const n = Math.round(Number(value) || 5);
        value = Math.max(1, Math.min(10, n));
    }
    if (k === "trayCollapsible" && value && barZoneOf(root, "tray") === "") return;
    if (root[k] === value) return;
    root[k] = value;
    root.save();
    if (k.indexOf("floatSnap") === 0 || k.indexOf("focus") === 0) {
        root.syncFloatingSnapToHypr();
    }
}

function isTrayAppHidden(root, appKey) {
    const k = String(appKey || "").trim().toLowerCase();
    if (!k || !Array.isArray(root.trayHiddenApps)) return false;
    for (let i = 0; i < root.trayHiddenApps.length; i++) {
        if (String(root.trayHiddenApps[i] || "").trim().toLowerCase() === k) return true;
    }
    return false;
}

function hideTrayApp(root, appKey) {
    const k = String(appKey || "").trim();
    if (!k || isTrayAppHidden(root, k)) return;
    const next = Array.isArray(root.trayHiddenApps) ? root.trayHiddenApps.slice() : [];
    next.push(k);
    root.trayHiddenApps = next;
    root.save();
}

function unhideTrayApp(root, appKey) {
    const k = String(appKey || "").trim().toLowerCase();
    if (!k || !Array.isArray(root.trayHiddenApps)) return;
    root.trayHiddenApps = root.trayHiddenApps.filter(x => String(x || "").trim().toLowerCase() !== k);
    root.save();
}

function syncSnoozeFromRuntimeState(root, runtimeState) {
    if (!runtimeState.isLoaded) return;
    const stored = runtimeState.get("notificationSnoozedUntil", null);
    const now = Date.now();
    let src = (stored && typeof stored === "object") ? stored : null;
    if (!src && root._legacySnoozeFromConfig && typeof root._legacySnoozeFromConfig === "object") {
        src = root._legacySnoozeFromConfig;
        root._legacySnoozeFromConfig = null;
    }
    const cleaned = {};
    if (src) {
        const keys = Object.keys(src);
        for (let i = 0; i < keys.length; i++) {
            const k = String(keys[i] || "").trim().toLowerCase();
            const until = Number(src[keys[i]]) || 0;
            if (k && until > now) cleaned[k] = until;
        }
    }
    root.notificationSnoozedUntil = cleaned;
    if (stored === null && Object.keys(cleaned).length > 0) {
        runtimeState.set("notificationSnoozedUntil", cleaned, false);
    }
}

function isNotificationAppSnoozed(root, appName) {
    const k = String(appName || "").trim().toLowerCase();
    if (!k || !root.notificationSnoozedUntil || typeof root.notificationSnoozedUntil !== "object") return false;
    const until = Number(root.notificationSnoozedUntil[k]) || 0;
    return until > Date.now();
}

function snoozeNotificationApp(root, runtimeState, appName, durationMs) {
    const k = String(appName || "").trim().toLowerCase();
    if (!k) return;
    const dur = Math.max(0, Number(durationMs) || 0);
    if (dur <= 0) {
        unsnoozeNotificationApp(root, runtimeState, k);
        return;
    }
    const now = Date.now();
    const prev = (root.notificationSnoozedUntil && typeof root.notificationSnoozedUntil === "object")
        ? root.notificationSnoozedUntil
        : {};
    const next = {};
    const keys = Object.keys(prev);
    for (let i = 0; i < keys.length; i++) {
        const key = keys[i];
        if (Number(prev[key]) > now) next[key] = Number(prev[key]);
    }
    next[k] = now + dur;
    root.notificationSnoozedUntil = next;
    runtimeState.set("notificationSnoozedUntil", next, false);
}

function unsnoozeNotificationApp(root, runtimeState, appName) {
    const k = String(appName || "").trim().toLowerCase();
    if (!k || !root.notificationSnoozedUntil || typeof root.notificationSnoozedUntil !== "object") return;
    if (!root.notificationSnoozedUntil.hasOwnProperty(k)) return;
    const next = Object.assign({}, root.notificationSnoozedUntil);
    delete next[k];
    root.notificationSnoozedUntil = next;
    runtimeState.set("notificationSnoozedUntil", next, false);
}

// ---- Bar Layout Delegation (BarLayoutConfig.js) ----
function barMeta(root, id) {
    return BarLayout.barMeta(id);
}

function commitBarResult(root, res, shouldSave) {
    root.bar = res.bar;
    if (barZoneOf(root, "tray") === "" && root.trayCollapsible) root.trayCollapsible = false;
    if (shouldSave) root.save();
}

function applyBarState(root, leftArr, centerArr, rightArr, shouldSave) {
    commitBarResult(root, BarLayout.sanitizeBarZones(leftArr, centerArr, rightArr), shouldSave);
}

function normalizeBarState(root, hadBarKey, legacyPayload) {
    const lp = (legacyPayload && typeof legacyPayload === "object") ? legacyPayload : ({});
    const legacyValues = {};
    for (let i = 0; i < root.barModuleCatalog.length; i++) {
        const lk = root.barModuleCatalog[i].legacyKey;
        if (lk && lk.length > 0) legacyValues[lk] = lp.hasOwnProperty(lk) ? !!lp[lk] : true;
    }
    commitBarResult(root,
        BarLayout.normalizeBarState(hadBarKey, root.bar, lp.barLeftOrder, lp.barRightOrder, legacyValues),
        false
    );
}

function barZoneOf(root, id) {
    return BarLayout.barZoneOf(root.bar, id);
}

function barAvailableModules(root) {
    return BarLayout.barAvailableModules(root.bar);
}

function barInsertAt(root, zone, id, targetIndex) {
    const zones = BarLayout.barInsertAt(root.bar, zone, id, targetIndex);
    if (zones) applyBarState(root, zones.left, zones.center, zones.right, true);
}

function barReorderInZone(root, zone, fromIdx, toIdx) {
    const zones = BarLayout.barReorderInZone(root.bar, zone, fromIdx, toIdx);
    if (zones) applyBarState(root, zones.left, zones.center, zones.right, true);
}

function barRemoveAt(root, zone, idx) {
    const zones = BarLayout.barRemoveAt(root.bar, zone, idx);
    if (zones) applyBarState(root, zones.left, zones.center, zones.right, true);
}

function barAddModule(root, id, targetZone) {
    barInsertAt(root, targetZone, id, -1);
}

function barRemoveModule(root, id) {
    const zones = BarLayout.barRemoveModule(root.bar, id);
    applyBarState(root, zones.left, zones.center, zones.right, true);
}

function barJumpModule(root, id, targetZone) {
    barAddModule(root, id, targetZone);
}

function barCanMoveLeft(root, id, zone, index) {
    return BarLayout.barCanMoveLeft(root.bar, id, zone, index);
}

function barCanMoveRight(root, id, zone, index) {
    return BarLayout.barCanMoveRight(root.bar, id, zone, index);
}

function barMoveAt(root, zone, index, dir) {
    const zones = BarLayout.barMoveAt(root.bar, zone, index, dir);
    if (zones) applyBarState(root, zones.left, zones.center, zones.right, true);
}

function barMoveModule(root, id, dir, zone, index) {
    const zones = BarLayout.barMoveModule(root.bar, id, dir, zone, index);
    if (zones) applyBarState(root, zones.left, zones.center, zones.right, true);
}

function resetBarLayout(root) {
    const d = BarLayout.defaultBarCopy();
    applyBarState(root, d.left, d.center, d.right, true);
}

function maybeMigrateWidgetData(root) {
    if (!root._widgetDataLoaded) return;
    if (root._widgetDataFileExists) {
        root._legacyWidgetDataFromConfig = null;
        return;
    }
    if (root._legacyWidgetDataFromConfig && typeof root._legacyWidgetDataFromConfig === "object") {
        const migrated = Object.assign({}, root._legacyWidgetDataFromConfig, root.desktopWidgetData || ({}));
        root.desktopWidgetData = migrated;
        root._legacyWidgetDataFromConfig = null;
        root._widgetDataFileExists = true;
        root.flushWidgetDataNow();
    }
}

function finishStartupResync(root, startupTimer) {
    root.isLoaded = true;
    if (!root._startupResyncScheduled) {
        root._startupResyncScheduled = true;
        startupTimer.restart();
    } else {
        root.syncFloatingSnapToHypr();
    }
}

function loadFromJson(root, raw, runtimeState, startupTimer) {
    const txt = String(raw || "");
    if (root.isLoaded && root._lastSavedJson.length > 0 && txt === root._lastSavedJson) {
        return;
    }
    let hadFoldersKey = false;
    let hadBarKey = false;
    let needsMigrationSave = false;
    const legacyPayload = {};
    try {
        if (txt.trim().length > 0) {
            const parsed = JSON.parse(txt);
            for (let i = 0; i < root.persistedKeys.length; i++) {
                const k = root.persistedKeys[i];
                if (parsed.hasOwnProperty(k)) {
                    try {
                        root[k] = parsed[k];
                        if (k === "desktopFolders") hadFoldersKey = true;
                        if (k === "bar") hadBarKey = true;
                    } catch (propErr) {
                        console.warn("Config: skipped invalid value for key", k, propErr);
                    }
                }
            }
            // Drop retired style, titlebar, and shape preferences on next save.
            if (parsed.hasOwnProperty("designLevel")
                || parsed.hasOwnProperty("cornerRadius")
                || parsed.hasOwnProperty("uiStyle")
                || parsed.hasOwnProperty("materialTonalColors")
                || parsed.hasOwnProperty("disableWindowRounding")
                || parsed.hasOwnProperty("floatingTitlebars")) {
                needsMigrationSave = true;
            }
            if (!parsed.hasOwnProperty("barMarginLeft")) root.barMarginLeft = root.barMargin;
            if (!parsed.hasOwnProperty("barMarginRight")) root.barMarginRight = root.barMargin;
            const dockPos = String(root.dockPosition || "bottom").toLowerCase();
            root.dockPosition = (dockPos === "left" || dockPos === "right") ? dockPos : "bottom";
            const dockAlign = String(root.dockAlignment || "center").toLowerCase();
            root.dockAlignment = (dockAlign === "left" || dockAlign === "right") ? dockAlign : "center";
            const dockSty = String(root.dockStyle || "panel").toLowerCase();
            root.dockStyle = (dockSty === "floating") ? "floating" : "panel";
            for (let j = 0; j < root.legacyReadKeys.length; j++) {
                const lk = root.legacyReadKeys[j];
                if (parsed.hasOwnProperty(lk)) {
                    legacyPayload[lk] = parsed[lk];
                    needsMigrationSave = true;
                }
            }
            if (parsed.hasOwnProperty("desktopWidgetData") && parsed.desktopWidgetData && typeof parsed.desktopWidgetData === "object") {
                root._legacyWidgetDataFromConfig = parsed.desktopWidgetData;
                needsMigrationSave = true;
            }
            if (parsed.hasOwnProperty("notificationSnoozedUntil") && parsed.notificationSnoozedUntil && typeof parsed.notificationSnoozedUntil === "object") {
                root._legacySnoozeFromConfig = parsed.notificationSnoozedUntil;
                needsMigrationSave = true;
            }
        }
    } catch (e) {
        console.warn("Config: failed to parse settings.json:", e);
    }
    root.workspaceCount = Math.max(1, Math.min(10, Math.round(Number(root.workspaceCount) || 5)));
    normalizeBarState(root, hadBarKey, legacyPayload);
    if (barZoneOf(root, "tray") === "") root.trayCollapsible = false;
    DesktopHelper.ensureDesktopDefaults(root, hadFoldersKey);
    maybeMigrateWidgetData(root);
    syncSnoozeFromRuntimeState(root, runtimeState);
    root._lastSavedJson = txt;
    root.isLoaded = true;
    if (!hadBarKey || needsMigrationSave) root.save();
    if (!root._startupResyncScheduled) {
        root._startupResyncScheduled = true;
        startupTimer.restart();
    } else {
        root.syncFloatingSnapToHypr();
    }
}
