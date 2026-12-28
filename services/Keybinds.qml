pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "KeybindsCategorizer.js" as KeyCat
import "KeybindsParser.js" as KeyParser

// Queries live Hyprland keybindings via `hyprctl binds -j`, categorizes them generically,
// detects shortcut conflicts, and manages safe user overrides in ~/.config/hypr/conf/dshell-keybinds.lua.
Singleton {
    id: root

    readonly property string customPath: Quickshell.env("HOME") + "/.config/hypr/conf/dshell-keybinds.lua"
    readonly property string helperBin: Quickshell.env("HOME") + "/.local/bin/dctl"

    readonly property var categories: [
        "All",
        "Window Management",
        "Workspaces",
        "Layout",
        "Media & Hardware",
        "Shell & Overlays",
        "Applications",
        "Custom"
    ]

    property var binds: []           // [{ keys, combo, desc, raw, category, custom, conflict, locked, release, mouse, submap, dispatcher, arg }]
    property var customBinds: []     // [{ combo, cmd, desc }]
    property int conflictCount: 0
    property bool loaded: false

    property var _rawLiveBinds: []
    property bool _liveReady: false
    property string _pendingOkMsg: ""
    property string _pendingFailMsg: ""

    function refresh() {
        customFile.reload();
        if (!bindsProc.running) bindsProc.running = true;
    }

    function escapeLua(s) { return KeyParser.escapeLua(s); }
    function unescapeLua(s) { return KeyParser.unescapeLua(s); }
    function decodeModmask(mask) { return KeyParser.decodeModmask(mask); }
    function canonicalModName(tok) { return KeyParser.canonicalModName(tok); }
    function prettyKeyName(rawKey) { return KeyCat.prettyKeyName(rawKey); }
    function canonicalComboKey(mods, rawKey) { return KeyParser.canonicalComboKey(mods, rawKey); }
    function canonicalFromComboString(comboStr) { return KeyParser.canonicalFromComboString(comboStr); }
    function titleCaseWord(w) { return KeyCat.titleCaseWord(w); }
    function deriveAppNameFromExec(argStr) { return KeyCat.deriveAppNameFromExec(argStr); }
    function describeExecArg(argStr) { return KeyCat.describeExecArg(argStr); }
    function describeKeyByHardwareName(rawKey) { return KeyCat.describeKeyByHardwareName(rawKey); }
    function categorizeLiveBind(b) { return KeyCat.categorizeLiveBind(b); }

    function parseCustomLua(rawText) {
        root.customBinds = KeyParser.parseCustomLua(rawText);
        if (root._liveReady) rebuildBinds();
    }

    function rebuildBinds() {
        const res = KeyParser.rebuildBinds(root._rawLiveBinds, root.customBinds);
        root.binds = res.binds;
        root.conflictCount = res.conflictCount;
        root.loaded = true;
    }

    function writeCustomBinds(list) {
        customWriter.write(KeyParser.formatCustomBindsLua(list));
    }

    function addCustomBind(combo, cmd, desc) {
        const c = String(combo || "").trim();
        const a = String(cmd || "").trim();
        if (!c || !a) return false;
        const next = root.customBinds.slice();
        next.push({ combo: c, cmd: a, desc: String(desc || "").trim() || a });
        root.customBinds = next;
        root._pendingOkMsg = "Added keybind: " + c;
        root._pendingFailMsg = "Failed to save keybind: " + c;
        writeCustomBinds(next);
        return true;
    }

    function removeCustomBind(idx) {
        if (idx < 0 || idx >= root.customBinds.length) return;
        const next = root.customBinds.slice();
        const removed = next.splice(idx, 1)[0];
        root.customBinds = next;
        const comboStr = removed ? removed.combo : "";
        root._pendingOkMsg = "Removed keybind: " + comboStr;
        root._pendingFailMsg = "Failed to remove keybind: " + comboStr;
        writeCustomBinds(next);
    }

    AtomicFileWriter {
        id: customWriter
        helperBin: root.helperBin
        targetPath: root.customPath
        label: "Keybinds"
        onFinished: function (ok) {
            const okMsg = root._pendingOkMsg;
            const failMsg = root._pendingFailMsg;
            root._pendingOkMsg = "";
            root._pendingFailMsg = "";
            if (ok) {
                if (okMsg.length > 0) Notify.status(okMsg);
                Quickshell.execDetached(["hyprctl", "reload"]);
                refreshDelay.restart();
            } else if (failMsg.length > 0) {
                Notify.status(failMsg);
            }
        }
    }

    Timer {
        id: refreshDelay
        interval: 350
        repeat: false
        onTriggered: root.refresh()
    }

    FileView {
        id: customFile
        path: root.customPath
        watchChanges: false
        printErrors: false
        onLoaded: root.parseCustomLua(text())
        onLoadFailed: {
            root.customBinds = [];
            if (root._liveReady) root.rebuildBinds();
        }
    }

    Process {
        id: bindsProc
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(String(text || "[]"));
                    root._rawLiveBinds = Array.isArray(arr) ? arr : [];
                    root._liveReady = true;
                    root.rebuildBinds();
                } catch (e) {
                    console.warn("Keybinds: failed to parse hyprctl binds -j:", e);
                }
            }
        }
    }
}
