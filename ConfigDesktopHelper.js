.pragma library
.import "DesktopLayoutConfig.js" as DesktopLayout

// Desktop widget, folder, preset & batch helpers for Config.qml.
// Every function takes the Config singleton (`root`) as its first argument.

function desktopState(root) {
    return {
        desktopWidgets: root.desktopWidgets,
        desktopWidgetsByMonitor: root.desktopWidgetsByMonitor,
        desktopFolders: root.desktopFolders,
        desktopWidgetStacks: root.desktopWidgetStacks,
        desktopClockX: root.desktopClockX,
        desktopClockY: root.desktopClockY,
        desktopSystemX: root.desktopSystemX,
        desktopSystemY: root.desktopSystemY
    };
}

// Narrow state slice for per-widget config lookups so QML bindings reading widget
// geometry do not subscribe to unrelated desktopWidgetStacks / desktopFolders updates.
function widgetConfigState(root) {
    return {
        desktopWidgets: root.desktopWidgets,
        desktopWidgetsByMonitor: root.desktopWidgetsByMonitor,
        desktopClockX: root.desktopClockX,
        desktopClockY: root.desktopClockY,
        desktopSystemX: root.desktopSystemX,
        desktopSystemY: root.desktopSystemY
    };
}

function expandHome(root, p) {
    return DesktopLayout.expandHome(p, root.homeDir);
}

function tildePath(root, p) {
    return DesktopLayout.tildePath(p, root.homeDir);
}

function defaultWidgetConfig(root, id) {
    return DesktopLayout.defaultWidgetConfig(id, root.desktopClockX, root.desktopClockY, root.desktopSystemX, root.desktopSystemY);
}

function getWidgetData(root, id, fallback) {
    if (root.desktopWidgetData && typeof root.desktopWidgetData === "object" && root.desktopWidgetData.hasOwnProperty(id)) {
        return root.desktopWidgetData[id];
    }
    return fallback;
}

function setWidgetData(root, id, value) {
    const next = Object.assign({}, root.desktopWidgetData || {});
    if (value === undefined || value === null) {
        delete next[id];
    } else {
        next[id] = value;
    }
    root.desktopWidgetData = next;
    root.saveWidgetData();
}

function removeWidgetData(root, id) {
    setWidgetData(root, id, null);
}

function clearWidgetData(root, id) {
    if (id === undefined || id === null || String(id).length === 0) {
        root.desktopWidgetData = ({});
        root.saveWidgetData();
        return;
    }
    setWidgetData(root, id, null);
}

function defaultDesktopFolders(root) {
    return DesktopLayout.defaultDesktopFolders(root.homeDir);
}

function getWidgetConfig(root, id) {
    return DesktopLayout.getWidgetConfig(id, widgetConfigState(root));
}

// Per-monitor widget lookup: uses screen-specific map when present, falling back to shared desktopWidgets.
function getWidgetConfigForScreen(root, screenName, id) {
    return DesktopLayout.getWidgetConfigForScreen(screenName, id, widgetConfigState(root));
}

function updateWidgetForScreen(root, screenName, id, patch) {
    const sName = String(screenName || "");
    if (!sName) {
        updateWidget(root, id, patch);
        return;
    }
    const cur = getWidgetConfigForScreen(root, sName, id);
    const entry = DesktopLayout.makeWidgetEntry(cur, patch);
    const nextByMon = Object.assign({}, root.desktopWidgetsByMonitor || {});
    const prevMonMap = (nextByMon[sName] && typeof nextByMon[sName] === "object")
        ? Object.assign({}, nextByMon[sName])
        : {};
    prevMonMap[id] = entry;
    nextByMon[sName] = prevMonMap;
    root.desktopWidgetsByMonitor = nextByMon;

    if (patch && patch.enabled === false) {
        root.pruneWidgetsFromStacks([id], true, sName);
    }
    root.desktopLayoutRevision++;
    root.save();
}

// ---- Built-in & Custom Named Desktop Layout Presets ----
function presetNames(root) {
    return DesktopLayout.presetNames(root.desktopLayoutPresets);
}

function saveLayoutPreset(root, name, screenName) {
    const clean = String(name || "").trim();
    if (!clean) return false;
    const snapshot = DesktopLayout.buildPresetSnapshot(screenName, desktopState(root));
    const nextPresets = Object.assign({}, root.desktopLayoutPresets || {});
    nextPresets[clean] = { widgets: snapshot, savedAt: Date.now() };
    root.desktopLayoutPresets = nextPresets;
    root.activeLayoutPreset = clean;
    root.desktopLayoutRevision++;
    root.save();
    return true;
}

function deleteLayoutPreset(root, name) {
    const clean = String(name || "").trim();
    if (!clean || root.builtinPresets[clean]) return false;
    const nextPresets = Object.assign({}, root.desktopLayoutPresets || {});
    delete nextPresets[clean];
    root.desktopLayoutPresets = nextPresets;
    if (root.activeLayoutPreset === clean) root.activeLayoutPreset = "";
    root.desktopLayoutRevision++;
    root.save();
    return true;
}

function applyLayoutPreset(root, name, screenName) {
    const clean = String(name || "").trim();
    const custom = (root.desktopLayoutPresets && typeof root.desktopLayoutPresets === "object") ? root.desktopLayoutPresets : {};
    const preset = custom[clean] || root.builtinPresets[clean];
    if (!preset || !preset.widgets) return false;

    const nextMap = DesktopLayout.buildPresetWidgetMap(preset, desktopState(root));
    if (screenName && String(screenName).length > 0) {
        const nextByMon = Object.assign({}, root.desktopWidgetsByMonitor || {});
        nextByMon[String(screenName)] = nextMap;
        root.desktopWidgetsByMonitor = nextByMon;
    } else {
        root.desktopWidgetsByMonitor = {};
        root.desktopWidgets = nextMap;
    }
    root.desktopWidgetsEnabled = true;
    root.activeLayoutPreset = clean;
    root.desktopLayoutRevision++;
    root.save();
    return true;
}

function updateWidget(root, id, patch) {
    const next = Object.assign({}, root.desktopWidgets || {});
    const cur = getWidgetConfig(root, id);
    const entry = DesktopLayout.makeWidgetEntry(cur, patch);
    next[id] = entry;
    // Propagate toggle/updates into any per-monitor maps too so widget picker toggles take immediate effect
    if (root.desktopWidgetsByMonitor && typeof root.desktopWidgetsByMonitor === "object") {
        const nextByMon = Object.assign({}, root.desktopWidgetsByMonitor);
        const mons = Object.keys(nextByMon);
        for (let i = 0; i < mons.length; i++) {
            const m = Object.assign({}, nextByMon[mons[i]] || {});
            m[id] = Object.assign({}, m[id] || entry, patch || {});
            nextByMon[mons[i]] = m;
        }
        root.desktopWidgetsByMonitor = nextByMon;
    }
    if (id === "clock") {
        root.desktopClockX = entry.x;
        root.desktopClockY = entry.y;
    } else if (id === "system") {
        root.desktopSystemX = entry.x;
        root.desktopSystemY = entry.y;
    }
    root.desktopWidgets = next;
    if (patch && patch.enabled === false) {
        root.pruneWidgetsFromStacks([id], true);
    }
    root.desktopLayoutRevision++;
    root.save();
}

function findFreeDesktopSpot(root, screenList, w, h, excludeId, screenName, preferredX, preferredY) {
    let screenW = 1600, screenH = 900;
    const screens = screenList || [];
    let targetScreen = screens.length > 0 ? screens[0] : null;
    if (screenName && String(screenName).length > 0) {
        for (let s = 0; s < screens.length; s++) {
            if (screens[s] && screens[s].name === screenName) { targetScreen = screens[s]; break; }
        }
    }
    if (targetScreen && targetScreen.width > 300 && targetScreen.height > 200) {
        screenW = Math.round(targetScreen.width);
        screenH = Math.round(targetScreen.height);
    }
    return DesktopLayout.findFreeDesktopSpot(
        w, h, excludeId, screenName, preferredX, preferredY,
        screenW, screenH, root.barHeight, root.barMargin, desktopState(root)
    );
}

function toggleWidget(root, screenList, id, screenName) {
    const sName = String(screenName || "");
    const cur = sName ? getWidgetConfigForScreen(root, sName, id) : getWidgetConfig(root, id);
    const nextEnabled = !(root.desktopWidgetsEnabled && cur.enabled);
    if (nextEnabled) {
        if (!root.desktopWidgetsEnabled) root.desktopWidgetsEnabled = true;
        const spot = findFreeDesktopSpot(root, screenList, cur.width || cur.compactWidth, cur.height || cur.compactHeight, id, sName, cur.x, cur.y);
        updateWidget(root, id, { enabled: true, x: spot.x, y: spot.y });
    } else {
        updateWidget(root, id, { enabled: false });
    }
}

function findFolderIndexByPath(root, rawPath) {
    return DesktopLayout.findFolderIndexByPath(root.desktopFolders, rawPath, root.homeDir);
}

function addDesktopFolder(root, screenList, rawPath, customLabel, customIcon, customColorKey, targetX, targetY, isFile, screenName) {
    // Support both 8-arg form (rawPath, label, icon, colorKey, x, y, isFile, screenName)
    // and short 4-arg form (rawPath, x, y, screenName).
    if (typeof customLabel === "number" && typeof customIcon === "number") {
        screenName = customColorKey;
        targetX = customLabel;
        targetY = customIcon;
        customLabel = "";
        customIcon = "";
        customColorKey = "";
        isFile = false;
    }
    const sName = String(screenName || "");
    const normalized = expandHome(root, rawPath).replace(/\/+$/, "") || "/";
    const list = Array.isArray(root.desktopFolders) ? root.desktopFolders.slice() : [];
    const hasPos = (typeof targetX === "number" && !isNaN(targetX) && typeof targetY === "number" && !isNaN(targetY));
    const existingIdx = findFolderIndexByPath(root, normalized);
    if (existingIdx >= 0) {
        const patch = { enabled: true };
        if (hasPos) {
            patch.x = Math.round(targetX);
            patch.y = Math.round(targetY);
        }
        if (sName.length > 0) patch.screen = sName;
        if (isFile !== undefined && isFile !== null) patch.isFile = !!isFile;
        if (customLabel && String(customLabel).trim().length > 0) patch.label = String(customLabel).trim();
        if (customIcon && String(customIcon).length > 0) patch.icon = String(customIcon);
        if (customColorKey && String(customColorKey).length > 0) patch.colorKey = String(customColorKey);
        list[existingIdx] = Object.assign({}, list[existingIdx], patch);
        root.desktopFolders = list;
        root.desktopLayoutRevision++;
        root.save();
        return list[existingIdx].id;
    }
    const parts = normalized.split("/").filter(s => s.length > 0);
    const fallbackLabel = parts.length > 0 ? parts[parts.length - 1] : "Root";
    const id = (isFile ? "file-" : "folder-") + Date.now() + "-" + Math.floor(Math.random() * 1000);
    const col = list.length % 4;
    const row = Math.floor(list.length / 4);
    const appearance = DesktopLayout.inferFolderAppearance(fallbackLabel, isFile);
    const freeSpot = hasPos ? { x: Math.round(targetX), y: Math.round(targetY) } : findFreeDesktopSpot(root, screenList, 96, 102, id, sName, 360 + col * 108, 236 + row * 112);

    const folderObj = {
        id: id,
        label: (customLabel && String(customLabel).trim().length > 0) ? String(customLabel).trim() : fallbackLabel,
        path: normalized,
        icon: (customIcon && String(customIcon).length > 0) ? String(customIcon) : appearance.icon,
        colorKey: (customColorKey && String(customColorKey).length > 0) ? String(customColorKey) : appearance.colorKey,
        isFile: !!isFile,
        enabled: true,
        x: freeSpot.x,
        y: freeSpot.y,
        width: 96,
        height: 102,
        expanded: false
    };
    if (sName.length > 0) folderObj.screen = sName;
    list.push(folderObj);
    root.desktopFolders = list;
    root.desktopLayoutRevision++;
    root.save();
    return id;
}

function updateDesktopFolder(root, id, patch) {
    const list = Array.isArray(root.desktopFolders) ? root.desktopFolders.slice() : [];
    for (let i = 0; i < list.length; i++) {
        if (list[i].id === id) {
            list[i] = DesktopLayout.normalizeFolderEntry(list[i], patch);
            root.desktopFolders = list;
            root.desktopLayoutRevision++;
            root.save();
            return;
        }
    }
}

function removeDesktopFolder(root, id) {
    const list = Array.isArray(root.desktopFolders) ? root.desktopFolders.slice() : [];
    let changed = false;
    const next = [];
    for (let i = 0; i < list.length; i++) {
        const f = list[i];
        if (f && f.id === id) {
            changed = true;
            if (f.desktopDirSync) {
                next.push(Object.assign({}, f, { enabled: false }));
            }
            continue;
        }
        next.push(f);
    }
    if (!changed) return;
    root.desktopFolders = next;
    root.desktopLayoutRevision++;
    root.save();
}

// Mirror every file & subfolder inside ~/Desktop onto Config.desktopFolders on the primary screen:
// - Adds any ~/Desktop entry not already represented on the desktop at a collision-free position
// - Preserves user-dragged coordinates for existing entries
// - Prunes previously synced entries whose files were removed from ~/Desktop
function syncDesktopDirEntries(root, screenList, entries, screenName) {
    if (!Array.isArray(entries)) return false;
    const sName = String(screenName || "");
    const list = Array.isArray(root.desktopFolders) ? root.desktopFolders.slice() : [];

    const normPath = (raw) => {
        const exp = DesktopLayout.expandHome(raw, root.homeDir);
        if (!exp) return "";
        return exp.length > 1 ? exp.replace(/\/+$/, "") : exp;
    };

    const liveByPath = {};
    const liveList = [];
    for (let i = 0; i < entries.length; i++) {
        const e = entries[i];
        if (!e || !e.path) continue;
        const p = normPath(e.path);
        if (!p || liveByPath[p]) continue;
        const item = {
            path: p,
            name: String(e.name || p.split("/").filter(s => s.length > 0).pop() || "File"),
            isFile: !e.isDir
        };
        liveByPath[p] = item;
        liveList.push(item);
    }

    let changed = false;
    const existingPaths = {};
    const kept = [];
    for (let i = 0; i < list.length; i++) {
        const f = list[i];
        if (!f) continue;
        const np = normPath(f.path);
        if (f.desktopDirSync && !liveByPath[np]) {
            changed = true;
            continue;
        }
        if (f.desktopDirSync && liveByPath[np]) {
            const wantIsFile = !!liveByPath[np].isFile;
            if (!!f.isFile !== wantIsFile) {
                kept.push(Object.assign({}, f, { isFile: wantIsFile }));
                changed = true;
                existingPaths[np] = true;
                continue;
            }
        }
        kept.push(f);
        if (np) existingPaths[np] = true;
    }

    // Place newly discovered ~/Desktop items in a tidy top-left desktop icon grid avoiding collisions.
    let colIdx = 0;
    for (let i = 0; i < liveList.length; i++) {
        const item = liveList[i];
        if (existingPaths[item.path]) continue;
        const col = Math.floor(colIdx / 7);
        const row = colIdx % 7;
        colIdx++;
        const prefX = 24 + col * 108;
        const prefY = 64 + row * 112;
        const id = (item.isFile ? "deskfile-" : "deskdir-") + item.name.replace(/[^a-zA-Z0-9._-]/g, "_") + "-" + Date.now() + "-" + i;
        const appearance = DesktopLayout.inferFolderAppearance(item.name, item.isFile);
        const tmpRoot = Object.assign({}, root, { desktopFolders: kept });
        const spot = findFreeDesktopSpot(tmpRoot, screenList, 96, 102, id, sName, prefX, prefY);
        const folderObj = {
            id: id,
            label: item.name,
            path: item.path,
            icon: appearance.icon,
            colorKey: appearance.colorKey,
            isFile: !!item.isFile,
            desktopDirSync: true,
            enabled: true,
            x: spot.x,
            y: spot.y,
            width: 96,
            height: 102,
            expanded: false
        };
        if (sName.length > 0) folderObj.screen = sName;
        kept.push(folderObj);
        existingPaths[item.path] = true;
        changed = true;
    }

    if (changed) {
        root.desktopFolders = kept;
        root.desktopLayoutRevision++;
        root.save();
    }
    return changed;
}

// Atomic batch commit for multi-selected widgets & folders (single revision bump & save).
function batchUpdateDesktopItems(root, screenName, widgetPatches, folderPatches) {
    const sName = String(screenName || "");
    let changed = false;

    if (Array.isArray(widgetPatches) && widgetPatches.length > 0) {
        if (sName.length > 0) {
            const nextByMon = Object.assign({}, root.desktopWidgetsByMonitor || {});
            const monMap = (nextByMon[sName] && typeof nextByMon[sName] === "object")
                ? Object.assign({}, nextByMon[sName])
                : {};
            for (let i = 0; i < widgetPatches.length; i++) {
                const wp = widgetPatches[i];
                if (!wp || !wp.id) continue;
                const id = String(wp.id);
                const cur = getWidgetConfigForScreen(root, sName, id);
                monMap[id] = DesktopLayout.makeWidgetEntry(cur, wp.patch);
                changed = true;
            }
            nextByMon[sName] = monMap;
            root.desktopWidgetsByMonitor = nextByMon;
        } else {
            const nextGlobal = Object.assign({}, root.desktopWidgets || {});
            for (let i = 0; i < widgetPatches.length; i++) {
                const wp = widgetPatches[i];
                if (!wp || !wp.id) continue;
                const id = String(wp.id);
                const cur = getWidgetConfig(root, id);
                const entry = DesktopLayout.makeWidgetEntry(cur, wp.patch);
                nextGlobal[id] = entry;
                if (id === "clock") {
                    root.desktopClockX = entry.x;
                    root.desktopClockY = entry.y;
                } else if (id === "system") {
                    root.desktopSystemX = entry.x;
                    root.desktopSystemY = entry.y;
                }
                changed = true;
            }
            root.desktopWidgets = nextGlobal;
        }
    }

    if (Array.isArray(folderPatches) && folderPatches.length > 0) {
        const list = Array.isArray(root.desktopFolders) ? root.desktopFolders.slice() : [];
        const patchById = {};
        for (let i = 0; i < folderPatches.length; i++) {
            const fp = folderPatches[i];
            if (fp && fp.id) patchById[String(fp.id)] = fp.patch || {};
        }
        let foldersChanged = false;
        for (let j = 0; j < list.length; j++) {
            const patch = patchById[String(list[j].id)];
            if (!patch) continue;
            list[j] = DesktopLayout.normalizeFolderEntry(list[j], patch);
            foldersChanged = true;
            changed = true;
        }
        if (foldersChanged) root.desktopFolders = list;
    }

    if (changed) {
        root.desktopLayoutRevision++;
        root.save();
    }
}

// Atomic batch removal of selected widgets (hidden) and folder references (unpinned; never deletes disk dirs).
function batchRemoveDesktopItems(root, screenName, widgetIds, folderIds) {
    const sName = String(screenName || "");
    let changed = false;

    if (Array.isArray(widgetIds) && widgetIds.length > 0) {
        if (sName.length > 0) {
            const nextByMon = Object.assign({}, root.desktopWidgetsByMonitor || {});
            const monMap = (nextByMon[sName] && typeof nextByMon[sName] === "object")
                ? Object.assign({}, nextByMon[sName])
                : {};
            for (let i = 0; i < widgetIds.length; i++) {
                const id = String(widgetIds[i] || "");
                if (!id) continue;
                const cur = getWidgetConfigForScreen(root, sName, id);
                monMap[id] = DesktopLayout.makeWidgetEntry(cur, { enabled: false });
                changed = true;
            }
            nextByMon[sName] = monMap;
            root.desktopWidgetsByMonitor = nextByMon;
        } else {
            const nextGlobal = Object.assign({}, root.desktopWidgets || {});
            for (let i = 0; i < widgetIds.length; i++) {
                const id = String(widgetIds[i] || "");
                if (!id) continue;
                const cur = getWidgetConfig(root, id);
                nextGlobal[id] = DesktopLayout.makeWidgetEntry(cur, { enabled: false });
                changed = true;
            }
            root.desktopWidgets = nextGlobal;
        }
    }

    if (Array.isArray(folderIds) && folderIds.length > 0) {
        const removeSet = {};
        for (let i = 0; i < folderIds.length; i++) {
            const fid = String(folderIds[i] || "");
            if (fid) removeSet[fid] = true;
        }
        const prev = Array.isArray(root.desktopFolders) ? root.desktopFolders : [];
        const kept = [];
        let foldersChanged = false;
        for (let i = 0; i < prev.length; i++) {
            const f = prev[i];
            if (f && removeSet[String(f.id)]) {
                foldersChanged = true;
                if (f.desktopDirSync) kept.push(Object.assign({}, f, { enabled: false }));
                continue;
            }
            kept.push(f);
        }
        if (foldersChanged) {
            root.desktopFolders = kept;
            changed = true;
        }
    }

    if (changed) {
        if (Array.isArray(widgetIds) && widgetIds.length > 0) {
            root.pruneWidgetsFromStacks(widgetIds, true, sName);
        }
        root.desktopLayoutRevision++;
        root.save();
    }
}

function captureDesktopSnapshot(root) {
    return JSON.parse(JSON.stringify({
        widgets: root.desktopWidgets || ({}),
        byMon: root.desktopWidgetsByMonitor || ({}),
        folders: Array.isArray(root.desktopFolders) ? root.desktopFolders : [],
        stacks: Array.isArray(root.desktopWidgetStacks) ? root.desktopWidgetStacks : []
    }));
}

function restoreDesktopSnapshot(root, snap) {
    if (!snap || typeof snap !== "object") return false;
    root.desktopWidgets = snap.widgets || ({});
    root.desktopWidgetsByMonitor = snap.byMon || ({});
    root.desktopFolders = Array.isArray(snap.folders) ? snap.folders : [];
    root.desktopWidgetStacks = Array.isArray(snap.stacks) ? snap.stacks : [];
    root.desktopLayoutRevision++;
    root.save();
    return true;
}

function resetDesktopLayout(root) {
    const res = DesktopLayout.computeResetDesktopLayout(desktopState(root), root.homeDir);
    root.desktopClockX = 36;
    root.desktopClockY = 84;
    root.desktopSystemX = 36;
    root.desktopSystemY = 232;
    root.desktopWidgets = res.widgets;
    root.desktopWidgetsByMonitor = {};
    root.activeLayoutPreset = "";
    root.desktopFolders = res.folders;
    root.desktopLayoutRevision++;
    root.save();
}

function ensureDesktopDefaults(root, hadFoldersKey) {
    if (!hadFoldersKey || !Array.isArray(root.desktopFolders)) {
        root.desktopFolders = defaultDesktopFolders(root);
    }
    if (!root.desktopWidgets || typeof root.desktopWidgets !== "object") {
        root.desktopWidgets = {};
    }
    root.desktopLayoutRevision++;
}
