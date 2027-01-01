pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Lightweight persistent JSON cache for data-heavy Settings panes so tabs render
// cached content immediately on frame 0 and smoothly animate in live updates.
Singleton {
    id: root

    readonly property string cachePath: (Quickshell.env("HOME") || "") + "/.cache/quickshell/settings-panes-cache.json"
    property var store: ({})
    property bool loaded: false
    property bool _dirty: false
    property bool _clearedAll: false
    property var _deletedKeys: ({})
    property string _lastSavedJson: ""

    function get(section, fallback) {
        const key = String(section || "");
        if (!key || !root.store || typeof root.store !== "object") return fallback;
        const entry = root.store[key];
        return entry !== undefined ? entry : fallback;
    }

    function set(section, value) {
        const key = String(section || "");
        if (!key) return;
        const next = Object.assign({}, root.store || ({}));
        next[key] = value;
        root.store = next;
        root._dirty = true;
        if (root._deletedKeys && root._deletedKeys[key]) {
            const nextDel = Object.assign({}, root._deletedKeys);
            delete nextDel[key];
            root._deletedKeys = nextDel;
        }
        if (root.loaded) saveDebounce.restart();
    }

    function clear(section) {
        const key = String(section || "");
        if (!key) {
            root.store = ({});
            root._clearedAll = true;
            root._deletedKeys = ({});
        } else {
            const next = Object.assign({}, root.store || ({}));
            delete next[key];
            root.store = next;
            const nextDel = Object.assign({}, root._deletedKeys || ({}));
            nextDel[key] = true;
            root._deletedKeys = nextDel;
        }
        root._dirty = true;
        if (root.loaded) saveDebounce.restart();
    }

    function flushNow() {
        if (!root.loaded) return;
        saveDebounce.stop();
        root._dirty = false;
        const serialized = JSON.stringify(root.store || ({}));
        if (serialized === root._lastSavedJson) return;
        root._lastSavedJson = serialized;
        writer.write(serialized);
    }

    FileView {
        id: cacheFile
        path: root.cachePath
        watchChanges: false
        printErrors: false
        onLoaded: {
            let parsed = ({});
            try {
                const raw = String(text() || "").trim();
                const obj = raw.length > 0 ? JSON.parse(raw) : ({});
                if (obj && typeof obj === "object" && !Array.isArray(obj)) {
                    parsed = obj;
                }
            } catch (e) {
                parsed = ({});
            }
            if (root._clearedAll) {
                // Keep in-memory store written after clear()
            } else if (root._dirty && root.store && typeof root.store === "object") {
                const merged = Object.assign({}, parsed, root.store);
                const del = root._deletedKeys || ({});
                const delKeys = Object.keys(del);
                for (let i = 0; i < delKeys.length; i++) {
                    delete merged[delKeys[i]];
                }
                root.store = merged;
            } else {
                root.store = parsed;
            }
            root._clearedAll = false;
            root._deletedKeys = ({});
            root._lastSavedJson = JSON.stringify(parsed);
            root.loaded = true;
            if (root._dirty) saveDebounce.restart();
        }
        onLoadFailed: {
            root._clearedAll = false;
            root._deletedKeys = ({});
            root.loaded = true;
            if (root._dirty) saveDebounce.restart();
        }
    }

    Timer {
        id: saveDebounce
        interval: 350
        repeat: false
        onTriggered: root.flushNow()
    }

    AtomicFileWriter {
        id: writer
        targetPath: root.cachePath
        label: "SettingsCache"
    }

    Component.onDestruction: {
        if (root._dirty && root.loaded) {
            saveDebounce.stop();
            root._dirty = false;
            cacheFile.setText(JSON.stringify(root.store || ({})));
        }
    }
}
