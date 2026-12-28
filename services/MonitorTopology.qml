pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import ".."

// Multi-monitor topology memory: fingerprints connected monitor sets and
// persists/restores monitor layouts and workspace-to-monitor assignments
// in ~/.local/state/dshell/monitor-topologies.json.
Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string statePath: homeDir + "/.local/state/dshell/monitor-topologies.json"
    readonly property string helperBin: homeDir + "/.local/bin/dctl"

    property bool isLoaded: false
    property var savedTopologies: ({})
    property string _lastSeenFingerprint: ""
    property bool _restoring: false

    function _normToken(raw) {
        return String(raw || "").trim().replace(/\s+/g, "_").replace(/[|:]/g, "-");
    }

    function computeFingerprint(monitors) {
        if (!Array.isArray(monitors) || monitors.length === 0) return "";
        const sorted = monitors.slice().sort((a, b) => {
            const an = String((a && a.name) || "");
            const bn = String((b && b.name) || "");
            return an < bn ? -1 : (an > bn ? 1 : 0);
        });
        const parts = [];
        for (let i = 0; i < sorted.length; i++) {
            const m = sorted[i];
            if (!m || !m.name) continue;
            const name = _normToken(m.name);
            const make = _normToken(m.make);
            const model = _normToken(m.model);
            const serial = _normToken(m.serial);
            let idPart = "";
            if (make.length > 0 || model.length > 0 || serial.length > 0) {
                idPart = [make, model, serial].filter(s => s.length > 0).join(":");
            } else {
                const w = Number(m.width) || 0;
                const h = Number(m.height) || 0;
                idPart = w + "x" + h;
            }
            parts.push(name + ":" + idPart);
        }
        return parts.join("|");
    }

    readonly property string currentFingerprint: computeFingerprint(Display.monitors)

    readonly property var savedTopologyList: {
        const map = root.savedTopologies;
        if (!map || typeof map !== "object") return [];
        const keys = Object.keys(map);
        const out = [];
        for (let i = 0; i < keys.length; i++) {
            const fp = keys[i];
            const entry = map[fp];
            if (!entry || typeof entry !== "object") continue;
            out.push({
                fingerprint: fp,
                label: String(entry.label || fp),
                savedAt: String(entry.savedAt || ""),
                monitors: Array.isArray(entry.monitors) ? entry.monitors : [],
                workspaceMonitors: (entry.workspaceMonitors && typeof entry.workspaceMonitors === "object")
                    ? entry.workspaceMonitors : ({})
            });
        }
        out.sort((a, b) => {
            if (a.fingerprint === root.currentFingerprint && b.fingerprint !== root.currentFingerprint) return -1;
            if (b.fingerprint === root.currentFingerprint && a.fingerprint !== root.currentFingerprint) return 1;
            return String(b.savedAt).localeCompare(String(a.savedAt));
        });
        return out;
    }

    function defaultLabelForMonitors(monitors) {
        if (!Array.isArray(monitors) || monitors.length === 0) return "Display Setup";
        const names = [];
        for (let i = 0; i < monitors.length; i++) {
            const m = monitors[i];
            if (m && m.name) names.push(String(m.name));
        }
        return names.length > 0 ? names.join(" + ") : "Display Setup";
    }

    function _captureWorkspaceMonitors() {
        const map = ({});
        if (Hyprland.workspaces && Hyprland.workspaces.values) {
            const vals = Hyprland.workspaces.values;
            for (let i = 0; i < vals.length; i++) {
                const ws = vals[i];
                if (!ws) continue;
                const id = Number(ws.id);
                if (!Number.isFinite(id) || id <= 0) continue;
                const monName = (ws.monitor && ws.monitor.name) ? String(ws.monitor.name) : "";
                if (monName.length > 0) map[String(id)] = monName;
            }
        }
        return map;
    }

    function _persist() {
        const payload = JSON.stringify({
            topologies: root.savedTopologies || ({})
        }, null, 2);
        topoWriter.write(payload);
    }

    function saveCurrentTopology(label) {
        const mons = Array.isArray(Display.monitors) ? Display.monitors : [];
        if (mons.length === 0) {
            Notify.status("No displays connected to save");
            return false;
        }
        const fp = root.computeFingerprint(mons);
        if (!fp) return false;

        const cleanLabel = String(label || "").trim() || defaultLabelForMonitors(mons);
        const savedMons = [];
        for (let i = 0; i < mons.length; i++) {
            const m = mons[i];
            if (!m || !m.name) continue;
            savedMons.push({
                name: String(m.name),
                width: Number(m.width) || 1920,
                height: Number(m.height) || 1080,
                refreshRate: Number(m.refreshRate) || 60,
                x: Math.round(Number(m.x) || 0),
                y: Math.round(Number(m.y) || 0),
                scale: Number(m.scale) || 1.0,
                transform: Number(m.transform) || 0,
                disabled: !!m.disabled,
                vrr: typeof m.vrr === "number" ? m.vrr : (m.vrr ? 1 : 0),
                bitdepth: Number(m.bitdepth) || 8,
                colorManagementPreset: String(m.colorManagementPreset || "auto"),
                mirrorOf: String(m.mirrorOf || "none")
            });
        }

        const next = Object.assign({}, root.savedTopologies || ({}));
        next[fp] = {
            label: cleanLabel,
            savedAt: new Date().toISOString(),
            monitors: savedMons,
            workspaceMonitors: _captureWorkspaceMonitors()
        };
        root.savedTopologies = next;
        root._lastSeenFingerprint = fp;
        root._persist();
        Notify.status("Saved display topology: " + cleanLabel);
        return true;
    }

    function restoreTopology(fp) {
        const targetFp = String(fp || root.currentFingerprint || "").trim();
        if (!targetFp) return false;
        const map = root.savedTopologies || ({});
        const topo = map[targetFp];
        if (!topo || !Array.isArray(topo.monitors) || topo.monitors.length === 0) {
            return false;
        }

        const connectedNames = ({});
        const liveMons = Array.isArray(Display.monitors) ? Display.monitors : [];
        for (let i = 0; i < liveMons.length; i++) {
            if (liveMons[i] && liveMons[i].name) connectedNames[String(liveMons[i].name)] = true;
        }

        const luaCmds = [];
        let enabledRemaining = 0;
        for (let i = 0; i < topo.monitors.length; i++) {
            const sm = topo.monitors[i];
            if (sm && sm.name && connectedNames[sm.name] && !sm.disabled) enabledRemaining++;
        }

        for (let i = 0; i < topo.monitors.length; i++) {
            const sm = topo.monitors[i];
            if (!sm || !sm.name || !connectedNames[sm.name]) continue;
            if (sm.disabled && enabledRemaining > 0) {
                const cmd = Display.buildMonitorLua(sm, { disabled: true });
                if (cmd.length > 0) luaCmds.push(cmd);
            } else {
                const opts = {
                    disabled: false,
                    position: Math.round(Number(sm.x) || 0) + "x" + Math.round(Number(sm.y) || 0),
                    scale: Number(sm.scale) > 0 ? Number(sm.scale) : 1.0,
                    transform: Number(sm.transform) || 0,
                    vrr: typeof sm.vrr === "number" ? sm.vrr : (sm.vrr ? 1 : 0),
                    bitdepth: Number(sm.bitdepth) === 10 ? 10 : 8,
                    cm: String(sm.colorManagementPreset || "auto")
                };
                if (sm.mirrorOf && sm.mirrorOf !== "none" && connectedNames[sm.mirrorOf]) {
                    opts.mirror = sm.mirrorOf;
                }
                const cmd = Display.buildMonitorLua(sm, opts);
                if (cmd.length > 0) luaCmds.push(cmd);
            }
        }

        if (luaCmds.length === 0) return false;

        root._restoring = true;
        Display.runHyprEval(luaCmds.join("; "));

        const wsMap = (topo.workspaceMonitors && typeof topo.workspaceMonitors === "object")
            ? topo.workspaceMonitors : ({});
        const wsKeys = Object.keys(wsMap);
        const wsArgs = [];
        for (let i = 0; i < wsKeys.length; i++) {
            const wsId = parseInt(wsKeys[i], 10);
            const monName = String(wsMap[wsKeys[i]] || "").replace(/[^A-Za-z0-9_.:-]/g, "");
            if (!isNaN(wsId) && wsId > 0 && monName.length > 0 && connectedNames[monName]) {
                wsArgs.push("dispatch moveworkspacetomonitor " + wsId + " " + monName);
            }
        }
        if (wsArgs.length > 0) {
            wsRestoreTimer.pendingBatch = wsArgs.join(" ; ");
            wsRestoreTimer.restart();
        } else {
            restoreClearTimer.restart();
        }

        Notify.status("Restored display topology: " + String(topo.label || targetFp));
        return true;
    }

    function deleteTopology(fp) {
        const key = String(fp || "").trim();
        if (!key) return false;
        const map = root.savedTopologies || ({});
        if (!Object.prototype.hasOwnProperty.call(map, key)) return false;
        const label = String((map[key] && map[key].label) || key);
        const next = Object.assign({}, map);
        delete next[key];
        root.savedTopologies = next;
        root._persist();
        Notify.status("Deleted display topology: " + label);
        return true;
    }

    function _handleMonitorsChanged() {
        if (!root.isLoaded) return;
        const fp = root.currentFingerprint;
        if (!fp) return;
        if (root._lastSeenFingerprint.length === 0) {
            root._lastSeenFingerprint = fp;
            return;
        }
        if (fp === root._lastSeenFingerprint) return;
        root._lastSeenFingerprint = fp;

        if (root._restoring) return;
        const autoRestore = (Config.monitorTopologyAutoRestore !== undefined)
            ? !!Config.monitorTopologyAutoRestore
            : true;
        if (!autoRestore) return;
        const map = root.savedTopologies || ({});
        if (Object.prototype.hasOwnProperty.call(map, fp)) {
            root.restoreTopology(fp);
        }
    }

    Timer {
        id: debounceTimer
        interval: 800
        repeat: false
        onTriggered: root._handleMonitorsChanged()
    }

    Timer {
        id: wsRestoreTimer
        interval: 350
        repeat: false
        property string pendingBatch: ""
        onTriggered: {
            const batch = pendingBatch;
            pendingBatch = "";
            if (batch.length > 0) {
                Quickshell.execDetached(["hyprctl", "--batch", batch]);
            }
            restoreClearTimer.restart();
        }
    }

    Timer {
        id: restoreClearTimer
        interval: 1200
        repeat: false
        onTriggered: root._restoring = false
    }

    Connections {
        target: Display
        function onMonitorsChanged() {
            debounceTimer.restart();
        }
    }

    AtomicFileWriter {
        id: topoWriter
        helperBin: root.helperBin
        targetPath: root.statePath
        label: "MonitorTopology"
    }

    FileView {
        id: stateFile
        path: root.statePath
        watchChanges: false
        printErrors: false
        onLoaded: {
            let parsed = ({});
            try {
                const raw = String(text() || "").trim();
                const obj = raw.length > 0 ? JSON.parse(raw) : ({});
                if (obj && typeof obj === "object" && obj.topologies && typeof obj.topologies === "object") {
                    parsed = obj.topologies;
                }
            } catch (e) {
                parsed = ({});
            }
            root.savedTopologies = parsed;
            root.isLoaded = true;
            if (root.currentFingerprint.length > 0 && root._lastSeenFingerprint.length === 0) {
                root._lastSeenFingerprint = root.currentFingerprint;
            }
        }
        onLoadFailed: {
            root.savedTopologies = ({});
            root.isLoaded = true;
            if (root.currentFingerprint.length > 0 && root._lastSeenFingerprint.length === 0) {
                root._lastSeenFingerprint = root.currentFingerprint;
            }
        }
    }
}
