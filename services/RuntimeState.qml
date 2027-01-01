pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Persistent runtime state store (~/.local/state/quickshell/runtime-state.json)
// so Pomodoro, FocusModes, and Notification history/DND
// survive Quickshell reloads, restarts, and session pauses.
Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string stateDir: homeDir + "/.local/state/quickshell"
    readonly property string statePath: stateDir + "/runtime-state.json"
    // Resolved directly (without importing Config) to avoid a Config <-> RuntimeState singleton cycle.
    readonly property string helperBin: homeDir + "/.local/bin/dctl"

    property bool isLoaded: false
    property var data: ({})
    property bool _dirty: false
    property string _lastSavedJson: ""

    function get(key, fallback) {
        if (root.data && typeof root.data === "object" && root.data.hasOwnProperty(key)) {
            return root.data[key];
        }
        return fallback;
    }

    function set(key, value, immediate) {
        const cur = root.data && typeof root.data === "object" ? root.data : ({});
        const hadKey = cur.hasOwnProperty(key);
        if (value === undefined || value === null) {
            if (!hadKey) return;
        } else if (hadKey && cur[key] === value && typeof value !== "object") {
            return;
        }
        const next = Object.assign({}, cur);
        if (value === undefined || value === null) {
            delete next[key];
        } else {
            next[key] = value;
        }
        root.data = next;
        root._dirty = true;
        if (immediate) flushNow();
        else saveTimer.restart();
    }

    // Stale-while-revalidate snapshot cache for async/network desktop widgets.
    // Returns { hit, data, updatedAtMs, ageMs, stale }.
    function getCache(key, maxAgeMs, signature) {
        const raw = root.get("cache_" + key, null);
        if (!raw || typeof raw !== "object" || raw.data === undefined) {
            return { hit: false, data: null, updatedAtMs: 0, ageMs: 1e15, stale: true };
        }
        if (signature !== undefined && String(raw.signature || "") !== String(signature || "")) {
            return { hit: false, data: null, updatedAtMs: 0, ageMs: 1e15, stale: true };
        }
        const ts = Number(raw.updatedAtMs) || 0;
        const age = Math.max(0, Date.now() - ts);
        const ttl = Number(maxAgeMs) > 0 ? Number(maxAgeMs) : 600000;
        return {
            hit: true,
            data: raw.data,
            updatedAtMs: ts,
            ageMs: age,
            stale: ts <= 0 || age >= ttl
        };
    }

    function setCache(key, payload, signature) {
        root.set("cache_" + key, {
            data: payload,
            updatedAtMs: Date.now(),
            signature: signature !== undefined ? String(signature || "") : ""
        }, false);
    }

    function flushNow() {
        if (!root.isLoaded) return;
        saveTimer.stop();
        root._dirty = false;
        const serialized = JSON.stringify(root.data || ({}), null, 2);
        if (serialized === root._lastSavedJson) return;
        root._lastSavedJson = serialized;
        atomicWriter.write(serialized);
    }

    AtomicFileWriter {
        id: atomicWriter
        helperBin: root.helperBin
        targetPath: root.statePath
        label: "RuntimeState"
    }

    Timer {
        id: saveTimer
        interval: 250
        repeat: false
        onTriggered: root.flushNow()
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
                if (obj && typeof obj === "object") parsed = obj;
            } catch (e) {
                parsed = ({});
            }
            if (root._dirty && root.data && typeof root.data === "object") {
                root.data = Object.assign({}, parsed, root.data);
            } else {
                root.data = parsed;
            }
            root._lastSavedJson = JSON.stringify(parsed, null, 2);
            root.isLoaded = true;
            if (root._dirty) saveTimer.restart();
        }
        onLoadFailed: {
            if (!root._dirty) root.data = ({});
            root.isLoaded = true;
            if (root._dirty) saveTimer.restart();
        }
    }

    Component.onDestruction: {
        if (root._dirty && root.isLoaded) {
            saveTimer.stop();
            root._dirty = false;
            stateFile.setText(JSON.stringify(root.data || ({}), null, 2));
        }
    }
}
