.pragma library

// Pure bar-layout catalog, normalization, and editing helpers for Config.qml.

var BAR_MODULE_CATALOG = [
    { id: "ws",       label: "Workspaces",    shortLabel: "WS",     icon: "󰍺", legacyKey: "showWorkspaces",        repeatable: false },
    { id: "layout",   label: "Layout Mode",   shortLabel: "Layout", icon: "󰕰", legacyKey: "showLayout",            repeatable: false },
    { id: "mpris",    label: "Media",         shortLabel: "Media",  icon: "󰎈", legacyKey: "showMpris",             repeatable: false },
    { id: "activity", label: "Activity",      shortLabel: "Active", icon: "󰑊", legacyKey: "showActivityPill",      repeatable: false },
    { id: "clock",    label: "Clock",         shortLabel: "Clock",  icon: "󰥔", legacyKey: "showClock",             repeatable: false },
    { id: "tray",             label: "System Tray",      shortLabel: "Tray",  icon: "󰇄", legacyKey: "showTray", repeatable: false },
    { id: "tray_collapsible", label: "Collapsible Tray", shortLabel: "CTray", icon: "󰇄", legacyKey: "",         repeatable: false },
    { id: "bt",       label: "Bluetooth",     shortLabel: "BT",     icon: "󰂯", legacyKey: "showBluetooth",         repeatable: false },
    { id: "caffeine",  label: "Caffeine",        shortLabel: "Caf",    icon: "󰅶", legacyKey: "showCaffeine",          repeatable: false },
    { id: "dictation", label: "Voice Dictation", shortLabel: "Mic",    icon: "󰍬", legacyKey: "",                      repeatable: false },
    { id: "net",      label: "Wi-Fi",         shortLabel: "Wi-Fi",  icon: "󰤨", legacyKey: "showNetwork",           repeatable: false },
    { id: "vol",      label: "Volume",        shortLabel: "Vol",    icon: "󰕾", legacyKey: "",                      repeatable: false },
    { id: "bell",       label: "Notifications", shortLabel: "Bell",   icon: "󰂚", legacyKey: "showNotificationsBell", repeatable: false },
    { id: "kbd",        label: "Keyboard Layout", shortLabel: "Kbd",  icon: "󰌌", legacyKey: "",                      repeatable: false },
    { id: "drives",     label: "USB Drives",      shortLabel: "USB",  icon: "󰕓", legacyKey: "",                      repeatable: false },
    { id: "updates",    label: "System Updates",  shortLabel: "Upd",  icon: "󰚰", legacyKey: "",                      repeatable: false },
    { id: "bat",        label: "Battery",       shortLabel: "Bat",    icon: "󰁹", legacyKey: "showBattery",           repeatable: false },
    { id: "appearance", label: "Appearance",     shortLabel: "Theme",  icon: "palette",  legacyKey: "",                      repeatable: false },
    { id: "settings",   label: "Control Center", shortLabel: "Ctrl",   icon: "settings", legacyKey: "",                      repeatable: false },
    { id: "privacy",    label: "Privacy Indicators", shortLabel: "Priv", icon: "shield", legacyKey: "",                      repeatable: false },
    { id: "appmenu",    label: "App Menu",       shortLabel: "Menu",   icon: "menu",     legacyKey: "",                      repeatable: false },
    { id: "osk",        label: "On-Screen Keyboard", shortLabel: "OSK", icon: "keyboard", legacyKey: "",                     repeatable: false },
    { id: "sep",        label: "Separator",      shortLabel: "|",      icon: "|",        legacyKey: "",                      repeatable: true }
];

var DEFAULT_BAR = {
    left:   ["ws", "layout", "activity", "mpris"],
    center: ["clock"],
    right:  ["privacy", "tray", "bt", "caffeine", "net", "sep", "vol", "bell", "sep", "bat"]
};

var DEFAULT_BAR_LEFT_ORDER = ["ws", "layout", "activity", "mpris"];
var DEFAULT_BAR_RIGHT_ORDER = ["privacy", "tray", "bt", "caffeine", "net", "sep", "vol", "bell", "sep", "bat"];
var ALL_BAR_MODULES = ["ws", "layout", "mpris", "activity", "clock", "tray", "tray_collapsible", "bt", "caffeine", "dictation", "net", "vol", "bell", "kbd", "drives", "updates", "bat", "appearance", "settings", "privacy", "appmenu", "osk", "sep"];

function defaultBarCopy() {
    return {
        left: DEFAULT_BAR.left.slice(),
        center: DEFAULT_BAR.center.slice(),
        right: DEFAULT_BAR.right.slice()
    };
}

function barMeta(id) {
    var k = String(id || "");
    for (var i = 0; i < BAR_MODULE_CATALOG.length; i++) {
        if (BAR_MODULE_CATALOG[i].id === k) return BAR_MODULE_CATALOG[i];
    }
    return { id: k, label: k, shortLabel: k, icon: "󰒓", legacyKey: "" };
}

function _toArr(src) {
    if (!src) return [];
    if (Array.isArray(src)) return src;
    if (typeof src === "object" && typeof src.length === "number" && src.length >= 0) {
        var out = [];
        for (var i = 0; i < src.length; i++) out.push(src[i]);
        return out;
    }
    return [];
}

function sanitizeBarZones(leftArr, centerArr, rightArr) {
    var allowed = {};
    for (var i = 0; i < ALL_BAR_MODULES.length; i++) allowed[ALL_BAR_MODULES[i]] = true;

    var seen = {};
    function clean(src) {
        var list = _toArr(src);
        var out = [];
        for (var j = 0; j < list.length; j++) {
            var k = String(list[j] || "");
            if (!allowed[k]) continue;
            if (k === "sep") {
                out.push(k);
            } else if (!seen[k]) {
                seen[k] = true;
                out.push(k);
            }
        }
        return out;
    }

    var nextLeft = clean(leftArr);
    var nextCenter = clean(centerArr);
    var nextRight = clean(rightArr);

    var legacyFlags = {};
    for (var c = 0; c < BAR_MODULE_CATALOG.length; c++) {
        var m = BAR_MODULE_CATALOG[c];
        if (m.legacyKey && m.legacyKey.length > 0) {
            legacyFlags[m.legacyKey] = !!seen[m.id];
        }
    }

    return {
        bar: { left: nextLeft, center: nextCenter, right: nextRight },
        barLeftOrder: nextLeft.slice(),
        barRightOrder: nextRight.slice(),
        legacyFlags: legacyFlags
    };
}

function normalizeBarState(hadBarKey, barObj, barLeftOrder, barRightOrder, legacyValues) {
    if (hadBarKey && barObj && typeof barObj === "object") {
        var res = sanitizeBarZones(barObj.left, barObj.center, barObj.right);
        if (res.bar.left.length > 0 || res.bar.center.length > 0 || res.bar.right.length > 0) {
            return res;
        }
        return sanitizeBarZones(DEFAULT_BAR.left, DEFAULT_BAR.center, DEFAULT_BAR.right);
    }

    // Backward-compatible migration from legacy barLeftOrder / barRightOrder / show* slot flags.
    function legacyEnabled(id) {
        var m = barMeta(id);
        if (!m.legacyKey || m.legacyKey.length === 0) return true;
        return legacyValues ? !!legacyValues[m.legacyKey] : true;
    }

    var rawLeft = Array.isArray(barLeftOrder) ? barLeftOrder : DEFAULT_BAR.left;
    var rawRight = Array.isArray(barRightOrder) ? barRightOrder : DEFAULT_BAR.right;
    var migLeft = [];
    var migCenter = [];
    var migRight = [];
    var seen = {};

    for (var i = 0; i < rawLeft.length; i++) {
        var k = String(rawLeft[i] || "");
        if (ALL_BAR_MODULES.indexOf(k) >= 0 && (k === "sep" || !seen[k]) && legacyEnabled(k)) {
            if (k !== "sep") seen[k] = true;
            migLeft.push(k);
        }
    }
    for (var j = 0; j < rawRight.length; j++) {
        var rk = String(rawRight[j] || "");
        if (ALL_BAR_MODULES.indexOf(rk) >= 0 && (rk === "sep" || !seen[rk]) && legacyEnabled(rk)) {
            if (rk !== "sep") seen[rk] = true;
            migRight.push(rk);
        }
    }
    if (!seen["clock"] && legacyEnabled("clock")) {
        seen["clock"] = true;
        migCenter.push("clock");
    }
    return sanitizeBarZones(migLeft, migCenter, migRight);
}

function barZoneOf(barObj, id) {
    var k = String(id || "");
    var b = barObj || DEFAULT_BAR;
    if (Array.isArray(b.left) && b.left.indexOf(k) >= 0) return "left";
    if (Array.isArray(b.center) && b.center.indexOf(k) >= 0) return "center";
    if (Array.isArray(b.right) && b.right.indexOf(k) >= 0) return "right";
    return "";
}

function barAvailableModules(barObj) {
    var out = [];
    for (var i = 0; i < BAR_MODULE_CATALOG.length; i++) {
        var m = BAR_MODULE_CATALOG[i];
        if (m.repeatable) continue;
        if (barZoneOf(barObj, m.id) === "") out.push(m);
    }
    return out;
}

function _cloneZones(barObj) {
    var b = barObj || DEFAULT_BAR;
    return {
        left: (Array.isArray(b.left) ? b.left : []).slice(),
        center: (Array.isArray(b.center) ? b.center : []).slice(),
        right: (Array.isArray(b.right) ? b.right : []).slice()
    };
}

function _zoneKey(zone) {
    return (zone === "left" || zone === "center" || zone === "right") ? zone : "right";
}

function barInsertAt(barObj, zone, id, targetIndex) {
    var k = String(id || "");
    if (ALL_BAR_MODULES.indexOf(k) < 0) return null;
    var z = _zoneKey(zone);
    var zones = _cloneZones(barObj);

    var idx = Number(targetIndex);
    var targetArrBefore = zones[z];
    if (isNaN(idx) || idx < 0) idx = targetArrBefore.length;

    if (k !== "sep") {
        var oldIdxInTarget = targetArrBefore.indexOf(k);
        var altTray = (k === "tray") ? "tray_collapsible" : (k === "tray_collapsible" ? "tray" : "");
        zones.left = zones.left.filter(function (x) { return x !== k && x !== altTray; });
        zones.center = zones.center.filter(function (x) { return x !== k && x !== altTray; });
        zones.right = zones.right.filter(function (x) { return x !== k && x !== altTray; });
        if (oldIdxInTarget >= 0 && oldIdxInTarget < idx) idx--;
    }

    var dst = zones[z];
    var clamped = Math.max(0, Math.min(dst.length, Math.round(idx)));
    dst.splice(clamped, 0, k);
    return zones;
}

function barReorderInZone(barObj, zone, fromIdx, toIdx) {
    var z = _zoneKey(zone);
    var zones = _cloneZones(barObj);
    var arr = zones[z];

    var from = Math.round(Number(fromIdx));
    var to = Math.round(Number(toIdx));
    if (isNaN(from) || isNaN(to) || from < 0 || from >= arr.length) return null;
    if (to < 0) to = 0;
    if (to > arr.length) to = arr.length;
    if (from === to || from + 1 === to) return null;

    var item = arr.splice(from, 1)[0];
    if (from < to) to--;
    var clamped = Math.max(0, Math.min(arr.length, to));
    arr.splice(clamped, 0, item);
    return zones;
}

function barRemoveAt(barObj, zone, idx) {
    var z = _zoneKey(zone);
    var zones = _cloneZones(barObj);
    var arr = zones[z];
    var i = Math.round(Number(idx));
    if (isNaN(i) || i < 0 || i >= arr.length) return null;
    arr.splice(i, 1);
    return zones;
}

function barRemoveModule(barObj, id) {
    var k = String(id || "");
    var b = barObj || DEFAULT_BAR;
    return {
        left: (Array.isArray(b.left) ? b.left : []).filter(function (x) { return x !== k; }),
        center: (Array.isArray(b.center) ? b.center : []).filter(function (x) { return x !== k; }),
        right: (Array.isArray(b.right) ? b.right : []).filter(function (x) { return x !== k; })
    };
}

function _locateBarItem(barObj, id, zone, index) {
    var k = String(id || "");
    var b = barObj || DEFAULT_BAR;
    var left = Array.isArray(b.left) ? b.left : [];
    var center = Array.isArray(b.center) ? b.center : [];
    var right = Array.isArray(b.right) ? b.right : [];

    if (zone === "left" || zone === "center" || zone === "right") {
        var arr = zone === "left" ? left : (zone === "center" ? center : right);
        var idx = Math.round(Number(index));
        if (!isNaN(idx) && idx >= 0 && idx < arr.length && (!k || arr[idx] === k)) {
            return { zone: zone, index: idx, id: String(arr[idx]) };
        }
        // Repeatable modules (currently separators) have no unique ID.
        // They must be addressed by their exact zone/index, never by first-match lookup.
        if (k && barMeta(k).repeatable) return null;
        if (k) {
            var zIdx = arr.indexOf(k);
            if (zIdx >= 0) return { zone: zone, index: zIdx, id: k };
        }
        return null;
    }

    if (!k || barMeta(k).repeatable) return null;
    var li = left.indexOf(k);
    if (li >= 0) return { zone: "left", index: li, id: k };
    var ci = center.indexOf(k);
    if (ci >= 0) return { zone: "center", index: ci, id: k };
    var ri = right.indexOf(k);
    if (ri >= 0) return { zone: "right", index: ri, id: k };
    return null;
}

function barCanMoveLeft(barObj, id, zone, index) {
    var loc = _locateBarItem(barObj, id, zone, index);
    if (!loc) return false;
    if (loc.zone === "right" || loc.zone === "center") return true;
    return loc.index > 0;
}

function barCanMoveRight(barObj, id, zone, index) {
    var loc = _locateBarItem(barObj, id, zone, index);
    if (!loc) return false;
    if (loc.zone === "left" || loc.zone === "center") return true;
    var b = barObj || DEFAULT_BAR;
    var right = Array.isArray(b.right) ? b.right : [];
    return loc.index >= 0 && loc.index < right.length - 1;
}

function barMoveAt(barObj, zone, index, dir) {
    return barMoveModule(barObj, "", dir, zone, index);
}

function barMoveModule(barObj, id, dir, zone, index) {
    var d = Number(dir) || 0;
    if (d === 0) return null;
    var zones = _cloneZones(barObj);
    var loc = _locateBarItem(zones, id, zone, index);
    if (!loc) return null;

    var left = zones.left;
    var center = zones.center;
    var right = zones.right;
    var k = loc.id;
    var idx = loc.index;

    if (d < 0) {
        if (loc.zone === "left") {
            if (idx <= 0) return null;
            left[idx] = left[idx - 1];
            left[idx - 1] = k;
        } else if (loc.zone === "center") {
            if (idx > 0) {
                center[idx] = center[idx - 1];
                center[idx - 1] = k;
            } else {
                center.splice(0, 1);
                left.push(k);
            }
        } else if (loc.zone === "right") {
            if (idx > 0) {
                right[idx] = right[idx - 1];
                right[idx - 1] = k;
            } else {
                right.splice(0, 1);
                center.push(k);
            }
        } else {
            return null;
        }
    } else {
        if (loc.zone === "left") {
            if (idx < left.length - 1) {
                left[idx] = left[idx + 1];
                left[idx + 1] = k;
            } else {
                left.splice(idx, 1);
                center.unshift(k);
            }
        } else if (loc.zone === "center") {
            if (idx < center.length - 1) {
                center[idx] = center[idx + 1];
                center[idx + 1] = k;
            } else {
                center.splice(idx, 1);
                right.unshift(k);
            }
        } else if (loc.zone === "right") {
            if (idx >= right.length - 1) return null;
            right[idx] = right[idx + 1];
            right[idx + 1] = k;
        } else {
            return null;
        }
    }
    return zones;
}
