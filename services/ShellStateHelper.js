.pragma library

// Pure XKB abbreviation, Hyprland occlusion batch parsing, and timer formatting helpers for ShellState.qml.

function abbreviateKeymap(fullName) {
    var s = String(fullName || "").trim();
    if (!s) return "";
    var paren = s.match(/\(([^)]+)\)/);
    if (paren && paren[1]) {
        var inner = paren[1].trim();
        if (/^[A-Za-z]{2,3}$/.test(inner)) return inner.toUpperCase();
    }
    var low = s.toLowerCase();
    if (low.indexOf("english") === 0) {
        if (low.indexOf("uk") >= 0 || low.indexOf("british") >= 0) return "GB";
        if (low.indexOf("dvorak") >= 0) return "DV";
        if (low.indexOf("colemak") >= 0) return "CM";
        return "US";
    }
    var prefixes = [
        ["german", "DE"], ["french", "FR"], ["spanish", "ES"], ["italian", "IT"],
        ["portuguese", "PT"], ["russian", "RU"], ["ukrainian", "UA"], ["polish", "PL"],
        ["swedish", "SE"], ["norwegian", "NO"], ["danish", "DK"], ["finnish", "FI"],
        ["dutch", "NL"], ["japanese", "JP"], ["korean", "KR"], ["chinese", "ZH"],
        ["arabic", "AR"], ["hebrew", "HE"], ["greek", "GR"], ["turkish", "TR"],
        ["czech", "CZ"]
    ];
    for (var i = 0; i < prefixes.length; i++) {
        if (low.indexOf(prefixes[i][0]) === 0) return prefixes[i][1];
    }
    var letters = s.replace(/[^A-Za-z]/g, "");
    return letters.slice(0, 2).toUpperCase() || s.slice(0, 2).toUpperCase();
}

function parseKeyboardsJson(raw) {
    var parsed = JSON.parse(String(raw || "{}"));
    var kbs = Array.isArray(parsed.keyboards) ? parsed.keyboards : [];
    var chosen = null;
    var anyCaps = false;
    var anyNum = false;
    for (var i = 0; i < kbs.length; i++) {
        if (!kbs[i]) continue;
        if (kbs[i].capsLock) anyCaps = true;
        if (kbs[i].numLock) anyNum = true;
        if (!chosen && kbs[i].main) chosen = kbs[i];
    }
    if (!chosen && kbs.length > 0) chosen = kbs[0];
    return {
        hasKeyboards: kbs.length > 0,
        hasChosen: !!chosen,
        mainName: chosen ? String(chosen.name || "") : "",
        activeKeymap: (chosen && chosen.active_keymap) ? String(chosen.active_keymap) : "",
        anyCaps: anyCaps,
        anyNum: anyNum
    };
}

function splitJsonSequence(raw) {
    var s = String(raw || "");
    var items = [];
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
        if (ch === "{" || ch === "[") {
            if (depth === 0) start = i;
            depth++;
        } else if (ch === "}" || ch === "]") {
            depth--;
            if (depth === 0 && start >= 0) {
                items.push(s.slice(start, i + 1));
                start = -1;
            }
        }
    }
    return items;
}

function normalizeHyprAddress(raw) {
    var hex = String(raw || "").trim().replace(/^0x/i, "").replace(/[^0-9a-fA-F]/g, "").toLowerCase();
    return hex.length > 0 ? ("0x" + hex) : "";
}

function parseOcclusionBatch(raw) {
    var chunks = splitJsonSequence(raw);
    if (chunks.length < 2) return null;
    var monitors = JSON.parse(chunks[0]);
    var clients = JSON.parse(chunks[1]);
    var activeWin = chunks.length >= 3 ? JSON.parse(chunks[2]) : {};
    var activeWs = chunks.length >= 4 ? JSON.parse(chunks[3]) : null;

    var activeWorkspaceId = 0;
    var activeWorkspaceName = "";
    var activeLayout = undefined;
    if (activeWs && typeof activeWs === "object") {
        activeWorkspaceId = Number(activeWs.id) || 0;
        activeWorkspaceName = String(activeWs.name || "");
        var rawLayout = String(activeWs.tiledLayout || "").trim().toLowerCase();
        if (rawLayout.length > 0) {
            if (rawLayout === "lua:floating" || rawLayout === "floating") activeLayout = "lua:floating";
            else if (rawLayout === "scrolling") activeLayout = "scrolling";
            else if (rawLayout === "master") activeLayout = "master";
            else activeLayout = "dwindle";
        }
    }

    var actFs = false;
    var activeWindowAddress = "";
    if (activeWin && typeof activeWin === "object") {
        var fsVal = Number(activeWin.fullscreen);
        var fsClient = Number(activeWin.fullscreenClient);
        actFs = (fsVal > 0) || (fsClient > 0);
        if (activeWin.address && activeWin.address !== "0x0") {
            activeWindowAddress = normalizeHyprAddress(activeWin.address);
        }
    }

    var monByWs = {};
    var monNameById = {};
    var nextOccluded = {};
    var tiledAreaByMon = {};
    if (Array.isArray(monitors)) {
        for (var i = 0; i < monitors.length; i++) {
            var m = monitors[i];
            if (!m || !m.name) continue;
            var name = String(m.name);
            if (m.id !== undefined && m.id !== null) {
                monNameById[Number(m.id)] = name;
            }
            nextOccluded[name] = false;
            tiledAreaByMon[name] = 0;
            var scale = Math.max(0.25, Number(m.scale) || 1.0);
            var tr = Number(m.transform) || 0;
            var rot = (tr % 2 === 1);
            var rawW = Number(m.width) || 1920;
            var rawH = Number(m.height) || 1080;
            var logW = (rot ? rawH : rawW) / scale;
            var logH = (rot ? rawW : rawH) / scale;
            var res = Array.isArray(m.reserved) ? m.reserved : [0, 0, 0, 0];
            var workW = Math.max(1, logW - (Number(res[0]) || 0) - (Number(res[2]) || 0));
            var workH = Math.max(1, logH - (Number(res[1]) || 0) - (Number(res[3]) || 0));
            var wsId = (m.activeWorkspace && m.activeWorkspace.id !== undefined)
                ? Number(m.activeWorkspace.id)
                : -999999;
            monByWs[wsId] = {
                name: name,
                workArea: workW * workH,
                focused: !!m.focused
            };
        }
    }

    var mappedClients = [];
    var dockClients = [];
    if (Array.isArray(clients)) {
        for (var j = 0; j < clients.length; j++) {
            var c = clients[j];
            if (!c || c.mapped === false) continue;
            var cWsId = (c.workspace && c.workspace.id !== undefined) ? Number(c.workspace.id) : -999998;
            var wname = c.workspace ? String(c.workspace.name || "") : "";
            var normAddr = (c.address && c.address !== "0x0") ? normalizeHyprAddress(c.address) : "";
            var cFsVal = Number(c.fullscreen) || 0;
            var cFsClient = Number(c.fullscreenClient) || 0;
            var isFs = (cFsVal > 0) || (cFsClient > 0);
            var focusHist = (c.focusHistoryID !== undefined) ? Number(c.focusHistoryID) : 999;

            if (normAddr) {
                var cMonId = (c.monitor !== undefined && c.monitor !== null) ? Number(c.monitor) : -1;
                var cAt = (Array.isArray(c.at) && c.at.length >= 2) ? [Number(c.at[0]) || 0, Number(c.at[1]) || 0] : null;
                var cSize = (Array.isArray(c.size) && c.size.length >= 2) ? [Number(c.size[0]) || 0, Number(c.size[1]) || 0] : null;
                var isMin = (wname === "special:minimized") || !!c.hidden;
                var originWsId = cWsId;
                if (isMin && Array.isArray(c.tags)) {
                    for (var ti = 0; ti < c.tags.length; ti++) {
                        var mTag = String(c.tags[ti] || "").match(/^dshell-minimized-from-(\d+)\*?$/);
                        if (mTag) { originWsId = Number(mTag[1]); break; }
                    }
                }
                dockClients.push({
                    address: normAddr,
                    className: String(c.class || ""),
                    initialClass: String(c.initialClass || ""),
                    title: String(c.title || c.initialTitle || c.class || "Window"),
                    wsId: isMin ? originWsId : cWsId,
                    originWsId: originWsId,
                    wsName: wname,
                    monitorId: cMonId,
                    monitorName: monNameById[cMonId] || "",
                    floating: !!c.floating,
                    fullscreen: isFs,
                    hidden: !!c.hidden,
                    minimized: isMin,
                    at: cAt,
                    size: cSize,
                    focusHistoryID: focusHist
                });
            }

            if (c.hidden === true) continue;

            if (normAddr && cWsId > 0 && wname.indexOf("special:") !== 0) {
                mappedClients.push({
                    address: normAddr,
                    title: String(c.title || c.initialTitle || c.class || "Window"),
                    className: String(c.class || ""),
                    initialClass: String(c.initialClass || ""),
                    wsId: cWsId,
                    wsName: wname,
                    monitorId: cMonId,
                    monitorName: monNameById[cMonId] || "",
                    floating: !!c.floating,
                    fullscreen: isFs,
                    minimized: isMin,
                    at: cAt,
                    size: cSize,
                    focusHistoryID: focusHist
                });
            }

            var mon = monByWs[cWsId];
            if (!mon) continue;

            if (isFs) {
                nextOccluded[mon.name] = true;
                if (mon.focused) actFs = true;
                continue;
            }
            if (!c.floating && Array.isArray(c.size) && c.size.length >= 2) {
                var cw = Math.max(0, Number(c.size[0]) || 0);
                var ch = Math.max(0, Number(c.size[1]) || 0);
                tiledAreaByMon[mon.name] = (tiledAreaByMon[mon.name] || 0) + (cw * ch);
                if (tiledAreaByMon[mon.name] >= (mon.workArea * 0.85)) {
                    nextOccluded[mon.name] = true;
                }
            }
        }
    }
    mappedClients.sort(function (a, b) { return a.focusHistoryID - b.focusHistoryID; });
    dockClients.sort(function (a, b) { return a.focusHistoryID - b.focusHistoryID; });

    var outObj = {
        hyprClients: mappedClients,
        dockClients: dockClients,
        activeWindowAddress: activeWindowAddress,
        activeWindowFullscreen: actFs,
        occludedMonitors: nextOccluded
    };
    if (activeWorkspaceId > 0) outObj.activeWorkspaceId = activeWorkspaceId;
    if (activeWorkspaceName.length > 0) outObj.activeWorkspaceName = activeWorkspaceName;
    if (activeLayout !== undefined) outObj.activeLayout = activeLayout;
    return outObj;
}

var OCCLUSION_EVENTS = {
    activewindow: true,
    activewindowv2: true,
    workspace: true,
    workspacev2: true,
    activespecial: true,
    focusedmon: true,
    focusedmonv2: true,
    fullscreen: true,
    closewindow: true,
    openwindow: true,
    movewindow: true,
    movewindowv2: true,
    changefloatingmode: true,
    configreloaded: true,
    monitoradded: true,
    monitorremoved: true
};

function isOcclusionEvent(name) {
    return !!OCCLUSION_EVENTS[String(name || "")];
}

// Plans a peek/unpeek toggle using ShellState's normalized schemas:
// - Restore inspects live `dockClients` currently in `special:desktop_peek`
//   (survives restarts, lock/unlock, and externally closed windows without touching `special:minimized`).
// - Peek inspects `hyprClients` (which already excludes hidden and `special:*` workspaces).
function planDesktopPeekToggle(hyprClients, dockClients, savedAddresses, savedWorkspaceId, activeWorkspaceId, activeWindowAddress) {
    var liveDock = Array.isArray(dockClients) ? dockClients : [];
    var liveHypr = Array.isArray(hyprClients) ? hyprClients : [];
    var saved = Array.isArray(savedAddresses) ? savedAddresses : [];

    var livePeeked = [];
    for (var i = 0; i < liveDock.length; i++) {
        var dc = liveDock[i];
        if (!dc || !dc.address) continue;
        if (String(dc.wsName || "") === "special:desktop_peek") {
            livePeeked.push(String(dc.address));
        }
    }

    if (livePeeked.length > 0 || saved.length > 0) {
        var targetWs = Number(savedWorkspaceId) > 0
            ? Math.round(Number(savedWorkspaceId))
            : (Number(activeWorkspaceId) > 0 ? Math.round(Number(activeWorkspaceId)) : 1);
        var toRestore = livePeeked;
        if (toRestore.length === 0) {
            return { mode: "clear", addresses: [], targetWs: -1, commands: [] };
        }
        var restoreCmds = [];
        for (var r = 0; r < toRestore.length; r++) {
            restoreCmds.push("dispatch movetoworkspacesilent " + targetWs + ",address:" + toRestore[r]);
        }
        return { mode: "restore", addresses: toRestore, targetWs: targetWs, commands: restoreCmds };
    }

    var activeWs = Number(activeWorkspaceId) > 0 ? Math.round(Number(activeWorkspaceId)) : -1;
    var activeAddr = normalizeHyprAddress(activeWindowAddress);
    if (activeWs <= 0 && activeAddr) {
        for (var a = 0; a < liveHypr.length; a++) {
            var hc = liveHypr[a];
            if (hc && normalizeHyprAddress(hc.address) === activeAddr && Number(hc.wsId) > 0) {
                activeWs = Math.round(Number(hc.wsId));
                break;
            }
        }
    }
    if (activeWs <= 0) {
        for (var b = 0; b < liveHypr.length; b++) {
            var fc = liveHypr[b];
            if (fc && Number(fc.wsId) > 0) {
                activeWs = Math.round(Number(fc.wsId));
                break;
            }
        }
    }
    if (activeWs <= 0) {
        return { mode: "noop", addresses: [], targetWs: -1, commands: [] };
    }

    var peekAddrs = [];
    var peekCmds = [];
    for (var p = 0; p < liveHypr.length; p++) {
        var pc = liveHypr[p];
        if (!pc || !pc.address) continue;
        if (Math.round(Number(pc.wsId)) === activeWs) {
            var addr = String(pc.address);
            peekAddrs.push(addr);
            peekCmds.push("dispatch movetoworkspacesilent special:desktop_peek,address:" + addr);
        }
    }
    if (peekAddrs.length === 0) {
        return { mode: "noop", addresses: [], targetWs: -1, commands: [] };
    }
    return { mode: "peek", addresses: peekAddrs, targetWs: activeWs, commands: peekCmds };
}

function shallowBoolMapEqual(a, b) {
    if (a === b) return true;
    if (!a || !b) return false;
    var ka = Object.keys(a);
    var kb = Object.keys(b);
    if (ka.length !== kb.length) return false;
    for (var i = 0; i < ka.length; i++) {
        var k = ka[i];
        if (!!a[k] !== !!b[k]) return false;
    }
    return true;
}

function clientsSignature(list) {
    if (!Array.isArray(list) || list.length === 0) return "";
    var out = [];
    for (var i = 0; i < list.length; i++) {
        var c = list[i];
        if (!c) continue;
        out.push(
            String(c.address || "") + "|" +
            String(c.wsId !== undefined ? c.wsId : "") + "|" +
            String(c.className || "") + "|" +
            String(c.initialClass || "") + "|" +
            String(c.title || "") + "|" +
            String(c.monitorName || "") + "|" +
            (c.floating ? "1" : "0") +
            (c.fullscreen ? "1" : "0") +
            (c.minimized ? "1" : "0") + "|" +
            (c.at ? (c.at[0] + "," + c.at[1]) : "") + "|" +
            (c.size ? (c.size[0] + "," + c.size[1]) : "")
        );
    }
    return out.join("\n");
}

function formatMMSS(secs) {
    var s = Math.max(0, Math.floor(Number(secs) || 0));
    var m = Math.floor(s / 60);
    var r = s % 60;
    return String(m).padStart(2, "0") + ":" + String(r).padStart(2, "0");
}
