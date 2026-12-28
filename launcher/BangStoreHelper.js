.pragma library

// Pure helper logic for loading, merging, editing, renaming, and deleting
// launcher !bangs (`data/bangs.json` + `~/.config/quickshell/bangs.json`).
// Supports deletion tombstones ({ bang: "yt", deleted: true }) so bundled bangs
// can be removed without mutating the shipped data/bangs.json file.

var VALID_TYPES = ["url", "cmd", "command", "sh", "shell", "dsearch-filter"];

function normalizeKey(raw) {
    return String(raw || "").trim().replace(/^!+/, "").toLowerCase();
}

function isValidKey(k) {
    return /^[a-z0-9_-]+$/i.test(String(k || ""));
}

function isTombstone(b) {
    if (!b || typeof b !== "object") return false;
    var key = normalizeKey(b.bang);
    return isValidKey(key) && b.deleted === true;
}

function isValidBang(b) {
    if (!b || typeof b !== "object" || b.deleted === true) return false;
    var key = normalizeKey(b.bang);
    return isValidKey(key) && VALID_TYPES.indexOf(String(b.type || "")) >= 0;
}

function sanitizeUserEntries(list) {
    if (!Array.isArray(list)) return [];
    var out = [];
    for (var i = 0; i < list.length; i++) {
        var b = list[i];
        if (isValidBang(b) || isTombstone(b)) out.push(b);
    }
    return out;
}

function _cloneBang(b) {
    var out = {};
    var keys = Object.keys(b || {});
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i];
        if (k === "_origin") continue;
        var v = b[k];
        out[k] = Array.isArray(v) ? v.slice() : v;
    }
    return out;
}

function mergeBangs(bundledList, userList) {
    var merged = [];
    var indexByKey = {};
    var i, b, key;

    if (Array.isArray(bundledList)) {
        for (i = 0; i < bundledList.length; i++) {
            b = bundledList[i];
            if (!isValidBang(b)) continue;
            key = normalizeKey(b.bang);
            if (indexByKey[key] !== undefined) {
                merged[indexByKey[key]] = _cloneBang(b);
            } else {
                indexByKey[key] = merged.length;
                merged.push(_cloneBang(b));
            }
        }
    }

    if (Array.isArray(userList)) {
        for (i = 0; i < userList.length; i++) {
            b = userList[i];
            if (isTombstone(b)) {
                key = normalizeKey(b.bang);
                if (indexByKey[key] !== undefined) {
                    merged[indexByKey[key]] = null;
                    delete indexByKey[key];
                }
                continue;
            }
            if (!isValidBang(b)) continue;
            key = normalizeKey(b.bang);
            if (indexByKey[key] !== undefined) {
                merged[indexByKey[key]] = _cloneBang(b);
            } else {
                indexByKey[key] = merged.length;
                merged.push(_cloneBang(b));
            }
        }
    }

    var active = [];
    for (i = 0; i < merged.length; i++) {
        if (merged[i] !== null) active.push(merged[i]);
    }
    return active;
}

function annotateBangs(bundledList, userList) {
    var bundledMap = {};
    var userMap = {};
    var i, k;

    if (Array.isArray(bundledList)) {
        for (i = 0; i < bundledList.length; i++) {
            if (isValidBang(bundledList[i])) {
                bundledMap[normalizeKey(bundledList[i].bang)] = true;
            }
        }
    }
    if (Array.isArray(userList)) {
        for (i = 0; i < userList.length; i++) {
            if (isValidBang(userList[i])) {
                userMap[normalizeKey(userList[i].bang)] = true;
            }
        }
    }

    var active = mergeBangs(bundledList, userList);
    var out = [];
    for (i = 0; i < active.length; i++) {
        var entry = _cloneBang(active[i]);
        k = normalizeKey(entry.bang);
        if (userMap[k] && bundledMap[k]) entry._origin = "edited";
        else if (userMap[k]) entry._origin = "custom";
        else entry._origin = "bundled";
        out.push(entry);
    }
    return out;
}

function _isBundledKey(bundledList, key) {
    if (!Array.isArray(bundledList)) return false;
    var norm = normalizeKey(key);
    for (var i = 0; i < bundledList.length; i++) {
        if (isValidBang(bundledList[i]) && normalizeKey(bundledList[i].bang) === norm) {
            return true;
        }
    }
    return false;
}

function _normalizeAliases(rawAliases, selfKey) {
    var arr = Array.isArray(rawAliases)
        ? rawAliases
        : String(rawAliases || "").split(/[\s,]+/);
    var seen = {};
    var out = [];
    for (var i = 0; i < arr.length; i++) {
        var a = normalizeKey(arr[i]);
        if (!a || a === selfKey || !isValidKey(a) || seen[a]) continue;
        seen[a] = true;
        out.push(a);
    }
    return out;
}

function upsertBangInUserList(bundledList, userList, originalKey, newEntry) {
    var src = newEntry || {};
    var key = normalizeKey(src.bang);
    if (!key || !isValidKey(key)) {
        return { ok: false, error: "Trigger must contain only letters, numbers, '-' or '_'" };
    }

    var rawType = String(src.type || "").trim().toLowerCase();
    var type = rawType === "command" ? "cmd" : (rawType === "shell" ? "sh" : rawType);
    if (VALID_TYPES.indexOf(type) < 0) {
        return { ok: false, error: "Select a valid bang type" };
    }

    var cleaned = {
        bang: key,
        type: type
    };
    var label = String(src.label || "").trim();
    if (label.length > 0) cleaned.label = label;

    var aliases = _normalizeAliases(src.aliases, key);
    if (aliases.length > 0) cleaned.aliases = aliases;

    var desc = String(src.description || "").trim();
    if (desc.length > 0) cleaned.description = desc;

    if (type === "url") {
        var tpl = String(src.template || "").trim();
        if (tpl.length === 0) {
            return { ok: false, error: "Web URL template is required (use {query} for search text)" };
        }
        cleaned.template = tpl;
        var emptyUrl = String(src.emptyUrl || "").trim();
        if (emptyUrl.length > 0) cleaned.emptyUrl = emptyUrl;
    } else if (type === "cmd") {
        var cmd = String(src.cmd || "").trim();
        if (cmd.length === 0) {
            return { ok: false, error: "Command is required" };
        }
        cleaned.cmd = cmd;
        if (src.confirm) cleaned.confirm = true;
    } else if (type === "dsearch-filter") {
        var flt = String(src.filter || "").trim();
        if (flt.length === 0) {
            return { ok: false, error: "dsearch filter is required (e.g. type:pdf)" };
        }
        cleaned.filter = flt;
    }

    var orig = normalizeKey(originalKey);
    var nextList = [];
    var existing = sanitizeUserEntries(userList);
    for (var i = 0; i < existing.length; i++) {
        var cur = existing[i];
        var ck = normalizeKey(cur.bang);
        if (ck === key || (orig && ck === orig)) continue;
        nextList.push(_cloneBang(cur));
    }

    if (orig && orig !== key && _isBundledKey(bundledList, orig)) {
        nextList.push({ bang: orig, deleted: true });
    }

    nextList.push(cleaned);
    return { ok: true, userList: nextList };
}

function deleteBangInUserList(bundledList, userList, key) {
    var norm = normalizeKey(key);
    var nextList = [];
    var existing = sanitizeUserEntries(userList);
    for (var i = 0; i < existing.length; i++) {
        var cur = existing[i];
        if (normalizeKey(cur.bang) === norm) continue;
        nextList.push(_cloneBang(cur));
    }
    if (norm && _isBundledKey(bundledList, norm)) {
        nextList.push({ bang: norm, deleted: true });
    }
    return nextList;
}
