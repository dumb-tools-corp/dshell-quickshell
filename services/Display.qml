pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "DisplayHelper.js" as DisplayHelper

// Single source of truth for Hyprland monitor topology (2, 3+ monitors), presets,
// interactive coordinate positioning, scale/mode/transform/VRR/HDR/10-bit controls,
// and optional external monitor brightness via ddcutil.
Singleton {
    id: root

    readonly property string savedLayoutPath: Quickshell.env("HOME") + "/.config/hypr/conf/dshell-monitors.lua"
    readonly property string helperBin: Quickshell.env("HOME") + "/.local/bin/dctl"
    property var monitors: []          // Parsed from `hyprctl monitors all -j`
    property bool busy: false
    property alias ddcAvailable: ddcCtrl.available
    property alias ddcMap: ddcCtrl.ddcMap
    property string activePreset: ""   // "extend" | "mirror" | "external" | "internal" | ""
    property string activePlacement: "right" // "left" | "right" | "above" | "below"

    // 15s auto-revert confirmation state for display changes
    property bool pendingRevert: false
    property int revertSecondsLeft: 0
    property var _revertSnapshot: null

    property var _evalQueue: []
    property bool _reloadAfterLayoutWrite: false
    property string _pendingWriteOkMsg: ""
    property string _pendingWriteFailMsg: ""
    property var configuredVrr: ({})
    property var _pendingVrrVerify: null
    property alias _ddcPending: ddcCtrl._ddcPending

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
    readonly property string primarySummary: DisplayHelper.primarySummary(monitors, activePreset, enabledCount)

    function isInternal(mon) { return DisplayHelper.isInternal(mon); }
    function findMonitor(name) { return DisplayHelper.findMonitor(root.monitors, name); }
    function logicalSize(mon) { return DisplayHelper.logicalSize(mon); }
    function formatMode(m) { return DisplayHelper.formatMode(m); }
    function parseBitdepth(m) { return DisplayHelper.parseBitdepth(m); }
    function escapeLua(s) { return DisplayHelper.escapeLua(s); }
    function buildMonitorLua(mon, opts) { return DisplayHelper.buildMonitorLua(mon, opts); }

    function refresh() {
        if (!monProc.running) monProc.running = true;
    }

    function refreshDdc() {
        ddcCtrl.refresh(externalMonitors.length > 0);
    }

    function detectPreset(list) {
        const res = DisplayHelper.detectPreset(list, root.internalMonitor, root.externalMonitors);
        root.activePreset = res.activePreset;
        if (res.hasPlacement) root.activePlacement = res.activePlacement;
    }

    function parseMonitors(raw) {
        try {
            const cleaned = DisplayHelper.parseMonitors(raw, root.configuredVrr);
            if (!cleaned) return;
            root.monitors = cleaned;
            root.detectPreset(cleaned);
            if (root._pendingVrrVerify) {
                const pv = root._pendingVrrVerify;
                root._pendingVrrVerify = null;
                const vrrRes = DisplayHelper.evaluateVrrVerify(cleaned, pv);
                if (vrrRes.clearVrr) {
                    const nextCfg = Object.assign({}, root.configuredVrr);
                    nextCfg[pv.name] = 0;
                    root.configuredVrr = nextCfg;
                }
                Notify.status(vrrRes.message);
            }
        } catch (e) {}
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

    function _captureRevertSnapshot() {
        return DisplayHelper.captureRevertSnapshot(root.monitors);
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
        const expr = DisplayHelper.buildPresetCommands(preset, root.monitors, root.internalMonitor, root.externalMonitors);
        if (expr.length > 0) applyWithRevert(expr);
    }

    // Place `targetName` relative to `anchorName` ("left" | "right" | "above" | "below"),
    // preserving all other connected monitors (works cleanly for 2, 3, or N monitors).
    function placeMonitor(targetName, relation, anchorName) {
        const res = DisplayHelper.computePlaceMonitor(
            root.monitors, targetName, relation, anchorName,
            root.internalMonitor, root.externalMonitor
        );
        if (!res) return;
        if (res.updatePlacement) root.activePlacement = res.placement;
        applyWithRevert(res.luaExpr);
    }

    function setRelativePlacement(side) {
        const intr = root.internalMonitor;
        const ext = root.externalMonitor;
        if (!intr || !ext) return;
        placeMonitor(ext.name, side, intr.name);
    }

    function _atomicWriteLayout(txt, reloadAfter, okMsg, failMsg) {
        root._reloadAfterLayoutWrite = !!reloadAfter;
        root._pendingWriteOkMsg = String(okMsg || "");
        root._pendingWriteFailMsg = String(failMsg || "");
        layoutWriter.write(txt);
    }

    function saveLayout() {
        if (!Array.isArray(root.monitors) || root.monitors.length === 0) return;
        root._atomicWriteLayout(
            DisplayHelper.formatSavedLayoutLua(root.monitors),
            false,
            "Monitor layout saved to conf/dshell-monitors.lua",
            "Failed to save monitor layout"
        );
    }

    function resetSavedLayout() {
        root._atomicWriteLayout(
            "-- Auto-managed by Quickshell Display Manager (dshell).\n-- No saved layout overrides.\n",
            true,
            "Saved monitor layout cleared",
            "Failed to clear saved monitor layout"
        );
    }

    function _flushDdcQueue() { ddcCtrl._flushDdcQueue(); }
    function setExternalBrightness(bus, percent) { ddcCtrl.setExternalBrightness(bus, percent); }

    DisplayDdcController {
        id: ddcCtrl
    }

    AtomicFileWriter {
        id: layoutWriter
        helperBin: root.helperBin
        targetPath: root.savedLayoutPath
        label: "Display (dshell-monitors.lua)"
        onFinished: function (ok) {
            const okMsg = root._pendingWriteOkMsg;
            const failMsg = root._pendingWriteFailMsg;
            const shouldReload = root._reloadAfterLayoutWrite;
            root._pendingWriteOkMsg = "";
            root._pendingWriteFailMsg = "";
            root._reloadAfterLayoutWrite = false;
            if (ok) {
                if (okMsg.length > 0) Notify.status(okMsg);
                if (shouldReload) {
                    Quickshell.execDetached(["hyprctl", "reload"]);
                    refreshTimer.restart();
                }
            } else if (failMsg.length > 0) {
                Notify.status(failMsg);
            }
        }
    }

    IpcHandler {
        target: "display"
        function cycle(): void { root.cycleDisplayMode(); }
        function confirm(): void { root.confirmPendingLayout(); }
        function revert(): void { root.revertPendingLayout(); }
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
