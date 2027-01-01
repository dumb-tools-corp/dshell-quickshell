.pragma library

// Pure permission metadata, widget normalization, merge/category computation, and KV diff helpers for WidgetRegistry.qml.

var PERMISSION_LABELS = {
    "storage": "Isolated Storage",
    "network": "Network Access",
    "notifications": "Desktop Notifications",
    "clipboard": "Clipboard",
    "filesystem": "Filesystem Access",
    "exec": "Run Sandboxed Scripts",
    "host_exec": "Run Host Tool Scripts",
    "open_url": "Open Links in Browser",
    "launch": "Launch Apps & Shell Actions",
    "setup": "Post-Approval Setup Hook",
    "system.cpu": "CPU & System Metrics",
    "system.battery": "Battery & Power Profiles",
    "system.network": "Network & Wi-Fi Info",
    "system.media": "Media Playback & Controls",
    "system.audio": "Audio Volume & Mute",
    "system.bluetooth": "Bluetooth Status & Toggle",
    "system.brightness": "Display Brightness",
    "system.display": "Monitor Layout Info",
    "system.workspaces": "Hyprland Workspaces",
    "system.caffeine": "Caffeine Awake Mode",
    "unrestricted_qml": "Privileged Direct QML I/O"
};

function permissionLabel(permId) {
    var k = String(permId || "").toLowerCase();
    return PERMISSION_LABELS[k] || String(permId || "Permission");
}

function permissionGlyph(permId) {
    var k = String(permId || "").toLowerCase();
    if (k === "storage") return "hard-drive";
    if (k === "network" || k === "open_url") return "globe";
    if (k === "notifications") return "bell";
    if (k === "clipboard") return "clipboard";
    if (k === "filesystem") return "folder";
    if (k === "exec" || k === "host_exec" || k === "setup" || k === "launch") return "terminal";
    if (k.indexOf("system.") === 0) return "monitor-cog";
    if (k === "unrestricted_qml") return "shield-alert";
    return "lock";
}

function isHighRiskPermission(permId) {
    var k = String(permId || "").toLowerCase();
    return k === "unrestricted_qml" || k === "host_exec" || k === "exec" || k === "filesystem" || k === "setup" || k === "launch";
}

function isSafeToken(raw) {
    var s = String(raw || "").trim();
    return s.length > 0 && s.length <= 128 && /^[a-zA-Z0-9][a-zA-Z0-9._-]*$/.test(s);
}

function normalizeBuiltin(b) {
    return {
        id: String(b.id),
        name: String(b.name || b.id),
        desc: String(b.desc || ""),
        category: String(b.category || "Utilities"),
        icon: String(b.icon || "sparkles"),
        file: String(b.file || ""),
        sourceUrl: "",
        settingsUrl: "",
        cw: Number(b.cw || 280),
        ch: Number(b.ch || 160),
        ew: Number(b.ew || 380),
        eh: Number(b.eh || 280),
        x: Number(b.x || 350),
        y: Number(b.y || 200),
        defOn: !!b.defOn,
        hasSettings: !!b.hasSettings || (Array.isArray(b.settingsSchema) && b.settingsSchema.length > 0),
        settingsSchema: Array.isArray(b.settingsSchema) ? b.settingsSchema : [],
        source: "builtin",
        version: "builtin",
        path: "",
        status: "approved",
        permissions: [],
        auditFlags: [],
        manifestSha256: "",
        qmlSha256: ""
    };
}

function normalizeExternal(w) {
    var g = (w && typeof w.geometry === "object" && w.geometry) ? w.geometry : {};
    var schema = (w && Array.isArray(w.settingsSchema)) ? w.settingsSchema : [];
    var perms = (w && Array.isArray(w.permissions)) ? w.permissions : [];
    var flags = (w && Array.isArray(w.auditFlags)) ? w.auditFlags : [];
    var settingsUrl = String(w.settingsUrl || "");
    return {
        id: String(w.id || ""),
        name: String(w.name || w.id || "Widget"),
        desc: String(w.description || w.desc || ""),
        category: String(w.category || "Utilities"),
        icon: String(w.icon || "sparkles"),
        file: String(w.entry || "Widget.qml"),
        sourceUrl: String(w.sourceUrl || ""),
        settingsUrl: settingsUrl,
        cw: Number(g.cw || 280),
        ch: Number(g.ch || 160),
        ew: Number(g.ew || 380),
        eh: Number(g.eh || 280),
        x: Number(g.x || 350),
        y: Number(g.y || 200),
        defOn: false,
        hasSettings: settingsUrl.length > 0 || schema.length > 0 || perms.length > 0,
        settingsSchema: schema,
        source: String(w.source || "user"),
        version: String(w.version || "1.0.0"),
        path: String(w.path || ""),
        status: String(w.status || "pending"),
        permissions: perms,
        auditFlags: flags,
        manifestSha256: String(w.manifestSha256 || ""),
        qmlSha256: String(w.qmlSha256 || "")
    };
}

function buildBuiltinList(catalogWidgets) {
    var out = [];
    for (var i = 0; i < catalogWidgets.length; i++) {
        out.push(normalizeBuiltin(catalogWidgets[i]));
    }
    return out;
}

function buildApprovedWidgets(builtinList, externalWidgets) {
    var out = [];
    var seen = {};
    var builtinOverrides = {};

    // Index SQLite-backed builtin packages so they replace legacy WidgetCatalog.js entries in-place
    for (var i = 0; i < externalWidgets.length; i++) {
        var w = externalWidgets[i];
        if (w && w.status === "approved" && w.id) {
            if (w.source === "builtin") {
                builtinOverrides[w.id] = w;
            } else if (!seen[w.id]) {
                out.push(w);
                seen[w.id] = true;
            }
        }
    }
    // Emit built-in catalog in canonical order, substituting migrated SQLite packages seamlessly
    for (var j = 0; j < builtinList.length; j++) {
        var b = builtinList[j];
        if (!b || !b.id || seen[b.id]) continue;
        out.push(builtinOverrides[b.id] || b);
        seen[b.id] = true;
    }
    // Any new builtin package not listed in legacy WidgetCatalog.js
    for (var k in builtinOverrides) {
        if (!seen[k]) {
            out.push(builtinOverrides[k]);
            seen[k] = true;
        }
    }
    return out;
}

function buildApprovedExternalWidgets(externalWidgets) {
    var out = [];
    for (var i = 0; i < externalWidgets.length; i++) {
        var w = externalWidgets[i];
        if (w && w.source !== "builtin" && w.status === "approved" && w.id) out.push(w);
    }
    return out;
}

function buildPendingWidgets(externalWidgets) {
    var out = [];
    for (var i = 0; i < externalWidgets.length; i++) {
        var w = externalWidgets[i];
        if (w && (w.status === "pending" || w.status === "needs_review")) {
            out.push(w);
        }
    }
    return out;
}

function buildAllWidgets(builtinList, externalWidgets) {
    var out = [];
    var seen = {};
    var builtinOverrides = {};
    for (var i = 0; i < externalWidgets.length; i++) {
        var ew = externalWidgets[i];
        if (ew && ew.id && ew.source === "builtin") builtinOverrides[ew.id] = ew;
    }
    for (var b = 0; b < builtinList.length; b++) {
        var bi = builtinList[b];
        if (!bi || !bi.id || seen[bi.id]) continue;
        out.push(builtinOverrides[bi.id] || bi);
        seen[bi.id] = true;
    }
    for (var j = 0; j < externalWidgets.length; j++) {
        var w = externalWidgets[j];
        if (w && w.id && !seen[w.id]) {
            out.push(w);
            seen[w.id] = true;
        }
    }
    return out;
}

function buildCategories(catalogCategories, approvedWidgets) {
    var base = catalogCategories.slice();
    // Insert "External" right after "Active" so installed external packages have a dedicated tab
    var activeIdx = base.indexOf("Active");
    if (activeIdx >= 0) base.splice(activeIdx + 1, 0, "External");
    else base.unshift("External");

    var seen = {};
    for (var i = 0; i < base.length; i++) seen[base[i]] = true;
    for (var j = 0; j < approvedWidgets.length; j++) {
        var c = String(approvedWidgets[j].category || "").trim();
        if (c.length > 0 && !seen[c]) {
            base.push(c);
            seen[c] = true;
        }
    }
    return base;
}

function findById(externalWidgets, builtinList, id) {
    var key = String(id || "");
    if (!key) return null;
    for (var i = 0; i < externalWidgets.length; i++) {
        if (externalWidgets[i].id === key) return externalWidgets[i];
    }
    for (var j = 0; j < builtinList.length; j++) {
        if (builtinList[j].id === key) return builtinList[j];
    }
    return null;
}

function checkHasPermission(w, permId) {
    if (!w) return false;
    // Legacy unmigrated built-ins (no manifest/sourceUrl) remain unrestricted
    if (w.source === "builtin" && (!w.sourceUrl || w.sourceUrl.length === 0)) return true;
    if (w.status !== "approved") return false;
    var target = String(permId || "").toLowerCase();
    for (var i = 0; i < w.permissions.length; i++) {
        var p = w.permissions[i];
        if (String(p.id || "").toLowerCase() === target) {
            return p.state === "granted";
        }
    }
    return false;
}

function buildSaveSettingsShell(settingsObj) {
    var keys = Object.keys(settingsObj);
    if (keys.length === 0) return "";
    var cmds = [];
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i];
        if (!isSafeToken(k)) continue;
        var valJson = JSON.stringify(settingsObj[k]);
        if (valJson === undefined) continue;
        cmds.push("\"$BIN\" widget kv-set \"$WID\" settings "
            + "'" + String(k).replace(/'/g, "'\\''") + "' "
            + "'" + String(valJson).replace(/'/g, "'\\''") + "' >/dev/null");
    }
    return cmds.join(" && ");
}

function diffKvDump(prev, next) {
    var prevObj = prev || {};
    var seen = {};
    var changedIds = [];
    var prevKeys = Object.keys(prevObj);
    var nextKeys = Object.keys(next);
    for (var i = 0; i < prevKeys.length; i++) seen[prevKeys[i]] = true;
    for (var j = 0; j < nextKeys.length; j++) seen[nextKeys[j]] = true;
    var allKeys = Object.keys(seen);
    for (var m = 0; m < allKeys.length; m++) {
        var k = allKeys[m];
        if (JSON.stringify(prevObj[k] || null) !== JSON.stringify(next[k] || null)) {
            changedIds.push(k);
        }
    }
    return changedIds;
}
