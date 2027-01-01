import QtQuick
import Quickshell.Io
import ".."

// Persistent launcher state (frecency usage, app launches, recent emojis, hidden apps,
// pinned favorites, and pinned clipboard entries) backed by FileView + AtomicFileWriter.
Item {
    id: storeObj

    property string stateDir: ""
    property var store: ({ apps: ({}), usage: ({}), emoji: [], hidden: [], hiddenWallpapers: [], pinned: [], pinnedClips: [] })
    readonly property bool busy: storeWriter.busy

    signal loaded()
    signal clipboardPinToggled()

    FileView {
        id: stateFile
        path: storeObj.stateDir.length > 0 ? (storeObj.stateDir + "/state.json") : ""
        printErrors: false
        onLoaded: {
            try {
                const raw = String(text() || "").trim();
                if (raw.length > 0) {
                    const s = JSON.parse(raw);
                    storeObj.store = {
                        apps: (s.apps && typeof s.apps === "object") ? s.apps : ({}),
                        usage: (s.usage && typeof s.usage === "object") ? s.usage : ({}),
                        emoji: Array.isArray(s.emoji) ? s.emoji : [],
                        hidden: Array.isArray(s.hidden) ? s.hidden : [],
                        hiddenWallpapers: Array.isArray(s.hiddenWallpapers) ? s.hiddenWallpapers : [],
                        pinned: Array.isArray(s.pinned) ? s.pinned : [],
                        pinnedClips: Array.isArray(s.pinnedClips) ? s.pinnedClips : []
                    };
                }
            } catch (e) { /* first run */ }
            storeObj.loaded();
        }
        onLoadFailed: storeObj.loaded()
    }

    AtomicFileWriter {
        id: storeWriter
        helperBin: Config.helperBin
        targetPath: storeObj.stateDir + "/state.json"
        label: "Launcher (state.json)"
    }

    function load(_runCaptureFn) {
        if (stateFile.path.length > 0) stateFile.reload();
    }

    function save() {
        storeWriter.write(JSON.stringify({
            apps: storeObj.store.apps || ({}),
            usage: storeObj.store.usage || ({}),
            emoji: storeObj.store.emoji || [],
            hidden: storeObj.store.hidden || [],
            hiddenWallpapers: storeObj.store.hiddenWallpapers || [],
            pinned: storeObj.store.pinned || [],
            pinnedClips: storeObj.store.pinnedClips || []
        }));
    }

    function updateStore(patch) {
        storeObj.store = Object.assign({
            apps: storeObj.store.apps || ({}),
            usage: storeObj.store.usage || ({}),
            emoji: storeObj.store.emoji || [],
            hidden: storeObj.store.hidden || [],
            hiddenWallpapers: storeObj.store.hiddenWallpapers || [],
            pinned: storeObj.store.pinned || [],
            pinnedClips: storeObj.store.pinnedClips || []
        }, patch);
        save();
    }

    function frecencyBoost(key) {
        const k = String(key || "");
        if (!k) return 0;
        const map = storeObj.store.usage || ({});
        const rec = map[k];
        if (!rec) return 0;
        let boost = Math.min(Number(rec.n) || 0, 30) * 12;
        const days = (Date.now() - (Number(rec.t) || 0)) / 86400000;
        if (days >= 0 && days < 7) boost += Math.round((7 - days) * 8);
        return boost;
    }

    function bumpUsage(key) {
        const k = String(key || "");
        if (!k) return;
        const usage = Object.assign({}, storeObj.store.usage || ({}));
        const r = usage[k] || { n: 0, t: 0 };
        usage[k] = { n: (Number(r.n) || 0) + 1, t: Date.now() };
        // Keep usage map bounded to the 400 most recent entries
        const keys = Object.keys(usage);
        if (keys.length > 400) {
            keys.sort((a, b) => (usage[b].t || 0) - (usage[a].t || 0));
            for (let i = 400; i < keys.length; i++) delete usage[keys[i]];
        }
        updateStore({ usage: usage });
    }

    function bumpApp(id) {
        const apps = Object.assign({}, storeObj.store.apps || ({}));
        const r = apps[id] || { n: 0, t: 0 };
        apps[id] = { n: r.n + 1, t: Date.now() };
        updateStore({ apps: apps });
    }

    function bumpEmoji(g) {
        const list = [g].concat((storeObj.store.emoji || []).filter(x => x !== g)).slice(0, 32);
        updateStore({ emoji: list });
    }

    function isAppHidden(id) {
        return (storeObj.store.hidden || []).indexOf(id) >= 0;
    }

    function setAppHidden(id, hide) {
        let list = (storeObj.store.hidden || []).filter(x => x !== id);
        if (hide) list.push(id);
        updateStore({ hidden: list });
    }

    function isWallpaperHidden(path) {
        const p = String(path || "");
        if (!p) return false;
        return (storeObj.store.hiddenWallpapers || []).indexOf(p) >= 0;
    }

    function setWallpaperHidden(path, hide) {
        const p = String(path || "");
        if (!p) return;
        let list = (storeObj.store.hiddenWallpapers || []).filter(x => x !== p);
        if (hide) list.push(p);
        updateStore({ hiddenWallpapers: list });
    }

    function isPinned(key) {
        const list = storeObj.store.pinned || [];
        return list.indexOf(String(key || "")) >= 0;
    }

    function togglePinned(key) {
        const k = String(key || "");
        if (!k) return;
        const cur = Array.isArray(storeObj.store.pinned) ? storeObj.store.pinned : [];
        const exists = cur.indexOf(k) >= 0;
        const next = exists ? cur.filter(x => x !== k) : cur.concat([k]);
        updateStore({ pinned: next });
        Notify.status(exists ? "Unpinned from Launcher" : "Pinned to Launcher top");
    }

    function toggleClipboardPin(info, clipboardProvider, shFn) {
        if (!info) return;
        const cur = Array.isArray(storeObj.store.pinnedClips) ? storeObj.store.pinnedClips : [];
        if (info.isPinnedClip) {
            const pid = String(info.pinnedClipId || "");
            const next = cur.filter(p => p && String(p.id) !== pid);
            if (info.imagePath && shFn) {
                const imgPath = String(info.imagePath);
                const allowedPrefix = storeObj.stateDir + "/pinned-clips/";
                if (storeObj.stateDir.length > 0 && imgPath.indexOf(allowedPrefix) === 0 && imgPath.indexOf("..") < 0) {
                    shFn("rm -f -- \"$1\"", [imgPath]);
                }
            }
            updateStore({ pinnedClips: next });
            storeObj.clipboardPinToggled();
            Notify.status("Unpinned clipboard entry");
            return;
        }
        if (info.entry && clipboardProvider) {
            clipboardProvider.captureForPin(info.entry, storeObj.stateDir, function (pinObj) {
                const latest = Array.isArray(storeObj.store.pinnedClips) ? storeObj.store.pinnedClips : [];
                const deduped = latest.filter(p => p && p.title !== pinObj.title);
                storeObj.updateStore({ pinnedClips: [pinObj].concat(deduped).slice(0, 50) });
                storeObj.clipboardPinToggled();
                Notify.status("Pinned clipboard entry");
            });
        }
    }
}
