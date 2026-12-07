pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../widgets/WidgetCatalog.js" as Catalog
import ".."

// Single source of truth merging built-in desktop widgets (WidgetCatalog.js) with
// SQLite-registered external widget packages managed by `dshell-ctl widget`.
Singleton {
    id: root

    property int revision: 0
    property int kvRevision: 0
    property bool loaded: false
    property bool _refreshPending: false
    property bool busy: listProc.running || scanProc.running || actionProc.running
    property string dbPath: ""
    property string widgetsDir: ""
    property var externalWidgets: []
    property var kvDump: ({})
    property string activeReviewId: ""
    property string _queuedReviewId: ""
    property string _pendingOkMsg: ""
    property string _pendingFailMsg: ""

    signal registryUpdated()
    signal widgetKvChanged(string widgetId)
    signal pendingReviewChanged(int count)
    signal actionCompleted(bool ok, string message)

    function permissionLabel(permId) {
        const k = String(permId || "").toLowerCase();
        const map = {
            "storage": "Isolated Storage",
            "network": "Network Access",
            "notifications": "Desktop Notifications",
            "clipboard": "Clipboard",
            "filesystem": "Filesystem Access",
            "exec": "Run Sandboxed Scripts",
            "host_exec": "Run Host Tool Scripts",
            "open_url": "Open Links in Browser",
            "launch": "Launch Apps & Shell Actions",
            "setup": "Post-Approval Setup Hook",
            "system.cpu": "CPU & System Metrics",
            "system.battery": "Battery & Power Profiles",
            "system.network": "Network & Wi-Fi Info",
            "system.media": "Media Playback & Controls",
            "system.audio": "Audio Volume & Mute",
            "system.bluetooth": "Bluetooth Status & Toggle",
            "system.brightness": "Display Brightness",
            "system.display": "Monitor Layout Info",
            "system.workspaces": "Hyprland Workspaces",
            "system.caffeine": "Caffeine Awake Mode",
            "unrestricted_qml": "Privileged Direct QML I/O"
        };
        return map[k] || String(permId || "Permission");
    }

    function permissionGlyph(permId) {
        const k = String(permId || "").toLowerCase();
        if (k === "storage") return "󰆼";
        if (k === "network" || k === "open_url") return "󰖟";
        if (k === "notifications") return "󰂚";
        if (k === "clipboard") return "󰅌";
        if (k === "filesystem") return "󰉋";
        if (k === "exec" || k === "host_exec" || k === "setup" || k === "launch") return "󰆍";
        if (k.indexOf("system.") === 0) return "󰍛";
        if (k === "unrestricted_qml") return "󰀪";
        return "󰌾";
    }

    function isHighRiskPermission(permId) {
        const k = String(permId || "").toLowerCase();
        return k === "unrestricted_qml" || k === "host_exec" || k === "exec" || k === "filesystem" || k === "setup";
    }

    function requestReview(id) {
        const target = String(id || "").trim().toLowerCase();
        if (!target) {
            if (pendingWidgets.length > 0) {
                root.activeReviewId = pendingWidgets[0].id;
            }
            return;
        }
        root._queuedReviewId = target;
        root.refresh();
    }

    function dismissReview() {
        root.activeReviewId = "";
        root._queuedReviewId = "";
    }

    function _normalizeBuiltin(b) {
        return {
            id: String(b.id),
            name: String(b.name || b.id),
            desc: String(b.desc || ""),
            category: String(b.category || "Utilities"),
            icon: String(b.icon || "󰕮"),
            file: String(b.file || ""),
            sourceUrl: "",
            settingsUrl: "",
            cw: Number(b.cw || 280),
            ch: Number(b.ch || 160),
            ew: Number(b.ew || 380),
            eh: Number(b.eh || 280),
            x: Number(b.x || 350),
            y: Number(b.y || 200),
            defOn: !!b.defOn,
            hasSettings: !!b.hasSettings || (Array.isArray(b.settingsSchema) && b.settingsSchema.length > 0),
            settingsSchema: Array.isArray(b.settingsSchema) ? b.settingsSchema : [],
            source: "builtin",
            version: "builtin",
            path: "",
            status: "approved",
            permissions: [],
            auditFlags: [],
            manifestSha256: "",
            qmlSha256: ""
        };
    }

    function _normalizeExternal(w) {
        const g = (w && typeof w.geometry === "object" && w.geometry) ? w.geometry : ({});
        const schema = (w && Array.isArray(w.settingsSchema)) ? w.settingsSchema : [];
        const perms = (w && Array.isArray(w.permissions)) ? w.permissions : [];
        const flags = (w && Array.isArray(w.auditFlags)) ? w.auditFlags : [];
        const settingsUrl = String(w.settingsUrl || "");
        return {
            id: String(w.id || ""),
            name: String(w.name || w.id || "Widget"),
            desc: String(w.description || w.desc || ""),
            category: String(w.category || "Utilities"),
            icon: String(w.icon || "󰕮"),
            file: String(w.entry || "Widget.qml"),
            sourceUrl: String(w.sourceUrl || ""),
            settingsUrl: settingsUrl,
            cw: Number(g.cw || 280),
            ch: Number(g.ch || 160),
            ew: Number(g.ew || 380),
            eh: Number(g.eh || 280),
            x: Number(g.x || 350),
            y: Number(g.y || 200),
            defOn: false,
            hasSettings: settingsUrl.length > 0 || schema.length > 0 || perms.length > 0,
            settingsSchema: schema,
            source: String(w.source || "user"),
            version: String(w.version || "1.0.0"),
            path: String(w.path || ""),
            status: String(w.status || "pending"),
            permissions: perms,
            auditFlags: flags,
            manifestSha256: String(w.manifestSha256 || ""),
            qmlSha256: String(w.qmlSha256 || "")
        };
    }

    readonly property var _builtinList: {
        const out = [];
        for (let i = 0; i < Catalog.WIDGETS.length; i++) {
            out.push(_normalizeBuiltin(Catalog.WIDGETS[i]));
        }
        return out;
    }

    readonly property var approvedWidgets: {
        const _r = root.revision;
        const out = [];
        const seen = ({});
        const builtinOverrides = ({});

        // Index SQLite-backed builtin packages so they replace legacy WidgetCatalog.js entries in-place
        for (let i = 0; i < externalWidgets.length; i++) {
            const w = externalWidgets[i];
            if (w && w.status === "approved" && w.id) {
                if (w.source === "builtin") {
                    builtinOverrides[w.id] = w;
                } else if (!seen[w.id]) {
                    out.push(w);
                    seen[w.id] = true;
                }
            }
        }
        // Emit built-in catalog in canonical order, substituting migrated SQLite packages seamlessly
        for (let i = 0; i < _builtinList.length; i++) {
            const b = _builtinList[i];
            if (!b || !b.id || seen[b.id]) continue;
            out.push(builtinOverrides[b.id] || b);
            seen[b.id] = true;
        }
        // Any new builtin package not listed in legacy WidgetCatalog.js
        for (const k in builtinOverrides) {
            if (!seen[k]) {
                out.push(builtinOverrides[k]);
                seen[k] = true;
            }
        }
        return out;
    }

    readonly property var approvedExternalWidgets: {
        const _r = root.revision;
        const out = [];
        for (let i = 0; i < externalWidgets.length; i++) {
            const w = externalWidgets[i];
            if (w && w.source !== "builtin" && w.status === "approved" && w.id) out.push(w);
        }
        return out;
    }

    readonly property var pendingWidgets: {
        const _r = root.revision;
        const out = [];
        for (let i = 0; i < externalWidgets.length; i++) {
            const w = externalWidgets[i];
            if (w && (w.status === "pending" || w.status === "needs_review")) {
                out.push(w);
            }
        }
        return out;
    }

    readonly property var allWidgets: {
        const _r = root.revision;
        const out = _builtinList.slice();
        const seen = ({});
        for (let i = 0; i < out.length; i++) seen[out[i].id] = true;
        for (let i = 0; i < externalWidgets.length; i++) {
            const w = externalWidgets[i];
            if (w && w.id && !seen[w.id]) {
                out.push(w);
                seen[w.id] = true;
            }
        }
        return out;
    }

    readonly property var categories: {
        const _r = root.revision;
        const base = Catalog.CATEGORIES.slice();
        // Insert "External" right after "Active" so installed external packages have a dedicated tab
        const activeIdx = base.indexOf("Active");
        if (activeIdx >= 0) base.splice(activeIdx + 1, 0, "External");
        else base.unshift("External");

        const seen = ({});
        for (let i = 0; i < base.length; i++) seen[base[i]] = true;
        for (let i = 0; i < approvedWidgets.length; i++) {
            const c = String(approvedWidgets[i].category || "").trim();
            if (c.length > 0 && !seen[c]) {
                base.push(c);
                seen[c] = true;
            }
        }
        return base;
    }

    function byId(id) {
        const key = String(id || "");
        if (!key) return null;
        for (let i = 0; i < externalWidgets.length; i++) {
            if (externalWidgets[i].id === key) return externalWidgets[i];
        }
        for (let i = 0; i < _builtinList.length; i++) {
            if (_builtinList[i].id === key) return _builtinList[i];
        }
        return null;
    }

    function isApproved(id) {
        const w = byId(id);
        return !!w && w.status === "approved";
    }

    function hasPermission(widgetId, permId) {
        const w = byId(widgetId);
        if (!w) return false;
        // Legacy unmigrated built-ins (no manifest/sourceUrl) remain unrestricted
        if (w.source === "builtin" && (!w.sourceUrl || w.sourceUrl.length === 0)) return true;
        if (w.status !== "approved") return false;
        const target = String(permId || "").toLowerCase();
        for (let i = 0; i < w.permissions.length; i++) {
            const p = w.permissions[i];
            if (String(p.id || "").toLowerCase() === target) {
                return p.state === "granted";
            }
        }
        return false;
    }

    function refresh() {
        if (listProc.running) {
            root._refreshPending = true;
            return;
        }
        root._refreshPending = false;
        listProc.command = [Config.helperBin, "widget", "list"];
        listProc.running = true;
    }

    function scan() {
        if (scanProc.running) return;
        scanProc.environment = { BIN: Config.helperBin };
        scanProc.command = [
            "sh", "-c",
            "\"$BIN\" widget sync-builtins --no-notify >/dev/null 2>&1; " +
            "\"$BIN\" widget migrate-legacy >/dev/null 2>&1; " +
            "\"$BIN\" widget scan --no-notify >/dev/null 2>&1 || true"
        ];
        scanProc.running = true;
    }

    function approve(id, grantedList, deniedList) {
        if (!id || actionProc.running) return false;
        const cmd = [Config.helperBin, "widget", "approve", String(id), "--no-notify"];
        if (Array.isArray(grantedList) && grantedList.length > 0) {
            cmd.push("--grant", grantedList.join(","));
        }
        if (Array.isArray(deniedList) && deniedList.length > 0) {
            cmd.push("--deny", deniedList.join(","));
        }
        root._pendingOkMsg = "Approved widget: " + id;
        root._pendingFailMsg = "Failed to approve widget: " + id;
        actionProc.command = cmd;
        actionProc.running = true;
        return true;
    }

    function setPermission(id, perm, state) {
        if (!id || !perm || actionProc.running) return false;
        root._pendingOkMsg = "";
        root._pendingFailMsg = "Failed to update permission";
        actionProc.command = [Config.helperBin, "widget", "set-perm", String(id), String(perm), String(state), "--no-notify"];
        actionProc.running = true;
        return true;
    }

    function setStatus(id, status) {
        if (!id || !status || actionProc.running) return false;
        root._pendingOkMsg = "";
        root._pendingFailMsg = "Failed to update widget status";
        actionProc.command = [Config.helperBin, "widget", "set-status", String(id), String(status), "--no-notify"];
        actionProc.running = true;
        return true;
    }

    function removeWidget(id, purge) {
        if (!id || actionProc.running) return false;
        const cmd = [Config.helperBin, "widget", "remove", String(id), "--no-notify"];
        if (purge) cmd.push("--purge");
        root._pendingOkMsg = (purge ? "Uninstalled widget: " : "Unregistered widget: ") + id;
        root._pendingFailMsg = "Failed to remove widget: " + id;
        actionProc.command = cmd;
        actionProc.running = true;
        return true;
    }

    property var _kvWriteQueue: []
    property bool _kvDumpPending: false

    function _enqueueKvWrite(cmd, env) {
        const q = root._kvWriteQueue.slice();
        q.push({ cmd: cmd, env: env || ({}) });
        root._kvWriteQueue = q;
        _drainKvWriteQueue();
    }

    function _drainKvWriteQueue() {
        if (kvWriteProc.running || root._kvWriteQueue.length === 0) return;
        const q = root._kvWriteQueue.slice();
        const next = q.shift();
        root._kvWriteQueue = q;
        kvWriteProc.environment = next.env || ({});
        kvWriteProc.command = next.cmd;
        kvWriteProc.running = true;
    }

    function refreshKvDump() {
        if (kvDumpProc.running) {
            root._kvDumpPending = true;
            return;
        }
        kvDumpProc.command = [Config.helperBin, "widget", "kv-dump"];
        kvDumpProc.running = true;
    }

    function peekExternalSettings(id) {
        const entry = root.kvDump && root.kvDump[String(id || "")];
        return (entry && entry.settings && typeof entry.settings === "object") ? entry.settings : ({});
    }

    function peekExternalData(id) {
        const entry = root.kvDump && root.kvDump[String(id || "")];
        return (entry && entry.data && typeof entry.data === "object") ? entry.data : ({});
    }

    function getExternalSettings(id) {
        const _r = root.kvRevision;
        return peekExternalSettings(id);
    }

    function getExternalData(id) {
        const _r = root.kvRevision;
        return peekExternalData(id);
    }

    function saveExternalData(id, key, value) {
        const wid = String(id || "").trim();
        const k = String(key || "").trim();
        if (!wid || !k) return false;
        const valJson = JSON.stringify(value);
        _enqueueKvWrite([Config.helperBin, "widget", "kv-set", wid, "data", k, valJson], ({}));
        return true;
    }

    function saveExternalSettings(id, settingsObj) {
        const wid = String(id || "").trim();
        if (!wid || !settingsObj || typeof settingsObj !== "object") return false;
        const keys = Object.keys(settingsObj);
        if (keys.length === 0) return false;
        const cmds = [];
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            const valJson = JSON.stringify(settingsObj[k]);
            cmds.push("\"$BIN\" widget kv-set \"$WID\" settings "
                + "'" + String(k).replace(/'/g, "'\\''") + "' "
                + "'" + String(valJson).replace(/'/g, "'\\''") + "' >/dev/null");
        }
        _enqueueKvWrite(["sh", "-c", cmds.join(" && ")], { BIN: Config.helperBin, WID: wid });
        return true;
    }

    function clearKv(id, ns) {
        const wid = String(id || "").trim();
        if (!wid) return false;
        const cmd = [Config.helperBin, "widget", "kv-clear", wid];
        if (ns && String(ns).length > 0) cmd.push(String(ns));
        _enqueueKvWrite(cmd, ({}));
        return true;
    }

    function _applyListJson(raw) {
        try {
            const obj = JSON.parse(String(raw || "{}"));
            if (!obj || !obj.ok || !Array.isArray(obj.widgets)) return;
            const prevPending = root.pendingWidgets.length;
            root.dbPath = String(obj.db || "");
            root.widgetsDir = String(obj.widgetsDir || "");
            const next = [];
            for (let i = 0; i < obj.widgets.length; i++) {
                const norm = _normalizeExternal(obj.widgets[i]);
                if (norm.id.length > 0) next.push(norm);
            }
            root.externalWidgets = next;
            root.loaded = true;
            root.revision = root.revision + 1;
            root.registryUpdated();
            if (root.pendingWidgets.length !== prevPending) {
                root.pendingReviewChanged(root.pendingWidgets.length);
            }
            if (root._queuedReviewId.length > 0) {
                const qid = root._queuedReviewId;
                root._queuedReviewId = "";
                if (root.byId(qid)) {
                    root.activeReviewId = qid;
                }
            }
            root.refreshKvDump();
        } catch (e) {
            root.loaded = true;
        }
    }

    Process {
        id: listProc
        stdout: StdioCollector {
            onStreamFinished: root._applyListJson(text)
        }
        onExited: {
            if (root._refreshPending) {
                root._refreshPending = false;
                root.refresh();
            }
        }
    }

    Process {
        id: kvDumpProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (obj && obj.ok && obj.widgets && typeof obj.widgets === "object") {
                        const prev = root.kvDump || ({});
                        const next = obj.widgets;
                        const seen = ({});
                        const changedIds = [];
                        const prevKeys = Object.keys(prev);
                        const nextKeys = Object.keys(next);
                        for (let i = 0; i < prevKeys.length; i++) seen[prevKeys[i]] = true;
                        for (let i = 0; i < nextKeys.length; i++) seen[nextKeys[i]] = true;
                        const allKeys = Object.keys(seen);
                        for (let i = 0; i < allKeys.length; i++) {
                            const k = allKeys[i];
                            if (JSON.stringify(prev[k] || null) !== JSON.stringify(next[k] || null)) {
                                changedIds.push(k);
                            }
                        }
                        root.kvDump = next;
                        root.kvRevision = root.kvRevision + 1;
                        for (let i = 0; i < changedIds.length; i++) {
                            root.widgetKvChanged(changedIds[i]);
                        }
                    }
                } catch (e) {}
            }
        }
        onExited: {
            if (root._kvDumpPending) {
                root._kvDumpPending = false;
                root.refreshKvDump();
            }
        }
    }

    Process {
        id: kvWriteProc
        onExited: {
            kvWriteProc.environment = ({});
            if (root._kvWriteQueue.length > 0) {
                root._drainKvWriteQueue();
            } else {
                root.refreshKvDump();
            }
        }
    }

    Process {
        id: scanProc
        onExited: root.refresh()
    }

    Process {
        id: actionProc
        onExited: (code) => {
            const ok = (code === 0);
            const msg = ok ? root._pendingOkMsg : root._pendingFailMsg;
            root._pendingOkMsg = "";
            root._pendingFailMsg = "";
            if (msg.length > 0) Notify.status(msg);
            root.actionCompleted(ok, msg);
            root.refresh();
        }
    }

    Connections {
        target: Config
        function onDesktopWidgetsEnabledChanged() {
            if (Config.desktopWidgetsEnabled && !root.loaded) root.scan();
        }
    }

    Component.onCompleted: {
        if (Config.desktopWidgetsEnabled) root.scan();
    }
}
