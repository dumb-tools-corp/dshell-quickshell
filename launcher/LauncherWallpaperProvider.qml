import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Wallpaper catalog loader, dsearch semantic/folder-restricted search, random wallpaper selector,
// and multi-monitor action builder.
Item {
    id: provider

    property var runCaptureFn: null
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

    function applyRandom(currentMode, currentResults, closeAfter) {
        const list = (currentMode === "wallpapers" && currentResults && currentResults.length > 0) ? currentResults : wallpaperData;
        if (list.length > 0) {
            const idx = Math.floor(Math.random() * list.length);
            const target = list[idx];
            const path = target.wallPath || target.path;
            if (currentMode === "wallpapers") provider.selectIndexRequested(idx);
            provider.activeWallpaperPath = path;
            Theme.applyWallpaper(path, provider.wallpaperTargetMonitor);
            if (closeAfter) provider.dismissRequested();
            return;
        }
        if (!runCaptureFn) return;
        const dir = Config.expandHome(Config.wallpaperDir || "~/Pictures/Wallpapers");
        runCaptureFn([Config.helperBin, "list-wallpapers", dir, "random"], function (raw) {
            const p = String(raw || "").trim();
            if (p.length > 0) {
                provider.activeWallpaperPath = p;
                Theme.applyWallpaper(p, provider.wallpaperTargetMonitor);
            }
        });
    }

    function _makeItem(w, screens, ssLabel, tildeFn) {
        const wpPath = w.path;
        const curTarget = provider.wallpaperTargetMonitor || "";
        const actions = [
            {
                label: curTarget ? ("Apply (" + curTarget + ")") : "Apply (All Monitors)",
                keepOpen: true,
                run: () => {
                    if (!provider.wallpaperTargetMonitor) provider.activeWallpaperPath = wpPath;
                    Theme.applyWallpaper(wpPath, provider.wallpaperTargetMonitor);
                }
            },
            {
                label: "Apply & Close",
                run: () => {
                    if (!provider.wallpaperTargetMonitor) provider.activeWallpaperPath = wpPath;
                    Theme.applyWallpaper(wpPath, provider.wallpaperTargetMonitor);
                }
            },
            {
                label: (curTarget === "" ? "● " : "") + "Target: All Monitors",
                keepOpen: true,
                run: () => {
                    provider.wallpaperTargetMonitor = "";
                    provider.activeWallpaperPath = wpPath;
                    Theme.applyWallpaper(wpPath, "");
                    Notify.status("Wallpaper target: All monitors");
                }
            }
        ];
        for (let s = 0; s < screens.length; s++) {
            const monName = String(screens[s] && screens[s].name || "");
            if (!monName) continue;
            actions.push({
                label: (curTarget === monName ? "● " : "") + "Target: " + monName,
                keepOpen: true,
                run: () => {
                    provider.wallpaperTargetMonitor = monName;
                    Theme.applyWallpaper(wpPath, monName);
                    Notify.status("Applied to monitor " + monName);
                }
            });
        }
        actions.push({
            label: ssLabel,
            keepOpen: true,
            run: () => {
                const steps = [0, 15, 30, 60, 180];
                const cur = Number(Config.wallpaperSlideshowMinutes) || 0;
                const idx = steps.indexOf(cur);
                const next = steps[(idx + 1) % steps.length];
                Config.set("wallpaperSlideshowMinutes", next);
                provider.updated();
                Notify.status(next > 0 ? ("Wallpaper slideshow: every " + (next >= 60 ? (next / 60 + "h") : (next + "m"))) : "Wallpaper slideshow: Off");
            }
        });
        actions.push({
            label: "Copy Path",
            keepOpen: true,
            run: () => { Quickshell.execDetached(["wl-copy", "--", wpPath]); Notify.status("Copied wallpaper path"); }
        });
        return {
            key: "wall:" + wpPath,
            section: "Wallpapers",
            title: w.name,
            subtitle: tildeFn ? tildeFn(wpPath) : wpPath,
            glyph: "󰸉",
            isWallpaper: true,
            wallPath: wpPath,
            thumbPath: String(w.thumb || wpPath),
            isActive: provider.activeWallpaperPath.length > 0 && wpPath === provider.activeWallpaperPath,
            copyPath: wpPath,
            actions: actions
        };
    }

    function buildItems(terms, tildeFn) {
        const out = [];
        const screens = Quickshell.screens || [];
        const ssMins = Number(Config.wallpaperSlideshowMinutes) || 0;
        const ssLabel = ssMins > 0
            ? ("Slideshow: Every " + (ssMins >= 60 ? (Math.round(ssMins / 60) + "h") : (ssMins + "m")))
            : "Slideshow: Off";

        if (terms.length === 0) {
            for (let i = 0; i < wallpaperData.length; i++) {
                out.push(_makeItem(wallpaperData[i], screens, ssLabel, tildeFn));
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
            if (!p || seen[p]) continue;
            seen[p] = true;
            const local = byPath[p];
            if (local) {
                out.push(_makeItem(local, screens, ssLabel, tildeFn));
            } else {
                const slash = p.lastIndexOf("/");
                const name = String(h.name || (slash >= 0 ? p.slice(slash + 1) : p));
                out.push(_makeItem({ path: p, name: name, thumb: p }, screens, ssLabel, tildeFn));
            }
        }

        // 2. Instant local filename fallback (covers typing before debounce or unindexed files)
        for (let i = 0; i < wallpaperData.length; i++) {
            const w = wallpaperData[i];
            if (seen[w.path]) continue;
            const hay = String(w.name || "").toLowerCase();
            let ok = true;
            for (let t = 0; t < terms.length; t++) {
                if (hay.indexOf(terms[t]) < 0) { ok = false; break; }
            }
            if (!ok) continue;
            seen[w.path] = true;
            out.push(_makeItem(w, screens, ssLabel, tildeFn));
        }

        return out;
    }

    Component.onDestruction: clearSearch()
}
