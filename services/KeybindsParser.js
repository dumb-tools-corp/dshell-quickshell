.pragma library
.import "KeybindsCategorizer.js" as Cat

// Pure Lua parsing/serialization, modifier decoding, conflict detection, and bind rebuilding for Keybinds.qml.

function escapeLua(s) {
    return String(s || "")
        .replace(/\\/g, "\\\\")
        .replace(/"/g, '\\"')
        .replace(/\r/g, "\\r")
        .replace(/\n/g, "\\n")
        .replace(/\t/g, "\\t");
}

function unescapeLua(s) {
    return String(s || "").replace(/\\(.)/g, function (_, ch) {
        if (ch === "n") return "\n";
        if (ch === "r") return "\r";
        if (ch === "t") return "\t";
        return ch;
    });
}

function decodeModmask(mask) {
    var m = Number(mask) || 0;
    var mods = [];
    if (m & 64) mods.push("SUPER");
    if (m & 4)  mods.push("CTRL");
    if (m & 8)  mods.push("ALT");
    if (m & 1)  mods.push("SHIFT");
    if (m & 32) mods.push("MOD3");
    if (m & 128) mods.push("MOD5");
    return mods;
}

function canonicalModName(tok) {
    var u = String(tok || "").trim().toUpperCase();
    if (u === "SUPER" || u === "MOD4" || u === "META" || u === "WIN" || u === "LOGO") return "SUPER";
    if (u === "CTRL" || u === "CONTROL") return "CTRL";
    if (u === "ALT" || u === "MOD1") return "ALT";
    if (u === "SHIFT") return "SHIFT";
    if (u === "MOD3") return "MOD3";
    if (u === "MOD5") return "MOD5";
    return "";
}

function canonicalComboKey(mods, rawKey) {
    var order = ["SUPER", "CTRL", "ALT", "SHIFT", "MOD3", "MOD5"];
    var seen = {};
    for (var i = 0; i < mods.length; i++) {
        var cm = canonicalModName(mods[i]);
        if (cm) seen[cm] = true;
    }
    var sorted = [];
    for (var j = 0; j < order.length; j++) {
        if (seen[order[j]]) sorted.push(order[j]);
    }
    var normKey = String(rawKey || "").trim().toUpperCase();
    if (normKey) sorted.push(normKey);
    return sorted.join("+");
}

function canonicalFromComboString(comboStr) {
    var parts = String(comboStr || "").split("+")
        .map(function (s) { return s.trim(); })
        .filter(function (s) { return s.length > 0; });
    var mods = [];
    var mainKey = "";
    for (var i = 0; i < parts.length; i++) {
        var cm = canonicalModName(parts[i]);
        if (cm) mods.push(cm);
        else mainKey = parts[i];
    }
    return canonicalComboKey(mods, mainKey);
}

function parseCustomLua(rawText) {
    var lines = String(rawText || "").split(/\r?\n/);
    var customs = [];
    var lastComment = "";
    for (var i = 0; i < lines.length; i++) {
        var s = lines[i].trim();
        if (!s) {
            lastComment = "";
            continue;
        }
        if (s.indexOf("--") === 0) {
            var txt = s.replace(/^-+/, "").trim();
            if (txt && txt.indexOf("Auto-managed") !== 0 && txt.indexOf("Safe custom") !== 0) {
                lastComment = txt;
            }
            continue;
        }
        var m = s.match(/^hl\.bind\(\s*"((?:[^"\\]|\\.)*)"\s*,\s*hl\.dsp\.exec_cmd\(\s*"((?:[^"\\]|\\.)*)"\s*\)\s*\)$/);
        if (m) {
            var combo = unescapeLua(m[1]).trim();
            var cmd = unescapeLua(m[2]).trim();
            customs.push({
                combo: combo,
                cmd: cmd,
                desc: lastComment || cmd
            });
        }
        lastComment = "";
    }
    return customs;
}

function rebuildBinds(rawLiveBinds, customBinds) {
    var live = Array.isArray(rawLiveBinds) ? rawLiveBinds : [];
    var customs = Array.isArray(customBinds) ? customBinds : [];

    var customByCanon = {};
    for (var i = 0; i < customs.length; i++) {
        var c = customs[i];
        if (!c || !c.combo) continue;
        var ck = canonicalFromComboString(c.combo);
        if (ck) customByCanon[ck] = c;
    }

    var items = [];
    var matchedCustomKeys = {};
    for (var li = 0; li < live.length; li++) {
        var b = live[li];
        if (!b) continue;
        var rawKey = String(b.key || "").trim();
        if (!rawKey && !b.keycode) continue;
        var keyStr = rawKey || ("code:" + b.keycode);
        var mods = decodeModmask(b.modmask);
        var prettyKey = Cat.prettyKeyName(keyStr);
        var keys = mods.concat(prettyKey ? [prettyKey] : []);
        var combo = keys.join(" + ");
        var submap = String(b.submap || "").trim();
        var isRelease = !!b.release;
        var isLocked = !!b.locked;
        var isMouse = !!b.mouse || keyStr.indexOf("mouse") === 0;
        var canonCombo = canonicalComboKey(mods, keyStr);
        var conflictKey = submap.toUpperCase() + "|" + canonCombo + "|" + (isRelease ? "R" : "P");

        var cust = (!submap && !isRelease) ? customByCanon[canonCombo] : null;
        var desc = "";
        var category = "";
        var raw = String(b.dispatcher || "") + (b.arg ? (" " + String(b.arg)) : "");
        var isCustom = false;

        if (cust) {
            isCustom = true;
            matchedCustomKeys[canonCombo] = true;
            desc = cust.desc || cust.cmd;
            raw = cust.cmd;
            category = "Custom";
        } else {
            var catInfo = Cat.categorizeLiveBind(b);
            desc = catInfo.desc;
            category = catInfo.category;
        }

        if (submap) {
            desc = "[" + submap + "] " + desc;
        }

        items.push({
            combo: combo,
            keys: keys,
            desc: desc,
            raw: raw,
            category: category,
            custom: isCustom,
            locked: isLocked,
            release: isRelease,
            mouse: isMouse,
            submap: submap,
            dispatcher: String(b.dispatcher || ""),
            arg: String(b.arg || ""),
            rawKey: keyStr,
            modmask: Number(b.modmask) || 0,
            conflictKey: conflictKey,
            conflict: false
        });
    }

    for (var ci = 0; ci < customs.length; ci++) {
        var ce = customs[ci];
        if (!ce || !ce.combo) continue;
        var cck = canonicalFromComboString(ce.combo);
        if (!cck || matchedCustomKeys[cck]) continue;
        var ckeys = ce.combo.split("+")
            .map(function (s) { return s.trim(); })
            .filter(function (s) { return s.length > 0; });
        items.push({
            combo: ckeys.join(" + "),
            keys: ckeys,
            desc: ce.desc || ce.cmd,
            raw: ce.cmd,
            category: "Custom",
            custom: true,
            locked: false,
            release: false,
            mouse: false,
            submap: "",
            dispatcher: "exec",
            arg: ce.cmd,
            rawKey: ckeys.length > 0 ? ckeys[ckeys.length - 1] : "",
            modmask: 0,
            conflictKey: "|" + cck + "|P",
            conflict: false
        });
    }

    var counts = {};
    for (var k1 = 0; k1 < items.length; k1++) {
        var keyC = items[k1].conflictKey;
        counts[keyC] = (counts[keyC] || 0) + 1;
    }
    var conflicts = 0;
    for (var k2 = 0; k2 < items.length; k2++) {
        var isC = (counts[items[k2].conflictKey] || 0) > 1;
        items[k2].conflict = isC;
        if (isC) conflicts++;
    }

    var wsGroups = {};
    for (var wi = 0; wi < items.length; wi++) {
        var it = items[wi];
        if (it.category === "Workspaces" && !it.conflict && !it.custom && !it.submap && /^[0-9]$/.test(it.rawKey)) {
            var gk = it.modmask + "|" + it.dispatcher;
            if (!wsGroups[gk]) wsGroups[gk] = [];
            wsGroups[gk].push(wi);
        }
    }
    var collapsedIndices = {};
    var collapsedEntries = [];
    var gKeys = Object.keys(wsGroups);
    for (var g = 0; g < gKeys.length; g++) {
        var idxs = wsGroups[gKeys[g]];
        if (idxs.length === 10) {
            var sample = items[idxs[0]];
            var gMods = decodeModmask(sample.modmask);
            var gOutKeys = gMods.concat(["1..0"]);
            var isMove = sample.dispatcher.toLowerCase().indexOf("move") >= 0;
            for (var kk = 0; kk < idxs.length; kk++) collapsedIndices[idxs[kk]] = true;
            collapsedEntries.push({
                insertAt: idxs[0],
                entry: {
                    combo: gOutKeys.join(" + "),
                    keys: gOutKeys,
                    desc: isMove ? "Move Window to Workspace 1–10" : "Switch to Workspace 1–10",
                    raw: (isMove ? "movetoworkspace" : "workspace") + " 1..10",
                    category: "Workspaces",
                    custom: false,
                    conflict: false,
                    locked: sample.locked,
                    release: sample.release,
                    mouse: false,
                    submap: "",
                    dispatcher: sample.dispatcher,
                    arg: "1..10"
                }
            });
        }
    }

    var finalBinds = [];
    var insertMap = {};
    for (var ceIdx = 0; ceIdx < collapsedEntries.length; ceIdx++) {
        insertMap[collapsedEntries[ceIdx].insertAt] = collapsedEntries[ceIdx].entry;
    }
    for (var fi = 0; fi < items.length; fi++) {
        if (insertMap[fi]) finalBinds.push(insertMap[fi]);
        if (collapsedIndices[fi]) continue;
        finalBinds.push(items[fi]);
    }

    return { binds: finalBinds, conflictCount: conflicts };
}

function formatCustomBindsLua(list) {
    var lines = [
        "-- Auto-managed by Quickshell System Settings (dshell).",
        "-- Safe custom keybinds layer: conf/keymaps.lua is never modified."
    ];
    for (var i = 0; i < list.length; i++) {
        var b = list[i];
        if (!b || !b.combo || !b.cmd) continue;
        if (b.desc) lines.push("-- " + String(b.desc).replace(/[\r\n]+/g, " "));
        lines.push('hl.bind("' + escapeLua(b.combo) + '", hl.dsp.exec_cmd("' + escapeLua(b.cmd) + '"))');
    }
    return lines.join("\n") + "\n";
}
