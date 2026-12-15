pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../widgets/WidgetCatalog.js" as Catalog
import "WidgetRegistryHelper.js" as RegistryHelper
import ".."

// Single source of truth merging built-in desktop widgets (WidgetCatalog.js) with
// SQLite-registered external widget packages managed by `dctl widget`.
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

    function permissionLabel(permId) { return RegistryHelper.permissionLabel(permId); }
    function permissionGlyph(permId) { return RegistryHelper.permissionGlyph(permId); }
    function isHighRiskPermission(permId) { return RegistryHelper.isHighRiskPermission(permId); }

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

    function _normalizeBuiltin(b) { return RegistryHelper.normalizeBuiltin(b); }
    function _normalizeExternal(w) { return RegistryHelper.normalizeExternal(w); }

    readonly property var _builtinList: RegistryHelper.buildBuiltinList(Catalog.WIDGETS)

    readonly property var approvedWidgets: {
        const _r = root.revision;
        return RegistryHelper.buildApprovedWidgets(_builtinList, externalWidgets);
    }

    readonly property var approvedExternalWidgets: {
        const _r = root.revision;
        return RegistryHelper.buildApprovedExternalWidgets(externalWidgets);
    }

    readonly property var pendingWidgets: {
        const _r = root.revision;
        return RegistryHelper.buildPendingWidgets(externalWidgets);
    }

    readonly property var allWidgets: {
        const _r = root.revision;
        return RegistryHelper.buildAllWidgets(_builtinList, externalWidgets);
    }

    readonly property var categories: {
        const _r = root.revision;
        return RegistryHelper.buildCategories(Catalog.CATEGORIES, approvedWidgets);
    }

    function byId(id) {
        return RegistryHelper.findById(externalWidgets, _builtinList, id);
    }

    function isApproved(id) {
        const w = byId(id);
        return !!w && w.status === "approved";
    }

    function hasPermission(widgetId, permId) {
        return RegistryHelper.checkHasPermission(byId(widgetId), permId);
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
        const curMap = peekExternalData(wid);
        if (curMap && curMap.hasOwnProperty(k) && JSON.stringify(curMap[k]) === valJson) {
            return true;
        }
        _enqueueKvWrite([Config.helperBin, "widget", "kv-set", wid, "data", k, valJson], ({}));
        return true;
    }

    function saveExternalSettings(id, settingsObj) {
        const wid = String(id || "").trim();
        if (!wid || !settingsObj || typeof settingsObj !== "object") return false;
        const shellCmd = RegistryHelper.buildSaveSettingsShell(settingsObj);
        if (shellCmd.length === 0) return false;
        _enqueueKvWrite(["sh", "-c", shellCmd], { BIN: Config.helperBin, WID: wid });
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
                        const changedIds = RegistryHelper.diffKvDump(root.kvDump, obj.widgets);
                        root.kvDump = obj.widgets;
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
