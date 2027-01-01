import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Wallpaper catalog loader, dsearch semantic/folder-restricted search, random wallpaper selector,
// and multi-monitor action builder.
Item {
    id: provider

    property var runCaptureFn: null
    property var launcherStore: null
    property string dsearchBin: "dsearch"
    property var wallpaperData: []
    property string activeWallpaperPath: ""
    property string wallpaperTargetMonitor: ""
    property bool loading: false

    // Folder-restricted dsearch semantic search state
    property var searchResults: []
    property string searchQuery: ""
    property bool searching: false
    property string _pendingQuery: ""
    property int _searchSeq: 0
    property int _inflightSeq: 0
    property string _inflightQuery: ""

    signal updated()
    signal selectIndexRequested(int idx)
    signal dismissRequested()

    Timer {
        id: searchDebounce
        interval: 150
        repeat: false
        onTriggered: provider._executeSearch()
    }

    Process {
        id: searchProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (provider._inflightSeq !== provider._searchSeq) return;
                provider.searching = false;
                provider.searchQuery = provider._inflightQuery;
                const raw = String(text || "").trim();
                if (!raw) {
                    provider.searchResults = [];
                    provider.updated();
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    const arr = Array.isArray(parsed) ? parsed : (Array.isArray(parsed.results) ? parsed.results : []);
                    provider.searchResults = arr.filter(h => h && !h.isDir && String(h.path || "").length > 0);
                } catch (e) {
                    provider.searchResults = [];
                }
                provider.updated();
            }
        }
        onExited: function (exitCode) {
            if (provider._inflightSeq !== provider._searchSeq) return;
            if (exitCode !== 0 && provider.searching) {
                provider.searching = false;
                provider.searchResults = [];
                provider.updated();
            }
        }
    }

    function clearSearch() {
        searchDebounce.stop();
        _searchSeq++;
        if (searchProc.running) searchProc.running = false;
        searching = false;
        searchQuery = "";
        _pendingQuery = "";
        if (searchResults.length > 0) {
            searchResults = [];
            provider.updated();
        }
    }

    function scheduleSearch(rawQuery) {
        const q = String(rawQuery || "").trim();
        _searchSeq++;
        if (searchProc.running) searchProc.running = false;
        if (q.length < 2) {
            searchDebounce.stop();
            searching = false;
            searchQuery = "";
            _pendingQuery = "";
            if (searchResults.length > 0) {
                searchResults = [];
                provider.updated();
            }
            return;
        }
        _pendingQuery = q;
        searching = true;
        searchDebounce.restart();
    }

    function _executeSearch() {
        const q = _pendingQuery;
        if (!q || q.length < 2) {
            searching = false;
            return;
        }
        const dir = Config.expandHome(Config.wallpaperDir || "~/Pictures/Wallpapers");
        _searchSeq++;
        _inflightSeq = _searchSeq;
        _inflightQuery = q;
        if (searchProc.running) searchProc.running = false;
        searchProc.command = [
            provider.dsearchBin,
            "query",
            "--type", "image",
            "--dir", dir,
            "--semantic",
            "--limit", "60",
            q
        ];
        searchProc.running = true;
    }

    function load(currentMode, currentQuery) {
        if (!runCaptureFn) return;
        loading = true;
        const dir = Config.expandHome(Config.wallpaperDir || "~/Pictures/Wallpapers");
        runCaptureFn([Config.helperBin, "list-wallpapers", dir], function (raw) {
            provider.loading = false;
            try {
                const parsed = JSON.parse(raw);
                const isArr = Array.isArray(parsed);
                if (!isArr && parsed && parsed.active !== undefined) {
                    provider.activeWallpaperPath = String(parsed.active || "");
                }
                provider.wallpaperData = isArr ? parsed : (parsed && Array.isArray(parsed.items) ? parsed.items : []);
                if (currentMode === "wallpapers" && String(currentQuery || "").trim().length === 0 && provider.activeWallpaperPath.length > 0) {
                    for (let i = 0; i < provider.wallpaperData.length; i++) {
                        if (provider.wallpaperData[i].path === provider.activeWallpaperPath) {
                            provider.selectIndexRequested(i);
                            break;
                        }
                    }
                }
            } catch (e) {
                provider.wallpaperData = [];
            }
        });
    }

    function _isHidden(path) {
        return !!(provider.launcherStore && typeof provider.launcherStore.isWallpaperHidden === "function"
            && provider.launcherStore.isWallpaperHidden(path));
    }

    function hideWallpaper(wpPath, wpName) {
        const p = String(wpPath || "");
        if (!p) return;
        if (provider.launcherStore && typeof provider.launcherStore.setWallpaperHidden === "function") {
            provider.launcherStore.setWallpaperHidden(p, true);
        }
        provider.updated();
        Notify.status("Hidden wallpaper: " + (wpName || p));
    }

    function deleteWallpaper(wpPath, wpName) {
        const p = String(wpPath || "");
        if (!p) return;
        Quickshell.execDetached([
            "sh", "-c",
            "if command -v gio >/dev/null 2>&1; then gio trash -- \"$1\"; else rm -f -- \"$1\"; fi",
            "_", p
        ]);
        provider.wallpaperData = (provider.wallpaperData || []).filter(w => w && w.path !== p);
        provider.searchResults = (provider.searchResults || []).filter(h => h && h.path !== p);
        if (provider.activeWallpaperPath === p) provider.activeWallpaperPath = "";
        provider.updated();
        Notify.status("Deleted wallpaper: " + (wpName || p));
    }

    function applyRandom(currentMode, currentResults, closeAfter) {
        const rawList = (currentMode === "wallpapers" && currentResults && currentResults.length > 0) ? currentResults : wallpaperData;
        const list = (rawList || []).filter(x => x && !provider._isHidden(x.wallPath || x.path));
        if (list.length > 0) {
            const idx = Math.floor(Math.random() * list.length);
            const target = list[idx];
            const path = target.wallPath || target.path;
            if (currentMode === "wallpapers") provider.selectIndexRequested(idx);
            provider.activeWallpaperPath = path;
            Theme.applyWallpaper(path, "");
            if (closeAfter) provider.dismissRequested();
            return;
        }
        if (!runCaptureFn) return;
        const dir = Config.expandHome(Config.wallpaperDir || "~/Pictures/Wallpapers");
        runCaptureFn([Config.helperBin, "list-wallpapers", dir, "random"], function (raw) {
            const p = String(raw || "").trim();
            if (p.length > 0) {
                provider.activeWallpaperPath = p;
                Theme.applyWallpaper(p, "");
            }
        });
    }

    function _makeItem(w, screens, tildeFn) {
        const wpPath = w.path;
        const actions = [
            {
                label: "Apply",
                keepOpen: true,
                run: () => {
                    provider.activeWallpaperPath = wpPath;
                    Theme.applyWallpaper(wpPath, "");
                }
            },
            {
                label: "Hide",
                keepOpen: true,
                run: () => provider.hideWallpaper(wpPath, w.name)
            },
            {
                label: "Delete",
                confirm: true,
                keepOpen: true,
                run: () => provider.deleteWallpaper(wpPath, w.name)
            }
        ];

        const monitorItems = [];
        for (let s = 0; s < screens.length; s++) {
            const sc = screens[s];
            const monName = String(sc && sc.name || "");
            if (!monName) continue;
            const res = (sc.width > 0 && sc.height > 0) ? (" · " + sc.width + "×" + sc.height) : "";
            monitorItems.push({
                label: monName + res,
                keepOpen: true,
                run: () => {
                    Theme.applyWallpaper(wpPath, monName);
                    Notify.status("Applied to " + monName);
                }
            });
        }
        if (monitorItems.length > 1) {
            actions.push({
                label: "Monitors",
                icon: "chevron-right",
                submenu: monitorItems
            });
        }

        return {
            key: "wall:" + wpPath,
            section: "Wallpapers",
            title: w.name,
            subtitle: tildeFn ? tildeFn(wpPath) : wpPath,
            glyph: "wallpaper",
            isWallpaper: true,
            wallPath: wpPath,
            thumbPath: String(w.thumb || wpPath),
            isActive: provider.activeWallpaperPath.length > 0 && wpPath === provider.activeWallpaperPath,
            copyPath: wpPath,
            applyAndCloseAction: {
                label: "Apply",
                keepOpen: false,
                run: () => {
                    provider.activeWallpaperPath = wpPath;
                    Theme.applyWallpaper(wpPath, "");
                }
            },
            actions: actions
        };
    }

    function buildItems(terms, tildeFn) {
        const out = [];
        const screens = Quickshell.screens || [];

        if (terms.length === 0) {
            for (let i = 0; i < wallpaperData.length; i++) {
                if (provider._isHidden(wallpaperData[i].path)) continue;
                out.push(_makeItem(wallpaperData[i], screens, tildeFn));
            }
            return out;
        }

        // Index local wallpaper catalog by path so dsearch hits reuse precomputed thumbnails.
        const byPath = {};
        for (let i = 0; i < wallpaperData.length; i++) {
            byPath[wallpaperData[i].path] = wallpaperData[i];
        }
        const seen = {};

        // 1. Folder-restricted dsearch semantic / caption / OCR hits (ranked by relevance)
        for (let i = 0; i < searchResults.length; i++) {
            const h = searchResults[i];
            const p = String(h.path || "");
            if (!p || seen[p] || provider._isHidden(p)) continue;
            seen[p] = true;
            const local = byPath[p];
            if (local) {
                out.push(_makeItem(local, screens, tildeFn));
            } else {
                const slash = p.lastIndexOf("/");
                const name = String(h.name || (slash >= 0 ? p.slice(slash + 1) : p));
                out.push(_makeItem({ path: p, name: name, thumb: p }, screens, tildeFn));
            }
        }

        // 2. Instant local filename fallback (covers typing before debounce or unindexed files)
        for (let i = 0; i < wallpaperData.length; i++) {
            const w = wallpaperData[i];
            if (seen[w.path] || provider._isHidden(w.path)) continue;
            const hay = String(w.name || "").toLowerCase();
            let ok = true;
            for (let t = 0; t < terms.length; t++) {
                if (hay.indexOf(terms[t]) < 0) { ok = false; break; }
            }
            if (!ok) continue;
            seen[w.path] = true;
            out.push(_makeItem(w, screens, tildeFn));
        }

        return out;
    }

    Component.onDestruction: clearSearch()
}
