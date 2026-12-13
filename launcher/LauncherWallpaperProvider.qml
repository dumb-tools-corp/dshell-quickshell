import QtQuick
import Quickshell
import ".."

// Wallpaper catalog loader, random wallpaper selector, and multi-monitor action builder.
Item {
    id: provider

    property var runCaptureFn: null
    property var wallpaperData: []
    property string activeWallpaperPath: ""
    property string wallpaperTargetMonitor: ""
    property bool loading: false

    signal updated()
    signal selectIndexRequested(int idx)
    signal dismissRequested()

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

    function buildItems(terms, tildeFn) {
        const out = [];
        const screens = Quickshell.screens || [];
        const ssMins = Number(Config.wallpaperSlideshowMinutes) || 0;
        const ssLabel = ssMins > 0
            ? ("Slideshow: Every " + (ssMins >= 60 ? (Math.round(ssMins / 60) + "h") : (ssMins + "m")))
            : "Slideshow: Off";
        for (let i = 0; i < wallpaperData.length; i++) {
            const w = wallpaperData[i];
            if (terms.length > 0) {
                const hay = String(w.name || "").toLowerCase();
                let ok = true;
                for (let t = 0; t < terms.length; t++) {
                    if (hay.indexOf(terms[t]) < 0) { ok = false; break; }
                }
                if (!ok) continue;
            }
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
                run: () => { Quickshell.execDetached(["wl-copy", wpPath]); Notify.status("Copied wallpaper path"); }
            });
            out.push({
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
            });
        }
        return out;
    }
}
