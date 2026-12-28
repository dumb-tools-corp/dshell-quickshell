.pragma library

// Pure Lua serialization/parsing, history coalescing, and hyprctl getoption batch parsing for HyprSettings.qml.

var GETOPTION_BATCH_QUERY =
    "j/getoption general:gaps_in;" +
    "j/getoption general:gaps_out;" +
    "j/getoption general:border_size;" +
    "j/getoption general:layout;" +
    "j/getoption general:resize_on_border;" +
    "j/getoption general:allow_tearing;" +
    "j/getoption dwindle:force_split;" +
    "j/getoption dwindle:preserve_split;" +
    "j/getoption dwindle:smart_split;" +
    "j/getoption dwindle:smart_resizing;" +
    "j/getoption dwindle:default_split_ratio;" +
    "j/getoption dwindle:use_active_for_splits;" +
    "j/getoption dwindle:split_width_multiplier;" +
    "j/getoption dwindle:precise_mouse_move;" +
    "j/getoption master:orientation;" +
    "j/getoption master:mfact;" +
    "j/getoption master:new_status;" +
    "j/getoption master:new_on_top;" +
    "j/getoption master:focus_master_on_close;" +
    "j/getoption master:smart_resizing;" +
    "j/getoption master:always_keep_position;" +
    "j/getoption master:allow_small_split;" +
    "j/getoption master:slave_count_for_center_master;" +
    "j/getoption scrolling:column_width;" +
    "j/getoption scrolling:direction;" +
    "j/getoption scrolling:fullscreen_on_one_column;" +
    "j/getoption scrolling:focus_fit_method;" +
    "j/getoption scrolling:follow_focus;" +
    "j/getoption scrolling:follow_min_visible;" +
    "j/getoption scrolling:wrap_focus;" +
    "j/getoption scrolling:wrap_swapcol;" +
    "j/getoption scrolling:explicit_column_widths;" +
    "j/getoption decoration:rounding;" +
    "j/getoption decoration:active_opacity;" +
    "j/getoption decoration:inactive_opacity;" +
    "j/getoption decoration:fullscreen_opacity;" +
    "j/getoption decoration:dim_inactive;" +
    "j/getoption decoration:dim_strength;" +
    "j/getoption decoration:blur:enabled;" +
    "j/getoption decoration:blur:size;" +
    "j/getoption decoration:blur:passes;" +
    "j/getoption decoration:blur:vibrancy;" +
    "j/getoption decoration:blur:xray;" +
    "j/getoption decoration:shadow:enabled;" +
    "j/getoption decoration:shadow:range;" +
    "j/getoption decoration:shadow:render_power;" +
    "j/getoption animations:enabled;" +
    "j/getoption input:kb_layout;" +
    "j/getoption input:kb_options;" +
    "j/getoption input:follow_mouse;" +
    "j/getoption input:mouse_refocus;" +
    "j/getoption input:numlock_by_default;" +
    "j/getoption input:sensitivity;" +
    "j/getoption input:accel_profile;" +
    "j/getoption input:scroll_factor;" +
    "j/getoption input:repeat_rate;" +
    "j/getoption input:repeat_delay;" +
    "j/getoption input:left_handed;" +
    "j/getoption input:natural_scroll;" +
    "j/getoption input:touchpad:natural_scroll;" +
    "j/getoption input:touchpad:tap-to-click;" +
    "j/getoption input:touchpad:disable_while_typing;" +
    "j/getoption input:touchpad:drag_lock;" +
    "j/getoption input:touchpad:scroll_factor;" +
    "j/getoption cursor:zoom_factor;" +
    "j/getoption cursor:inactive_timeout;" +
    "j/getoption cursor:no_warps;" +
    "j/getoption misc:vrr;" +
    "j/getoption misc:vfr;" +
    "j/getoption misc:disable_hyprland_logo;" +
    "j/getoption misc:focus_on_activate;" +
    "j/getoption misc:mouse_move_enables_dpms;" +
    "j/getoption misc:key_press_enables_dpms;" +
    "j/getoption xwayland:force_zero_scaling";

var LUA_PATH_MAP = {
    "general.gaps_in":                     { prop: "gapsIn",             type: "number" },
    "general.gaps_out":                    { prop: "gapsOut",            type: "number" },
    "general.border_size":                 { prop: "borderSize",         type: "number" },
    "general.layout":                      { prop: "layout",             type: "string" },
    "general.resize_on_border":            { prop: "resizeOnBorder",     type: "bool" },
    "general.allow_tearing":               { prop: "allowTearing",       type: "bool" },
    "dwindle.pseudotile":                  { prop: "dwindlePseudotile",  type: "bool" },
    "dwindle.force_split":                 { prop: "dwindleForceSplit",  type: "number" },
    "dwindle.preserve_split":              { prop: "dwindlePreserveSplit", type: "bool" },
    "dwindle.smart_split":                 { prop: "dwindleSmartSplit",  type: "bool" },
    "dwindle.smart_resizing":              { prop: "dwindleSmartResizing", type: "bool" },
    "dwindle.default_split_ratio":         { prop: "dwindleDefaultSplitRatio", type: "number" },
    "dwindle.use_active_for_splits":       { prop: "dwindleUseActiveForSplits", type: "bool" },
    "dwindle.split_width_multiplier":      { prop: "dwindleSplitWidthMultiplier", type: "number" },
    "dwindle.precise_mouse_move":          { prop: "dwindlePreciseMouseMove", type: "bool" },
    "master.orientation":                  { prop: "masterOrientation",  type: "string" },
    "master.mfact":                        { prop: "masterMfact",        type: "number" },
    "master.new_status":                   { prop: "masterNewStatus",    type: "string" },
    "master.new_on_top":                   { prop: "masterNewOnTop",     type: "bool" },
    "master.focus_master_on_close":        { prop: "masterFocusMasterOnClose", type: "bool" },
    "master.smart_resizing":               { prop: "masterSmartResizing", type: "bool" },
    "master.always_keep_position":         { prop: "masterAlwaysKeepPosition", type: "bool" },
    "master.allow_small_split":            { prop: "masterAllowSmallSplit", type: "bool" },
    "master.slave_count_for_center_master":{ prop: "masterSlaveCountForCenter", type: "number" },
    "scrolling.column_width":              { prop: "scrollingColumnWidth", type: "number" },
    "scrolling.direction":                 { prop: "scrollingDirection", type: "string" },
    "scrolling.fullscreen_on_one_column":  { prop: "scrollingFullscreenOnOneColumn", type: "bool" },
    "scrolling.focus_fit_method":          { prop: "scrollingFocusFitMethod", type: "number" },
    "scrolling.follow_focus":              { prop: "scrollingFollowFocus", type: "number" },
    "scrolling.follow_min_visible":        { prop: "scrollingFollowMinVisible", type: "number" },
    "scrolling.wrap_focus":                { prop: "scrollingWrapFocus", type: "bool" },
    "scrolling.wrap_swapcol":              { prop: "scrollingWrapSwapcol", type: "bool" },
    "scrolling.explicit_column_widths":    { prop: "scrollingExplicitColumnWidths", type: "string" },
    "decoration.rounding":                 { prop: "rounding",           type: "number" },
    "decoration.active_opacity":           { prop: "activeOpacity",      type: "number" },
    "decoration.inactive_opacity":         { prop: "inactiveOpacity",    type: "number" },
    "decoration.fullscreen_opacity":       { prop: "fullscreenOpacity",  type: "number" },
    "decoration.dim_inactive":             { prop: "dimInactive",        type: "bool" },
    "decoration.dim_strength":             { prop: "dimStrength",        type: "number" },
    "decoration.blur.enabled":             { prop: "blurEnabled",        type: "bool" },
    "decoration.blur.size":                { prop: "blurSize",           type: "number" },
    "decoration.blur.passes":              { prop: "blurPasses",         type: "number" },
    "decoration.blur.vibrancy":            { prop: "blurVibrancy",       type: "number" },
    "decoration.blur.xray":                { prop: "blurXray",           type: "bool" },
    "decoration.shadow.enabled":           { prop: "shadowEnabled",      type: "bool" },
    "decoration.shadow.range":             { prop: "shadowRange",        type: "number" },
    "decoration.shadow.render_power":      { prop: "shadowRenderPower",  type: "number" },
    "animations.enabled":                  { prop: "animationsEnabled",  type: "bool" },
    "input.kb_layout":                     { prop: "kbLayout",           type: "string" },
    "input.kb_options":                    { prop: "kbOptions",          type: "string" },
    "input.follow_mouse":                  { prop: "followMouse",        type: "number" },
    "input.mouse_refocus":                 { prop: "mouseRefocus",       type: "bool" },
    "input.numlock_by_default":            { prop: "numlockByDefault",   type: "bool" },
    "input.sensitivity":                   { prop: "sensitivity",        type: "number" },
    "input.accel_profile":                 { prop: "accelProfile",       type: "string" },
    "input.scroll_factor":                 { prop: "scrollFactor",       type: "number" },
    "input.repeat_rate":                   { prop: "repeatRate",         type: "number" },
    "input.repeat_delay":                  { prop: "repeatDelay",        type: "number" },
    "input.left_handed":                   { prop: "leftHanded",         type: "bool" },
    "input.natural_scroll":                { prop: "mouseNaturalScroll", type: "bool" },
    "input.touchpad.natural_scroll":       { prop: "naturalScroll",      type: "bool" },
    "input.touchpad.tap_to_click":         { prop: "tapToClick",         type: "bool" },
    "input.touchpad.disable_while_typing": { prop: "disableWhileTyping", type: "bool" },
    "input.touchpad.drag_lock":            { prop: "dragLock",           type: "bool" },
    "input.touchpad.scroll_factor":        { prop: "touchpadScrollFactor", type: "number" },
    "cursor.zoom_factor":                  { prop: "cursorZoomFactor",   type: "number" },
    "cursor.inactive_timeout":             { prop: "cursorInactiveTimeout", type: "number" },
    "cursor.no_warps":                     { prop: "cursorNoWarps",      type: "bool" },
    "misc.vrr":                            { prop: "miscVrr",            type: "number" },
    "misc.vfr":                            { prop: "miscVfr",            type: "bool" },
    "misc.disable_hyprland_logo":          { prop: "disableHyprlandLogo", type: "bool" },
    "misc.focus_on_activate":              { prop: "focusOnActivate",    type: "bool" },
    "misc.mouse_move_enables_dpms":        { prop: "mouseMoveEnablesDpms", type: "bool" },
    "misc.key_press_enables_dpms":         { prop: "keyPressEnablesDpms", type: "bool" },
    "xwayland.force_zero_scaling":         { prop: "xwaylandForceZeroScaling", type: "bool" }
};

var HYPR_OPTION_SPECS = [
    { opt: "general:gaps_in",                      prop: "gapsIn",                 type: "number", checkNaN: true },
    { opt: "general:gaps_out",                     prop: "gapsOut",                type: "number", checkNaN: true },
    { opt: "general:border_size",                  prop: "borderSize",             type: "number" },
    { opt: "general:layout",                       prop: "layout",                 type: "string" },
    { opt: "general:resize_on_border",             prop: "resizeOnBorder",         type: "bool" },
    { opt: "general:allow_tearing",                prop: "allowTearing",           type: "bool" },
    { opt: "dwindle:force_split",                  prop: "dwindleForceSplit",      type: "number" },
    { opt: "dwindle:preserve_split",               prop: "dwindlePreserveSplit",   type: "bool" },
    { opt: "dwindle:smart_split",                  prop: "dwindleSmartSplit",      type: "bool" },
    { opt: "dwindle:smart_resizing",               prop: "dwindleSmartResizing",   type: "bool" },
    { opt: "dwindle:default_split_ratio",          prop: "dwindleDefaultSplitRatio", type: "number" },
    { opt: "dwindle:use_active_for_splits",        prop: "dwindleUseActiveForSplits", type: "bool" },
    { opt: "dwindle:split_width_multiplier",       prop: "dwindleSplitWidthMultiplier", type: "number" },
    { opt: "dwindle:precise_mouse_move",           prop: "dwindlePreciseMouseMove", type: "bool" },
    { opt: "master:orientation",                   prop: "masterOrientation",      type: "string" },
    { opt: "master:mfact",                         prop: "masterMfact",            type: "number" },
    { opt: "master:new_status",                    prop: "masterNewStatus",        type: "string" },
    { opt: "master:new_on_top",                    prop: "masterNewOnTop",         type: "bool" },
    { opt: "master:focus_master_on_close",         prop: "masterFocusMasterOnClose", type: "bool" },
    { opt: "master:smart_resizing",                prop: "masterSmartResizing",    type: "bool" },
    { opt: "master:always_keep_position",          prop: "masterAlwaysKeepPosition", type: "bool" },
    { opt: "master:allow_small_split",             prop: "masterAllowSmallSplit",  type: "bool" },
    { opt: "master:slave_count_for_center_master", prop: "masterSlaveCountForCenter", type: "number" },
    { opt: "scrolling:column_width",               prop: "scrollingColumnWidth",   type: "number" },
    { opt: "scrolling:direction",                  prop: "scrollingDirection",     type: "string" },
    { opt: "scrolling:fullscreen_on_one_column",   prop: "scrollingFullscreenOnOneColumn", type: "bool" },
    { opt: "scrolling:focus_fit_method",           prop: "scrollingFocusFitMethod", type: "number" },
    { opt: "scrolling:follow_focus",               prop: "scrollingFollowFocus",   type: "number" },
    { opt: "scrolling:follow_min_visible",         prop: "scrollingFollowMinVisible", type: "number" },
    { opt: "scrolling:wrap_focus",                 prop: "scrollingWrapFocus",     type: "bool" },
    { opt: "scrolling:wrap_swapcol",               prop: "scrollingWrapSwapcol",   type: "bool" },
    { opt: "scrolling:explicit_column_widths",     prop: "scrollingExplicitColumnWidths", type: "string" },
    { opt: "decoration:rounding",                  prop: "rounding",               type: "number" },
    { opt: "decoration:active_opacity",            prop: "activeOpacity",          type: "number" },
    { opt: "decoration:inactive_opacity",          prop: "inactiveOpacity",        type: "number" },
    { opt: "decoration:fullscreen_opacity",        prop: "fullscreenOpacity",      type: "number" },
    { opt: "decoration:dim_inactive",              prop: "dimInactive",            type: "bool" },
    { opt: "decoration:dim_strength",              prop: "dimStrength",            type: "number" },
    { opt: "decoration:blur:enabled",              prop: "blurEnabled",            type: "bool" },
    { opt: "decoration:blur:size",                 prop: "blurSize",               type: "number" },
    { opt: "decoration:blur:passes",               prop: "blurPasses",             type: "number" },
    { opt: "decoration:blur:vibrancy",             prop: "blurVibrancy",           type: "number" },
    { opt: "decoration:blur:xray",                 prop: "blurXray",               type: "bool" },
    { opt: "decoration:shadow:enabled",            prop: "shadowEnabled",          type: "bool" },
    { opt: "decoration:shadow:range",              prop: "shadowRange",            type: "number" },
    { opt: "decoration:shadow:render_power",       prop: "shadowRenderPower",      type: "number" },
    { opt: "animations:enabled",                   prop: "animationsEnabled",      type: "bool" },
    { opt: "input:kb_layout",                      prop: "kbLayout",               type: "string" },
    { opt: "input:kb_options",                     prop: "kbOptions",              type: "string" },
    { opt: "input:follow_mouse",                   prop: "followMouse",            type: "number" },
    { opt: "input:mouse_refocus",                  prop: "mouseRefocus",           type: "bool" },
    { opt: "input:numlock_by_default",             prop: "numlockByDefault",       type: "bool" },
    { opt: "input:sensitivity",                    prop: "sensitivity",            type: "number" },
    { opt: "input:accel_profile",                  prop: "accelProfile",           type: "string" },
    { opt: "input:scroll_factor",                  prop: "scrollFactor",           type: "number" },
    { opt: "input:repeat_rate",                    prop: "repeatRate",             type: "number" },
    { opt: "input:repeat_delay",                   prop: "repeatDelay",            type: "number" },
    { opt: "input:left_handed",                    prop: "leftHanded",             type: "bool" },
    { opt: "input:natural_scroll",                 prop: "mouseNaturalScroll",     type: "bool" },
    { opt: "input:touchpad:natural_scroll",        prop: "naturalScroll",          type: "bool" },
    { opt: "input:touchpad:tap-to-click",          prop: "tapToClick",             type: "bool" },
    { opt: "input:touchpad:disable_while_typing",  prop: "disableWhileTyping",     type: "bool" },
    { opt: "input:touchpad:drag_lock",             prop: "dragLock",               type: "bool" },
    { opt: "input:touchpad:scroll_factor",         prop: "touchpadScrollFactor",   type: "number" },
    { opt: "cursor:zoom_factor",                   prop: "cursorZoomFactor",       type: "number" },
    { opt: "cursor:inactive_timeout",              prop: "cursorInactiveTimeout",  type: "number" },
    { opt: "cursor:no_warps",                      prop: "cursorNoWarps",          type: "bool" },
    { opt: "misc:vrr",                             prop: "miscVrr",                type: "number" },
    { opt: "misc:vfr",                             prop: "miscVfr",                type: "bool" },
    { opt: "misc:disable_hyprland_logo",           prop: "disableHyprlandLogo",    type: "bool" },
    { opt: "misc:focus_on_activate",               prop: "focusOnActivate",        type: "bool" },
    { opt: "misc:mouse_move_enables_dpms",         prop: "mouseMoveEnablesDpms",   type: "bool" },
    { opt: "misc:key_press_enables_dpms",          prop: "keyPressEnablesDpms",    type: "bool" },
    { opt: "xwayland:force_zero_scaling",          prop: "xwaylandForceZeroScaling", type: "bool" }
];

function coerceValue(type, val) {
    if (type === "bool") return !!val;
    if (type === "string") return String(val);
    return Number(val);
}

// ---- Window border color helpers ----
function parseHexColor(raw) {
    var s = String(raw === undefined || raw === null ? "" : raw).trim().toLowerCase();
    if (s.indexOf("0x") === 0) s = s.slice(2);
    if (s.charAt(0) === "#") s = s.slice(1);
    if (/^[0-9a-f]{3}$/.test(s)) {
        s = s.charAt(0) + s.charAt(0) + s.charAt(1) + s.charAt(1) + s.charAt(2) + s.charAt(2);
    } else if (/^[0-9a-f]{4}$/.test(s)) {
        s = s.charAt(1) + s.charAt(1) + s.charAt(2) + s.charAt(2) + s.charAt(3) + s.charAt(3);
    } else if (/^[0-9a-f]{8}$/.test(s)) {
        s = s.slice(2);
    }
    if (!/^[0-9a-f]{6}$/.test(s)) return null;
    return {
        r: parseInt(s.slice(0, 2), 16),
        g: parseInt(s.slice(2, 4), 16),
        b: parseInt(s.slice(4, 6), 16),
        hex: "#" + s
    };
}

function normalizeHexColor(raw, fallback) {
    var p = parseHexColor(raw);
    if (p) return p.hex;
    var f = parseHexColor(fallback);
    return f ? f.hex : "#7d8e82";
}

function rgbToHex(r, g, b) {
    function h2(v) {
        var n = Math.max(0, Math.min(255, Math.round(Number(v) || 0)));
        return (n < 16 ? "0" : "") + n.toString(16);
    }
    return "#" + h2(r) + h2(g) + h2(b);
}

function hyprColorFromHex(raw, alpha) {
    var p = parseHexColor(raw);
    if (!p) return "0xff7d8e82";
    var a = (alpha === undefined) ? 255 : Math.max(0, Math.min(255, Math.round(Number(alpha))));
    var ah = (a < 16 ? "0" : "") + a.toString(16);
    return "0x" + ah + p.hex.slice(1);
}

function dimHexColor(raw, factor) {
    var p = parseHexColor(raw);
    if (!p) return "#0a0a0a";
    var f = Number(factor);
    if (isNaN(f)) f = 0.45;
    f = Math.max(0, Math.min(1, f));
    return rgbToHex(p.r * f, p.g * f, p.b * f);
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

function _luaKeyIdent(seg) {
    return /^[a-zA-Z_][a-zA-Z0-9_]*$/.test(seg) ? seg : ("[" + luaLiteral(seg) + "]");
}

function parseOverridesLua(raw) {
    var parsed = {};
    var lines = String(raw || "").split(/\r?\n/);
    var stack = [];
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim();
        if (!line || line.indexOf("--") === 0) continue;
        if (line.indexOf("hl.config(") === 0 || line === "})" || line === ")") continue;
        var openMatch = line.match(/^(?:\[['"]([^'"]+)['"]\]|([a-zA-Z0-9_]+))\s*=\s*\{\s*$/);
        if (openMatch) {
            stack.push(openMatch[1] || openMatch[2]);
            continue;
        }
        if (/^\}\s*,?\s*$/.test(line)) {
            if (stack.length > 0) stack.pop();
            continue;
        }
        var kvMatch = line.match(/^(?:\[['"]([^'"]+)['"]\]|([a-zA-Z0-9_]+))\s*=\s*(.+?)\s*,?\s*$/);
        if (kvMatch && stack.length >= 1) {
            var fullKey = stack.concat([kvMatch[1] || kvMatch[2]]).join(".");
            parsed[fullKey] = parseLuaValue(kvMatch[3]);
        }
    }
    return parsed;
}

function isValidLuaPath(path) {
    var parts = String(path || "").split(".");
    if (parts.length < 2 || parts.length > 4) return false;
    for (var i = 0; i < parts.length; i++) {
        var seg = parts[i];
        if (!/^[a-zA-Z0-9_-]+$/.test(seg)) return false;
        if (seg === "__proto__" || seg === "constructor" || seg === "prototype") return false;
    }
    return true;
}

function buildLuaConfigExpr(path, val) {
    if (!isValidLuaPath(path)) return "";
    var parts = String(path).split(".");
    var inner = luaLiteral(val);
    for (var i = parts.length - 1; i >= 0; i--) {
        inner = "{ " + _luaKeyIdent(parts[i]) + " = " + inner + " }";
    }
    return "hl.config(" + inner + ")";
}

function _emitLuaTree(node, indent, lines) {
    var keys = Object.keys(node).sort();
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i];
        var v = node[k];
        if (v !== null && typeof v === "object" && !Array.isArray(v)) {
            lines.push(indent + _luaKeyIdent(k) + " = {");
            _emitLuaTree(v, indent + "\t", lines);
            lines.push(indent + "},");
        } else {
            lines.push(indent + _luaKeyIdent(k) + " = " + luaLiteral(v) + ",");
        }
    }
}

function formatOverridesLua(overrides) {
    var tree = Object.create(null);
    var keys = Object.keys(overrides || {});
    for (var i = 0; i < keys.length; i++) {
        var p = keys[i];
        if (!isValidLuaPath(p)) continue;
        var val = overrides[p];
        var parts = p.split(".");
        var cur = tree;
        for (var j = 0; j < parts.length - 1; j++) {
            var seg = parts[j];
            if (!cur[seg] || typeof cur[seg] !== "object") cur[seg] = Object.create(null);
            cur = cur[seg];
        }
        cur[parts[parts.length - 1]] = val;
    }

    var lines = [
        "-- Auto-managed by Quickshell System Settings (dshell).",
        "-- Safe overrides layer: your hand-edited conf/*.lua files are untouched.",
        "hl.config({"
    ];
    _emitLuaTree(tree, "\t", lines);
    lines.push("})");
    return lines.join("\n") + "\n";
}

function _titleCase(s) {
    return String(s || "")
        .replace(/^col\./, "")
        .replace(/[_-]+/g, " ")
        .replace(/\b\w/g, function (c) { return c.toUpperCase(); })
        .trim();
}

function categoryForHyprOption(colonName) {
    var cn = String(colonName || "");
    var parts = cn.split(":");
    var sec = parts[0] || "";
    var sub = parts[1] || "";

    if (sec === "decoration" || sec === "animations") return "appearance";
    if (sec === "render" || sec === "xwayland" || sec === "opengl" || sec === "layers") return "display";
    if (sec === "general" || sec === "dwindle" || sec === "master" || sec === "scrolling" || sec === "group" || sec === "layout") return "layout";
    if (sec === "gestures") return "gestures";
    if (sec === "binds") return "shortcuts";
    if (sec === "cursor") return "mouse";
    if (sec === "input") {
        if (sub.indexOf("kb_") === 0 || sub === "numlock_by_default" || sub === "repeat_rate"
                || sub === "repeat_delay" || sub === "resolve_binds_by_sym" || sub === "virtualkeyboard") {
            return "keyboard";
        }
        return "mouse";
    }
    if (sec === "misc") {
        var displayMisc = {
            vrr: 1, mouse_move_enables_dpms: 1, key_press_enables_dpms: 1,
            disable_scale_notification: 1, render_unfocused_fps: 1, screencopy_force_8b: 1,
            background_color: 1, force_default_wallpaper: 1, disable_hyprland_logo: 1,
            disable_splash_rendering: 1, "col.splash": 1, font_family: 1, splash_font_family: 1
        };
        if (displayMisc[sub]) return "display";
        var powerMisc = {
            allow_session_lock_restore: 1, session_lock_xray: 1, session_lock_blur: 1,
            lockdead_screen_delay: 1
        };
        if (powerMisc[sub]) return "power";
        var layoutMisc = {
            animate_manual_resizes: 1, animate_mouse_windowdragging: 1, enable_swallow: 1,
            swallow_regex: 1, swallow_exception_regex: 1, focus_on_activate: 1,
            mouse_move_focuses_monitor: 1, always_follow_on_dnd: 1, close_special_on_empty: 1,
            on_focus_under_fullscreen: 1, exit_window_retains_fullscreen: 1,
            initial_workspace_tracking: 1, initial_workspace_token_timeout: 1,
            size_limits_tiled: 1, new_float_force_onscreen: 1, float_force_onscreen: 1,
            layers_hog_keyboard_focus: 1, middle_click_paste: 1
        };
        if (layoutMisc[sub]) return "layout";
        if (sub === "bell_sound") return "audio";
        return "backup";
    }
    // ecosystem, quirks, input-capture, experimental, debug -> System & Diagnostics
    return "backup";
}

function parseHyprDescriptions(raw) {
    var parsed = [];
    try { parsed = JSON.parse(String(raw || "[]")); } catch (e) { return { items: [], sections: [] }; }
    if (!Array.isArray(parsed)) return { items: [], sections: [] };

    var items = [];
    var secCounts = Object.create(null);

    for (var i = 0; i < parsed.length; i++) {
        var row = parsed[i];
        if (!row || !row.name) continue;
        var colonName = String(row.name);
        var colonParts = colonName.split(":");
        var section = colonParts[0] || "general";
        var subGroup = colonParts.length >= 3 ? colonParts.slice(1, -1).join(":") : "";
        var leaf = colonParts[colonParts.length - 1] || colonName;
        var luaPath = colonName.replace(/:/g, ".");
        var defVal = row["default"];
        var curVal = row["current"];
        var minVal = row["min"];
        var maxVal = row["max"];
        var mapObj = row["map"];

        var kind = "string";
        var mapList = null;
        if (typeof defVal === "boolean") {
            kind = "bool";
        } else if (leaf.indexOf("col.") === 0 || colonName.indexOf(":col.") >= 0) {
            kind = "color";
        } else if (Array.isArray(defVal)) {
            kind = "vec2";
        } else if (mapObj && typeof mapObj === "object") {
            kind = "enum";
            mapList = [];
            if (Array.isArray(mapObj)) {
                for (var mi = 0; mi < mapObj.length; mi++) {
                    mapList.push({ value: mi, label: String(mapObj[mi]) });
                }
            } else {
                var mkeys = Object.keys(mapObj);
                for (var mk = 0; mk < mkeys.length; mk++) {
                    var k = mkeys[mk];
                    mapList.push({ value: isNaN(Number(k)) ? k : Number(k), label: String(mapObj[k]) });
                }
            }
        } else if (typeof defVal === "number") {
            var isFloat = (Math.floor(defVal) !== defVal)
                || (typeof curVal === "number" && Math.floor(curVal) !== curVal)
                || (typeof minVal === "number" && Math.floor(minVal) !== minVal)
                || (typeof maxVal === "number" && Math.floor(maxVal) !== maxVal);
            kind = isFloat ? "float" : "int";
        }

        var label = (subGroup ? (_titleCase(subGroup.replace(/:/g, " ")) + " · ") : "") + _titleCase(leaf);
        var curDisplay = Array.isArray(curVal) ? curVal.join(" ") : (curVal === null || curVal === undefined ? "" : curVal);
        var defDisplay = Array.isArray(defVal) ? defVal.join(" ") : (defVal === null || defVal === undefined ? "" : defVal);

        secCounts[section] = (secCounts[section] || 0) + 1;
        items.push({
            colonName: colonName,
            luaPath: luaPath,
            category: categoryForHyprOption(colonName),
            section: section,
            subGroup: subGroup,
            leaf: leaf,
            label: label,
            description: String(row.description || ""),
            kind: kind,
            defaultVal: defDisplay,
            currentVal: curDisplay,
            min: (typeof minVal === "number" && isFinite(minVal)) ? minVal : null,
            max: (typeof maxVal === "number" && isFinite(maxVal)) ? maxVal : null,
            map: mapList
        });
    }

    var preferredOrder = [
        "general", "decoration", "animations", "input", "gestures",
        "misc", "binds", "cursor", "dwindle", "master", "scrolling",
        "group", "render", "xwayland", "layers", "layout", "ecosystem",
        "opengl", "input-capture", "quirks", "experimental", "debug"
    ];
    var sections = [];
    for (var pi = 0; pi < preferredOrder.length; pi++) {
        var ps = preferredOrder[pi];
        if (secCounts[ps]) sections.push({ id: ps, label: _titleCase(ps), count: secCounts[ps] });
    }
    var rem = Object.keys(secCounts).sort();
    for (var ri = 0; ri < rem.length; ri++) {
        if (preferredOrder.indexOf(rem[ri]) < 0) {
            sections.push({ id: rem[ri], label: _titleCase(rem[ri]), count: secCounts[rem[ri]] });
        }
    }
    return { items: items, sections: sections };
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
        var placement = String(r.placement || "");
        if (!placement) {
            if (r.floating) placement = "float";
            else if (r.tile) placement = "tile";
        }
        if (placement === "float") lines.push("\tfloat = true,");
        else if (placement === "tile") lines.push("\ttile = true,");
        else if (placement === "maximize") lines.push("\tmaximize = true,");
        else if (placement === "fullscreen") lines.push("\tfullscreen = true,");

        if (r.center) lines.push("\tcenter = true,");
        if (r.pin) lines.push("\tpin = true,");
        if (r.noBlur) lines.push("\tno_blur = true,");
        if (r.noAnim) lines.push("\tno_anim = true,");
        if (r.noShadow) lines.push("\tno_shadow = true,");
        if (r.stayFocused) lines.push("\tstay_focused = true,");
        var inh = String(r.idleInhibit || "");
        if (inh === "focus" || inh === "fullscreen" || inh === "always") {
            lines.push("\tidle_inhibit = " + luaLiteral(inh) + ",");
        }
        var ws = Number(r.workspace) || 0;
        if (ws >= 1 && ws <= 10) {
            lines.push("\tworkspace = " + luaLiteral(String(ws) + (r.silent ? " silent" : "")) + ",");
        }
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
    var base = Object.assign({
        id: "dshell-rule-" + nowMs,
        enabled: true,
        matchClass: "",
        matchTitle: "",
        placement: "default",
        floating: false,
        tile: false,
        center: false,
        pin: false,
        noBlur: false,
        noAnim: false,
        noShadow: false,
        stayFocused: false,
        idleInhibit: "",
        workspace: 0,
        silent: false,
        opacity: 1.0,
        width: 0,
        height: 0
    }, rule || {});
    if (base.placement === "float") { base.floating = true; base.tile = false; }
    else if (base.placement === "tile") { base.floating = false; base.tile = true; }
    else if (base.placement === "maximize" || base.placement === "fullscreen" || base.placement === "default") {
        base.floating = false; base.tile = false;
    }
    return base;
}

function makeWorkspaceRuleEntry(rule, nowMs) {
    return Object.assign({
        id: "dshell-wsrule-" + nowMs,
        enabled: true,
        workspace: 1,
        layout: "lua:floating",
        persistent: false,
        monitor: "",
        gapsIn: -1,
        gapsOut: -1,
        borderSize: -1
    }, rule || {});
}

function makeKeybindEntry(kb, nowMs) {
    return Object.assign({
        id: "dshell-kb-" + nowMs,
        enabled: true,
        label: "Custom Shortcut",
        mods: "SUPER",
        key: "",
        actionType: "exec",
        actionValue: ""
    }, kb || {});
}

function _buildKeybindActionLua(kb) {
    var t = String(kb.actionType || "exec");
    var v = String(kb.actionValue || "").trim();
    if (t === "exec") {
        if (!v) return "";
        return "hl.dsp.exec_cmd(" + luaLiteral(v) + ")";
    }
    if (t === "shell") {
        var shellCmds = {
            launcher: "quickshell ipc call launcher toggle all",
            settings: "quickshell ipc call settings toggle ''",
            overview: "quickshell ipc call overview toggle",
            lock: "quickshell ipc call lockscreen lock",
            screenshot: "quickshell ipc call capture toggle smart",
            theme: "quickshell ipc call theme toggle",
            nightlight: "quickshell ipc call nightlight toggle",
            dnd: "quickshell ipc call notifications toggleDnd",
            powermenu: "quickshell ipc call powermenu toggle"
        };
        var sc = shellCmds[v] || "";
        return sc ? ("hl.dsp.exec_cmd(" + luaLiteral(sc) + ")") : "";
    }
    if (t === "window") {
        if (v === "close") return "hl.dsp.window.close({ active = true })";
        if (v === "float") return "hl.dsp.window.float({ action = 'toggle', active = true })";
        if (v === "fullscreen") return "hl.dsp.window.fullscreen({ mode = 'fullscreen', action = 'toggle' })";
        if (v === "maximize") return "hl.dsp.window.fullscreen({ mode = 'maximized', action = 'toggle' })";
        if (v === "center") return "hl.dsp.window.center({ active = true })";
        if (v === "pin") return "hl.dsp.window.pin({ active = true })";
        return "";
    }
    if (t === "workspace") {
        if (v === "next") return "hl.dsp.focus({ workspace = 'e+1' })";
        if (v === "prev") return "hl.dsp.focus({ workspace = 'e-1' })";
        if (v === "move_next") return "hl.dsp.window.move({ workspace = 'r+1' })";
        if (v === "move_prev") return "hl.dsp.window.move({ workspace = 'r-1' })";
        var n = Math.max(1, Math.min(10, Math.round(Number(v) || 0)));
        if (n >= 1 && n <= 10) return "hl.dsp.focus({ workspace = " + n + " })";
        return "";
    }
    if (t === "layout") {
        if (v === "toggle") {
            return "function() local fl = require('conf.floating_layout'); local nxt = fl.toggle_workspace_layout(); if nxt then hl.exec_cmd('quickshell ipc call osd layout ' .. nxt) end end";
        }
        var layoutMap = {
            dwindle: "dwindle",
            master: "master",
            scrolling: "scrolling",
            floating: "lua:floating",
            "lua:floating": "lua:floating"
        };
        var lay = layoutMap[v];
        if (lay) {
            return "function() local fl = require('conf.floating_layout'); local ws = hl.get_active_workspace(); if ws then fl.set_workspace_layout(ws, " + luaLiteral(lay) + "); hl.exec_cmd('quickshell ipc call osd layout ' .. " + luaLiteral(lay) + ") end end";
        }
        return "";
    }
    if (t === "media") {
        var mediaCmds = {
            play_pause: "playerctl play-pause",
            next: "playerctl next",
            prev: "playerctl previous",
            mute: "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle",
            vol_up: "wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+",
            vol_down: "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-",
            bright_up: "brightnessctl set 5%+",
            bright_down: "brightnessctl set 5%-"
        };
        var mc = mediaCmds[v] || "";
        return mc ? ("hl.dsp.exec_cmd(" + luaLiteral(mc) + ")") : "";
    }
    return "";
}

function formatKeybindOverridesLua(overrides) {
    var map = (overrides && typeof overrides === "object") ? overrides : {};
    var keys = Object.keys(map).sort();
    var lines = [
        "-- Auto-managed by Quickshell System Settings (dshell).",
        "-- User overrides for built-in keybinds in conf/keymaps.lua.",
        "return {"
    ];
    for (var i = 0; i < keys.length; i++) {
        var id = String(keys[i] || "").replace(/[^a-zA-Z0-9_.-]/g, "");
        if (!id) continue;
        var ov = map[keys[i]];
        if (!ov || typeof ov !== "object") continue;
        var fields = [];
        if (ov.enabled === false) fields.push("enabled = false");
        else if (ov.enabled === true) fields.push("enabled = true");
        if (typeof ov.combo === "string" && ov.combo.trim().length > 0) {
            fields.push("combo = " + luaLiteral(ov.combo.trim()));
        }
        if (typeof ov.cmd === "string" && ov.cmd.trim().length > 0) {
            fields.push("cmd = " + luaLiteral(ov.cmd.trim()));
        }
        if (fields.length > 0) {
            lines.push("\t[" + luaLiteral(id) + "] = { " + fields.join(", ") + " },");
        }
    }
    lines.push("}");
    return lines.join("\n") + "\n";
}

function formatKeybindsLua(keybinds) {
    var list = Array.isArray(keybinds) ? keybinds : [];
    var lines = [
        "-- Auto-managed by Quickshell System Settings (dshell).",
        "-- Custom user keyboard shortcuts."
    ];
    for (var i = 0; i < list.length; i++) {
        var kb = list[i];
        if (!kb || kb.enabled === false) continue;
        var key = String(kb.key || "").trim().replace(/[^a-zA-Z0-9_]/g, "");
        if (!key) continue;
        var mods = String(kb.mods || "").trim().replace(/[^a-zA-Z0-9_+ ]/g, "");
        var combo = mods.length > 0 ? (mods + " + " + key) : key;
        var act = _buildKeybindActionLua(kb);
        if (!act) continue;
        var desc = String(kb.label || "Custom Shortcut").trim();
        lines.push("hl.bind(" + luaLiteral(combo) + ", " + act + ", { description = " + luaLiteral(desc) + " })");
    }
    return lines.join("\n") + "\n";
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
