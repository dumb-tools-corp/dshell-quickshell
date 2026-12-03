.pragma library
.import "widgets/WidgetCatalog.js" as Catalog

// Pure desktop widget, stack, folder, collision & preset layout helpers for Config.qml.

var BUILTIN_PRESETS = {
    "Dashboard": {
        widgets: {
            clock:    { enabled: true, x: 36,  y: 72,  width: 288, height: 136, expanded: false },
            system:   { enabled: true, x: 36,  y: 220, width: 288, height: 156, expanded: false },
            weather:  { enabled: true, x: 36,  y: 388, width: 288, height: 148, expanded: false },
            media:    { enabled: true, x: 336, y: 72,  width: 300, height: 136, expanded: false },
            todo:     { enabled: true, x: 336, y: 220, width: 300, height: 220, expanded: false }
        }
    },
    "Focus": {
        widgets: {
            clock:    { enabled: true, x: 36, y: 72,  width: 288, height: 136, expanded: false },
            pomodoro: { enabled: true, x: 36, y: 220, width: 288, height: 152, expanded: false },
            todo:     { enabled: true, x: 36, y: 384, width: 288, height: 210, expanded: false }
        }
    },
    "Minimal": {
        widgets: {
            clock:    { enabled: true, x: 36, y: 72, width: 288, height: 136, expanded: false }
        }
    }
};

function expandHome(p, homeDir) {
    var s = String(p || "").trim();
    if (s === "~") return homeDir;
    if (s.indexOf("~/") === 0) return homeDir + s.slice(1);
    return s;
}

function tildePath(p, homeDir) {
    var s = String(p || "");
    if (s === homeDir) return "~";
    if (s.indexOf(homeDir + "/") === 0) return "~" + s.slice(homeDir.length);
    return s;
}

function defaultWidgetConfig(id, clockX, clockY, systemX, systemY) {
    var meta = Catalog.byId(id);
    if (meta) {
        var x = id === "clock" ? clockX : (id === "system" ? systemX : meta.x);
        var y = id === "clock" ? clockY : (id === "system" ? systemY : meta.y);
        return {
            enabled: !!meta.defOn,
            x: x,
            y: y,
            width: meta.cw,
            height: meta.ch,
            compactWidth: meta.cw,
            compactHeight: meta.ch,
            expandedWidth: meta.ew,
            expandedHeight: meta.eh,
            expanded: false
        };
    }
    return {
        enabled: false,
        x: 350,
        y: 236,
        width: 280,
        height: 160,
        compactWidth: 280,
        compactHeight: 160,
        expandedWidth: 380,
        expandedHeight: 280,
        expanded: false
    };
}

function defaultDesktopFolders(homeDir) {
    return [{
        id: "folder-desktop",
        label: "Desktop",
        path: homeDir + "/Desktop",
        icon: "󰟀",
        colorKey: "#4A90E2",
        enabled: true,
        x: 360,
        y: 236,
        width: 96,
        height: 102,
        expanded: false
    }];
}

function getWidgetConfig(id, state) {
    var base = defaultWidgetConfig(id, state.desktopClockX, state.desktopClockY, state.desktopSystemX, state.desktopSystemY);
    var saved = (state.desktopWidgets && typeof state.desktopWidgets === "object" && state.desktopWidgets[id])
        ? state.desktopWidgets[id]
        : {};
    return Object.assign({}, base, saved);
}

function getWidgetConfigForScreen(screenName, id, state) {
    var base = defaultWidgetConfig(id, state.desktopClockX, state.desktopClockY, state.desktopSystemX, state.desktopSystemY);
    var sName = String(screenName || "");
    var byMon = (state.desktopWidgetsByMonitor && typeof state.desktopWidgetsByMonitor === "object")
        ? state.desktopWidgetsByMonitor
        : {};
    var monMap = (sName.length > 0 && byMon[sName] && typeof byMon[sName] === "object")
        ? byMon[sName]
        : null;
    if (monMap && monMap[id]) {
        return Object.assign({}, base, monMap[id]);
    }
    var saved = (state.desktopWidgets && typeof state.desktopWidgets === "object" && state.desktopWidgets[id])
        ? state.desktopWidgets[id]
        : {};
    return Object.assign({}, base, saved);
}

function makeWidgetEntry(cur, patch) {
    var merged = Object.assign({}, cur, patch || {});
    return {
        enabled: !!merged.enabled,
        x: Math.round(Number(merged.x) || 0),
        y: Math.round(Number(merged.y) || 0),
        width: Math.round(Number(merged.width) || cur.compactWidth),
        height: Math.round(Number(merged.height) || cur.compactHeight),
        expanded: !!merged.expanded
    };
}

function _isDefaultDisabledWidget(entry, def) {
    if (!entry || typeof entry !== "object") return true;
    if (entry.enabled) return false;
    if (def.enabled) return false;
    var ex = Math.round(Number(entry.x) || 0);
    var ey = Math.round(Number(entry.y) || 0);
    var ew = Math.round(Number(entry.width) || def.compactWidth);
    var eh = Math.round(Number(entry.height) || def.compactHeight);
    return ex === Math.round(def.x)
        && ey === Math.round(def.y)
        && ew === Math.round(def.compactWidth)
        && eh === Math.round(def.compactHeight)
        && !entry.expanded;
}

function compactWidgetMap(widgetMap, state) {
    var out = {};
    if (!widgetMap || typeof widgetMap !== "object") return out;
    var keys = Object.keys(widgetMap);
    for (var i = 0; i < keys.length; i++) {
        var id = keys[i];
        var entry = widgetMap[id];
        if (!entry || typeof entry !== "object") continue;
        var def = defaultWidgetConfig(id, state.desktopClockX, state.desktopClockY, state.desktopSystemX, state.desktopSystemY);
        if (!_isDefaultDisabledWidget(entry, def)) {
            out[id] = makeWidgetEntry(def, entry);
        }
    }
    return out;
}

function compactMonitorWidgetMap(monMap, globalMap, state) {
    var out = {};
    if (!monMap || typeof monMap !== "object") return out;
    var keys = Object.keys(monMap);
    for (var i = 0; i < keys.length; i++) {
        var id = keys[i];
        var entry = monMap[id];
        if (!entry || typeof entry !== "object") continue;
        var def = defaultWidgetConfig(id, state.desktopClockX, state.desktopClockY, state.desktopSystemX, state.desktopSystemY);
        var gEntry = (globalMap && typeof globalMap === "object") ? globalMap[id] : null;
        var globalEnabled = gEntry ? !!gEntry.enabled : !!def.enabled;
        // Keep if enabled, explicitly overriding an enabled global/default widget, or customized geometry.
        if (entry.enabled || globalEnabled || !_isDefaultDisabledWidget(entry, def)) {
            out[id] = makeWidgetEntry(def, entry);
        }
    }
    return out;
}

function presetNames(desktopLayoutPresets) {
    var names = ["Dashboard", "Focus", "Minimal"];
    var custom = (desktopLayoutPresets && typeof desktopLayoutPresets === "object") ? desktopLayoutPresets : {};
    var keys = Object.keys(custom).sort();
    for (var i = 0; i < keys.length; i++) {
        if (names.indexOf(keys[i]) === -1) names.push(keys[i]);
    }
    return names;
}

function buildPresetSnapshot(screenName, state) {
    var snapshot = {};
    for (var i = 0; i < Catalog.WIDGETS.length; i++) {
        var id = Catalog.WIDGETS[i].id;
        var cfg = screenName ? getWidgetConfigForScreen(screenName, id, state) : getWidgetConfig(id, state);
        if (cfg.enabled) {
            snapshot[id] = {
                enabled: true,
                x: cfg.x, y: cfg.y, width: cfg.width, height: cfg.height, expanded: !!cfg.expanded
            };
        }
    }
    return snapshot;
}

function buildPresetWidgetMap(preset, state) {
    var nextMap = {};
    for (var i = 0; i < Catalog.WIDGETS.length; i++) {
        var id = Catalog.WIDGETS[i].id;
        var def = defaultWidgetConfig(id, state.desktopClockX, state.desktopClockY, state.desktopSystemX, state.desktopSystemY);
        var target = preset.widgets[id];
        if (target && target.enabled) {
            nextMap[id] = {
                enabled: true,
                x: Math.round(Number(target.x) || def.x),
                y: Math.round(Number(target.y) || def.y),
                width: Math.round(Number(target.width) || def.compactWidth),
                height: Math.round(Number(target.height) || def.compactHeight),
                expanded: !!target.expanded
            };
        } else if (def.enabled) {
            // Explicitly disable default-on widgets not included in this preset
            nextMap[id] = {
                enabled: false,
                x: def.x, y: def.y, width: def.compactWidth, height: def.compactHeight, expanded: false
            };
        }
    }
    return nextMap;
}

function findFreeDesktopSpot(w, h, excludeId, screenName, preferredX, preferredY, screenW, screenH, barHeight, barMargin, state) {
    var bw = Math.max(96, Math.round(Number(w) || 260));
    var bh = Math.max(96, Math.round(Number(h) || 160));
    var sw = (screenW > 300) ? Math.round(screenW) : 1600;
    var sh = (screenH > 200) ? Math.round(screenH) : 900;

    var margin = 16;
    var topSafe = Math.max(40, Math.round((Number(barHeight) || 26) + (Number(barMargin) || 0) + 14));
    var minX = margin;
    var minY = topSafe;
    var maxX = Math.max(minX, sw - margin - bw);
    var maxY = Math.max(minY, sh - margin - bh);

    var occupied = [];
    for (var i = 0; i < Catalog.WIDGETS.length; i++) {
        var wid = Catalog.WIDGETS[i].id;
        if (wid === excludeId) continue;
        var wc = screenName ? getWidgetConfigForScreen(screenName, wid, state) : getWidgetConfig(wid, state);
        if (wc && wc.enabled) {
            occupied.push({
                x: Math.round(Number(wc.x) || 0),
                y: Math.round(Number(wc.y) || 0),
                w: Math.max(96, Math.round(Number(wc.width) || wc.compactWidth || 260)),
                h: Math.max(80, Math.round(Number(wc.height) || wc.compactHeight || 150))
            });
        }
    }
    var folders = Array.isArray(state.desktopFolders) ? state.desktopFolders : [];
    var sFilter = String(screenName || "");
    for (var j = 0; j < folders.length; j++) {
        var f = folders[j];
        if (!f || !f.enabled || f.id === excludeId) continue;
        if (sFilter.length > 0 && f.screen && String(f.screen).length > 0 && String(f.screen) !== sFilter) continue;
        occupied.push({
            x: Math.round(Number(f.x) || 0),
            y: Math.round(Number(f.y) || 0),
            w: Math.max(96, Math.round(Number(f.width) || 96)),
            h: Math.max(102, Math.round(Number(f.height) || 102))
        });
    }

    function overlapArea(cx, cy, pad) {
        var total = 0;
        for (var k = 0; k < occupied.length; k++) {
            var o = occupied[k];
            var ox1 = o.x - pad, oy1 = o.y - pad;
            var ox2 = o.x + o.w + pad, oy2 = o.y + o.h + pad;
            var ix = Math.max(0, Math.min(cx + bw, ox2) - Math.max(cx, ox1));
            var iy = Math.max(0, Math.min(cy + bh, oy2) - Math.max(cy, oy1));
            total += ix * iy;
        }
        return total;
    }

    // 1. Keep preferred coordinates if they fit on screen and don't overlap anything
    if (typeof preferredX === "number" && !isNaN(preferredX) && typeof preferredY === "number" && !isNaN(preferredY)) {
        var px = Math.max(minX, Math.min(maxX, Math.round(preferredX)));
        var py = Math.max(minY, Math.min(maxY, Math.round(preferredY)));
        if (overlapArea(px, py, 12) === 0) return { x: px, y: py };
    }

    // 2. Scan clean grid positions (16px step) for the first completely free space
    var step = 16;
    var pads = [12, 4];
    for (var p = 0; p < pads.length; p++) {
        var pad = pads[p];
        for (var cy = minY; cy <= maxY; cy += step) {
            for (var cx = minX; cx <= maxX; cx += step) {
                if (overlapArea(cx, cy, pad) === 0) {
                    return { x: Math.round(cx), y: Math.round(cy) };
                }
            }
        }
    }

    // 3. Fallback when screen is completely full: pick spot with minimum overlap
    var bestX = minX, bestY = minY, bestArea = 1e18;
    for (var fy = minY; fy <= maxY; fy += 24) {
        for (var fx = minX; fx <= maxX; fx += 24) {
            var a = overlapArea(fx, fy, 0);
            if (a < bestArea) {
                bestArea = a;
                bestX = fx;
                bestY = fy;
            }
        }
    }
    return { x: Math.round(bestX), y: Math.round(bestY) };
}

function findFolderIndexByPath(desktopFolders, rawPath, homeDir) {
    var target = expandHome(rawPath, homeDir).replace(/\/+$/, "") || "/";
    var list = Array.isArray(desktopFolders) ? desktopFolders : [];
    for (var i = 0; i < list.length; i++) {
        var p = expandHome(list[i].path, homeDir).replace(/\/+$/, "") || "/";
        if (p === target) return i;
    }
    return -1;
}

function inferFolderAppearance(fallbackLabel, isFile) {
    var autoIcon = isFile ? "󰈔" : "󰉋";
    var autoColor = "#4A90E2";
    var low = String(fallbackLabel || "").toLowerCase();
    if (isFile) {
        var dot = low.lastIndexOf(".");
        var ext = dot >= 0 ? low.slice(dot + 1) : "";
        if (["png", "jpg", "jpeg", "webp", "gif", "svg", "avif"].indexOf(ext) !== -1) { autoIcon = "󰋩"; autoColor = "#A855F7"; }
        else if (["mp4", "mkv", "webm", "mov", "avi"].indexOf(ext) !== -1) { autoIcon = "󰕧"; autoColor = "#E67E22"; }
        else if (["mp3", "flac", "wav", "ogg", "m4a"].indexOf(ext) !== -1) { autoIcon = "󰝚"; autoColor = "#EC4899"; }
        else if (ext === "pdf") { autoIcon = "󰈦"; autoColor = "#E05A5A"; }
        else if (["zip", "tar", "gz", "xz", "7z", "rar", "zst"].indexOf(ext) !== -1) { autoIcon = "󰗄"; autoColor = "#F59E0B"; }
        else if (["py", "js", "ts", "qml", "lua", "rs", "go", "c", "cpp", "h", "sh", "json", "toml", "yaml", "yml", "md", "txt"].indexOf(ext) !== -1) { autoIcon = "󰈮"; autoColor = "#3B82F6"; }
        else if (["doc", "docx", "odt", "rtf", "csv", "xlsx", "pptx"].indexOf(ext) !== -1) { autoIcon = "󰈙"; autoColor = "#2563EB"; }
        else { autoIcon = "󰈔"; autoColor = "#64748B"; }
    } else {
        if (low === "desktop") autoIcon = "󰟀";
        else if (low === "documents" || low === "docs") autoIcon = "󰈙";
        else if (low === "downloads") autoIcon = "󰉍";
        else if (low === "pictures" || low === "photos" || low === "wallpapers") autoIcon = "󰉏";
        else if (low === "projects" || low === "code" || low === "dev" || low === "src") autoIcon = "󰅩";
        else if (low === "music" || low === "audio") autoIcon = "󰌳";
        else if (low === "videos" || low === "recordings") autoIcon = "󰕧";
        else if (low === "books") autoIcon = "󰂺";
        else if (low === "games") autoIcon = "󰊗";
        else if (low === ".config" || low === "config") autoIcon = "󰒓";
    }
    return { icon: autoIcon, colorKey: autoColor };
}

function normalizeFolderEntry(base, patch) {
    var merged = Object.assign({}, base, patch || {});
    merged.x = Math.round(Number(merged.x) || 0);
    merged.y = Math.round(Number(merged.y) || 0);
    merged.width = Math.round(Number(merged.width) || 96);
    merged.height = Math.round(Number(merged.height) || 102);
    merged.icon = String(merged.icon || "󰉋");
    merged.colorKey = String(merged.colorKey || "#4A90E2");
    merged.enabled = !!merged.enabled;
    merged.expanded = !!merged.expanded;
    if (merged.screen !== undefined && merged.screen !== null) {
        merged.screen = String(merged.screen);
    }
    return merged;
}

function _stackMatchesScreen(st, screenName) {
    var sName = String(screenName || "");
    if (!sName) return true;
    var stScreen = st && st.screen ? String(st.screen) : "";
    return !stScreen || stScreen === sName;
}

function findStackForWidget(desktopWidgetStacks, widgetId, screenName) {
    var wid = String(widgetId || "");
    if (!wid) return null;
    var sName = String(screenName || "");
    var stacks = Array.isArray(desktopWidgetStacks) ? desktopWidgetStacks : [];
    var fallbackMatch = null;
    for (var i = 0; i < stacks.length; i++) {
        var st = stacks[i];
        if (!st || !Array.isArray(st.members)) continue;
        var mIdx = st.members.indexOf(wid);
        if (mIdx < 0) continue;
        var stScreen = st.screen ? String(st.screen) : "";
        if (sName.length > 0) {
            if (stScreen === sName) {
                return { stack: st, index: i, memberIndex: mIdx };
            }
            if (!stScreen && !fallbackMatch) {
                fallbackMatch = { stack: st, index: i, memberIndex: mIdx };
            }
        } else {
            return { stack: st, index: i, memberIndex: mIdx };
        }
    }
    return fallbackMatch;
}

function pruneWidgetsFromStacks(desktopWidgetStacks, widgetIds, screenName) {
    if (!Array.isArray(widgetIds) || widgetIds.length === 0) return { changed: false, stacks: desktopWidgetStacks };
    var sName = String(screenName || "");
    var removeSet = {};
    for (var i = 0; i < widgetIds.length; i++) removeSet[String(widgetIds[i])] = true;
    var prev = Array.isArray(desktopWidgetStacks) ? desktopWidgetStacks : [];
    var next = [];
    var changed = false;
    for (var s = 0; s < prev.length; s++) {
        var st = prev[s];
        if (!st || !Array.isArray(st.members)) continue;
        if (sName.length > 0 && !_stackMatchesScreen(st, sName)) {
            next.push(st);
            continue;
        }
        var kept = st.members.filter(function (m) { return !removeSet[String(m)]; });
        if (kept.length !== st.members.length) changed = true;
        if (kept.length >= 2) {
            var active = Math.max(0, Math.min(kept.length - 1, Number(st.activeIndex) || 0));
            var entry = { id: String(st.id || ("stack-" + s)), members: kept, activeIndex: active };
            if (st.screen) entry.screen = String(st.screen);
            next.push(entry);
        } else if (st.members.length >= 2) {
            changed = true;
        }
    }
    return { changed: changed, stacks: next };
}

function computeStackWidgets(screenName, widgetIds, anchorId, state) {
    var sName = String(screenName || "");
    var rawIds = Array.isArray(widgetIds)
        ? widgetIds.map(String).filter(function (s) { return s.length > 0; })
        : [];
    if (rawIds.length < 2) return null;

    var prevStacks = Array.isArray(state.desktopWidgetStacks) ? state.desktopWidgetStacks : [];
    var anchor = (anchorId && rawIds.indexOf(String(anchorId)) >= 0) ? String(anchorId) : rawIds[0];

    var mergedMembers = [];
    function addMember(id) {
        if (id && mergedMembers.indexOf(id) < 0) mergedMembers.push(id);
    }

    var anchorStackInfo = findStackForWidget(prevStacks, anchor, sName);
    if (anchorStackInfo) {
        for (var i = 0; i < anchorStackInfo.stack.members.length; i++) {
            addMember(String(anchorStackInfo.stack.members[i]));
        }
    } else {
        addMember(anchor);
    }

    for (var r = 0; r < rawIds.length; r++) {
        var wid = rawIds[r];
        var info = findStackForWidget(prevStacks, wid, sName);
        if (info) {
            for (var j = 0; j < info.stack.members.length; j++) addMember(String(info.stack.members[j]));
        } else {
            addMember(wid);
        }
    }
    if (mergedMembers.length < 2) return null;

    var memberSet = {};
    for (var m = 0; m < mergedMembers.length; m++) memberSet[mergedMembers[m]] = true;
    var nextStacks = [];
    for (var p = 0; p < prevStacks.length; p++) {
        var st = prevStacks[p];
        if (!st || !Array.isArray(st.members)) continue;
        if (sName.length > 0 && !_stackMatchesScreen(st, sName)) {
            nextStacks.push(st);
            continue;
        }
        var kept = st.members.filter(function (x) { return !memberSet[String(x)]; });
        if (kept.length >= 2) {
            var keptEntry = {
                id: String(st.id || ("stack-" + p)),
                members: kept,
                activeIndex: Math.max(0, Math.min(kept.length - 1, Number(st.activeIndex) || 0))
            };
            if (st.screen) keptEntry.screen = String(st.screen);
            nextStacks.push(keptEntry);
        }
    }

    var newId = anchorStackInfo ? String(anchorStackInfo.stack.id) : ("stack-" + Date.now());
    var startActive = anchorStackInfo
        ? Math.max(0, Math.min(mergedMembers.length - 1, Number(anchorStackInfo.stack.activeIndex) || 0))
        : 0;
    var created = { id: newId, members: mergedMembers, activeIndex: startActive };
    if (sName.length > 0) created.screen = sName;
    nextStacks.push(created);

    var anchorCfg = sName.length > 0 ? getWidgetConfigForScreen(sName, anchor, state) : getWidgetConfig(anchor, state);
    var wPatches = [];
    for (var k = 0; k < mergedMembers.length; k++) {
        wPatches.push({
            id: mergedMembers[k],
            patch: {
                enabled: true,
                x: Math.round(Number(anchorCfg.x) || 36),
                y: Math.round(Number(anchorCfg.y) || 84),
                width: Math.max(215, Math.round(Number(anchorCfg.width) || 215)),
                height: Math.max(112, Math.round(Number(anchorCfg.height) || 112)),
                expanded: !!anchorCfg.expanded
            }
        });
    }

    return { id: newId, stacks: nextStacks, patches: wPatches };
}

function setStackActiveIndex(desktopWidgetStacks, stackId, nextIndex) {
    var sid = String(stackId || "");
    var prev = Array.isArray(desktopWidgetStacks) ? desktopWidgetStacks : [];
    var changed = false;
    var next = prev.map(function (st) {
        if (!st || String(st.id) !== sid || !Array.isArray(st.members) || st.members.length === 0) return st;
        var n = st.members.length;
        var idx = ((Math.round(Number(nextIndex) || 0) % n) + n) % n;
        if (idx === Number(st.activeIndex)) return st;
        changed = true;
        var updated = { id: st.id, members: st.members.slice(), activeIndex: idx };
        if (st.screen) updated.screen = String(st.screen);
        return updated;
    });
    return { changed: changed, stacks: next };
}

function computeResetDesktopLayout(state, homeDir) {
    var resetState = {
        desktopWidgets: state.desktopWidgets,
        desktopWidgetsByMonitor: state.desktopWidgetsByMonitor,
        desktopClockX: 36,
        desktopClockY: 84,
        desktopSystemX: 36,
        desktopSystemY: 232
    };
    var nextWidgets = {};
    for (var i = 0; i < Catalog.WIDGETS.length; i++) {
        var id = Catalog.WIDGETS[i].id;
        var prev = getWidgetConfig(id, resetState);
        var def = defaultWidgetConfig(id, 36, 84, 36, 232);
        if (prev.enabled || def.enabled) {
            nextWidgets[id] = {
                enabled: prev.enabled,
                x: def.x,
                y: def.y,
                width: def.compactWidth,
                height: def.compactHeight,
                expanded: false
            };
        }
    }
    var list = (Array.isArray(state.desktopFolders) && state.desktopFolders.length > 0)
        ? state.desktopFolders.slice()
        : defaultDesktopFolders(homeDir);
    for (var f = 0; f < list.length; f++) {
        var col = f % 4;
        var row = Math.floor(f / 4);
        list[f] = Object.assign({}, list[f], {
            x: 360 + col * 108,
            y: 236 + row * 112,
            width: 96,
            height: 102,
            icon: String(list[f].icon || "󰉋"),
            colorKey: String(list[f].colorKey || "primary"),
            expanded: false
        });
    }
    return { widgets: nextWidgets, folders: list };
}
