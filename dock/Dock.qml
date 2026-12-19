import QtQuick
import QtQuick.Layouts
import Quickshell
import QtQuick.Effects
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import ".."

PanelWindow {
    id: dockWindow

    required property var modelData
    screen: modelData

    // Dock layout mode: either a full-width bottom edge-to-edge bar, or an offset dock
    // that can sit along the bottom, left, or right edge.
    readonly property bool edgeToEdge: !!Config.dockEdgeToEdge
    readonly property string dockPosition: {
        const p = String(Config.dockPosition || "bottom").toLowerCase();
        return (p === "left" || p === "right") ? p : "bottom";
    }
    readonly property string dockAlignment: {
        const a = String(Config.dockAlignment || "center").toLowerCase();
        return (a === "left" || a === "right") ? a : "center";
    }
    readonly property bool vertical: !dockWindow.edgeToEdge && dockWindow.dockPosition !== "bottom"

    anchors {
        top: dockWindow.vertical
        bottom: true
        left: !dockWindow.vertical || dockWindow.dockPosition === "left"
        right: !dockWindow.vertical || dockWindow.dockPosition === "right"
    }
    margins.bottom: 0

    // Enough headroom for magnified icons + floating labels in either orientation.
    implicitWidth: dockWindow.vertical ? 112 : 0
    implicitHeight: dockWindow.vertical ? 0 : 112
    color: "transparent"

    // Offset for the floating dock derives from live window gaps / Hyprland gaps_out;
    // edge-to-edge mode is always flush with the bottom edge.
    readonly property int sideGapSetting: dockWindow.vertical
        ? (dockWindow.dockPosition === "left" ? Theme.windowGapLeft : Theme.windowGapRight)
        : Theme.windowGapBottom
    readonly property int minSideOffset: Math.max(12, dockWindow.sideGapSetting + Theme.windowBorderSize * 2, Config.floatSnapGap)
    readonly property int measuredWindowGap: {
        const _r = dockWindow._hyprRev;
        const list = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : [];
        const wsId = dockWindow.activeWsId;
        const monW = dockWindow.screen ? dockWindow.screen.width : 0;
        const monH = dockWindow.screen ? dockWindow.screen.height : 0;
        const monX = Number(dockWindow.screen && dockWindow.screen.x) || 0;
        const monY = Number(dockWindow.screen && dockWindow.screen.y) || 0;
        if (monW <= 0 || monH <= 0) return -1;
        let best = -1;
        for (let i = 0; i < list.length; i++) {
            const tl = list[i];
            const ipc = tl ? tl.lastIpcObject : null;
            if (!ipc || ipc.floating || ipc.fullscreen) continue;
            if (wsId > 0 && ipc.workspace && Number(ipc.workspace.id) !== wsId) continue;
            if (ipc.at && ipc.size) {
                let gap;
                if (dockWindow.vertical && dockWindow.dockPosition === "left") {
                    gap = Math.round(Number(ipc.at[0]) - monX);
                } else if (dockWindow.vertical) {
                    gap = Math.round((monX + monW) - (Number(ipc.at[0]) + Number(ipc.size[0])));
                } else {
                    gap = Math.round((monY + monH) - (Number(ipc.at[1]) + Number(ipc.size[1])));
                }
                if (gap >= 0 && gap <= 48 && (best < 0 || gap < best)) best = gap;
            }
        }
        return best;
    }
    readonly property int windowOffset: {
        if (dockWindow.edgeToEdge) return 0;
        if (dockWindow.activeWsFullscreen) return dockWindow.minSideOffset;
        if (dockWindow.measuredWindowGap > 0) return Math.max(dockWindow.measuredWindowGap, dockWindow.minSideOffset);
        return dockWindow.minSideOffset;
    }

    Component.onCompleted: {
        refreshFileThumbs();
        fsProc.running = true;
        publishDockInset();
    }
    Component.onDestruction: {
        if (dockWindow._insetScreenName.length > 0) {
            ShellState.setDockInset(dockWindow._insetScreenName, 0);
        }
    }

    readonly property var hyprMonitor: {
        if (!dockWindow.screen) return null;
        if (Hyprland.monitorFor) {
            const m = Hyprland.monitorFor(dockWindow.screen);
            if (m) return m;
        }
        if (Hyprland.monitors && Hyprland.monitors.values) {
            const vals = Hyprland.monitors.values;
            for (let i = 0; i < vals.length; i++) {
                if (vals[i] && vals[i].name === dockWindow.screen.name) return vals[i];
            }
        }
        return null;
    }

    readonly property int activeWsId: (hyprMonitor && hyprMonitor.activeWorkspace) ? hyprMonitor.activeWorkspace.id : -1

    // Re-evaluate window/fullscreen state on Hyprland events
    property int _hyprRev: 0
    property bool activeWsFullscreen: false

    Process {
        id: fsProc
        command: ["sh", "-c", "hyprctl activeworkspace -j 2>/dev/null || echo '{}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(text);
                    dockWindow.activeWsFullscreen = !!(obj && obj.hasfullscreen);
                } catch (e) {}
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const n = event ? String(event.name || "") : "";
            if (n === "configreloaded" && !fsProc.running) fsProc.running = true;
            if (n === "fullscreen" || n === "openwindow" || n === "closewindow" || n === "movewindow"
                || n === "workspace" || n === "workspacev2" || n === "activewindow" || n === "changefloatingmode") {
                Hyprland.refreshToplevels();
                if (!fsProc.running) fsProc.running = true;
                dockWindow._hyprRev++;
            }
        }
    }

    // Tuning constants
    readonly property int baseIconSize: 40
    readonly property int maxIconSize: 58
    readonly property real magnifyRadius: 110
    readonly property int dockThickness: dockWindow.baseIconSize + 14

    // True when a fullscreen or overlapping window occupies the active workspace.
    // In displace mode tiled windows are moved out of the dock's reserved band, so they
    // do not count as blocking (only floating/fullscreen overlap still auto-hides).
    readonly property bool hasBlockingWindow: {
        const _r = dockWindow._hyprRev;
        if (dockWindow.activeWsFullscreen) return true;
        const list = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : [];
        const wsId = dockWindow.activeWsId;
        const monName = dockWindow.screen ? dockWindow.screen.name : "";
        const monW = dockWindow.screen ? dockWindow.screen.width : 0;
        const monH = dockWindow.screen ? dockWindow.screen.height : 0;
        const monX = Number(dockWindow.screen && dockWindow.screen.x) || 0;
        const monY = Number(dockWindow.screen && dockWindow.screen.y) || 0;
        if (monW <= 0 || monH <= 0) return false;
        const displacing = Config.dockDisplaceWindows && !Config.dockAutoHide;
        const offset = dockWindow.windowOffset;
        const thickness = dockWindow.dockThickness;
        const bandBottom = monH - thickness - (dockWindow.edgeToEdge ? 0 : offset);
        const bandLeft = thickness + (dockWindow.edgeToEdge ? 0 : offset);
        for (let i = 0; i < list.length; i++) {
            const tl = list[i];
            const ipc = tl ? tl.lastIpcObject : null;
            if (!ipc) continue;
            const onWs = (wsId > 0 && ipc.workspace && Number(ipc.workspace.id) === wsId)
                || (wsId <= 0 && monName && tl.monitor && tl.monitor.name === monName);
            if (!onWs) continue;
            const fs = ipc.fullscreen === true || Number(ipc.fullscreen || 0) > 0;
            if (fs) return true;
            if (displacing && !ipc.floating) continue;
            if (!ipc.at || !ipc.size) continue;
            const wx = Number(ipc.at[0]) - monX;
            const wy = Number(ipc.at[1]) - monY;
            const ww = Number(ipc.size[0]);
            const wh = Number(ipc.size[1]);
            if (dockWindow.vertical) {
                if (dockWindow.dockPosition === "left") {
                    if (wx < bandLeft) return true;
                } else {
                    if (wx + ww > monW - bandLeft) return true;
                }
            } else if (wy + wh > bandBottom) {
                return true;
            }
        }
        return false;
    }

    readonly property bool autoHideActive: Config.dockAutoHide || dockWindow.hasBlockingWindow
    readonly property bool reservesSpace: Config.dockDisplaceWindows && !dockWindow.autoHideActive
    readonly property int reservedEdgeSpace: dockWindow.reservesSpace
        ? (dockWindow.dockThickness + (dockWindow.edgeToEdge ? 0 : dockWindow.windowOffset))
        : 0

    exclusionMode: dockWindow.reservesSpace ? ExclusionMode.Normal : ExclusionMode.Ignore
    exclusiveZone: dockWindow.reservedEdgeSpace
    WlrLayershell.layer: (autoHideActive || activeWsFullscreen) ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.namespace: "quickshell-dock"

    mask: Region { item: dockHitbox }

    readonly property bool pointerInside: hoverSensor.hovered
    readonly property real pointerX: hoverSensor.hovered ? hoverSensor.point.position.x : -1
    readonly property real pointerY: hoverSensor.hovered ? hoverSensor.point.position.y : -1
    readonly property bool softwareRendering: String(Quickshell.env("QT_QUICK_BACKEND") || "").trim().toLowerCase() === "software"
        || GraphicsInfo.api === GraphicsInfo.Software

    // Drag-to-reorder state (committed on release so Repeater doesn't destroy the active grab)
    property string draggingKind: ""
    property int draggingIndex: -1
    property int dragTargetIndex: -1

    // Right-click app context menu state
    property var contextMenuItem: null
    property real contextMenuX: 0
    property real contextMenuY: 0

    property bool dockShown: !autoHideActive

    // Publish the visible dock's bottom reserve so OSD and notifications stack above it.
    readonly property int dockReservedBottom: (dockWindow.dockShown && !dockWindow.vertical)
        ? (dockWindow.windowOffset + dockWindow.dockThickness + 8)
        : 0
    property string _insetScreenName: ""

    function publishDockInset() {
        const name = dockWindow.screen ? String(dockWindow.screen.name || "") : "";
        if (dockWindow._insetScreenName.length > 0 && dockWindow._insetScreenName !== name) {
            ShellState.setDockInset(dockWindow._insetScreenName, 0);
        }
        dockWindow._insetScreenName = name;
        if (name.length > 0) ShellState.setDockInset(name, dockWindow.dockReservedBottom);
    }

    onScreenChanged: publishDockInset()
    onDockReservedBottomChanged: publishDockInset()

    onAutoHideActiveChanged: {
        if (autoHideActive) {
            if (!pointerInside && contextMenuItem === null) dockShown = false;
        } else {
            hideTimer.stop();
            dockShown = true;
        }
    }

    onContextMenuItemChanged: {
        if (contextMenuItem !== null) {
            hideTimer.stop();
        } else if (dockWindow.autoHideActive && !dockWindow.pointerInside) {
            hideTimer.restart();
        }
    }

    Timer {
        id: hideTimer
        interval: 350
        repeat: false
        onTriggered: if (dockWindow.autoHideActive && !dockWindow.pointerInside && dockWindow.contextMenuItem === null) dockWindow.dockShown = false
    }

    // ---- File thumbnails (persistent XDG cache via dctl thumbnail) ----
    property var fileThumbCache: ({})
    property int _thumbRev: 0
    property bool _thumbRefreshPending: false

    Process {
        id: thumbProc
        stdout: StdioCollector {
            onStreamFinished: {
                let parsed = null;
                try { parsed = JSON.parse(String(text || "{}")); } catch (e) { return; }
                const items = (parsed && Array.isArray(parsed.items)) ? parsed.items : [];
                const next = Object.assign({}, dockWindow.fileThumbCache || {});
                let changed = false;
                for (let i = 0; i < items.length; i++) {
                    const item = items[i];
                    if (!item) continue;
                    const src = String(item.path || "");
                    if (!src) continue;
                    const rawThumb = String(item.thumbPath || "");
                    const url = rawThumb.length > 0
                        ? (rawThumb.startsWith("file://") ? rawThumb : ("file://" + rawThumb))
                        : "";
                    if (next[src] !== url) {
                        next[src] = url;
                        changed = true;
                    }
                }
                if (changed) {
                    dockWindow.fileThumbCache = next;
                    dockWindow._thumbRev++;
                }
            }
        }
        onRunningChanged: {
            if (!running && dockWindow._thumbRefreshPending) {
                dockWindow._thumbRefreshPending = false;
                Qt.callLater(() => dockWindow.refreshFileThumbs());
            }
        }
    }

    function refreshFileThumbs() {
        const files = Config.dockPinnedFiles || [];
        const targets = [];
        for (let i = 0; i < files.length; i++) {
            const raw = String(files[i] || "").trim();
            if (!raw || isFolderPath(raw)) continue;
            const p = Config.expandHome(raw);
            if (targets.indexOf(p) < 0) targets.push(p);
        }
        if (targets.length === 0) return;
        if (thumbProc.running) {
            dockWindow._thumbRefreshPending = true;
            return;
        }
        thumbProc.command = [Config.helperBin, "thumbnail", "--scale", "128"].concat(targets);
        thumbProc.running = true;
    }

    Connections {
        target: Config
        function onDockPinnedFilesChanged() { dockWindow.refreshFileThumbs(); }
    }

    function normalizeId(raw) {
        return String(raw || "").trim().toLowerCase().replace(/\.desktop$/, "");
    }

    function resolveEntry(appId) {
        if (!appId || typeof DesktopEntries === "undefined") return null;
        return DesktopEntries.heuristicLookup(appId) || null;
    }

    // Canonical dedup key so "helium-browser" and window class "helium" resolve to the same app
    function canonicalKey(raw, entry) {
        if (entry) {
            if (entry.id) return normalizeId(entry.id);
            if (entry.name) return normalizeId(entry.name);
        }
        return normalizeId(raw);
    }

    // Extra aliases help match desktop IDs/classes that differ by vendor prefix
    // (e.g. pinned "t3code" vs window class "com.t3tools.T3Code").
    function appAliasKeys(raw, entry) {
        const out = [];
        function add(value) {
            const n = normalizeId(value);
            if (!n || out.indexOf(n) >= 0) return;
            out.push(n);
            const dot = n.lastIndexOf(".");
            if (dot >= 0 && dot + 1 < n.length) {
                const tail = n.slice(dot + 1);
                if (tail.length >= 2 && out.indexOf(tail) < 0) out.push(tail);
            }
        }
        add(raw);
        if (entry) {
            add(entry.id);
            add(entry.name);
            if (entry.startupWMClass) add(entry.startupWMClass);
        }
        return out;
    }

    function aliasSetsOverlap(a, b) {
        for (let i = 0; i < a.length; i++) {
            if (b.indexOf(a[i]) >= 0) return true;
        }
        return false;
    }

    function resolveIcon(appId, entry) {
        if (entry && entry.icon) {
            const p = Quickshell.iconPath(entry.icon, true);
            if (p) return p;
        }
        return Quickshell.iconPath(appId, true) || "";
    }

    function fileDisplayName(path) {
        const clean = String(path || "").replace(/\/+$/, "");
        const idx = clean.lastIndexOf("/");
        return idx >= 0 ? clean.slice(idx + 1) : clean;
    }

    function isImageFile(path) {
        return /\.(png|jpe?g|webp|svg|gif|bmp)$/i.test(String(path || ""));
    }

    function isFolderPath(path) {
        const lower = String(path || "").toLowerCase();
        const name = fileDisplayName(path);
        return lower.endsWith("/") || name.lastIndexOf(".") <= 0;
    }

    function firstThemeIcon(names) {
        for (let i = 0; i < names.length; i++) {
            const p = Quickshell.iconPath(names[i], true);
            if (p && p.length > 0) return p;
        }
        return "";
    }

    function resolveFileIcon(path) {
        const _tr = dockWindow._thumbRev;
        const lower = String(path || "").toLowerCase();
        if (isImageFile(lower)) return "file://" + path;
        if (dockWindow.fileThumbCache && dockWindow.fileThumbCache[path]) return dockWindow.fileThumbCache[path];
        const name = fileDisplayName(path);
        if (isFolderPath(path)) {
            const n = name.toLowerCase();
            if (n === "downloads") return firstThemeIcon(["folder-download", "folder", "inode-directory"]);
            if (n === "documents") return firstThemeIcon(["folder-documents", "folder", "inode-directory"]);
            if (n === "pictures") return firstThemeIcon(["folder-pictures", "folder", "inode-directory"]);
            if (n === "music") return firstThemeIcon(["folder-music", "folder", "inode-directory"]);
            if (n === "videos") return firstThemeIcon(["folder-videos", "folder", "inode-directory"]);
            if (n === "desktop") return firstThemeIcon(["user-desktop", "folder", "inode-directory"]);
            return firstThemeIcon(["folder", "inode-directory", "folder-symbolic"]);
        }
        if (/\.(mp4|mkv|webm|mov)$/.test(lower)) return firstThemeIcon(["video-x-generic", "media-playback-start"]);
        if (/\.(mp3|flac|ogg|wav)$/.test(lower)) return firstThemeIcon(["audio-x-generic"]);
        if (/\.(zip|tar|gz|xz|zst|7z)$/.test(lower)) return firstThemeIcon(["package-x-generic", "application-x-archive"]);
        if (/\.(csv|xls|xlsx|ods)$/.test(lower)) return firstThemeIcon(["x-office-spreadsheet", "text-x-generic"]);
        return firstThemeIcon(["x-office-document", "text-x-generic", "application-x-generic"]);
    }

    function resolveFileFallbackGlyph(path) {
        const lower = String(path || "").toLowerCase();
        if (isFolderPath(path)) return "folder";
        if (isImageFile(lower)) return "image";
        if (/\.(mp4|mkv|webm|mov)$/.test(lower)) return "movie";
        if (/\.(mp3|flac|ogg|wav)$/.test(lower)) return "audio_file";
        if (/\.(zip|tar|gz|xz|zst|7z)$/.test(lower)) return "folder_zip";
        if (/\.(csv|xls|xlsx|ods)$/.test(lower)) return "table_chart";
        return "description";
    }

    function togglePinApp(appId) {
        const targetAliases = appAliasKeys(appId, resolveEntry(appId));
        if (targetAliases.length === 0) return;
        const cur = (Config.dockPinnedApps || []).slice();
        const idx = cur.findIndex(x => aliasSetsOverlap(appAliasKeys(x, resolveEntry(x)), targetAliases));
        if (idx >= 0) cur.splice(idx, 1);
        else cur.push(appId);
        Config.set("dockPinnedApps", cur);
    }

    function addPinnedFile(rawUrl) {
        let path = String(rawUrl || "").trim();
        if (!path) return;
        if (path.startsWith("file://")) path = decodeURIComponent(path.slice(7));
        if (path.endsWith(".desktop")) {
            const base = fileDisplayName(path).replace(/\.desktop$/, "");
            togglePinApp(base);
            return;
        }
        const cur = (Config.dockPinnedFiles || []).slice();
        if (cur.indexOf(path) === -1) {
            cur.push(path);
            Config.set("dockPinnedFiles", cur);
        }
    }

    function removePinnedFile(path) {
        const cur = (Config.dockPinnedFiles || []).filter(p => p !== path);
        Config.set("dockPinnedFiles", cur);
    }

    function movePinnedItem(kind, fromIdx, toIdx) {
        if (fromIdx < 0 || toIdx < 0 || fromIdx === toIdx) return;
        const key = (kind === "file") ? "dockPinnedFiles" : "dockPinnedApps";
        const cur = (kind === "file" ? (Config.dockPinnedFiles || []) : (Config.dockPinnedApps || [])).slice();
        if (fromIdx >= cur.length || toIdx >= cur.length) return;
        const moved = cur.splice(fromIdx, 1)[0];
        cur.splice(toIdx, 0, moved);
        Config.set(key, cur);
    }

    // Group running Hyprland windows by matching app aliases
    readonly property var runningGroups: {
        const _r = dockWindow._hyprRev;
        const map = {};
        const groups = [];
        const list = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : [];
        const focusedAddr = Hyprland.activeToplevel ? Hyprland.activeToplevel.address : "";
        for (let i = 0; i < list.length; i++) {
            const tl = list[i];
            if (!tl || !tl.lastIpcObject) continue;
            const cls = tl.lastIpcObject.class || tl.lastIpcObject.initialClass || "";
            const entry = resolveEntry(cls);
            const key = canonicalKey(cls, entry);
            if (!key) continue;
            const aliases = appAliasKeys(cls, entry);
            let group = null;
            for (let a = 0; a < aliases.length && !group; a++) {
                if (map[aliases[a]]) group = map[aliases[a]];
            }
            if (!group) {
                group = { key: key, cls: cls, entry: entry, aliases: aliases, windows: [], focused: false };
                groups.push(group);
            } else {
                for (let a = 0; a < aliases.length; a++) {
                    if (group.aliases.indexOf(aliases[a]) < 0) group.aliases.push(aliases[a]);
                }
            }
            for (let a = 0; a < aliases.length; a++) map[aliases[a]] = group;
            group.windows.push(tl);
            if (tl.address === focusedAddr) group.focused = true;
        }
        return groups;
    }

    function runningGroupForAliases(aliases) {
        const groups = dockWindow.runningGroups || [];
        for (let i = 0; i < groups.length; i++) {
            if (aliasSetsOverlap(groups[i].aliases || [], aliases)) return groups[i];
        }
        return null;
    }

    // Combined list: pinned apps -> unpinned running apps -> pinned files/documents
    readonly property var dockItems: {
        const _tr = dockWindow._thumbRev;
        const pinned = Config.dockPinnedApps || [];
        const files = Config.dockPinnedFiles || [];
        const groups = dockWindow.runningGroups || [];
        const seen = {};
        const out = [];

        function markSeen(keys) {
            for (let k = 0; k < keys.length; k++) seen[keys[k]] = true;
        }
        function isSeen(keys) {
            for (let k = 0; k < keys.length; k++) {
                if (seen[keys[k]]) return true;
            }
            return false;
        }

        for (let i = 0; i < pinned.length; i++) {
            const raw = String(pinned[i] || "").trim();
            const entry = resolveEntry(raw);
            const key = canonicalKey(raw, entry);
            const aliases = appAliasKeys(raw, entry);
            if (!key || aliases.length === 0 || isSeen(aliases)) continue;
            markSeen(aliases);
            const run = dockWindow.runningGroupForAliases(aliases);
            if (run) markSeen(run.aliases || [run.key]);
            out.push({
                kind: "app",
                key: key,
                appId: raw,
                name: entry ? entry.name : raw,
                entry: entry,
                icon: resolveIcon(raw, entry),
                running: !!run,
                focused: !!(run && run.focused),
                windows: run ? run.windows : [],
                pinned: true,
                pinnedIndex: i
            });
        }

        const extra = [];
        for (let i = 0; i < groups.length; i++) {
            const run = groups[i];
            const aliases = run.aliases && run.aliases.length > 0 ? run.aliases : [run.key];
            if (isSeen(aliases)) continue;
            markSeen(aliases);
            const entry = run.entry || resolveEntry(run.cls);
            extra.push({
                kind: "app",
                key: run.key,
                appId: run.cls,
                name: entry ? entry.name : run.cls,
                entry: entry,
                icon: resolveIcon(run.cls, entry),
                running: true,
                focused: run.focused,
                windows: run.windows,
                pinned: false,
                pinnedIndex: -1
            });
        }

        if (out.length > 0 && extra.length > 0) {
            out.push({ kind: "divider", key: "__div_apps__" });
        }
        let combined = out.concat(extra);

        if (files.length > 0) {
            if (combined.length > 0) combined.push({ kind: "divider", key: "__div_files__" });
            for (let i = 0; i < files.length; i++) {
                const fpath = String(files[i] || "").trim();
                if (!fpath) continue;
                combined.push({
                    kind: "file",
                    key: "file:" + fpath,
                    path: fpath,
                    name: fileDisplayName(fpath),
                    icon: resolveFileIcon(fpath),
                    fallbackGlyph: resolveFileFallbackGlyph(fpath),
                    running: false,
                    focused: false,
                    windows: [],
                    pinned: true,
                    pinnedIndex: i
                });
            }
        }
        return combined;
    }

    function launchApp(item) {
        if (item.kind === "file") {
            Quickshell.execDetached(["xdg-open", item.path]);
            return;
        }
        if (item.entry && item.entry.execute) {
            item.entry.execute();
        } else {
            Quickshell.execDetached(["gtk-launch", item.appId]);
        }
    }

    property string _pendingFocusAddr: ""
    property bool _pendingFocusMinimized: false

    Timer {
        id: activationCommitTimer
        interval: 32
        repeat: false
        onTriggered: {
            const addr = dockWindow._pendingFocusAddr;
            const isMin = dockWindow._pendingFocusMinimized;
            dockWindow._pendingFocusAddr = "";
            dockWindow._pendingFocusMinimized = false;
            if (!addr) return;
            if (isMin) {
                Quickshell.execDetached([
                    "hyprctl", "eval",
                    "if hypr_floating_layout and hypr_floating_layout.restore_minimized then hypr_floating_layout.restore_minimized('" + addr + "') end"
                ]);
            } else {
                // Focus through Hyprland's Lua dispatcher (switches workspace when needed)
                // and raise stacked floating windows, matching WindowSwitcher.
                Quickshell.execDetached([
                    "hyprctl", "eval",
                    "hl.dispatch(hl.dsp.focus({ window = 'address:" + addr + "' })); hl.dispatch(hl.dsp.window.bring_to_top())"
                ]);
            }
        }
    }

    function activateItem(item) {
        if (item.kind === "file") {
            Quickshell.execDetached(["xdg-open", item.path]);
            return;
        }
        if (item.windows && item.windows.length > 0) {
            const focusedAddr = Hyprland.activeToplevel ? Hyprland.activeToplevel.address : "";
            let idx = 0;
            for (let i = 0; i < item.windows.length; i++) {
                if (item.windows[i] && item.windows[i].address === focusedAddr) {
                    idx = (i + 1) % item.windows.length;
                    break;
                }
            }
            const target = item.windows[idx];
            if (target) {
                const ipc = target.lastIpcObject || null;
                const rawAddr = target.address || (ipc ? ipc.address : "");
                const addr = String(rawAddr || "").replace(/[^0-9a-fxA-FX]/g, "");
                if (addr.length > 0) {
                    const wsName = (ipc && ipc.workspace && ipc.workspace.name !== undefined)
                        ? String(ipc.workspace.name)
                        : "";
                    const minimized = wsName === "special:minimized" || !!(ipc && ipc.hidden);
                    dockWindow._pendingFocusAddr = addr;
                    dockWindow._pendingFocusMinimized = minimized;
                    activationCommitTimer.restart();
                    return;
                }
            }
        }
        launchApp(item);
    }

    function openContextMenu(item, anchorX, anchorY) {
        if (!item || item.kind === "divider") return;
        dockWindow.contextMenuX = Number(anchorX) || 0;
        dockWindow.contextMenuY = Number(anchorY) || 0;
        dockWindow.contextMenuItem = item;
    }

    function closeContextMenu() {
        dockWindow.contextMenuItem = null;
    }

    function runAppAction(item, action) {
        if (!action) return;
        const cmd = (action.command && action.command.length > 0) ? Array.from(action.command) : null;
        if (cmd) {
            const entry = item.entry || dockWindow.resolveEntry(item.appId);
            if (entry && entry.runInTerminal) {
                const term = String(Config.terminalCmd || "ghostty").trim() || "ghostty";
                const base = term.slice(term.lastIndexOf("/") + 1).toLowerCase();
                let argv = [term, "-e"].concat(cmd);
                if (base === "wezterm") argv = [term, "start", "--"].concat(cmd);
                else if (base === "kitty") argv = [term, "--"].concat(cmd);
                Quickshell.execDetached(argv);
            } else {
                Quickshell.execDetached(cmd);
            }
        } else if (action.execute) {
            action.execute();
        }
    }

    readonly property var contextMenuActions: {
        const item = dockWindow.contextMenuItem;
        if (!item) return [];
        const out = [];
        if (item.kind === "file") {
            out.push({ label: "Open", icon: "folder_open", run: () => dockWindow.launchApp(item) });
            out.push({ label: "Unpin from Dock", icon: "push_pin", run: () => dockWindow.removePinnedFile(item.path) });
            return out;
        }
        if (item.kind !== "app") return [];
        const entry = item.entry || dockWindow.resolveEntry(item.appId);
        const pinId = (entry && entry.id) ? entry.id : item.appId;
        out.push({ label: "Open", icon: "open_in_new", run: () => dockWindow.activateItem(item) });
        const da = (entry && entry.actions) ? entry.actions : [];
        for (let i = 0; i < da.length; i++) {
            const action = da[i];
            if (!action) continue;
            out.push({
                label: String(action.name || "Action"),
                icon: "play_arrow",
                run: () => dockWindow.runAppAction(item, action)
            });
        }
        if (item.pinned) {
            out.push({ label: "Unpin from Dock", icon: "push_pin", run: () => dockWindow.togglePinApp(pinId) });
        } else {
            out.push({ label: "Pin to Dock", icon: "pin", run: () => dockWindow.togglePinApp(pinId) });
        }
        return out;
    }

    // Input mask region: either the dock pill (or full-width bar) while shown,
    // or a 4px reveal strip along the configured screen edge while hidden.
    Item {
        id: dockHitbox
        x: !dockWindow.dockShown
            ? ((dockWindow.vertical && dockWindow.dockPosition === "right") ? parent.width - 4 : 0)
            : (dockWindow.vertical
                ? 0
                : Math.max(0, Math.min(parent.width - width, dockPill.x - 8)))
        y: !dockWindow.dockShown
            ? (dockWindow.vertical ? 0 : parent.height - 4)
            : (dockWindow.vertical
                ? Math.max(0, Math.min(parent.height - height, dockPill.y - 8))
                : 0)
        width: !dockWindow.dockShown
            ? (dockWindow.vertical ? 4 : parent.width)
            : (dockWindow.vertical
                ? parent.width
                : (dockWindow.edgeToEdge ? parent.width : Math.min(parent.width, dockPill.width + 16)))
        height: !dockWindow.dockShown
            ? (dockWindow.vertical ? parent.height : 4)
            : (dockWindow.vertical
                ? Math.min(parent.height, dockPill.height + 16)
                : parent.height)
        z: 10

        HoverHandler {
            id: hoverSensor
            onHoveredChanged: {
                if (hovered) {
                    hideTimer.stop();
                    dockWindow.dockShown = true;
                } else if (dockWindow.autoHideActive) {
                    hideTimer.restart();
                }
            }
        }
    }

    // Dock pill / edge-to-edge bar surface
    Rectangle {
        id: dockPill
        width: dockWindow.vertical
            ? dockWindow.dockThickness
            : (dockWindow.edgeToEdge ? dockWindow.width : iconRow.implicitWidth + 16)
        height: dockWindow.vertical
            ? iconColumn.implicitHeight + 16
            : dockWindow.dockThickness
        x: {
            if (!dockWindow.vertical) {
                if (dockWindow.edgeToEdge) return 0;
                const off = dockWindow.windowOffset;
                if (dockWindow.dockAlignment === "left") return off;
                if (dockWindow.dockAlignment === "right") return Math.max(off, dockWindow.width - width - off);
                return Math.round((dockWindow.width - width) / 2);
            }
            return dockWindow.dockPosition === "left"
                ? dockWindow.windowOffset
                : dockWindow.width - width - dockWindow.windowOffset;
        }
        y: {
            if (!dockWindow.vertical) return dockWindow.height - height - dockWindow.windowOffset;
            const off = dockWindow.windowOffset;
            if (dockWindow.dockAlignment === "left") return off;
            if (dockWindow.dockAlignment === "right") return Math.max(off, dockWindow.height - height - off);
            return Math.round((dockWindow.height - height) / 2);
        }
        radius: dockWindow.edgeToEdge ? 0 : Theme.popupRadius
        color: Theme.isBrutalist
            ? Theme.surfaceContainer
            : Theme.alpha(Theme.surfaceContainerLow, 0.94)
        border.width: dropArea.containsDrag ? Theme.popupBorderWidth + 1 : Theme.popupBorderWidth
        border.color: dropArea.containsDrag ? Theme.primary : Theme.popupBorderColor
        opacity: dockWindow.dockShown ? 1.0 : 0.0

        transform: Translate {
            x: dockWindow.dockShown ? 0 : (dockWindow.vertical
                ? (dockWindow.dockPosition === "left" ? -(dockPill.width + 16) : (dockPill.width + 16))
                : 0)
            y: dockWindow.dockShown ? 0 : (dockWindow.vertical ? 0 : (dockPill.height + 16))
            Behavior on x {
                NumberAnimation {
                    duration: Theme.motionFastSpatialDuration
                    easing.type: Theme.motionSpatialEasing
                    easing.overshoot: Theme.motionFastOvershoot * 0.3
                }
            }
            Behavior on y {
                NumberAnimation {
                    duration: Theme.motionFastSpatialDuration
                    easing.type: Theme.motionSpatialEasing
                    easing.overshoot: Theme.motionFastOvershoot * 0.3
                }
            }
        }
        Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }

        // Drag-and-drop files, folders, or .desktop entries onto the dock to pin them
        DropArea {
            id: dropArea
            anchors.fill: parent
            onDropped: (drop) => {
                if (drop.hasUrls && drop.urls.length > 0) {
                    for (let i = 0; i < drop.urls.length; i++) {
                        dockWindow.addPinnedFile(drop.urls[i]);
                    }
                    drop.acceptProposedAction();
                }
            }
        }

        // Clicking empty pill space dismisses an open context menu
        MouseArea {
            anchors.fill: parent
            enabled: dockWindow.contextMenuItem !== null
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            onClicked: dockWindow.closeContextMenu()
        }

        Component {
            id: dockItemComponent

            Item {
                id: slot
                required property var modelData
                readonly property bool isDivider: modelData.kind === "divider"

                // Cosine magnification along the dock's main axis (X horizontal, Y vertical)
                readonly property real pointerPos: dockWindow.vertical ? dockWindow.pointerY : dockWindow.pointerX
                readonly property real centerPosInHitbox: {
                    const _px = dockWindow.pointerX;
                    const _py = dockWindow.pointerY;
                    const pt = dockWindow.vertical
                        ? slot.mapToItem(dockHitbox, 0, dockWindow.baseIconSize * 0.5)
                        : slot.mapToItem(dockHitbox, dockWindow.baseIconSize * 0.5, 0);
                    return dockWindow.vertical ? pt.y : pt.x;
                }
                readonly property real targetSize: {
                    if (isDivider) return 10;
                    if (!dockWindow.pointerInside || pointerPos < 0) return dockWindow.baseIconSize;
                    const dist = Math.abs(pointerPos - centerPosInHitbox);
                    if (dist >= dockWindow.magnifyRadius) return dockWindow.baseIconSize;
                    const t = Math.cos((dist / dockWindow.magnifyRadius) * (Math.PI * 0.5));
                    return Math.round(dockWindow.baseIconSize + (dockWindow.maxIconSize - dockWindow.baseIconSize) * t);
                }
                readonly property bool isHovered: !isDivider
                    && dockWindow.pointerInside
                    && Math.abs(pointerPos - centerPosInHitbox) < ((dockWindow.vertical ? height : width) * 0.52)

                width: dockWindow.vertical ? (isDivider ? dockWindow.baseIconSize : animatedSize) : animatedSize
                height: dockWindow.vertical ? animatedSize : (isDivider ? dockWindow.baseIconSize : animatedSize)
                anchors.right: dockWindow.vertical
                anchors.bottom: !dockWindow.vertical

                property real animatedSize: targetSize
                Behavior on animatedSize {
                    NumberAnimation {
                        duration: Theme.motionFastEffectsDuration
                        easing.type: Easing.OutCubic
                    }
                }

                // Divider (vertical in a horizontal dock, horizontal in a vertical dock)
                Rectangle {
                    visible: slot.isDivider
                    anchors.centerIn: parent
                    width: dockWindow.vertical ? dockWindow.baseIconSize - 12 : 1
                    height: dockWindow.vertical ? 1 : dockWindow.baseIconSize - 12
                    color: Theme.outline_variant
                }

                // Floating name tooltip beside/above the hovered icon
                Rectangle {
                    visible: slot.isHovered && dockWindow.draggingIndex < 0
                    anchors.horizontalCenter: !dockWindow.vertical
                    anchors.bottom: !dockWindow.vertical
                    anchors.bottomMargin: 8
                    anchors.verticalCenter: dockWindow.vertical
                    anchors.left: dockWindow.vertical && dockWindow.dockPosition === "left"
                    anchors.leftMargin: 8
                    anchors.right: dockWindow.vertical && dockWindow.dockPosition === "right"
                    anchors.rightMargin: 8
                    width: tipText.implicitWidth + 14
                    height: 22
                    radius: Theme.isBrutalist ? 0 : Theme.radiusSm
                    color: Theme.isBrutalist
                        ? Theme.surfaceContainer
                        : Theme.alpha(Theme.surfaceContainerHigh, 0.96)
                    border.width: Theme.popupBorderWidth
                    border.color: Theme.popupBorderColor

                    Text {
                        id: tipText
                        anchors.centerIn: parent
                        text: slot.isDivider ? "" : slot.modelData.name
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        color: Theme.foreground
                    }
                }

                // Drop-target indicator bar while dragging
                Rectangle {
                    visible: !slot.isDivider
                        && slot.modelData.pinned
                        && dockWindow.draggingIndex >= 0
                        && dockWindow.draggingKind === slot.modelData.kind
                        && dockWindow.dragTargetIndex === slot.modelData.pinnedIndex
                        && dockWindow.draggingIndex !== slot.modelData.pinnedIndex
                    x: dockWindow.vertical ? 4 : ((dockWindow.dragTargetIndex < dockWindow.draggingIndex) ? -3 : (parent.width + 1))
                    y: dockWindow.vertical ? ((dockWindow.dragTargetIndex < dockWindow.draggingIndex) ? -3 : (parent.height + 1)) : 4
                    width: dockWindow.vertical ? parent.width - 8 : 2
                    height: dockWindow.vertical ? 2 : parent.height - 8
                    radius: Theme.isBrutalist ? 0 : Theme.shapeExtraSmall
                    color: Theme.primary
                    z: 20
                }

                // Grounded bottom shadow (suppressed in the flat brutalist style)
                Rectangle {
                    visible: !slot.isDivider && !Theme.isBrutalist
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: iconTile.y + 2
                    width: iconTile.width
                    height: iconTile.height
                    radius: iconTile.radius
                    color: Theme.alpha(Theme.background, Theme.isDark ? 0.34 : 0.18)
                }

                // Themed icon tile (sharp + outlined in brutalist, rounded in expressive)
                Rectangle {
                    id: iconTile
                    visible: !slot.isDivider
                    anchors.centerIn: parent
                    width: parent.width - 4
                    height: parent.height - 4
                    radius: Theme.cardRadius
                    color: slot.modelData.kind === "app"
                        ? (slot.modelData.focused
                            ? Theme.primaryContainer
                            : (slot.modelData.running
                                ? Theme.mix(Theme.surfaceContainerHigh, Theme.primary, Theme.isDark ? 0.16 : 0.12)
                                : (slotIconImg.status === Image.Ready ? Theme.surfaceContainerHigh : Theme.primaryContainer)))
                        : (slotIconImg.status === Image.Ready ? Theme.surfaceContainerHigh : Theme.primaryContainer)
                    border.width: Theme.isBrutalist ? Theme.popupBorderWidth : 0
                    border.color: slot.modelData.focused ? Theme.primary : Theme.outline_variant
                    opacity: (dockWindow.draggingIndex === slot.modelData.pinnedIndex
                            && dockWindow.draggingKind === slot.modelData.kind)
                        ? 0.55 : 1.0

                    readonly property bool isEdgeToEdgeThumb: !slot.isDivider
                        && slot.modelData.kind === "file"
                        && !dockWindow.isFolderPath(slot.modelData.path)
                        && (dockWindow.isImageFile(slot.modelData.path)
                            || !!(dockWindow.fileThumbCache && dockWindow.fileThumbCache[slot.modelData.path]))

                    // Top-down lighting gradient on the backplate (tonal styles only)
                    Rectangle {
                        visible: !Theme.isBrutalist
                        anchors.fill: parent
                        anchors.margins: Theme.popupBorderWidth
                        radius: Math.max(0, iconTile.radius - 1)
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Theme.alpha(Theme.foreground, Theme.isDark ? 0.10 : 0.05) }
                            GradientStop { position: 0.5; color: Theme.alpha(Theme.foreground, 0.0) }
                            GradientStop { position: 1.0; color: Theme.alpha(Theme.background, Theme.isDark ? 0.12 : 0.08) }
                        }
                    }

                    // Mask for edge-to-edge file thumbnails (only active when needed)
                    Rectangle {
                        id: thumbMask
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: Math.max(0, iconTile.radius - 1)
                        visible: false
                        layer.enabled: iconTile.isEdgeToEdgeThumb && !dockWindow.softwareRendering
                    }

                    // Inset app/folder icon
                    Image {
                        id: slotIconImg
                        visible: !slot.isDivider && status === Image.Ready && !iconTile.isEdgeToEdgeThumb
                        anchors.centerIn: parent
                        width: parent.width - 10
                        height: parent.height - 10
                        source: slot.isDivider ? "" : slot.modelData.icon
                        sourceSize: Qt.size(dockWindow.maxIconSize * 2, dockWindow.maxIconSize * 2)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        asynchronous: true
                    }

                    // Edge-to-edge clipped file thumbnail (images, PDFs, videos)
                    Image {
                        id: thumbSourceImg
                        // Software rendering cannot run MultiEffect, so draw the raw crop there.
                        visible: iconTile.isEdgeToEdgeThumb && dockWindow.softwareRendering
                        anchors.fill: parent
                        anchors.margins: 1
                        source: iconTile.isEdgeToEdgeThumb ? slot.modelData.icon : ""
                        sourceSize: Qt.size(dockWindow.maxIconSize * 2, dockWindow.maxIconSize * 2)
                        fillMode: Image.PreserveAspectCrop
                        smooth: true
                        mipmap: true
                        asynchronous: true
                        layer.enabled: iconTile.isEdgeToEdgeThumb && !dockWindow.softwareRendering
                    }

                    MultiEffect {
                        visible: iconTile.isEdgeToEdgeThumb && !dockWindow.softwareRendering
                            && thumbSourceImg.status === Image.Ready
                        anchors.fill: thumbSourceImg
                        source: thumbSourceImg
                        maskEnabled: true
                        maskSource: thumbMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }

                    // Fallback glyphs / monograms
                    M3Icon {
                        visible: !slot.isDivider && slotIconImg.status !== Image.Ready && thumbSourceImg.status !== Image.Ready && slot.modelData.kind === "file"
                        anchors.centerIn: parent
                        icon: (!slot.isDivider && slot.modelData.fallbackGlyph) ? slot.modelData.fallbackGlyph : "description"
                        size: Math.round(parent.width * 0.52)
                        color: Theme.on_primary_container
                    }

                    Text {
                        visible: !slot.isDivider && slotIconImg.status !== Image.Ready && slot.modelData.kind !== "file"
                        anchors.centerIn: parent
                        text: slot.isDivider ? "" : slot.modelData.name.charAt(0).toUpperCase()
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(parent.width * 0.42)
                        font.bold: true
                        color: Theme.on_primary_container
                    }
                }

                // Active / focused indicator only (no underline on inactive icons)
                Rectangle {
                    visible: !slot.isDivider && slot.modelData.focused
                    x: dockWindow.vertical ? parent.width + 1 : Math.round((parent.width - width) / 2)
                    y: dockWindow.vertical ? Math.round((parent.height - height) / 2) : parent.height + 1
                    width: dockWindow.vertical ? (Theme.isBrutalist ? 2 : 3) : 10
                    height: dockWindow.vertical ? 10 : (Theme.isBrutalist ? 2 : 3)
                    radius: Theme.isBrutalist ? 0 : Theme.shapeExtraSmall
                    color: Theme.primary
                    Behavior on width { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
                    Behavior on height { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    id: slotMouse
                    enabled: !slot.isDivider
                    anchors.fill: parent
                    cursorShape: dockWindow.draggingIndex >= 0 ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    property real pressPos: 0
                    property bool didDrag: false

                    onPressed: (mouse) => {
                        if (mouse.button === Qt.LeftButton && slot.modelData.pinned) {
                            pressPos = dockWindow.vertical ? mouse.y : mouse.x;
                            didDrag = false;
                        }
                    }

                    onPositionChanged: (mouse) => {
                        if (!(mouse.buttons & Qt.LeftButton) || !slot.modelData.pinned) return;
                        const curPos = dockWindow.vertical ? mouse.y : mouse.x;
                        if (!didDrag && Math.abs(curPos - pressPos) > 8) {
                            didDrag = true;
                            dockWindow.draggingKind = slot.modelData.kind;
                            dockWindow.draggingIndex = slot.modelData.pinnedIndex;
                            dockWindow.dragTargetIndex = slot.modelData.pinnedIndex;
                        }
                        if (didDrag) {
                            const container = dockWindow.vertical ? iconColumn : iconRow;
                            const pt = slotMouse.mapToItem(container, mouse.x, mouse.y);
                            let bestIdx = dockWindow.draggingIndex;
                            let bestDist = 1e9;
                            for (let i = 0; i < container.children.length; i++) {
                                const child = container.children[i];
                                if (!child || !child.modelData || !child.modelData.pinned) continue;
                                if (child.modelData.kind !== dockWindow.draggingKind) continue;
                                const cc = dockWindow.vertical
                                    ? (child.y + child.height * 0.5)
                                    : (child.x + child.width * 0.5);
                                const d = Math.abs((dockWindow.vertical ? pt.y : pt.x) - cc);
                                if (d < bestDist) {
                                    bestDist = d;
                                    bestIdx = child.modelData.pinnedIndex;
                                }
                            }
                            dockWindow.dragTargetIndex = bestIdx;
                        }
                    }

                    onReleased: (mouse) => {
                        if (didDrag) {
                            const k = dockWindow.draggingKind;
                            const from = dockWindow.draggingIndex;
                            const to = dockWindow.dragTargetIndex;
                            dockWindow.draggingKind = "";
                            dockWindow.draggingIndex = -1;
                            dockWindow.dragTargetIndex = -1;
                            dockWindow.movePinnedItem(k, from, to);
                        }
                    }

                    onClicked: (mouse) => {
                        if (didDrag) { didDrag = false; return; }
                        if (mouse.button === Qt.RightButton) {
                            const pt = slot.mapToItem(null, slot.width * 0.5, slot.height * 0.5);
                            dockWindow.openContextMenu(slot.modelData, pt.x, pt.y);
                        } else if (mouse.button === Qt.MiddleButton) {
                            dockWindow.closeContextMenu();
                            dockWindow.launchApp(slot.modelData);
                        } else {
                            dockWindow.closeContextMenu();
                            dockWindow.activateItem(slot.modelData);
                        }
                    }
                }
            }
        }

        Row {
            id: iconRow
            visible: !dockWindow.vertical
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            anchors.horizontalCenter: !dockWindow.edgeToEdge || dockWindow.dockAlignment === "center"
            anchors.left: dockWindow.edgeToEdge && dockWindow.dockAlignment === "left"
            anchors.right: dockWindow.edgeToEdge && dockWindow.dockAlignment === "right"
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 4

            Repeater {
                model: dockWindow.dockItems
                delegate: dockItemComponent
            }
        }

        Column {
            id: iconColumn
            visible: dockWindow.vertical
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Repeater {
                model: dockWindow.dockItems
                delegate: dockItemComponent
            }
        }
    }

    // Right-click app context menu (desktop actions + pin/unpin)
    LazyLoader {
        id: contextMenuLoader
        active: dockWindow.contextMenuItem !== null
        onActiveChanged: if (!active) Qt.callLater(gc)

        PanelWindow {
            id: contextMenuWin
            screen: dockWindow.screen
            anchors {
                top: dockWindow.vertical
                bottom: !dockWindow.vertical
                left: !dockWindow.vertical || dockWindow.dockPosition === "left"
                right: dockWindow.vertical && dockWindow.dockPosition === "right"
            }
            margins.left: dockWindow.vertical
                ? ((dockWindow.dockPosition === "left")
                    ? dockWindow.windowOffset + dockWindow.dockThickness + 8
                    : 0)
                : {
                    const sw = dockWindow.width > 0 ? dockWindow.width : (screen ? screen.width : 0);
                    const w = contextMenuWin.implicitWidth;
                    const maxX = Math.max(8, sw - w - 8);
                    return Math.round(Math.max(8, Math.min(maxX, dockWindow.contextMenuX - w / 2)));
                }
            margins.right: (dockWindow.vertical && dockWindow.dockPosition === "right")
                ? dockWindow.windowOffset + dockWindow.dockThickness + 8
                : 0
            margins.top: {
                if (!dockWindow.vertical) return 0;
                const sh = screen ? screen.height : 0;
                const h = contextMenuWin.implicitHeight;
                const maxY = Math.max(8, sh - h - 8);
                return Math.round(Math.max(8, Math.min(maxY, dockWindow.contextMenuY - h / 2)));
            }
            margins.bottom: dockWindow.vertical
                ? 0
                : (dockWindow.windowOffset + dockWindow.dockThickness + 8)
            readonly property real menuIconWidth: Math.max(20, Math.ceil(Theme.sf(14) * 1.25))
            readonly property real fittedWidth: Math.ceil(menuMetrics.widest + contextMenuWin.menuIconWidth + 44)
            readonly property real maxMenuWidth: screen ? Math.max(140, screen.width - 16) : 400
            implicitWidth: Math.min(contextMenuWin.maxMenuWidth, Math.max(120, contextMenuWin.fittedWidth))
            readonly property int rowHeight: 32
            readonly property int rowSpacing: 2
            readonly property int listHeight: {
                const n = dockWindow.contextMenuActions.length;
                return n > 0 ? (n * rowHeight + (n - 1) * rowSpacing) : 0;
            }
            implicitHeight: Math.min(screen ? Math.max(120, screen.height - 120) : 420, listHeight + 12)
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-dock-menu"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            mask: Region { item: menuCard }

            HyprlandFocusGrab {
                windows: [contextMenuWin, dockWindow]
                active: contextMenuWin.visible && dockWindow.contextMenuItem !== null
                onCleared: dockWindow.closeContextMenu()
            }

            FocusScope {
                id: menuKeyScope
                anchors.fill: parent
                focus: true
                Component.onCompleted: Qt.callLater(() => menuKeyScope.forceActiveFocus())
                Keys.onEscapePressed: (ev) => {
                    ev.accepted = true;
                    dockWindow.closeContextMenu();
                }

                ContextMenuMetrics {
                    id: menuMetrics
                    labels: dockWindow.contextMenuActions.map(a => String(a && a.label ? a.label : ""))
                    pixelSize: Theme.fontSizeSmall
                }

                Rectangle {
                    id: menuCard
                    anchors.fill: parent
                    radius: Theme.popupRadius
                    color: Theme.isBrutalist ? Theme.surfaceContainer : Theme.surfaceContainerHigh
                    border.width: Theme.popupBorderWidth
                    border.color: Theme.popupBorderColor

                    ListView {
                        id: menuList
                        anchors.fill: parent
                        anchors.margins: 6
                        clip: true
                        spacing: contextMenuWin.rowSpacing
                        boundsBehavior: Flickable.StopAtBounds
                        model: dockWindow.contextMenuActions

                        delegate: Rectangle {
                            id: menuRow
                            required property var modelData
                            width: menuList.width
                            height: contextMenuWin.rowHeight
                            radius: Theme.controlRadius
                            color: rowMouse.containsMouse ? Theme.primaryContainer : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                M3Icon {
                                    Layout.preferredWidth: contextMenuWin.menuIconWidth
                                    icon: menuRow.modelData.icon || "open_in_new"
                                    size: Theme.sf(14)
                                    color: Theme.foreground
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: String(menuRow.modelData.label || "")
                                    elide: Text.ElideRight
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const act = menuRow.modelData;
                                    dockWindow.closeContextMenu();
                                    if (act && act.run) act.run();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
