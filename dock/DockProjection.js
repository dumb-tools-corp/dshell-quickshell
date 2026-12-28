.pragma library

// Pure Dock View-Model Projection:
// - Normalizes app IDs, canonical keys, and alias sets
// - Groups live Hyprland windows while preserving per-app MRU order
// - Keeps unpinned running apps in a stable first-seen slot order so focusing
//   between active unpinned apps never swaps their positions on the dock
// - Assigns 1-9 + A-Z peek slot indices

function normalizeId(raw) {
    return String(raw || "").trim().toLowerCase().replace(/\.desktop$/, "");
}

function canonicalKey(raw, entry) {
    if (entry) {
        if (entry.id) return normalizeId(entry.id);
        if (entry.name) return normalizeId(entry.name);
    }
    return normalizeId(raw);
}

function appAliasKeys(raw, entry) {
    const out = [];
    function add(value) {
        const n = normalizeId(value);
        if (!n || out.indexOf(n) >= 0) return;
        out.push(n);
        const dot = n.lastIndexOf(".");
        if (dot >= 0 && dot + 1 < n.length) {
            const tail = n.slice(dot + 1);
            if (tail.length >= 2 && out.indexOf(tail) < 0) out.push(tail);
        }
    }
    add(raw);
    if (entry) {
        add(entry.id);
        add(entry.name);
        if (entry.startupWMClass) add(entry.startupWMClass);
    }
    return out;
}

function aliasSetsOverlap(a, b) {
    if (!Array.isArray(a) || !Array.isArray(b)) return false;
    for (let i = 0; i < a.length; i++) {
        if (b.indexOf(a[i]) >= 0) return true;
    }
    return false;
}

function formatHyprAddr(raw) {
    const hex = String(raw || "").trim().replace(/^0x/i, "").replace(/[^0-9a-fA-F]/g, "").toLowerCase();
    return hex.length > 0 ? ("0x" + hex) : "";
}

function slotNumberToLabel(slotNumber) {
    const n = Number(slotNumber) || 0;
    if (n >= 1 && n <= 9) return String(n);
    if (n >= 10 && n <= 35) return String.fromCharCode(65 + (n - 10));
    return "";
}

function buildRunningGroups(dockClients, activeWindowAddress, resolveEntryFn) {
    const map = {};
    const groups = [];
    const list = Array.isArray(dockClients) ? dockClients : [];
    const focusedAddr = formatHyprAddr(activeWindowAddress);
    const lookup = typeof resolveEntryFn === "function" ? resolveEntryFn : (() => null);

    for (let i = 0; i < list.length; i++) {
        const c = list[i];
        if (!c) continue;
        const cls = c.className || c.initialClass || c.title || "";
        if (!cls) continue;
        const entry = lookup(cls) || (c.initialClass && c.initialClass !== cls ? lookup(c.initialClass) : null);
        const key = canonicalKey(cls, entry);
        if (!key) continue;
        const aliases = appAliasKeys(cls, entry);
        if (c.initialClass && c.initialClass !== cls) {
            const initAliases = appAliasKeys(c.initialClass, entry);
            for (let k = 0; k < initAliases.length; k++) {
                if (aliases.indexOf(initAliases[k]) < 0) aliases.push(initAliases[k]);
            }
        }
        let group = null;
        for (let a = 0; a < aliases.length && !group; a++) {
            if (map[aliases[a]]) group = map[aliases[a]];
        }
        if (!group) {
            group = { key: key, cls: cls, entry: entry, aliases: aliases, windows: [], focused: false };
            groups.push(group);
        } else {
            for (let a = 0; a < aliases.length; a++) {
                if (group.aliases.indexOf(aliases[a]) < 0) group.aliases.push(aliases[a]);
            }
        }
        for (let a = 0; a < aliases.length; a++) map[aliases[a]] = group;
        group.windows.push(c);
        if (focusedAddr.length > 0 && formatHyprAddr(c.address) === focusedAddr) {
            group.focused = true;
        }
    }
    return groups;
}

function buildDockItems(opts) {
    const pinned = Array.isArray(opts && opts.pinnedApps) ? opts.pinnedApps : [];
    const files = Array.isArray(opts && opts.pinnedFiles) ? opts.pinnedFiles : [];
    const groups = Array.isArray(opts && opts.runningGroups) ? opts.runningGroups : [];
    const tracker = (opts && opts.unpinnedTracker) ? opts.unpinnedTracker : { order: {}, seq: 0 };
    const resolveEntry = (opts && opts.resolveEntry) || (() => null);
    const resolvePinnedAppIcon = (opts && opts.resolvePinnedAppIcon) || (() => "");
    const resolveIcon = (opts && opts.resolveIcon) || (() => "");
    const resolveTrayItem = (opts && opts.resolveTrayItem) || (() => null);
    const resolveFileIcon = (opts && opts.resolveFileIcon) || (() => "");
    const resolveFileFallbackGlyph = (opts && opts.resolveFileFallbackGlyph) || (() => "description");
    const fileDisplayName = (opts && opts.fileDisplayName) || ((p) => String(p || ""));

    const seen = {};
    const out = [];

    function markSeen(keys) {
        for (let k = 0; k < keys.length; k++) seen[keys[k]] = true;
    }
    function isSeen(keys) {
        for (let k = 0; k < keys.length; k++) {
            if (seen[keys[k]]) return true;
        }
        return false;
    }
    function findRunningGroup(aliases) {
        for (let i = 0; i < groups.length; i++) {
            if (aliasSetsOverlap(groups[i].aliases || [], aliases)) return groups[i];
        }
        return null;
    }

    for (let i = 0; i < pinned.length; i++) {
        const raw = String(pinned[i] || "").trim();
        const entry = resolveEntry(raw);
        const key = canonicalKey(raw, entry);
        const aliases = appAliasKeys(raw, entry);
        if (!key || aliases.length === 0 || isSeen(aliases)) continue;
        markSeen(aliases);
        const run = findRunningGroup(aliases);
        if (run) markSeen(run.aliases || [run.key]);
        const trayIt = !run ? resolveTrayItem(aliases) : null;
        out.push({
            kind: "app",
            key: key,
            appId: raw,
            name: entry ? entry.name : raw,
            entry: entry,
            icon: resolvePinnedAppIcon(raw, entry),
            running: !!run || !!trayIt,
            focused: !!(run && run.focused),
            windows: run ? run.windows : [],
            trayItem: trayIt,
            pinned: true,
            pinnedIndex: i,
            slotNumber: 0
        });
    }

    const extra = [];
    const activeExtraKeys = {};
    for (let i = 0; i < groups.length; i++) {
        const run = groups[i];
        const aliases = run.aliases && run.aliases.length > 0 ? run.aliases : [run.key];
        if (isSeen(aliases)) continue;
        markSeen(aliases);
        activeExtraKeys[run.key] = true;
        if (tracker.order[run.key] === undefined) {
            tracker.seq += 1;
            tracker.order[run.key] = tracker.seq;
        }
        const entry = run.entry || resolveEntry(run.cls);
        extra.push({
            kind: "app",
            key: run.key,
            appId: run.cls,
            name: entry ? entry.name : run.cls,
            entry: entry,
            icon: resolveIcon(run.cls, entry),
            running: true,
            focused: run.focused,
            windows: run.windows,
            pinned: false,
            pinnedIndex: -1,
            slotNumber: 0
        });
    }
    for (const k in tracker.order) {
        if (!activeExtraKeys[k]) delete tracker.order[k];
    }
    extra.sort((a, b) => (tracker.order[a.key] || 0) - (tracker.order[b.key] || 0));

    if (out.length > 0 && extra.length > 0) {
        out.push({ kind: "divider", key: "__div_apps__" });
    }
    let combined = out.concat(extra);

    if (files.length > 0) {
        if (combined.length > 0) combined.push({ kind: "divider", key: "__div_files__" });
        for (let i = 0; i < files.length; i++) {
            const fpath = String(files[i] || "").trim();
            if (!fpath) continue;
            combined.push({
                kind: "file",
                key: "file:" + fpath,
                path: fpath,
                name: fileDisplayName(fpath),
                icon: resolveFileIcon(fpath),
                fallbackGlyph: resolveFileFallbackGlyph(fpath),
                running: false,
                focused: false,
                windows: [],
                pinned: true,
                pinnedIndex: i,
                slotNumber: 0
            });
        }
    }

    let pos = 0;
    for (let i = 0; i < combined.length; i++) {
        if (combined[i] && combined[i].kind !== "divider") {
            pos++;
            combined[i].slotNumber = pos;
        }
    }
    return combined;
}
