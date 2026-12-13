.pragma library

// Pure JS helpers for WidgetDataView: key humanization, metadata lookup,
// value summary formatting, agnostic data group building, and JSON export.

const SUFFIX_RE = /_(cfg|data|vals|val|days|slots|grid|best|text|page|items|names|goal|repo|state)$/i;

const WIDGET_KEY_ALIASES = {
    "todos": "todo",
    "matrix": "eisenhower",
    "sticky": "sticky"
};

const SYSTEM_RUNTIME_KEYS = {
    "notifications": true,
    "focusModes": true,
    "focusTimer": true,
    "battery_critical_cancelled": true
};

function humanizeKey(rawKey) {
    const s = String(rawKey || "")
        .replace(SUFFIX_RE, "")
        .replace(/[_-]+/g, " ")
        .replace(/([a-z])([A-Z])/g, "$1 $2")
        .trim();
    if (!s) return String(rawKey || "Data");
    return s.split(/\s+/).map(w => w.charAt(0).toUpperCase() + w.slice(1)).join(" ");
}

function fieldLabel(rawKey, groupId) {
    let s = String(rawKey || "");
    if (groupId && s.toLowerCase().indexOf(groupId.toLowerCase() + "_") === 0) {
        s = s.slice(groupId.length + 1);
    } else if (groupId && s.toLowerCase() === groupId.toLowerCase()) {
        return "data";
    }
    return s.replace(/_/g, " ");
}

function resolveWidgetMeta(rawKey, allWidgets) {
    const k = String(rawKey || "").toLowerCase();
    const base = k.replace(SUFFIX_RE, "");
    const lookup = WIDGET_KEY_ALIASES[base] || base;
    let best = null;
    let bestLen = 0;
    const list = Array.isArray(allWidgets) ? allWidgets : [];
    for (let i = 0; i < list.length; i++) {
        const w = list[i];
        const wid = String(w.id).toLowerCase();
        if (wid === lookup || wid === k) return w;
        if (k.indexOf(wid + "_") === 0 && wid.length > bestLen) {
            best = w;
            bestLen = wid.length;
        }
    }
    return best;
}

function formatValueSummary(val) {
    if (val === null || val === undefined) return "—";
    if (typeof val === "boolean") return val ? "On" : "Off";
    if (typeof val === "number") return String(val);
    if (typeof val === "string") {
        const t = val.trim();
        if (!t) return "(empty)";
        return t.length > 220 ? (t.slice(0, 220) + "…") : t;
    }
    if (Array.isArray(val)) {
        if (val.length === 0) return "(empty list)";
        const lines = [];
        const lim = Math.min(val.length, 8);
        for (let i = 0; i < lim; i++) {
            const it = val[i];
            if (it && typeof it === "object") {
                const done = it.done !== undefined ? (it.done ? "✓ " : "○ ") : "";
                const lbl = it.text || it.title || it.name || it.label || it.q || JSON.stringify(it);
                const tag = it.col !== undefined ? (" [" + it.col + "]") : (it.status ? (" [" + it.status + "]") : "");
                lines.push(done + String(lbl) + tag);
            } else {
                lines.push("• " + String(it));
            }
        }
        if (val.length > lim) lines.push("… +" + (val.length - lim) + " more");
        return lines.join("\n");
    }
    if (typeof val === "object") {
        const keys = Object.keys(val);
        if (keys.length === 0) return "(empty)";
        const lines = [];
        const lim = Math.min(keys.length, 8);
        for (let i = 0; i < lim; i++) {
            const k = keys[i];
            const v = val[k];
            let vStr = "";
            if (Array.isArray(v)) vStr = v.length + " item" + (v.length === 1 ? "" : "s");
            else if (v && typeof v === "object") vStr = JSON.stringify(v);
            else if (typeof v === "boolean") vStr = v ? "Yes" : "No";
            else vStr = String(v);
            if (vStr.length > 90) vStr = vStr.slice(0, 90) + "…";
            lines.push(k + ": " + vStr);
        }
        if (keys.length > lim) lines.push("… +" + (keys.length - lim) + " more fields");
        return lines.join("\n");
    }
    return String(val);
}

function isEmptyData(val) {
    if (val === null || val === undefined) return true;
    if (typeof val === "string") return val.trim().length === 0;
    if (Array.isArray(val)) return val.length === 0;
    if (typeof val === "object") return Object.keys(val).length === 0;
    return false;
}

function buildDataGroups(opts) {
    const wData = (opts.widgetData && typeof opts.widgetData === "object") ? opts.widgetData : ({});
    const rData = (opts.runtimeData && typeof opts.runtimeData === "object") ? opts.runtimeData : ({});
    const sqlData = (opts.sqlData && typeof opts.sqlData === "object") ? opts.sqlData : ({});
    const allWidgets = Array.isArray(opts.allWidgets) ? opts.allWidgets : [];
    const byIdFn = opts.byIdFn;
    const includeSettings = !!opts.includeSettings;
    const q = String(opts.searchQuery || "").trim().toLowerCase();
    const groupsMap = {};
    const groupOrder = [];

    function addEntry(storeName, key, val, explicitWid, explicitIsCfg, explicitLabel) {
        const isCfg = (explicitIsCfg !== undefined) ? !!explicitIsCfg : /_cfg$/i.test(key);
        if (!includeSettings && isCfg) return;
        if (!includeSettings && storeName === "runtime" && isEmptyData(val)) return;

        const meta = explicitWid
            ? (byIdFn ? byIdFn(explicitWid) : resolveWidgetMeta(explicitWid, allWidgets))
            : resolveWidgetMeta(key, allWidgets);
        const gid = explicitWid || (meta ? meta.id : key.replace(SUFFIX_RE, ""));
        if (!groupsMap[gid]) {
            groupsMap[gid] = {
                id: gid,
                name: meta ? meta.name : humanizeKey(gid),
                icon: meta ? meta.icon : "󰆼",
                category: meta ? meta.category : "Custom Data",
                entries: []
            };
            groupOrder.push(gid);
        }
        groupsMap[gid].entries.push({
            store: storeName,
            key: key,
            label: explicitLabel || fieldLabel(key, gid),
            isCfg: isCfg,
            value: val,
            summary: formatValueSummary(val)
        });
    }

    const wKeys = Object.keys(wData).sort();
    for (let i = 0; i < wKeys.length; i++) {
        addEntry("config", wKeys[i], wData[wKeys[i]]);
    }

    // Include SQLite widget_kv entries managed by dshell-ctl
    const sWids = Object.keys(sqlData).sort();
    for (let si = 0; si < sWids.length; si++) {
        const wid = sWids[si];
        const nsObj = sqlData[wid];
        if (!nsObj || typeof nsObj !== "object") continue;
        if (nsObj.data && typeof nsObj.data === "object") {
            const dk = Object.keys(nsObj.data).sort();
            for (let j = 0; j < dk.length; j++) {
                addEntry("sqlite_data", dk[j], nsObj.data[dk[j]], wid, false, "SQLite · " + humanizeKey(dk[j]));
            }
        }
        if (nsObj.settings && typeof nsObj.settings === "object") {
            const sk = Object.keys(nsObj.settings).sort();
            for (let j = 0; j < sk.length; j++) {
                addEntry("sqlite_settings", sk[j], nsObj.settings[sk[j]], wid, true, "SQLite Setting · " + humanizeKey(sk[j]));
            }
        }
    }

    // Include widget runtime entries (excluding shell system keys & network caches)
    const rKeys = Object.keys(rData).sort();
    for (let j = 0; j < rKeys.length; j++) {
        const rk = rKeys[j];
        if (SYSTEM_RUNTIME_KEYS[rk] || rk.indexOf("cache_") === 0) continue;
        addEntry("runtime", rk, rData[rk]);
    }

    const out = [];
    for (let g = 0; g < groupOrder.length; g++) {
        const grp = groupsMap[groupOrder[g]];
        if (q.length > 0) {
            let hay = (grp.name + " " + grp.category + " " + grp.id).toLowerCase();
            for (let e = 0; e < grp.entries.length; e++) {
                hay += " " + grp.entries[e].key.toLowerCase() + " " + grp.entries[e].summary.toLowerCase();
            }
            if (hay.indexOf(q) < 0) continue;
        }
        out.push(grp);
    }
    out.sort((a, b) => a.name.localeCompare(b.name));
    return out;
}

function groupToJsonObject(grp) {
    const obj = {};
    if (!grp || !Array.isArray(grp.entries)) return obj;
    for (let i = 0; i < grp.entries.length; i++) {
        obj[grp.entries[i].key] = grp.entries[i].value;
    }
    return obj;
}

function formatGroupRawJson(grp) {
    const s = JSON.stringify(groupToJsonObject(grp), null, 2);
    return s.length > 1600 ? (s.slice(0, 1600) + "\n… (truncated)") : s;
}
