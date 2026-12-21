pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "HyprSettingsHelper.js" as HyprHelper
import ".."

// omaSettings-inspired live Hyprland & shell configuration engine:
// - Reads live Hyprland options via `hyprctl getoption`
// - Applies edits instantly via `hyprctl eval "hl.config(...)"`
// - Persists ONLY modified overrides safely to ~/.config/hypr/conf/dshell-overrides.lua
//   (never overwrites hand-edited decorations.lua / devices.lua / keymaps.lua)
// - Tracks session changes with per-change Undo and Undo All.
Singleton {
    id: root

    readonly property string overridesPath: Quickshell.env("HOME") + "/.config/hypr/conf/dshell-overrides.lua"
    readonly property string windowRulesPath: Quickshell.env("HOME") + "/.config/hypr/conf/dshell-windowrules.lua"
    readonly property string helperBin: Quickshell.env("HOME") + "/.local/bin/dctl"

    property bool loaded: false
    property bool _overridesLoaded: false
    property bool _stale: true
    property bool _active: false
    property var overrides: ({})       // "section.key" -> value (written to dshell-overrides.lua)
    property var history: []           // [{ id, label, domain, path, oldVal, newVal }]
    property int _nextHistoryId: 1
    property bool _reloadAfterOverridesWrite: false
    property bool _reloadAfterRulesWrite: false
    property var _pendingEvalMap: ({})
    property bool _pendingEvalSyncLayout: false

    // ---- Live Hyprland state (aligned with conf/decorations.lua defaults) ----
    property int gapsIn: 5
    property int gapsOut: 11
    property int borderSize: 1
    property string layout: "dwindle"
    property int rounding: 0
    property real activeOpacity: 0.98
    property real inactiveOpacity: 0.93
    property bool dimInactive: true
    property real dimStrength: 0.05
    property bool blurEnabled: true
    property int blurSize: 8
    property int blurPasses: 1
    property bool animationsEnabled: true

    // ---- Input & Devices ----
    property string kbLayout: "us"
    property int followMouse: 1
    property real sensitivity: 0.0
    property int repeatRate: 25
    property int repeatDelay: 600
    property bool naturalScroll: true
    property bool tapToClick: true

    function markActive(active) {
        root._active = !!active;
        if (root._active && (root._stale || !root.loaded)) {
            root.refreshAll();
        }
    }

    function refreshAll() {
        root._stale = false;
        if (!readProc.running) readProc.running = true;
    }

    function refresh() {
        root.refreshAll();
    }

    function recordChange(label, domain, path, oldVal, newVal) {
        const res = HyprHelper.coalesceHistory(root.history, root._nextHistoryId, label, domain, path, oldVal, newVal);
        if (!res.changed) return;
        root._nextHistoryId = res.nextId;
        root.history = res.history;
    }

    function luaLiteral(v) { return HyprHelper.luaLiteral(v); }
    function parseLuaValue(raw) { return HyprHelper.parseLuaValue(raw); }
    function parseOverridesLua(raw) { return HyprHelper.parseOverridesLua(raw); }
    function isValidLuaPath(path) { return HyprHelper.isValidLuaPath(path); }
    function buildLuaConfigExpr(path, val) { return HyprHelper.buildLuaConfigExpr(path, val); }
    function escapeLuaRegex(s) { return HyprHelper.escapeLuaRegex(s); }

    function _atomicWriteOverrides(txt) {
        overridesWriter.write(txt);
    }

    function _atomicWriteRules(txt) {
        rulesWriter.write(txt);
    }

    function writeOverridesFile() {
        overridesWriteTimer.restart();
    }

    function _flushOverridesWriteNow() {
        overridesWriteTimer.stop();
        root._atomicWriteOverrides(HyprHelper.formatOverridesLua(root.overrides));
    }

    function _flushEvalQueueNow() {
        evalCoalesceTimer.stop();
        const map = root._pendingEvalMap || ({});
        const keys = Object.keys(map);
        const syncLayout = root._pendingEvalSyncLayout;
        root._pendingEvalMap = ({});
        root._pendingEvalSyncLayout = false;
        const parts = [];
        for (let i = 0; i < keys.length; i++) {
            const expr = buildLuaConfigExpr(keys[i], map[keys[i]]);
            if (expr.length > 0) parts.push(expr);
        }
        if (syncLayout) {
            parts.push("if hypr_floating_layout then hypr_floating_layout.sync_all() end");
        }
        if (parts.length > 0) {
            Quickshell.execDetached(["hyprctl", "eval", parts.join("; ")]);
        }
    }

    function applyLocalProp(path, val) {
        const spec = HyprHelper.LUA_PATH_MAP[path];
        if (spec) root[spec.prop] = HyprHelper.coerceValue(spec.type, val);
    }

    function currentHyprValue(path) {
        const spec = HyprHelper.LUA_PATH_MAP[path];
        return spec ? root[spec.prop] : null;
    }

    function setHypr(path, val, label, skipHistory) {
        if (!isValidLuaPath(path)) {
            console.warn("HyprSettings: rejected invalid Lua key path:", path);
            return;
        }
        const oldVal = currentHyprValue(path);
        applyLocalProp(path, val);
        const next = Object.assign({}, root.overrides || ({}));
        next[path] = val;
        root.overrides = next;
        writeOverridesFile();

        const nextEval = Object.assign({}, root._pendingEvalMap || ({}));
        nextEval[path] = val;
        root._pendingEvalMap = nextEval;
        if (path === "general.layout") root._pendingEvalSyncLayout = true;
        evalCoalesceTimer.restart();

        if (path === "general.gaps_out" || path === "general.border_size") {
            gapSyncTimer.restart();
        }
        if (!skipHistory) {
            recordChange(label || path, "hypr", path, oldVal, val);
        }
    }

    function setConfig(key, val, label, skipHistory) {
        const oldVal = Config[key];
        Config.set(key, val);
        if (!skipHistory) {
            recordChange(label || key, "config", key, oldVal, val);
        }
    }

    function undoOne(id) {
        const list = root.history.slice();
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            if (item.id === id) {
                list.splice(i, 1);
                root.history = list;
                if (item.domain === "hypr") {
                    setHypr(item.path, item.oldVal, item.label, true);
                } else if (item.domain === "config") {
                    setConfig(item.path, item.oldVal, item.label, true);
                }
                return;
            }
        }
    }

    function undoAll() {
        const list = root.history.slice();
        root.history = [];
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            if (item.domain === "hypr") {
                setHypr(item.path, item.oldVal, item.label, true);
            } else if (item.domain === "config") {
                setConfig(item.path, item.oldVal, item.label, true);
            }
        }
        Notify.status("Reverted all session changes");
    }

    function resetHyprOverrides() {
        overridesWriteTimer.stop();
        evalCoalesceTimer.stop();
        root._pendingEvalMap = ({});
        root._pendingEvalSyncLayout = false;
        root.overrides = ({});
        root.history = root.history.filter(x => x.domain !== "hypr");
        root._reloadAfterOverridesWrite = true;
        root._atomicWriteOverrides("-- Auto-managed by Quickshell System Settings (dshell).\n-- No active overrides.\n");
    }

    Timer {
        id: overridesWriteTimer
        interval: 250
        repeat: false
        onTriggered: root._flushOverridesWriteNow()
    }

    Timer {
        id: evalCoalesceTimer
        interval: 25
        repeat: false
        onTriggered: root._flushEvalQueueNow()
    }

    Timer {
        id: gapSyncTimer
        interval: 120
        repeat: false
        onTriggered: Theme.refreshWindowGaps()
    }

    Timer {
        id: reloadRefreshTimer
        interval: 350
        repeat: false
        onTriggered: {
            root.refresh();
            Theme.refreshWindowGaps();
        }
    }

    function writeWindowRulesFile() {
        root._reloadAfterRulesWrite = true;
        root._atomicWriteRules(HyprHelper.formatWindowRulesLua(Config.customWindowRules));
    }

    function addWindowRule(rule) {
        const list = (Array.isArray(Config.customWindowRules) ? Config.customWindowRules : []).slice();
        const entry = HyprHelper.makeWindowRuleEntry(rule, Date.now());
        list.unshift(entry);
        Config.set("customWindowRules", list);
        writeWindowRulesFile();
        Notify.status("Window rule added: " + (entry.matchClass || entry.matchTitle));
    }

    function toggleWindowRule(ruleId) {
        const list = (Array.isArray(Config.customWindowRules) ? Config.customWindowRules : []).slice();
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].id === ruleId) {
                list[i] = Object.assign({}, list[i], { enabled: list[i].enabled === false });
                break;
            }
        }
        Config.set("customWindowRules", list);
        writeWindowRulesFile();
    }

    function removeWindowRule(ruleId) {
        const list = (Array.isArray(Config.customWindowRules) ? Config.customWindowRules : []).filter(r => r && r.id !== ruleId);
        Config.set("customWindowRules", list);
        writeWindowRulesFile();
        Notify.status("Window rule removed");
    }

    FileView {
        id: overridesFile
        path: root.overridesPath
        watchChanges: false
        printErrors: false
        onLoaded: {
            const disk = root.parseOverridesLua(text());
            root.overrides = Object.assign({}, disk, root.overrides || ({}));
            root._overridesLoaded = true;
        }
        onLoadFailed: {
            root._overridesLoaded = true;
        }
    }

    AtomicFileWriter {
        id: overridesWriter
        helperBin: root.helperBin
        targetPath: root.overridesPath
        label: "HyprSettings (overrides)"
        onFinished: function (ok) {
            if (root._reloadAfterOverridesWrite) {
                root._reloadAfterOverridesWrite = false;
                if (ok) {
                    Quickshell.execDetached(["hyprctl", "reload"]);
                    reloadRefreshTimer.restart();
                    Notify.status("Hyprland overrides cleared & reloaded");
                } else {
                    Notify.status("Failed to clear Hyprland overrides");
                }
            }
        }
    }

    AtomicFileWriter {
        id: rulesWriter
        helperBin: root.helperBin
        targetPath: root.windowRulesPath
        label: "HyprSettings (windowrules)"
        onFinished: function (ok) {
            if (root._reloadAfterRulesWrite) {
                root._reloadAfterRulesWrite = false;
                if (ok) {
                    Quickshell.execDetached(["hyprctl", "reload", "config-only"]);
                } else {
                    Notify.status("Failed to save window rules");
                }
            }
        }
    }

    Component.onDestruction: {
        if (evalCoalesceTimer.running) root._flushEvalQueueNow();
        if (overridesWriteTimer.running) root._flushOverridesWriteNow();
    }

    function _parseBatchOptions(raw) {
        return HyprHelper.parseBatchOptions(raw);
    }

    Process {
        id: readProc
        command: ["hyprctl", "--batch", HyprHelper.GETOPTION_BATCH_QUERY]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = root._parseBatchOptions(text);
                    const specs = HyprHelper.HYPR_OPTION_SPECS;
                    for (let i = 0; i < specs.length; i++) {
                        const sp = specs[i];
                        const rawVal = d[sp.opt];
                        if (rawVal === undefined) continue;
                        if (sp.checkNaN && isNaN(rawVal)) continue;
                        root[sp.prop] = HyprHelper.coerceValue(sp.type, rawVal);
                    }
                    root.loaded = true;
                } catch (e) {}
            }
        }
    }

    // ---- Window rounding follows the shell's system appearance (Theme.popupRadius) ----
    // Brutalist -> 0px, Subtle -> 6px, Expressive -> 14px; applied live + persisted to overrides.
    readonly property int appearanceRounding: Math.max(0, Math.round(Number(Theme.popupRadius) || 0))

    function syncWindowRounding() {
        if (!Config.isLoaded || !root._overridesLoaded) return;
        const target = root.appearanceRounding;
        const saved = (root.overrides && root.overrides["decoration.rounding"] !== undefined)
            ? Number(root.overrides["decoration.rounding"]) : NaN;
        if (root.rounding === target && saved === target) return;
        root.setHypr("decoration.rounding", target, "Window rounding", true);
    }

    Timer {
        id: roundingSyncTimer
        interval: 150
        repeat: false
        onTriggered: root.syncWindowRounding()
    }

    onAppearanceRoundingChanged: roundingSyncTimer.restart()
    on_OverridesLoadedChanged: if (_overridesLoaded) roundingSyncTimer.restart()

    Connections {
        target: Config
        function onIsLoadedChanged() { if (Config.isLoaded) roundingSyncTimer.restart(); }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            // Re-assert rounding after a Hyprland config reload resets decoration options.
            if (event && String(event.name || "") === "configreloaded") roundingSyncTimer.restart();
            if (event && String(event.name || "") === "configreloaded") {
                root._stale = true;
                if (root._active) {
                    root.refreshAll();
                }
            }
        }
    }
}
