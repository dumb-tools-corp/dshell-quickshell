pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Single source of truth for Hyprland monitor topology (2, 3+ monitors), presets,
// interactive coordinate positioning, scale/mode/transform/VRR/HDR/10-bit controls,
// and optional external monitor brightness via ddcutil.
Singleton {
    id: root

    readonly property string savedLayoutPath: Quickshell.env("HOME") + "/.config/hypr/conf/dshell-monitors.lua"
    readonly property string helperBin: Quickshell.env("HOME") + "/.local/bin/dshell-ctl"
    property var monitors: []          // Parsed from `hyprctl monitors all -j`
    property bool busy: false
    property bool ddcAvailable: false
    property var ddcMap: ({})          // monitorName -> { bus, percent }
    property string activePreset: ""   // "extend" | "mirror" | "external" | "internal" | ""
    property string activePlacement: "right" // "left" | "right" | "above" | "below"

    // 15s auto-revert confirmation state for display changes
    property bool pendingRevert: false
    property int revertSecondsLeft: 0
    property var _revertSnapshot: null

    property var _evalQueue: []
    property string _layoutWritePayload: ""
    property string _layoutQueuedPayload: ""
    property bool _hasQueuedLayoutWrite: false
    property bool _reloadAfterLayoutWrite: false

    readonly property int count: monitors.length
    readonly property int enabledCount: {
        let n = 0;
        for (let i = 0; i < monitors.length; i++) if (!monitors[i].disabled) n++;
        return n;
    }

    readonly property var internalMonitor: {
        for (let i = 0; i < monitors.length; i++) {
            if (isInternal(monitors[i])) return monitors[i];
        }
        return monitors.length > 0 ? monitors[0] : null;
    }

    readonly property var externalMonitors: {
        const intr = internalMonitor;
        const out = [];
        for (let i = 0; i < monitors.length; i++) {
            if (!intr || monitors[i].name !== intr.name) out.push(monitors[i]);
        }
        return out;
    }

    readonly property var externalMonitor: externalMonitors.length > 0 ? externalMonitors[0] : null

    readonly property string primarySummary: {
        if (monitors.length === 0) return "Displays";
        if (monitors.length > 1) {
            if (activePreset === "mirror") return "Mirroring (" + monitors.length + ")";
            if (activePreset === "external") return "External only";
            if (activePreset === "internal") return "Built-in only";
            return enabledCount + " displays";
        }
        const m = monitors[0];
        const sc = Number(m.scale || 1).toFixed(2).replace(/\.?0+$/, "");
        return m.width + "×" + m.height + " · " + sc + "×";
    }

    function isInternal(mon) {
        if (!mon) return false;
        const name = String(mon.name || "");
        return name.indexOf("eDP") === 0 || name.indexOf("LVDS") === 0 || name.indexOf("DSI") === 0;
    }

    function findMonitor(name) {
        const n = String(name || "").trim();
        if (!n) return null;
        for (let i = 0; i < root.monitors.length; i++) {
            if (root.monitors[i] && root.monitors[i].name === n) return root.monitors[i];
        }
        return null;
    }

    function logicalSize(mon) {
        if (!mon) return { width: 1920, height: 1080 };
        const sc = Number(mon.scale) > 0 ? Number(mon.scale) : 1.0;
        const tr = Number(mon.transform) || 0;
        const swapped = (tr % 2) === 1;
        const rawW = Number(mon.width) || 1920;
        const rawH = Number(mon.height) || 1080;
        return {
            width: Math.max(320, Math.round((swapped ? rawH : rawW) / sc)),
            height: Math.max(200, Math.round((swapped ? rawW : rawH) / sc))
        };
    }

    function formatMode(m) {
        if (!m) return "";
        const hz = Math.round(Number(m.refreshRate || 60));
        return m.width + "×" + m.height + "@" + hz + "Hz";
    }

    function refresh() {
        if (!monProc.running) monProc.running = true;
    }

    function refreshDdc() {
        // Only probe ddcutil if external monitors exist and not already scanning
        if (externalMonitors.length === 0 || ddcProbeProc.running) return;
        ddcProbeProc.running = true;
    }

    function detectPreset(list) {
        if (!Array.isArray(list) || list.length < 2) {
            root.activePreset = "";
            return;
        }
        const intr = root.internalMonitor;
        const exts = root.externalMonitors;
        if (!intr || exts.length === 0) {
            root.activePreset = "";
            return;
        }

        let anyExtEnabled = false;
        let allExtMirrored = true;
        for (let i = 0; i < exts.length; i++) {
            const e = exts[i];
            if (!e.disabled) anyExtEnabled = true;
            if (!e.mirrorOf || e.mirrorOf === "none") allExtMirrored = false;
        }

        if (allExtMirrored && anyExtEnabled) {
            root.activePreset = "mirror";
        } else if (intr.disabled && anyExtEnabled) {
            root.activePreset = "external";
        } else if (!intr.disabled && !anyExtEnabled) {
            root.activePreset = "internal";
        } else {
            root.activePreset = "extend";
            const primaryExt = exts[0];
            if (primaryExt.x < intr.x) root.activePlacement = "left";
            else if (primaryExt.y < intr.y) root.activePlacement = "above";
            else if (primaryExt.y > intr.y) root.activePlacement = "below";
            else root.activePlacement = "right";
        }
    }

    function parseBitdepth(m) {
        if (typeof m.bitdepth === "number" && m.bitdepth > 0) return Math.round(m.bitdepth);
        const fmt = String(m.currentFormat || "").toUpperCase();
        if (fmt.indexOf("2101010") >= 0 || fmt.indexOf("101010") >= 0 || fmt.indexOf("161616") >= 0) return 10;
        return 8;
    }

    function parseMonitors(raw) {
        try {
            const arr = JSON.parse(raw);
            if (!Array.isArray(arr)) return;
            const cleaned = [];
            for (let i = 0; i < arr.length; i++) {
                const m = arr[i];
                if (!m || !m.name) continue;
                const modes = Array.isArray(m.availableModes) ? m.availableModes : [];
                const uniqModes = [];
                const seen = ({});
                for (let j = 0; j < modes.length; j++) {
                    const s = String(modes[j]);
                    if (!seen[s]) {
                        seen[s] = true;
                        uniqModes.push(s);
                    }
                }
                const cmRaw = String(m.colorManagementPreset || "auto").trim().toLowerCase();
                const hw = (m.hardwareDetails && typeof m.hardwareDetails === "object") ? m.hardwareDetails : ({});
                const liveVrr = !!m.vrr;
                const capVrr = hw.vrrCapable !== undefined ? !!hw.vrrCapable : true;
                const cfgVrr = (root.configuredVrr && root.configuredVrr[String(m.name)] !== undefined)
                    ? Number(root.configuredVrr[String(m.name)])
                    : (typeof m.vrr === "number" ? m.vrr : (liveVrr ? 1 : 0));
                const resolvedVrr = capVrr ? cfgVrr : 0;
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
            root.monitors = cleaned;
            root.detectPreset(cleaned);
            if (root._pendingVrrVerify) {
                const pv = root._pendingVrrVerify;
                root._pendingVrrVerify = null;
                const targetMon = cleaned.find(x => x.name === pv.name);
                const labels = ["Off", "On", "Fullscreen"];
                const modeLabel = labels[pv.mode] || String(pv.mode);
                if (!targetMon) {
                    Notify.status("Adaptive Sync: monitor " + pv.name + " not found");
                } else if (pv.mode > 0 && !targetMon.vrrCapable) {
                    const nextCfg = Object.assign({}, root.configuredVrr);
                    nextCfg[pv.name] = 0;
                    root.configuredVrr = nextCfg;
                    Notify.status("Adaptive Sync (VRR) not supported by " + pv.name);
                } else if (pv.mode === 1 && !targetMon.vrrLive) {
                    const nextCfg = Object.assign({}, root.configuredVrr);
                    nextCfg[pv.name] = 0;
                    root.configuredVrr = nextCfg;
                    Notify.status("Adaptive Sync failed to activate on " + pv.name);
                } else if (pv.mode === 2) {
                    Notify.status("Adaptive Sync set to Fullscreen on " + pv.name + (targetMon.vrrLive ? " (active)" : " (armed)"));
                } else if (pv.mode === 1) {
                    Notify.status("Adaptive Sync active on " + pv.name);
                } else {
                    Notify.status("Adaptive Sync turned Off on " + pv.name);
                }
            }
        } catch (e) {}
    }

    property var configuredVrr: ({})
    property var _pendingVrrVerify: null

    function escapeLua(s) {
        return String(s || "")
            .replace(/\\/g, "\\\\")
            .replace(/'/g, "\\'")
            .replace(/"/g, '\\"')
            .replace(/\r/g, "\\r")
            .replace(/\n/g, "\\n");
    }

    function _flushEvalQueue() {
        if (applyProc.running) return;
        const q = Array.isArray(root._evalQueue) ? root._evalQueue.slice() : [];
        if (q.length === 0) {
            root.busy = false;
            refreshTimer.restart();
            return;
        }
        // Coalesce all pending Lua monitor commands into a single hyprctl eval call
        const combined = q.join("; ");
        root._evalQueue = [];
        root.busy = true;
        applyProc.command = ["hyprctl", "eval", combined];
        applyProc.running = true;
    }

    function runHyprEval(luaExpr) {
        const expr = String(luaExpr || "").trim();
        if (expr.length === 0) return;
        const q = Array.isArray(root._evalQueue) ? root._evalQueue.slice() : [];
        q.push(expr);
        root._evalQueue = q;
        root.busy = true;
        if (!applyProc.running) {
            evalFlushTimer.restart();
        }
    }

    Timer {
        id: evalFlushTimer
        interval: 15
        repeat: false
        onTriggered: root._flushEvalQueue()
    }

    function buildMonitorLua(mon, opts) {
        if (!mon || !mon.name) return "";
        const o = opts || ({});
        const name = escapeLua(mon.name);
        if (o.disabled === true) {
            return "hl.monitor({ output = '" + name + "', disabled = true })";
        }
        const mode = o.mode ? String(o.mode).replace(/Hz$/i, "")
                            : (mon.width + "x" + mon.height + "@" + Math.round(mon.refreshRate));
        const scale = o.scale !== undefined ? Number(o.scale) : Number(mon.scale || 1);
        const transform = o.transform !== undefined ? Number(o.transform) : Number(mon.transform || 0);
        const pos = o.position !== undefined
            ? String(o.position)
            : (mon.disabled ? "auto" : (Math.round(Number(mon.x) || 0) + "x" + Math.round(Number(mon.y) || 0)));

        let extra = "";
        const vrrVal = (o.vrr !== undefined && o.vrr !== null)
            ? Math.max(0, Math.min(2, Math.round(Number(o.vrr) || 0)))
            : (mon.vrr ? (typeof mon.vrr === "number" ? mon.vrr : 1) : 0);
        if (o.vrr !== undefined || vrrVal > 0) {
            extra += ", vrr = " + vrrVal;
        }

        const bits = (o.bitdepth !== undefined && o.bitdepth !== null)
            ? (Number(o.bitdepth) === 10 ? 10 : 8)
            : Number(mon.bitdepth || 8);
        if (o.bitdepth !== undefined || bits === 10) {
            extra += ", bitdepth = " + bits;
        }

        const cm = (o.cm !== undefined && o.cm !== null)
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

    function _captureRevertSnapshot() {
        const list = Array.isArray(root.monitors) ? root.monitors : [];
        if (list.length === 0) return null;
        const cmds = [];
        for (let i = 0; i < list.length; i++) {
            const m = list[i];
            if (!m || !m.name) continue;
            if (m.disabled) {
                cmds.push(buildMonitorLua(m, { disabled: true }));
            } else {
                const opts = {};
                if (m.mirrorOf && m.mirrorOf !== "none") opts.mirror = m.mirrorOf;
                cmds.push(buildMonitorLua(m, opts));
            }
        }
        return cmds.length > 0 ? cmds : null;
    }

    function _armAutoRevert() {
        if (!root.pendingRevert) {
            const snap = _captureRevertSnapshot();
            if (!snap) return;
            root._revertSnapshot = snap;
        }
        root.revertSecondsLeft = 15;
        root.pendingRevert = true;
        revertCountdownTimer.restart();
    }

    function applyWithRevert(luaExpr) {
        const expr = String(luaExpr || "").trim();
        if (expr.length === 0) return;
        _armAutoRevert();
        runHyprEval(expr);
    }

    function confirmPendingLayout() {
        revertCountdownTimer.stop();
        root.pendingRevert = false;
        root.revertSecondsLeft = 0;
        root._revertSnapshot = null;
        Notify.status("Display layout confirmed");
    }

    function revertPendingLayout() {
        revertCountdownTimer.stop();
        const snap = root._revertSnapshot;
        root.pendingRevert = false;
        root.revertSecondsLeft = 0;
        root._revertSnapshot = null;
        if (Array.isArray(snap) && snap.length > 0) {
            runHyprEval(snap.join("; "));
            Notify.status("Display layout reverted");
        }
    }

    Timer {
        id: revertCountdownTimer
        interval: 1000
        repeat: true
        running: false
        onTriggered: {
            if (!root.pendingRevert) {
                stop();
                return;
            }
            if (root.revertSecondsLeft > 1) {
                root.revertSecondsLeft -= 1;
            } else {
                root.revertPendingLayout();
            }
        }
    }

    function applyMonitor(mon, opts) {
        if (!mon || !mon.name) return;
        const o = opts || ({});
        if (o.disabled === true && root.enabledCount <= 1 && !mon.disabled) {
            return; // Never disable last active display
        }
        const luaExpr = buildMonitorLua(mon, o);
        if (luaExpr.length > 0) applyWithRevert(luaExpr);
    }

    function setMonitorPosition(name, x, y) {
        const mon = findMonitor(name);
        const pos = Math.round(Number(x) || 0) + "x" + Math.round(Number(y) || 0);
        if (mon) {
            applyMonitor(mon, { position: pos });
            return;
        }
        const n = String(name || "").trim();
        if (n.length > 0) {
            applyWithRevert("hl.monitor({ output = '" + escapeLua(n) + "', position = '" + escapeLua(pos) + "' })");
        }
    }

    function setVrr(name, mode) {
        const m = Math.max(0, Math.min(2, Math.round(Number(mode) || 0)));
        const n = String(name || "").trim();
        if (n.length > 0) {
            const mon = findMonitor(n);
            if (mon && !mon.vrrCapable && m > 0) {
                Notify.status("Adaptive Sync (VRR) is not supported by " + n);
                return;
            }
            const nextCfg = Object.assign({}, root.configuredVrr);
            nextCfg[n] = m;
            root.configuredVrr = nextCfg;
            root._pendingVrrVerify = { name: n, mode: m };
            const luaExpr = mon
                ? buildMonitorLua(mon, { vrr: m })
                : ("hl.monitor({ output = '" + escapeLua(n) + "', vrr = " + m + " })");
            if (luaExpr.length > 0) runHyprEval(luaExpr);
            return;
        }
        runHyprEval("hl.config({ misc = { vrr = " + m + " } })");
    }

    function setBitdepth(name, bits) {
        const b = Number(bits) === 10 ? 10 : 8;
        const n = String(name || "").trim();
        if (!n) return;
        const mon = findMonitor(n);
        if (mon) {
            const opts = { bitdepth: b };
            // Dropping back to 8-bit from HDR returns color management to auto
            if (b === 8 && (mon.colorManagementPreset === "hdr" || mon.colorManagementPreset === "hdredid")) {
                opts.cm = "auto";
            }
            applyMonitor(mon, opts);
            return;
        }
        applyWithRevert("hl.monitor({ output = '" + escapeLua(n) + "', bitdepth = " + b + " })");
    }

    function setColorManagement(name, preset) {
        const p = String(preset || "auto").trim().toLowerCase();
        const n = String(name || "").trim();
        if (!n) return;
        const needs10 = (p === "hdr" || p === "hdredid");
        const mon = findMonitor(n);
        if (mon) {
            const opts = { cm: p };
            if (needs10) opts.bitdepth = 10;
            applyMonitor(mon, opts);
            return;
        }
        const extra = needs10 ? ", bitdepth = 10" : "";
        applyWithRevert("hl.monitor({ output = '" + escapeLua(n) + "', cm = '" + escapeLua(p) + "'" + extra + " })");
    }

    function cycleDisplayMode() {
        if (!Array.isArray(root.monitors) || root.monitors.length < 2) {
            Notify.status("Single display connected");
            return;
        }
        const order = ["extend", "mirror", "external", "internal"];
        const idx = order.indexOf(root.activePreset);
        const next = order[(idx + 1) % order.length];
        setPreset(next);
        const labels = {
            "extend": "Extend displays",
            "mirror": "Mirror displays",
            "external": "External display only",
            "internal": "Built-in display only"
        };
        Notify.status("Display: " + (labels[next] || next));
    }

    function setPreset(preset) {
        const list = root.monitors || [];
        if (list.length < 2) return;
        const intr = root.internalMonitor;
        const exts = root.externalMonitors;
        if (!intr || exts.length === 0) return;

        const cmds = [];
        if (preset === "mirror") {
            cmds.push(buildMonitorLua(intr, { disabled: false, position: "auto" }));
            for (let i = 0; i < exts.length; i++) {
                cmds.push(buildMonitorLua(exts[i], { disabled: false, position: "auto", mirror: intr.name }));
            }
        } else if (preset === "external") {
            for (let i = 0; i < exts.length; i++) {
                cmds.push(buildMonitorLua(exts[i], { disabled: false, position: "auto" }));
            }
            cmds.push("hl.monitor({ output = '" + escapeLua(intr.name) + "', disabled = true })");
        } else if (preset === "internal") {
            cmds.push(buildMonitorLua(intr, { disabled: false, position: "auto" }));
            for (let i = 0; i < exts.length; i++) {
                cmds.push("hl.monitor({ output = '" + escapeLua(exts[i].name) + "', disabled = true })");
            }
        } else {
            // extend: enable all displays side-by-side cleanly
            for (let i = 0; i < list.length; i++) {
                cmds.push(buildMonitorLua(list[i], { disabled: false, position: "auto" }));
            }
        }
        applyWithRevert(cmds.filter(s => s.length > 0).join("; "));
    }

    // Place `targetName` relative to `anchorName` ("left" | "right" | "above" | "below"),
    // preserving all other connected monitors (works cleanly for 2, 3, or N monitors).
    function placeMonitor(targetName, relation, anchorName) {
        const list = root.monitors || [];
        if (list.length < 2) return;

        const target = findMonitor(targetName) || root.externalMonitor;
        let anchor = findMonitor(anchorName) || root.internalMonitor;
        if (!target) return;
        if (!anchor || anchor.name === target.name) {
            anchor = null;
            for (let i = 0; i < list.length; i++) {
                if (list[i].name !== target.name && !list[i].disabled) {
                    anchor = list[i];
                    break;
                }
            }
            if (!anchor) {
                for (let i = 0; i < list.length; i++) {
                    if (list[i].name !== target.name) { anchor = list[i]; break; }
                }
            }
        }
        if (!anchor) return;

        const rel = String(relation || "right").toLowerCase();
        const tSz = logicalSize(target);
        const aSz = logicalSize(anchor);

        const posMap = ({});
        for (let i = 0; i < list.length; i++) {
            const m = list[i];
            if (!m.disabled || m.name === target.name || m.name === anchor.name) {
                posMap[m.name] = { x: Math.round(Number(m.x) || 0), y: Math.round(Number(m.y) || 0) };
            }
        }

        const ax = posMap[anchor.name].x;
        const ay = posMap[anchor.name].y;
        let tx = ax + aSz.width;
        let ty = ay;
        if (rel === "left") {
            tx = ax - tSz.width;
            ty = ay;
        } else if (rel === "above") {
            tx = ax;
            ty = ay - tSz.height;
        } else if (rel === "below") {
            tx = ax;
            ty = ay + aSz.height;
        }
        posMap[target.name] = { x: Math.round(tx), y: Math.round(ty) };

        // Shift coordinates so the entire active topology starts at (0, 0)
        let minX = 1e9, minY = 1e9;
        const names = Object.keys(posMap);
        for (let i = 0; i < names.length; i++) {
            if (posMap[names[i]].x < minX) minX = posMap[names[i]].x;
            if (posMap[names[i]].y < minY) minY = posMap[names[i]].y;
        }
        if (!isFinite(minX)) minX = 0;
        if (!isFinite(minY)) minY = 0;

        const cmds = [];
        for (let i = 0; i < list.length; i++) {
            const m = list[i];
            if (!posMap[m.name]) continue;
            const nx = Math.round(posMap[m.name].x - minX);
            const ny = Math.round(posMap[m.name].y - minY);
            cmds.push(buildMonitorLua(m, { disabled: false, position: nx + "x" + ny }));
        }
        if (root.externalMonitor && target.name === root.externalMonitor.name) {
            root.activePlacement = rel;
        }
        applyWithRevert(cmds.filter(s => s.length > 0).join("; "));
    }

    function setRelativePlacement(side) {
        const intr = root.internalMonitor;
        const ext = root.externalMonitor;
        if (!intr || !ext) return;
        placeMonitor(ext.name, side, intr.name);
    }

    function _atomicWriteLayout(txt, reloadAfter) {
        root._reloadAfterLayoutWrite = !!reloadAfter;
        if (layoutWriteProc.running) {
            root._layoutQueuedPayload = txt;
            root._hasQueuedLayoutWrite = true;
            return;
        }
        root._layoutWritePayload = txt;
        layoutWriteProc.stdinEnabled = true;
        layoutWriteProc.running = true;
    }

    function saveLayout() {
        if (!Array.isArray(root.monitors) || root.monitors.length === 0) return;
        const lines = [
            "-- Auto-managed by Quickshell Display Manager (dshell).",
            "-- Saved monitor topology; conf/devices.lua is never modified."
        ];
        for (let i = 0; i < root.monitors.length; i++) {
            const m = root.monitors[i];
            const name = escapeLua(m.name);
            if (m.disabled) {
                lines.push("hl.monitor({ output = '" + name + "', disabled = true })");
            } else {
                const mode = m.width + "x" + m.height + "@" + Math.round(m.refreshRate);
                const pos = Math.round(m.x) + "x" + Math.round(m.y);
                const scale = Number(m.scale || 1).toFixed(2).replace(/\.?0+$/, "");
                let extra = "";
                if (m.transform) extra += ", transform = " + Number(m.transform);
                if (m.vrr) extra += ", vrr = " + (typeof m.vrr === "number" ? m.vrr : 1);
                if (Number(m.bitdepth) === 10) extra += ", bitdepth = 10";
                const cm = String(m.colorManagementPreset || "").trim().toLowerCase();
                if (cm.length > 0 && cm !== "auto" && cm !== "srgb") {
                    extra += ", cm = '" + escapeLua(cm) + "'";
                }
                if (m.mirrorOf && m.mirrorOf !== "none") extra += ", mirror = '" + escapeLua(m.mirrorOf) + "'";
                lines.push("hl.monitor({ output = '" + name + "', mode = '" + mode + "', position = '" + pos + "', scale = " + scale + extra + " })");
            }
        }
        root._atomicWriteLayout(lines.join("\n") + "\n", false);
        Notify.status("Monitor layout saved to conf/dshell-monitors.lua");
    }

    function resetSavedLayout() {
        root._atomicWriteLayout("-- Auto-managed by Quickshell Display Manager (dshell).\n-- No saved layout overrides.\n", true);
        Notify.status("Saved monitor layout cleared");
    }

    Process {
        id: layoutWriteProc
        command: [root.helperBin, "atomic-write", root.savedLayoutPath]
        stdinEnabled: true
        onStarted: {
            layoutWriteProc.write(root._layoutWritePayload);
            layoutWriteProc.stdinEnabled = false;
        }
        onExited: function (exitCode) {
            if (exitCode !== 0) {
                console.warn("Display: atomic_write dshell-monitors.lua failed with exit", exitCode);
            } else if (root._reloadAfterLayoutWrite) {
                root._reloadAfterLayoutWrite = false;
                Quickshell.execDetached(["hyprctl", "reload"]);
                refreshTimer.restart();
            }
            if (root._hasQueuedLayoutWrite) {
                root._hasQueuedLayoutWrite = false;
                root._layoutWritePayload = root._layoutQueuedPayload;
                root._layoutQueuedPayload = "";
                layoutWriteProc.stdinEnabled = true;
                layoutWriteProc.running = true;
            }
        }
    }

    IpcHandler {
        target: "display"
        function cycle(): void { root.cycleDisplayMode(); }
        function confirm(): void { root.confirmPendingLayout(); }
        function revert(): void { root.revertPendingLayout(); }
    }

    FileView {
        id: savedLayoutFile
        path: root.savedLayoutPath
        watchChanges: false
        printErrors: false
    }

    property var _ddcPending: ({})

    function _flushDdcQueue() {
        if (ddcSetProc.running) return;
        const keys = Object.keys(root._ddcPending || ({}));
        if (keys.length === 0) return;
        const bus = keys[0];
        const p = root._ddcPending[bus];
        const next = Object.assign({}, root._ddcPending);
        delete next[bus];
        root._ddcPending = next;
        ddcSetProc.command = ["ddcutil", "--bus", String(bus), "--noverify", "setvcp", "10", String(p)];
        ddcSetProc.running = true;
    }

    function setExternalBrightness(bus, percent) {
        const b = String(bus || "").trim();
        if (!b || !ddcAvailable) return;
        const p = Math.max(0, Math.min(100, Math.round(percent)));
        const next = Object.assign({}, root.ddcMap);
        for (const k in next) {
            if (next[k] && String(next[k].bus) === b) {
                next[k] = { bus: next[k].bus, percent: p };
            }
        }
        root.ddcMap = next;
        const q = Object.assign({}, root._ddcPending || ({}));
        q[b] = p;
        root._ddcPending = q;
        ddcDebounceTimer.restart();
    }

    Timer {
        id: ddcDebounceTimer
        interval: 150
        repeat: false
        onTriggered: root._flushDdcQueue()
    }

    Process {
        id: ddcSetProc
        onExited: root._flushDdcQueue()
    }

    Timer {
        id: refreshTimer
        interval: 280
        repeat: false
        onTriggered: root.refresh()
    }

    Process {
        id: monProc
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: root.parseMonitors(text)
        }
    }

    Process {
        id: applyProc
        onExited: (exitCode) => {
            if (exitCode !== 0 && root._pendingVrrVerify) {
                const pv = root._pendingVrrVerify;
                root._pendingVrrVerify = null;
                Notify.status("Adaptive Sync update failed on " + pv.name);
            }
            if (root._evalQueue && root._evalQueue.length > 0) {
                root._flushEvalQueue();
            } else {
                root.busy = false;
                refreshTimer.restart();
            }
        }
    }

    // Optional external monitor DDC/CI brightness detection (runs only when external displays exist)
    Process {
        id: ddcProbeProc
        command: [
            "sh", "-c",
            "if ! command -v ddcutil >/dev/null 2>&1; then echo '__NO_DDC__'; exit 0; fi; " +
            "ddcutil detect --brief 2>/dev/null | awk '/I2C bus:/{bus=$NF; sub(\"/dev/i2c-\",\"\",bus)} /DRM connector:/{conn=$NF; sub(/^card[0-9]+-/,\"\",conn); if(bus!=\"\" && conn!=\"\") print conn \"|\" bus; bus=\"\"; conn=\"\"}' | while IFS='|' read -r conn bus; do " +
            "  val=$(ddcutil --bus \"$bus\" --brief getvcp 10 2>/dev/null | awk '{print $4}'); " +
            "  echo \"$conn|$bus|${val:-50}\"; " +
            "done"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = String(text || "").trim();
                if (t === "__NO_DDC__") {
                    root.ddcAvailable = false;
                    root.ddcMap = ({});
                    return;
                }
                root.ddcAvailable = true;
                const map = ({});
                const lines = t.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const parts = lines[i].split("|");
                    if (parts.length >= 3) {
                        const pct = parseInt(parts[2]);
                        map[parts[0].trim()] = {
                            bus: parts[1].trim(),
                            percent: isNaN(pct) ? 50 : Math.max(0, Math.min(100, pct))
                        };
                    }
                }
                root.ddcMap = map;
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event ? String(event.name || "") : "";
            if (name === "monitoradded" || name === "monitorremoved"
                    || name === "monitoraddedv2" || name === "monitorremovedv2"
                    || name === "configreloaded") {
                refreshTimer.restart();
            }
        }
    }

    Component.onCompleted: root.refresh()
}
