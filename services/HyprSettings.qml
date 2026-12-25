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
    readonly property string keybindsPath: Quickshell.env("HOME") + "/.config/hypr/conf/dshell-keybinds.lua"
    readonly property string keybindOverridesPath: Quickshell.env("HOME") + "/.config/hypr/conf/dshell-keybind-overrides.lua"
    readonly property string keybindsCatalogPath: Quickshell.env("HOME") + "/.local/state/quickshell/hypr_keybinds_catalog.json"
    readonly property string userOverridesPath: Quickshell.env("HOME") + "/.config/hypr/conf/user.lua"
    readonly property string helperBin: Quickshell.env("HOME") + "/.local/bin/dctl"

    property bool loaded: false
    property bool _overridesLoaded: false
    property bool _stale: true
    property bool _active: false
    property var overrides: ({})       // "section.key" -> value (written to dshell-overrides.lua)
    property var systemKeybinds: []    // exported live by ~/.config/hypr/conf/keymaps.lua
    property var history: []           // [{ id, label, domain, path, oldVal, newVal }]
    property int _nextHistoryId: 1
    property bool _reloadAfterOverridesWrite: false
    property bool _reloadAfterRulesWrite: false
    property bool _reloadAfterKeybindsWrite: false
    property bool _reloadAfterKeybindOverridesWrite: false
    property var _pendingEvalMap: ({})
    property bool _pendingEvalSyncLayout: false
    property string _pendingEvalLayoutValue: ""

    // ---- Live Hyprland state (aligned with conf/decorations.lua defaults) ----
    property int gapsIn: 5
    property int gapsOut: 11
    property int borderSize: 1
    property string layout: "scrolling"
    property bool resizeOnBorder: false
    property bool allowTearing: false
    property bool dwindlePseudotile: false
    property bool dwindlePreserveSplit: true
    property bool dwindleSmartSplit: false
    property real masterMfact: 0.55
    property string masterNewStatus: "slave"

    // ---- Decoration, Blur & Shadows ----
    property int rounding: 0
    property real activeOpacity: 0.98
    property real inactiveOpacity: 0.93
    property real fullscreenOpacity: 1.0
    property bool dimInactive: true
    property real dimStrength: 0.05
    property bool blurEnabled: true
    property int blurSize: 8
    property int blurPasses: 1
    property real blurVibrancy: 0.17
    property bool blurXray: false
    property bool shadowEnabled: true
    property int shadowRange: 4
    property int shadowRenderPower: 3
    property bool animationsEnabled: true

    // ---- Input, Keyboard & Touchpad ----
    property string kbLayout: "us"
    property string kbOptions: ""
    property int followMouse: 1
    property bool mouseRefocus: true
    property bool numlockByDefault: false
    property real sensitivity: 0.0
    property string accelProfile: ""
    property real scrollFactor: 1.0
    property int repeatRate: 25
    property int repeatDelay: 600
    property bool leftHanded: false
    property bool mouseNaturalScroll: false
    property bool naturalScroll: true
    property bool tapToClick: true
    property bool disableWhileTyping: true
    property bool dragLock: false
    property real touchpadScrollFactor: 1.0

    // ---- Cursor, Misc & XWayland ----
    property real cursorZoomFactor: 1.0
    property int cursorInactiveTimeout: 0
    property bool cursorNoWarps: false
    property int miscVrr: 0
    property bool miscVfr: true
    property bool disableHyprlandLogo: true
    property bool focusOnActivate: false
    property bool mouseMoveEnablesDpms: false
    property bool keyPressEnablesDpms: true
    property bool xwaylandForceZeroScaling: false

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
    function normalizeHexColor(raw, fallback) { return HyprHelper.normalizeHexColor(raw, fallback); }
    function hyprColorFromHex(raw, alpha) { return HyprHelper.hyprColorFromHex(raw, alpha); }
    function dimHexColor(raw, factor) { return HyprHelper.dimHexColor(raw, factor); }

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
        const layoutValue = String(root._pendingEvalLayoutValue || "");
        root._pendingEvalMap = ({});
        root._pendingEvalSyncLayout = false;
        root._pendingEvalLayoutValue = "";
        const parts = [];
        for (let i = 0; i < keys.length; i++) {
            const expr = buildLuaConfigExpr(keys[i], map[keys[i]]);
            if (expr.length > 0) parts.push(expr);
        }
        if (syncLayout) {
            if (layoutValue.length > 0) {
                parts.push("if hypr_floating_layout and hypr_floating_layout.apply_default_layout then hypr_floating_layout.apply_default_layout("
                    + root.luaLiteral(layoutValue) + ") end");
            } else {
                parts.push("if hypr_floating_layout then hypr_floating_layout.sync_all() end");
            }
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
        if (path === "general.layout") {
            root._pendingEvalSyncLayout = true;
            root._pendingEvalLayoutValue = String(val);
        }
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

    function resetOneOverride(path) {
        if (!root.overrides || !Object.prototype.hasOwnProperty.call(root.overrides, path)) return;
        const next = Object.assign({}, root.overrides);
        delete next[path];
        root.overrides = next;
        root.history = root.history.filter(x => !(x.domain === "hypr" && x.path === path));
        root._reloadAfterOverridesWrite = true;
        root._atomicWriteOverrides(HyprHelper.formatOverridesLua(root.overrides));
    }

    function reloadHyprland() {
        Quickshell.execDetached(["hyprctl", "reload"]);
        reloadRefreshTimer.restart();
        Notify.status("Reloaded Hyprland config");
    }

    function openUserOverrides() {
        const term = String(Config.terminalCmd || "").trim() || "ghostty";
        const base = term.split("/").pop().toLowerCase();
        const shellArgs = ["sh", "-lc", "exec \"${VISUAL:-${EDITOR:-nvim}}\" \"$1\"", "_", root.userOverridesPath];
        let cmd;
        if (base === "ghostty") cmd = [term, "--class=floating", "-e"].concat(shellArgs);
        else if (base === "kitty" || base === "alacritty") cmd = [term, "--class", "floating", "-e"].concat(shellArgs);
        else if (base === "foot") cmd = [term, "--app-id=floating", "-e"].concat(shellArgs);
        else cmd = [term, "-e"].concat(shellArgs);
        Quickshell.execDetached(cmd);
    }

    function resetHyprOverrides() {
        overridesWriteTimer.stop();
        evalCoalesceTimer.stop();
        root._pendingEvalMap = ({});
        root._pendingEvalSyncLayout = false;
        root._pendingEvalLayoutValue = "";
        root.overrides = ({});
        root.history = root.history.filter(x => x.domain !== "hypr");
        root._reloadAfterOverridesWrite = true;
        root._atomicWriteOverrides("-- Auto-managed by Quickshell System Settings (dshell).\n-- No active overrides.\n");
        borderSyncTimer.restart();
    }

    Timer {
        id: overridesWriteTimer
        interval: 650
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

    function addWorkspaceRule(rule) {
        const list = (Array.isArray(Config.customWorkspaceRules) ? Config.customWorkspaceRules : []).slice();
        const entry = HyprHelper.makeWorkspaceRuleEntry(rule, Date.now());
        const filtered = list.filter(r => r && Number(r.workspace) !== Number(entry.workspace));
        filtered.unshift(entry);
        Config.set("customWorkspaceRules", filtered);
        writeWindowRulesFile();
        Notify.status("Workspace " + entry.workspace + " rule saved");
    }

    function toggleWorkspaceRule(ruleId) {
        const list = (Array.isArray(Config.customWorkspaceRules) ? Config.customWorkspaceRules : []).slice();
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].id === ruleId) {
                list[i] = Object.assign({}, list[i], { enabled: list[i].enabled === false });
                break;
            }
        }
        Config.set("customWorkspaceRules", list);
        writeWindowRulesFile();
    }

    function removeWorkspaceRule(ruleId) {
        const list = (Array.isArray(Config.customWorkspaceRules) ? Config.customWorkspaceRules : []).filter(r => r && r.id !== ruleId);
        Config.set("customWorkspaceRules", list);
        writeWindowRulesFile();
        Notify.status("Workspace rule removed");
    }

    function writeKeybindsFile() {
        root._reloadAfterKeybindsWrite = true;
        keybindsWriter.write(HyprHelper.formatKeybindsLua(Config.customKeybinds));
    }

    function addKeybind(kb) {
        const list = (Array.isArray(Config.customKeybinds) ? Config.customKeybinds : []).slice();
        const entry = HyprHelper.makeKeybindEntry(kb, Date.now());
        list.unshift(entry);
        Config.set("customKeybinds", list);
        writeKeybindsFile();
        Notify.status("Shortcut added: " + (entry.mods ? (entry.mods + " + ") : "") + entry.key);
    }

    function toggleKeybind(kbId) {
        const list = (Array.isArray(Config.customKeybinds) ? Config.customKeybinds : []).slice();
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].id === kbId) {
                list[i] = Object.assign({}, list[i], { enabled: list[i].enabled === false });
                break;
            }
        }
        Config.set("customKeybinds", list);
        writeKeybindsFile();
    }

    function removeKeybind(kbId) {
        const list = (Array.isArray(Config.customKeybinds) ? Config.customKeybinds : []).filter(k => k && k.id !== kbId);
        Config.set("customKeybinds", list);
        writeKeybindsFile();
        Notify.status("Shortcut removed");
    }

    function writeKeybindOverridesFile() {
        root._reloadAfterKeybindOverridesWrite = true;
        keybindOverridesWriter.write(HyprHelper.formatKeybindOverridesLua(Config.keybindOverrides));
    }

    function setSystemKeybindOverride(id, patch) {
        const key = String(id || "").trim();
        if (!key) return;
        const cur = (Config.keybindOverrides && typeof Config.keybindOverrides === "object")
            ? Object.assign({}, Config.keybindOverrides) : ({});
        const prev = (cur[key] && typeof cur[key] === "object") ? Object.assign({}, cur[key]) : ({});
        const merged = Object.assign(prev, patch || {});
        // Clean up empty override if it matches default
        const def = root.systemKeybinds.find(b => b && b.id === key);
        if (def) {
            if (merged.combo !== undefined && String(merged.combo) === String(def.defaultCombo)) delete merged.combo;
            if (merged.cmd !== undefined && String(merged.cmd) === String(def.defaultCmd)) delete merged.cmd;
            if (merged.enabled === true) delete merged.enabled;
        }
        if (Object.keys(merged).length === 0) delete cur[key];
        else cur[key] = merged;
        Config.set("keybindOverrides", cur);
        writeKeybindOverridesFile();
    }

    function resetSystemKeybind(id) {
        const key = String(id || "").trim();
        if (!key) return;
        const cur = (Config.keybindOverrides && typeof Config.keybindOverrides === "object")
            ? Object.assign({}, Config.keybindOverrides) : ({});
        if (!Object.prototype.hasOwnProperty.call(cur, key)) return;
        delete cur[key];
        Config.set("keybindOverrides", cur);
        writeKeybindOverridesFile();
        Notify.status("Shortcut reset to default");
    }

    function resetAllSystemKeybinds() {
        Config.set("keybindOverrides", ({}));
        writeKeybindOverridesFile();
        Notify.status("All system shortcuts reset to defaults");
    }

    function addWindowRule(rule) {
        const list = (Array.isArray(Config.customWindowRules) ? Config.customWindowRules : []).slice();
        const entry = HyprHelper.makeWindowRuleEntry(rule, Date.now());
        list.unshift(entry);
        Config.set("customWindowRules", list);
        writeWindowRulesFile();
        Notify.status("Window rule added: " + (entry.matchClass || entry.matchTitle));
    }

    function updateWindowRule(ruleId, patch) {
        const list = (Array.isArray(Config.customWindowRules) ? Config.customWindowRules : []).slice();
        let updatedName = "";
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].id === ruleId) {
                const merged = HyprHelper.makeWindowRuleEntry(Object.assign({}, list[i], patch, { id: ruleId }), Date.now());
                list[i] = merged;
                updatedName = merged.matchClass || merged.matchTitle || "Rule";
                break;
            }
        }
        if (!updatedName) return;
        Config.set("customWindowRules", list);
        writeWindowRulesFile();
        Notify.status("Window rule updated: " + updatedName);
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

    FileView {
        id: keybindsCatalogFile
        path: root.keybindsCatalogPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(String(text() || "[]"));
                if (Array.isArray(parsed)) root.systemKeybinds = parsed;
            } catch (e) {}
        }
    }

    AtomicFileWriter {
        id: keybindOverridesWriter
        helperBin: root.helperBin
        targetPath: root.keybindOverridesPath
        label: "HyprSettings (keybind-overrides)"
        onFinished: function (ok) {
            if (root._reloadAfterKeybindOverridesWrite) {
                root._reloadAfterKeybindOverridesWrite = false;
                if (ok) {
                    Quickshell.execDetached(["hyprctl", "reload"]);
                    reloadRefreshTimer.restart();
                    keybindsCatalogReloadTimer.restart();
                } else {
                    Notify.status("Failed to save keybind overrides");
                }
            }
        }
    }

    Timer {
        id: keybindsCatalogReloadTimer
        interval: 450
        repeat: false
        onTriggered: {
            keybindsCatalogFile.reload();
            Keybinds.refresh();
        }
    }

    AtomicFileWriter {
        id: keybindsWriter
        helperBin: root.helperBin
        targetPath: root.keybindsPath
        label: "HyprSettings (keybinds)"
        onFinished: function (ok) {
            if (root._reloadAfterKeybindsWrite) {
                root._reloadAfterKeybindsWrite = false;
                if (ok) {
                    Quickshell.execDetached(["hyprctl", "reload", "config-only"]);
                } else {
                    Notify.status("Failed to save shortcuts");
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

    // ---- Brutalist-only window corners: always force 0px rounding ----
    function syncWindowRounding() {
        if (!Config.isLoaded || !root._overridesLoaded) return;
        const saved = (root.overrides && root.overrides["decoration.rounding"] !== undefined)
            ? Number(root.overrides["decoration.rounding"]) : NaN;
        if (root.rounding === 0 && saved === 0) return;
        root.setHypr("decoration.rounding", 0, "Window rounding", true);
    }

    Timer {
        id: roundingSyncTimer
        interval: 150
        repeat: false
        onTriggered: root.syncWindowRounding()
    }

    // ---- Window border color sync ----
    // Match-theme mode leaves general.col.* unmanaged so conf/decorations.lua reads
    // the live colors.lua (Theme.color4 / color0). Custom mode persists dimmed
    // active/inactive colors into dshell-overrides.lua and applies them live.
    function syncWindowBorders() {
        if (!Config.isLoaded || !root._overridesLoaded) return;
        const activeKey = "general.col.active_border";
        const inactiveKey = "general.col.inactive_border";
        const matchTheme = !!Config.borderMatchTheme;
        let activeHex;
        let inactiveHex;
        if (matchTheme) {
            activeHex = root.normalizeHexColor(String(Theme.color4), "#7d8e82");
            inactiveHex = root.normalizeHexColor(String(Theme.color0), "#0a0a0a");
        } else {
            activeHex = root.normalizeHexColor(Config.borderColor, "#7d8e82");
            inactiveHex = root.dimHexColor(activeHex, 0.45);
        }
        const activeVal = root.hyprColorFromHex(activeHex, 255);
        const inactiveVal = root.hyprColorFromHex(inactiveHex, 255);
        const next = Object.assign({}, root.overrides || ({}));
        let dirty = false;
        if (matchTheme) {
            if (Object.prototype.hasOwnProperty.call(next, activeKey)) { delete next[activeKey]; dirty = true; }
            if (Object.prototype.hasOwnProperty.call(next, inactiveKey)) { delete next[inactiveKey]; dirty = true; }
        } else {
            if (next[activeKey] !== activeVal) { next[activeKey] = activeVal; dirty = true; }
            if (next[inactiveKey] !== inactiveVal) { next[inactiveKey] = inactiveVal; dirty = true; }
        }
        if (dirty) {
            root.overrides = next;
            writeOverridesFile();
        }
        const expr = "hl.config({ general = { col = { active_border = "
            + root.luaLiteral(activeVal)
            + ", inactive_border = " + root.luaLiteral(inactiveVal) + " } } })";
        Quickshell.execDetached(["hyprctl", "eval", expr]);
    }

    Timer {
        id: borderSyncTimer
        interval: 150
        repeat: false
        onTriggered: root.syncWindowBorders()
    }

    function _hexToRgbParts(hex, fbR, fbG, fbB) {
        const clean = root.normalizeHexColor(hex, "").replace("#", "");
        if (clean.length !== 6) return [fbR, fbG, fbB];
        return [
            parseInt(clean.slice(0, 2), 16),
            parseInt(clean.slice(2, 4), 16),
            parseInt(clean.slice(4, 6), 16)
        ];
    }

    function _rgbCss(r, g, b) {
        const h = (v) => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, "0");
        return "rgb(" + h(r) + h(g) + h(b) + ")";
    }

    function syncTitlebars() {
        if (!Config.isLoaded) return;
        const bg = root._hexToRgbParts(String(Theme.background), 5, 5, 5);
        const srf = root._hexToRgbParts(String(Theme.surface), bg[0], bg[1], bg[2]);
        const fg = root._hexToRgbParts(String(Theme.foreground), 237, 237, 237);
        const activeCol = root._rgbCss(bg[0], bg[1], bg[2]);
        const inactiveCol = root._rgbCss(srf[0], srf[1], srf[2]);
        const inkCol = root._rgbCss(fg[0], fg[1], fg[2]);
        const fontFam = String(Config.fontFamily || "JetBrainsMono Nerd Font");
        const textSz = Math.max(9, Math.round(11 * (Number(Config.fontScale) || 0.85)));
        const enabledVal = Config.floatingTitlebars ? "true" : "false";
        const expr = "if hl.plugin and hl.plugin.hyprbars then "
            + "hl.config({ plugin = { hyprbars = { "
            + "enabled = " + enabledVal
            + ", bar_color = " + root.luaLiteral(activeCol)
            + ", bar_color_inactive = " + root.luaLiteral(inactiveCol)
            + ", col = { text = " + root.luaLiteral(inkCol) + " }"
            + ", inactive_button_color = 'rgba(00000000)'"
            + ", bar_text_font = " + root.luaLiteral(fontFam)
            + ", bar_text_size = " + textSz
            + " } } }); "
            + "if hl.plugin.hyprbars.set_button_fg then hl.plugin.hyprbars.set_button_fg(" + root.luaLiteral(inkCol) + ") end "
            + "end";
        Quickshell.execDetached(["hyprctl", "eval", expr]);
    }

    Timer {
        id: titlebarsSyncTimer
        interval: 150
        repeat: false
        onTriggered: root.syncTitlebars()
    }

    on_OverridesLoadedChanged: if (_overridesLoaded) { roundingSyncTimer.restart(); borderSyncTimer.restart(); titlebarsSyncTimer.restart(); }
    onLoadedChanged: if (loaded) { borderSyncTimer.restart(); titlebarsSyncTimer.restart(); }

    Connections {
        target: Config
        function onIsLoadedChanged() {
            if (Config.isLoaded) { roundingSyncTimer.restart(); borderSyncTimer.restart(); titlebarsSyncTimer.restart(); }
        }
        function onBorderMatchThemeChanged() { if (Config.isLoaded) borderSyncTimer.restart(); }
        function onBorderColorChanged() { if (Config.isLoaded) borderSyncTimer.restart(); }
        function onFloatingTitlebarsChanged() { if (Config.isLoaded) titlebarsSyncTimer.restart(); }
        function onFontFamilyChanged() { if (Config.isLoaded) titlebarsSyncTimer.restart(); }
        function onFontScaleChanged() { if (Config.isLoaded) titlebarsSyncTimer.restart(); }
    }

    Connections {
        target: Theme
        function onColor4Changed() { if (Config.isLoaded) borderSyncTimer.restart(); }
        function onColor0Changed() { if (Config.isLoaded) borderSyncTimer.restart(); }
        function onBackgroundChanged() { if (Config.isLoaded) titlebarsSyncTimer.restart(); }
        function onSurfaceChanged() { if (Config.isLoaded) titlebarsSyncTimer.restart(); }
        function onForegroundChanged() { if (Config.isLoaded) titlebarsSyncTimer.restart(); }
        function onModeChanged() { if (Config.isLoaded) titlebarsSyncTimer.restart(); }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event && String(event.name || "") === "configreloaded") {
                roundingSyncTimer.restart();
                borderSyncTimer.restart();
                titlebarsSyncTimer.restart();
                root._stale = true;
                if (root._active) {
                    root.refreshAll();
                }
            }
        }
    }
}
