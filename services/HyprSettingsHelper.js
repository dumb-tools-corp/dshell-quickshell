.pragma library

// Pure Lua serialization/parsing, history coalescing, and hyprctl getoption batch parsing for HyprSettings.qml.

var GETOPTION_BATCH_QUERY =
    "j/getoption general:gaps_in;" +
    "j/getoption general:gaps_out;" +
    "j/getoption general:border_size;" +
    "j/getoption general:layout;" +
    "j/getoption decoration:rounding;" +
    "j/getoption decoration:active_opacity;" +
    "j/getoption decoration:inactive_opacity;" +
    "j/getoption decoration:dim_inactive;" +
    "j/getoption decoration:dim_strength;" +
    "j/getoption decoration:blur:enabled;" +
    "j/getoption decoration:blur:size;" +
    "j/getoption decoration:blur:passes;" +
    "j/getoption animations:enabled;" +
    "j/getoption input:kb_layout;" +
    "j/getoption input:follow_mouse;" +
    "j/getoption input:sensitivity;" +
    "j/getoption input:repeat_rate;" +
    "j/getoption input:repeat_delay;" +
    "j/getoption input:touchpad:natural_scroll;" +
    "j/getoption input:touchpad:tap-to-click";

var LUA_PATH_MAP = {
    "general.gaps_in":               { prop: "gapsIn",            type: "number" },
    "general.gaps_out":              { prop: "gapsOut",           type: "number" },
    "general.border_size":           { prop: "borderSize",        type: "number" },
    "general.layout":                { prop: "layout",            type: "string" },
    "decoration.rounding":           { prop: "rounding",          type: "number" },
    "decoration.active_opacity":     { prop: "activeOpacity",     type: "number" },
    "decoration.inactive_opacity":   { prop: "inactiveOpacity",   type: "number" },
    "decoration.dim_inactive":       { prop: "dimInactive",       type: "bool" },
    "decoration.dim_strength":       { prop: "dimStrength",       type: "number" },
    "decoration.blur.enabled":       { prop: "blurEnabled",       type: "bool" },
    "decoration.blur.size":          { prop: "blurSize",          type: "number" },
    "decoration.blur.passes":        { prop: "blurPasses",        type: "number" },
    "animations.enabled":            { prop: "animationsEnabled", type: "bool" },
    "input.kb_layout":               { prop: "kbLayout",          type: "string" },
    "input.follow_mouse":            { prop: "followMouse",       type: "number" },
    "input.sensitivity":             { prop: "sensitivity",       type: "number" },
    "input.repeat_rate":             { prop: "repeatRate",        type: "number" },
    "input.repeat_delay":            { prop: "repeatDelay",       type: "number" },
    "input.touchpad.natural_scroll": { prop: "naturalScroll",     type: "bool" },
    "input.touchpad.tap_to_click":   { prop: "tapToClick",        type: "bool" }
};

var HYPR_OPTION_SPECS = [
    { opt: "general:gaps_in",                prop: "gapsIn",            type: "number", checkNaN: true },
    { opt: "general:gaps_out",               prop: "gapsOut",           type: "number", checkNaN: true },
    { opt: "general:border_size",            prop: "borderSize",        type: "number" },
    { opt: "general:layout",                 prop: "layout",            type: "string" },
    { opt: "decoration:rounding",            prop: "rounding",          type: "number" },
    { opt: "decoration:active_opacity",      prop: "activeOpacity",     type: "number" },
    { opt: "decoration:inactive_opacity",    prop: "inactiveOpacity",   type: "number" },
    { opt: "decoration:dim_inactive",        prop: "dimInactive",       type: "bool" },
    { opt: "decoration:dim_strength",        prop: "dimStrength",       type: "number" },
    { opt: "decoration:blur:enabled",        prop: "blurEnabled",       type: "bool" },
    { opt: "decoration:blur:size",           prop: "blurSize",          type: "number" },
    { opt: "decoration:blur:passes",         prop: "blurPasses",        type: "number" },
    { opt: "animations:enabled",             prop: "animationsEnabled", type: "bool" },
    { opt: "input:kb_layout",                prop: "kbLayout",          type: "string" },
    { opt: "input:follow_mouse",             prop: "followMouse",       type: "number" },
    { opt: "input:sensitivity",              prop: "sensitivity",       type: "number" },
    { opt: "input:repeat_rate",              prop: "repeatRate",        type: "number" },
    { opt: "input:repeat_delay",             prop: "repeatDelay",       type: "number" },
    { opt: "input:touchpad:natural_scroll",  prop: "naturalScroll",     type: "bool" },
    { opt: "input:touchpad:tap-to-click",    prop: "tapToClick",        type: "bool" }
];

function coerceValue(type, val) {
    if (type === "bool") return !!val;
    if (type === "string") return String(val);
    return Number(val);
}

function coalesceHistory(history, nextId, label, domain, path, oldVal, newVal) {
    if (String(oldVal) === String(newVal)) return { changed: false, history: history, nextId: nextId };
    var list = Array.isArray(history) ? history.slice() : [];
    for (var i = 0; i < list.length; i++) {
        if (list[i].domain === domain && list[i].path === path) {
            var origOld = list[i].oldVal;
            list.splice(i, 1);
            if (String(origOld) === String(newVal)) {
                return { changed: true, history: list, nextId: nextId };
            }
            list.unshift({
                id: nextId,
                label: label,
                domain: domain,
                path: path,
                oldVal: origOld,
                newVal: newVal
            });
            return { changed: true, history: list.slice(0, 40), nextId: nextId + 1 };
        }
    }
    list.unshift({
        id: nextId,
        label: label,
        domain: domain,
        path: path,
        oldVal: oldVal,
        newVal: newVal
    });
    return { changed: true, history: list.slice(0, 40), nextId: nextId + 1 };
}

function luaLiteral(v) {
    if (typeof v === "boolean") return v ? "true" : "false";
    if (typeof v === "number") return Number.isFinite(v) ? String(Math.round(v * 1000) / 1000) : "0";
    return "'" + String(v || "")
        .replace(/\\/g, "\\\\")
        .replace(/'/g, "\\'")
        .replace(/"/g, '\\"')
        .replace(/\r/g, "\\r")
        .replace(/\n/g, "\\n") + "'";
}

function parseLuaValue(raw) {
    var s = String(raw || "").trim();
    if (s === "true") return true;
    if (s === "false") return false;
    if (/^-?\d+(\.\d+)?$/.test(s)) return Number(s);
    if ((s.indexOf("'") === 0 && s.charAt(s.length - 1) === "'")
            || (s.indexOf('"') === 0 && s.charAt(s.length - 1) === '"')) {
        var inner = s.slice(1, -1);
        return inner.replace(/\\(.)/g, function (_, ch) {
            if (ch === "n") return "\n";
            if (ch === "r") return "\r";
            if (ch === "t") return "\t";
            return ch;
        });
    }
    return s;
}

function parseOverridesLua(raw) {
    var parsed = {};
    var lines = String(raw || "").split(/\r?\n/);
    var stack = [];
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim();
        if (!line || line.indexOf("--") === 0) continue;
        if (line.indexOf("hl.config(") === 0 || line === "})" || line === ")") continue;
        var openMatch = line.match(/^([a-zA-Z0-9_]+)\s*=\s*\{\s*$/);
        if (openMatch) {
            stack.push(openMatch[1]);
            continue;
        }
        if (/^\}\s*,?\s*$/.test(line)) {
            if (stack.length > 0) stack.pop();
            continue;
        }
        var kvMatch = line.match(/^([a-zA-Z0-9_]+)\s*=\s*(.+?)\s*,?\s*$/);
        if (kvMatch && stack.length >= 1) {
            var fullKey = stack.concat([kvMatch[1]]).join(".");
            parsed[fullKey] = parseLuaValue(kvMatch[2]);
        }
    }
    return parsed;
}

function isValidLuaPath(path) {
    var parts = String(path || "").split(".");
    if (parts.length !== 2 && parts.length !== 3) return false;
    for (var i = 0; i < parts.length; i++) {
        var seg = parts[i];
        if (!/^[a-zA-Z0-9_]+$/.test(seg)) return false;
        if (seg === "__proto__" || seg === "constructor" || seg === "prototype") return false;
    }
    return true;
}

function buildLuaConfigExpr(path, val) {
    if (!isValidLuaPath(path)) return "";
    var parts = String(path).split(".");
    if (parts.length === 2) {
        return "hl.config({ " + parts[0] + " = { " + parts[1] + " = " + luaLiteral(val) + " } })";
    }
    if (parts.length === 3) {
        return "hl.config({ " + parts[0] + " = { " + parts[1] + " = { " + parts[2] + " = " + luaLiteral(val) + " } } })";
    }
    return "";
}

function formatOverridesLua(overrides) {
    var tree = Object.create(null);
    var keys = Object.keys(overrides || {});
    for (var i = 0; i < keys.length; i++) {
        var p = keys[i];
        if (!isValidLuaPath(p)) continue;
        var val = overrides[p];
        var parts = p.split(".");
        if (parts.length === 2) {
            if (!tree[parts[0]]) tree[parts[0]] = Object.create(null);
            tree[parts[0]][parts[1]] = val;
        } else if (parts.length === 3) {
            if (!tree[parts[0]]) tree[parts[0]] = Object.create(null);
            if (!tree[parts[0]][parts[1]] || typeof tree[parts[0]][parts[1]] !== "object") {
                tree[parts[0]][parts[1]] = Object.create(null);
            }
            tree[parts[0]][parts[1]][parts[2]] = val;
        }
    }

    var lines = [
        "-- Auto-managed by Quickshell System Settings (dshell).",
        "-- Safe overrides layer: your hand-edited conf/*.lua files are untouched.",
        "hl.config({"
    ];
    var secs = Object.keys(tree).sort();
    for (var si = 0; si < secs.length; si++) {
        var s = secs[si];
        lines.push("\t" + s + " = {");
        var sub = tree[s];
        var skeys = Object.keys(sub).sort();
        for (var j = 0; j < skeys.length; j++) {
            var k = skeys[j];
            var v = sub[k];
            if (v !== null && typeof v === "object") {
                lines.push("\t\t" + k + " = {");
                var nkeys = Object.keys(v).sort();
                for (var m = 0; m < nkeys.length; m++) {
                    lines.push("\t\t\t" + nkeys[m] + " = " + luaLiteral(v[nkeys[m]]) + ",");
                }
                lines.push("\t\t},");
            } else {
                lines.push("\t\t" + k + " = " + luaLiteral(v) + ",");
            }
        }
        lines.push("\t},");
    }
    lines.push("})");
    return lines.join("\n") + "\n";
}

function escapeLuaRegex(s) {
    return String(s || "").replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function formatWindowRulesLua(rules) {
    var list = Array.isArray(rules) ? rules : [];
    var lines = [
        "-- Auto-managed by Quickshell System Settings (dshell).",
        "-- Custom per-app Hyprland window rules (hand-edited conf/windowrules.lua is untouched)."
    ];
    for (var i = 0; i < list.length; i++) {
        var r = list[i];
        if (!r || r.enabled === false) continue;
        var cls = String(r.matchClass || "").trim();
        var tit = String(r.matchTitle || "").trim();
        if (!cls && !tit) continue;
        var safeName = String(r.id || ("dshell-rule-" + (i + 1))).replace(/[^a-zA-Z0-9_-]/g, "-");
        lines.push("");
        lines.push("hl.window_rule({");
        lines.push("\tname = " + luaLiteral(safeName) + ",");
        lines.push("\tmatch = {");
        if (cls.length > 0) {
            var expr = (cls.charAt(0) === "^" || cls.indexOf(".*") !== -1) ? cls : ("^(" + escapeLuaRegex(cls) + ")$");
            lines.push("\t\tclass = " + luaLiteral(expr) + ",");
        }
        if (tit.length > 0) {
            var tExpr = (tit.charAt(0) === "^" || tit.indexOf(".*") !== -1) ? tit : (".*" + escapeLuaRegex(tit) + ".*");
            lines.push("\t\ttitle = " + luaLiteral(tExpr) + ",");
        }
        lines.push("\t},");
        if (r.floating) lines.push("\tfloat = true,");
        if (r.center) lines.push("\tcenter = true,");
        if (r.pin) lines.push("\tpin = true,");
        if (r.noBlur) lines.push("\tno_blur = true,");
        var ws = Number(r.workspace) || 0;
        if (ws >= 1 && ws <= 10) lines.push("\tworkspace = " + luaLiteral(String(ws)) + ",");
        var op = Number(r.opacity);
        if (!isNaN(op) && op >= 0.4 && op < 0.995) {
            var opStr = op.toFixed(2) + " " + Math.max(0.35, op - 0.05).toFixed(2);
            lines.push("\topacity = " + luaLiteral(opStr) + ",");
        }
        var rw = Math.round(Number(r.width) || 0);
        var rh = Math.round(Number(r.height) || 0);
        if (rw >= 120 && rh >= 120) {
            lines.push("\tsize = { " + rw + ", " + rh + " },");
        }
        lines.push("})");
    }
    return lines.join("\n") + "\n";
}

function makeWindowRuleEntry(rule, nowMs) {
    return Object.assign({
        id: "dshell-rule-" + nowMs,
        enabled: true,
        matchClass: "",
        matchTitle: "",
        floating: false,
        center: false,
        pin: false,
        noBlur: false,
        workspace: 0,
        opacity: 1.0,
        width: 0,
        height: 0
    }, rule || {});
}

function parseBatchOptions(raw) {
    var s = String(raw || "");
    var d = {};
    var depth = 0;
    var inStr = false;
    var esc = false;
    var start = -1;
    for (var i = 0; i < s.length; i++) {
        var ch = s[i];
        if (inStr) {
            if (esc) { esc = false; continue; }
            if (ch === "\\") { esc = true; continue; }
            if (ch === "\"") inStr = false;
            continue;
        }
        if (ch === "\"") { inStr = true; continue; }
        if (ch === "{") {
            if (depth === 0) start = i;
            depth++;
        } else if (ch === "}") {
            depth--;
            if (depth === 0 && start >= 0) {
                try {
                    var obj = JSON.parse(s.slice(start, i + 1));
                    var opt = String(obj.option || "");
                    if (opt.length > 0) {
                        if (obj.css !== undefined) {
                            d[opt] = Number(String(obj.css).replace(/,/g, " ").trim().split(/\s+/)[0]);
                        } else if (obj.custom !== undefined) {
                            d[opt] = Number(String(obj.custom).replace(/,/g, " ").trim().split(/\s+/)[0]);
                        } else if (obj.bool !== undefined) {
                            d[opt] = !!obj.bool;
                        } else if (obj.float !== undefined) {
                            d[opt] = Number(obj.float);
                        } else if (obj.int !== undefined) {
                            d[opt] = Number(obj.int);
                        } else if (obj.str !== undefined) {
                            d[opt] = String(obj.str);
                        }
                    }
                } catch (e) {}
                start = -1;
            }
        }
    }
    return d;
}
