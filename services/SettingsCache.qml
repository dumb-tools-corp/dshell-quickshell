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
        saveDebounce.restart();
    }

    function clear(section) {
        const key = String(section || "");
        if (!key) {
            root.store = ({});
        } else {
            const next = Object.assign({}, root.store || ({}));
            delete next[key];
            root.store = next;
        }
        saveDebounce.restart();
    }

    FileView {
        id: cacheFile
        path: root.cachePath
        watchChanges: false
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(String(text() || "{}"));
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                    root.store = parsed;
                }
            } catch (e) {}
            root.loaded = true;
        }
        onLoadFailed: {
            root.loaded = true;
        }
    }

    Timer {
        id: saveDebounce
        interval: 350
        repeat: false
        onTriggered: {
            try {
                writer.writeText(root.cachePath, JSON.stringify(root.store || ({})));
            } catch (e) {}
        }
    }

    AtomicFileWriter {
        id: writer
    }
}
