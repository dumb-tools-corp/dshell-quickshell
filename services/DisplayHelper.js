.pragma library

// Pure monitor topology, Lua command generation, preset/placement math, and DDC output parsing for Display.qml.

var DDC_PROBE_SCRIPT =
    "if ! command -v ddcutil >/dev/null 2>&1; then echo '__NO_DDC__'; exit 0; fi; " +
    "ddcutil detect --brief 2>/dev/null | awk '/I2C bus:/{bus=$NF; sub(\"/dev/i2c-\",\"\",bus)} /DRM connector:/{conn=$NF; sub(/^card[0-9]+-/,\"\",conn); if(bus!=\"\" && conn!=\"\") print conn \"|\" bus; bus=\"\"; conn=\"\"}' | while IFS='|' read -r conn bus; do " +
    "  val=$(ddcutil --bus \"$bus\" --brief getvcp 10 2>/dev/null | awk '{print $4}'); " +
    "  echo \"$conn|$bus|${val:-50}\"; " +
    "done";

function isInternal(mon) {
    if (!mon) return false;
    var name = String(mon.name || "");
    return name.indexOf("eDP") === 0 || name.indexOf("LVDS") === 0 || name.indexOf("DSI") === 0;
}

function findMonitor(monitors, name) {
    var n = String(name || "").trim();
    if (!n || !Array.isArray(monitors)) return null;
    for (var i = 0; i < monitors.length; i++) {
        if (monitors[i] && monitors[i].name === n) return monitors[i];
    }
    return null;
}

function logicalSize(mon) {
    if (!mon) return { width: 1920, height: 1080 };
    var sc = Number(mon.scale) > 0 ? Number(mon.scale) : 1.0;
    var tr = Number(mon.transform) || 0;
    var swapped = (tr % 2) === 1;
    var rawW = Number(mon.width) || 1920;
    var rawH = Number(mon.height) || 1080;
    return {
        width: Math.max(320, Math.round((swapped ? rawH : rawW) / sc)),
        height: Math.max(200, Math.round((swapped ? rawW : rawH) / sc))
    };
}

function formatMode(m) {
    if (!m) return "";
    var hz = Math.round(Number(m.refreshRate || 60));
    return m.width + "×" + m.height + "@" + hz + "Hz";
}

function primarySummary(monitors, activePreset, enabledCount) {
    if (!Array.isArray(monitors) || monitors.length === 0) return "Displays";
    if (monitors.length > 1) {
        if (activePreset === "mirror") return "Mirroring (" + monitors.length + ")";
        if (activePreset === "external") return "External only";
        if (activePreset === "internal") return "Built-in only";
        return enabledCount + " displays";
    }
    var m = monitors[0];
    var sc = Number(m.scale || 1).toFixed(2).replace(/\.?0+$/, "");
    return m.width + "×" + m.height + " · " + sc + "×";
}

function detectPreset(list, intr, exts) {
    if (!Array.isArray(list) || list.length < 2 || !intr || !Array.isArray(exts) || exts.length === 0) {
        return { activePreset: "", hasPlacement: false, activePlacement: "" };
    }
    var anyExtEnabled = false;
    var allExtMirrored = true;
    for (var i = 0; i < exts.length; i++) {
        var e = exts[i];
        if (!e.disabled) anyExtEnabled = true;
        if (!e.mirrorOf || e.mirrorOf === "none") allExtMirrored = false;
    }
    if (allExtMirrored && anyExtEnabled) {
        return { activePreset: "mirror", hasPlacement: false, activePlacement: "" };
    }
    if (intr.disabled && anyExtEnabled) {
        return { activePreset: "external", hasPlacement: false, activePlacement: "" };
    }
    if (!intr.disabled && !anyExtEnabled) {
        return { activePreset: "internal", hasPlacement: false, activePlacement: "" };
    }
    var primaryExt = exts[0];
    var place = "right";
    if (primaryExt.x < intr.x) place = "left";
    else if (primaryExt.y < intr.y) place = "above";
    else if (primaryExt.y > intr.y) place = "below";
    return { activePreset: "extend", hasPlacement: true, activePlacement: place };
}

function parseBitdepth(m) {
    if (typeof m.bitdepth === "number" && m.bitdepth > 0) return Math.round(m.bitdepth);
    var fmt = String(m.currentFormat || "").toUpperCase();
    if (fmt.indexOf("2101010") >= 0 || fmt.indexOf("101010") >= 0 || fmt.indexOf("161616") >= 0) return 10;
    return 8;
}

function parseMonitors(raw, configuredVrr) {
    var arr = JSON.parse(raw);
    if (!Array.isArray(arr)) return null;
    var cleaned = [];
    for (var i = 0; i < arr.length; i++) {
        var m = arr[i];
        if (!m || !m.name) continue;
        var modes = Array.isArray(m.availableModes) ? m.availableModes : [];
        var uniqModes = [];
        var seen = {};
        for (var j = 0; j < modes.length; j++) {
            var s = String(modes[j]);
            if (!seen[s]) {
                seen[s] = true;
                uniqModes.push(s);
            }
        }
        var cmRaw = String(m.colorManagementPreset || "auto").trim().toLowerCase();
        var hw = (m.hardwareDetails && typeof m.hardwareDetails === "object") ? m.hardwareDetails : {};
        var liveVrr = !!m.vrr;
        var capVrr = hw.vrrCapable !== undefined ? !!hw.vrrCapable : true;
        var cfgVrr = (configuredVrr && configuredVrr[String(m.name)] !== undefined)
            ? Number(configuredVrr[String(m.name)])
            : (typeof m.vrr === "number" ? m.vrr : (liveVrr ? 1 : 0));
        var resolvedVrr = capVrr ? cfgVrr : 0;
        cleaned.push({
            id: m.id,
            name: String(m.name),
            description: String(m.description || m.model || m.name),
            make: String(m.make || ""),
            model: String(m.model || ""),
            width: Number(m.width) || 1920,
            height: Number(m.height) || 1080,
            refreshRate: Number(m.refreshRate) || 60,
            x: Number(m.x) || 0,
            y: Number(m.y) || 0,
            scale: Number(m.scale) || 1.0,
            transform: Number(m.transform) || 0,
            disabled: !!m.disabled,
            focused: !!m.focused,
            mirrorOf: String(m.mirrorOf || "none"),
            vrr: resolvedVrr,
            vrrLive: liveVrr,
            bitdepth: parseBitdepth(m),
            colorManagementPreset: cmRaw || "auto",
            currentFormat: String(m.currentFormat || ""),
            hdrCapable: !!hw.hdr,
            vrrCapable: capVrr,
            availableModes: uniqModes
        });
    }
    return cleaned;
}

function evaluateVrrVerify(cleaned, pv) {
    var targetMon = null;
    for (var i = 0; i < cleaned.length; i++) {
        if (cleaned[i].name === pv.name) { targetMon = cleaned[i]; break; }
    }
    if (!targetMon) {
        return { message: "Adaptive Sync: monitor " + pv.name + " not found", clearVrr: false };
    }
    if (pv.mode > 0 && !targetMon.vrrCapable) {
        return { message: "Adaptive Sync (VRR) not supported by " + pv.name, clearVrr: true };
    }
    if (pv.mode === 1 && !targetMon.vrrLive) {
        return { message: "Adaptive Sync failed to activate on " + pv.name, clearVrr: true };
    }
    if (pv.mode === 2) {
        return { message: "Adaptive Sync set to Fullscreen on " + pv.name + (targetMon.vrrLive ? " (active)" : " (armed)"), clearVrr: false };
    }
    if (pv.mode === 1) {
        return { message: "Adaptive Sync active on " + pv.name, clearVrr: false };
    }
    return { message: "Adaptive Sync turned Off on " + pv.name, clearVrr: false };
}

function escapeLua(s) {
    return String(s || "")
        .replace(/\\/g, "\\\\")
        .replace(/'/g, "\\'")
        .replace(/"/g, '\\"')
        .replace(/\r/g, "\\r")
        .replace(/\n/g, "\\n");
}

function buildMonitorLua(mon, opts) {
    if (!mon || !mon.name) return "";
    var o = opts || {};
    var name = escapeLua(mon.name);
    if (o.disabled === true) {
        return "hl.monitor({ output = '" + name + "', disabled = true })";
    }
    var rawW = Number(mon.width);
    var rawH = Number(mon.height);
    var rawHz = Number(mon.refreshRate);
    var w = Number.isFinite(rawW) && rawW > 0 ? Math.round(rawW) : 1920;
    var h = Number.isFinite(rawH) && rawH > 0 ? Math.round(rawH) : 1080;
    var hz = Number.isFinite(rawHz) && rawHz > 0 ? Math.round(rawHz) : 60;
    var mode = o.mode ? String(o.mode).replace(/Hz$/i, "")
                      : (w + "x" + h + "@" + hz);
    var rawScale = o.scale !== undefined ? Number(o.scale) : Number(mon.scale);
    var scale = (Number.isFinite(rawScale) && rawScale > 0) ? rawScale : 1;
    var rawTr = o.transform !== undefined ? Number(o.transform) : Number(mon.transform);
    var transform = Number.isFinite(rawTr) ? Math.max(0, Math.min(7, Math.round(rawTr))) : 0;
    var rawX = Number(mon.x);
    var rawY = Number(mon.y);
    var mx = Number.isFinite(rawX) ? Math.round(rawX) : 0;
    var my = Number.isFinite(rawY) ? Math.round(rawY) : 0;
    var pos = o.position !== undefined
        ? String(o.position)
        : (mon.disabled ? "auto" : (mx + "x" + my));

    var extra = "";
    var vrrVal = (o.vrr !== undefined && o.vrr !== null)
        ? Math.max(0, Math.min(2, Math.round(Number(o.vrr) || 0)))
        : (mon.vrr ? (typeof mon.vrr === "number" ? mon.vrr : 1) : 0);
    if (o.vrr !== undefined || vrrVal > 0) {
        extra += ", vrr = " + vrrVal;
    }

    var bits = (o.bitdepth !== undefined && o.bitdepth !== null)
        ? (Number(o.bitdepth) === 10 ? 10 : 8)
        : Number(mon.bitdepth || 8);
    if (o.bitdepth !== undefined || bits === 10) {
        extra += ", bitdepth = " + bits;
    }

    var cm = (o.cm !== undefined && o.cm !== null)
        ? String(o.cm).trim().toLowerCase()
        : String(mon.colorManagementPreset || "").trim().toLowerCase();
    if (o.cm !== undefined && cm.length > 0) {
        extra += ", cm = '" + escapeLua(cm) + "'";
    } else if (cm.length > 0 && cm !== "auto" && cm !== "srgb") {
        extra += ", cm = '" + escapeLua(cm) + "'";
    }

    if (o.mirror && String(o.mirror).length > 0 && o.mirror !== "none") {
        extra += ", mirror = '" + escapeLua(o.mirror) + "'";
    }

    return "hl.monitor({ output = '" + name + "', mode = '" + escapeLua(mode)
        + "', position = '" + escapeLua(pos) + "', scale = " + scale + ", transform = " + transform + extra + " })";
}

function captureRevertSnapshot(monitors) {
    var list = Array.isArray(monitors) ? monitors : [];
    if (list.length === 0) return null;
    var cmds = [];
    for (var i = 0; i < list.length; i++) {
        var m = list[i];
        if (!m || !m.name) continue;
        if (m.disabled) {
            cmds.push(buildMonitorLua(m, { disabled: true }));
        } else {
            var opts = {};
            if (m.mirrorOf && m.mirrorOf !== "none") opts.mirror = m.mirrorOf;
            cmds.push(buildMonitorLua(m, opts));
        }
    }
    return cmds.length > 0 ? cmds : null;
}

function buildPresetCommands(preset, list, intr, exts) {
    if (!Array.isArray(list) || list.length < 2 || !intr || !Array.isArray(exts) || exts.length === 0) return "";
    var cmds = [];
    if (preset === "mirror") {
        cmds.push(buildMonitorLua(intr, { disabled: false, position: "auto" }));
        for (var i = 0; i < exts.length; i++) {
            cmds.push(buildMonitorLua(exts[i], { disabled: false, position: "auto", mirror: intr.name }));
        }
    } else if (preset === "external") {
        for (var j = 0; j < exts.length; j++) {
            cmds.push(buildMonitorLua(exts[j], { disabled: false, position: "auto" }));
        }
        cmds.push("hl.monitor({ output = '" + escapeLua(intr.name) + "', disabled = true })");
    } else if (preset === "internal") {
        cmds.push(buildMonitorLua(intr, { disabled: false, position: "auto" }));
        for (var k = 0; k < exts.length; k++) {
            cmds.push("hl.monitor({ output = '" + escapeLua(exts[k].name) + "', disabled = true })");
        }
    } else {
        for (var m = 0; m < list.length; m++) {
            cmds.push(buildMonitorLua(list[m], { disabled: false, position: "auto" }));
        }
    }
    return cmds.filter(function (s) { return s.length > 0; }).join("; ");
}

function computePlaceMonitor(list, targetName, relation, anchorName, internalMonitor, externalMonitor) {
    if (!Array.isArray(list) || list.length < 2) return null;
    var target = findMonitor(list, targetName) || externalMonitor;
    var anchor = findMonitor(list, anchorName) || internalMonitor;
    if (!target) return null;
    if (!anchor || anchor.name === target.name) {
        anchor = null;
        for (var i = 0; i < list.length; i++) {
            if (list[i].name !== target.name && !list[i].disabled) { anchor = list[i]; break; }
        }
        if (!anchor) {
            for (var j = 0; j < list.length; j++) {
                if (list[j].name !== target.name) { anchor = list[j]; break; }
            }
        }
    }
    if (!anchor) return null;

    var rel = String(relation || "right").toLowerCase();
    var tSz = logicalSize(target);
    var aSz = logicalSize(anchor);

    var posMap = {};
    for (var k = 0; k < list.length; k++) {
        var m = list[k];
        if (!m.disabled || m.name === target.name || m.name === anchor.name) {
            posMap[m.name] = { x: Math.round(Number(m.x) || 0), y: Math.round(Number(m.y) || 0) };
        }
    }

    var ax = posMap[anchor.name].x;
    var ay = posMap[anchor.name].y;
    var tx = ax + aSz.width;
    var ty = ay;
    if (rel === "left") { tx = ax - tSz.width; ty = ay; }
    else if (rel === "above") { tx = ax; ty = ay - tSz.height; }
    else if (rel === "below") { tx = ax; ty = ay + aSz.height; }
    posMap[target.name] = { x: Math.round(tx), y: Math.round(ty) };

    var minX = 1e9, minY = 1e9;
    var names = Object.keys(posMap);
    for (var n = 0; n < names.length; n++) {
        if (posMap[names[n]].x < minX) minX = posMap[names[n]].x;
        if (posMap[names[n]].y < minY) minY = posMap[names[n]].y;
    }
    if (!isFinite(minX)) minX = 0;
    if (!isFinite(minY)) minY = 0;

    var cmds = [];
    for (var c = 0; c < list.length; c++) {
        var cm = list[c];
        if (!posMap[cm.name]) continue;
        var nx = Math.round(posMap[cm.name].x - minX);
        var ny = Math.round(posMap[cm.name].y - minY);
        cmds.push(buildMonitorLua(cm, { disabled: false, position: nx + "x" + ny }));
    }
    return {
        luaExpr: cmds.filter(function (s) { return s.length > 0; }).join("; "),
        updatePlacement: !!(externalMonitor && target.name === externalMonitor.name),
        placement: rel
    };
}

function formatSavedLayoutLua(monitors) {
    var lines = [
        "-- Auto-managed by Quickshell Display Manager (dshell).",
        "-- Saved monitor topology; conf/devices.lua is never modified."
    ];
    for (var i = 0; i < monitors.length; i++) {
        var m = monitors[i];
        var name = escapeLua(m.name);
        if (m.disabled) {
            lines.push("hl.monitor({ output = '" + name + "', disabled = true })");
        } else {
            var mw = Number.isFinite(Number(m.width)) && Number(m.width) > 0 ? Math.round(Number(m.width)) : 1920;
            var mh = Number.isFinite(Number(m.height)) && Number(m.height) > 0 ? Math.round(Number(m.height)) : 1080;
            var mhz = Number.isFinite(Number(m.refreshRate)) && Number(m.refreshRate) > 0 ? Math.round(Number(m.refreshRate)) : 60;
            var mx = Number.isFinite(Number(m.x)) ? Math.round(Number(m.x)) : 0;
            var my = Number.isFinite(Number(m.y)) ? Math.round(Number(m.y)) : 0;
            var mode = mw + "x" + mh + "@" + mhz;
            var pos = mx + "x" + my;
            var mScaleNum = Number(m.scale);
            var scale = (Number.isFinite(mScaleNum) && mScaleNum > 0 ? mScaleNum : 1).toFixed(2).replace(/\.?0+$/, "");
            var extra = "";
            var trNum = Number(m.transform);
            if (Number.isFinite(trNum) && trNum !== 0) extra += ", transform = " + Math.max(0, Math.min(7, Math.round(trNum)));
            if (m.vrr) {
                var vrrNum = typeof m.vrr === "number" && Number.isFinite(m.vrr) ? Math.max(0, Math.min(2, Math.round(m.vrr))) : 1;
                if (vrrNum > 0) extra += ", vrr = " + vrrNum;
            }
            if (Number(m.bitdepth) === 10) extra += ", bitdepth = 10";
            var cm = String(m.colorManagementPreset || "").trim().toLowerCase();
            if (cm.length > 0 && cm !== "auto" && cm !== "srgb") {
                extra += ", cm = '" + escapeLua(cm) + "'";
            }
            if (m.mirrorOf && m.mirrorOf !== "none") extra += ", mirror = '" + escapeLua(m.mirrorOf) + "'";
            lines.push("hl.monitor({ output = '" + name + "', mode = '" + mode + "', position = '" + pos + "', scale = " + scale + extra + " })");
        }
    }
    return lines.join("\n") + "\n";
}

function parseDdcProbeOutput(raw) {
    var t = String(raw || "").trim();
    if (t === "__NO_DDC__") {
        return { available: false, map: {} };
    }
    var map = {};
    var lines = t.split("\n");
    for (var i = 0; i < lines.length; i++) {
        var parts = lines[i].split("|");
        if (parts.length >= 3) {
            var pct = parseInt(parts[2]);
            map[parts[0].trim()] = {
                bus: parts[1].trim(),
                percent: isNaN(pct) ? 50 : Math.max(0, Math.min(100, pct))
            };
        }
    }
    return { available: true, map: map };
}
