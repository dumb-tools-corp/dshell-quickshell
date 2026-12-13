.pragma library

var ROMAN_NUMERALS = ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"];

function romanWs(wsId, wsName) {
    var s = String(wsName || "").trim();
    if (s === "special:minimized") return "MIN";
    var id = Number(wsId) || 0;
    if (id >= 1 && id <= 10) return ROMAN_NUMERALS[id];
    if (s.indexOf("special:") === 0) return "S";
    return s.length > 0 ? s : (id > 0 ? String(id) : "");
}

function shortAppName(win) {
    if (!win) return "";
    var raw = String(win.className || win.initialClass || "").trim();
    if (!raw) return "Window";
    var parts = raw.split(".");
    var base = parts[parts.length - 1] || raw;
    return base.charAt(0).toUpperCase() + base.slice(1);
}

function normAddr(a) {
    return String(a || "").trim().replace(/^0x/i, "").toLowerCase();
}

function iconCandidates(appClass, initialClass) {
    var candidates = [];
    var raw = String(appClass || "").trim();
    var init = String(initialClass || "").trim();
    if (raw.length > 0) {
        candidates.push(raw);
        candidates.push(raw.toLowerCase());
        var parts = raw.split(".");
        if (parts.length > 1) {
            var last = parts[parts.length - 1];
            candidates.push(last);
            candidates.push(last.toLowerCase());
        }
    }
    if (init.length > 0) {
        candidates.push(init);
        candidates.push(init.toLowerCase());
    }
    return candidates;
}

function filterWindows(list, query) {
    var arr = list || [];
    var q = String(query || "").trim().toLowerCase();
    if (q.length === 0) return arr;
    var out = [];
    for (var i = 0; i < arr.length; i++) {
        var w = arr[i];
        if (!w) continue;
        var hay = (
            String(w.title || "") + " " +
            String(w.className || "") + " " +
            String(w.initialClass || "") + " " +
            String(w.wsName || "") + " " +
            romanWs(w.wsId, w.wsName)
        ).toLowerCase();
        if (hay.indexOf(q) !== -1) out.push(w);
    }
    return out;
}

function parseClients(jsonText, monitorNameFn, iconForFn) {
    var arr = JSON.parse(jsonText);
    var out = [];
    if (Array.isArray(arr)) {
        for (var i = 0; i < arr.length; i++) {
            var c = arr[i];
            if (!c || !c.mapped) continue;
            if (!c.address || c.address === "0x0") continue;
            var wsId = c.workspace ? Number(c.workspace.id) : 0;
            var wsName = c.workspace ? String(c.workspace.name || c.workspace.id || "") : "";
            var isMinimized = (wsName === "special:minimized");
            if (c.hidden && !isMinimized) continue;
            out.push({
                address: String(c.address),
                title: String(c.title || c.initialTitle || c.class || "Window"),
                className: String(c.class || ""),
                initialClass: String(c.initialClass || ""),
                wsId: wsId,
                wsName: wsName,
                monitorName: monitorNameFn(c.monitor),
                minimized: isMinimized,
                focusHistoryID: (c.focusHistoryID !== undefined && c.focusHistoryID !== null) ? Number(c.focusHistoryID) : 999,
                floating: !!c.floating,
                icon: iconForFn(c.class, c.initialClass)
            });
        }
    }
    out.sort(function(a, b) { return a.focusHistoryID - b.focusHistoryID; });
    return out;
}
