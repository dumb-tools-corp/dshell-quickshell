import QtQuick
import QtQuick.Layouts
import Quickshell
import QtQuick.Effects
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import ".."

PanelWindow {
    id: dockWindow

    required property var modelData
    screen: modelData

    // Mode & orientation
    readonly property bool edgeToEdge: false
    readonly property string dockPosition: {
        const p = String(Config.dockPosition || "bottom").toLowerCase();
        return (p === "left" || p === "right") ? p : "bottom";
    }
    readonly property string dockAlignment: {
        const a = String(Config.dockAlignment || "center").toLowerCase();
        return (a === "left" || a === "right") ? a : "center";
    }
    readonly property bool vertical: dockWindow.dockPosition !== "bottom"
    readonly property bool offsetEnabled: !!Config.dockOffset

    // Tuning constants
    readonly property int baseIconSize: Math.max(28, Math.min(56, Math.round(Number(Config.dockIconSize) || 40)))
    readonly property int maxIconSize: Math.round(dockWindow.baseIconSize * 1.45)
    readonly property real magnifyRadius: Math.max(96, dockWindow.baseIconSize * 2.75)
    readonly property int dockThickness: dockWindow.baseIconSize + 14
    readonly property real baseBgAlpha: Math.max(0.0, Math.min(1.0, Number(Config.dockOpacity !== undefined ? Config.dockOpacity : 1.0)))
    readonly property bool dynamicOpacityActive: Config.dockTransparent && Config.dockDynamicOpacity
    readonly property real targetDynamicAlpha: {
        if (!dockWindow.dynamicOpacityActive) return dockWindow.baseBgAlpha;
        const monName = dockWindow.screen ? String(dockWindow.screen.name || "") : "";
        const occluded = dockWindow.hasBlockingWindow || (monName.length > 0 && ShellState.isMonitorOccluded(monName));
        if (dockWindow.contextMenuItem !== null || dockWindow.pointerInside || occluded) return 0.7;
        const barDyn = (Theme.barSmartState && Theme.barSmartState.dynamicOpacity !== undefined)
            ? Number(Theme.barSmartState.dynamicOpacity)
            : 0.0;
        return barDyn >= 0.35 ? 0.35 : 0.0;
    }
    property real dynamicBgAlpha: targetDynamicAlpha
    Behavior on dynamicBgAlpha { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    readonly property real surfaceOpacity: dockWindow.dynamicOpacityActive ? dockWindow.dynamicBgAlpha : dockWindow.baseBgAlpha

    onTargetDynamicAlphaChanged: {
        if (!ShellState.focusedScreen || dockWindow.screen === ShellState.focusedScreen) {
            ShellState.dockDynamicOpacity = dockWindow.targetDynamicAlpha;
        }
    }

    // Status bar clearance: when displacing (ExclusionMode.Normal on Top layer),
    // Hyprland already offsets us below Bar.qml; when overlaying (ExclusionMode.Ignore),
    // we add Theme.barHeight + Theme.barMargin manually.
    readonly property int barTopClearance: Theme.barHeight + Theme.barMargin

    anchors {
        top: dockWindow.vertical
        bottom: true
        left: !dockWindow.vertical || dockWindow.dockPosition === "left"
        right: !dockWindow.vertical || dockWindow.dockPosition === "right"
    }
    margins.top: dockWindow.vertical ? dockWindow.barTopClearance : 0
    margins.bottom: 0
    margins.left: 0
    margins.right: 0

    // Wide enough on vertical docks so hover tooltips never clip (extra area is click-through via dockHitbox)
    implicitWidth: dockWindow.vertical ? Math.max(260, dockWindow.maxIconSize + dockWindow.windowOffset + 180) : 0
    implicitHeight: dockWindow.vertical ? 0 : Math.max(112, dockWindow.maxIconSize + dockWindow.windowOffset + 44)
    color: "transparent"

    // Offset for floating dock derives from live window gaps / Hyprland gaps_out
    readonly property int sideGapSetting: dockWindow.vertical
        ? (dockWindow.dockPosition === "left" ? Theme.windowGapLeft : Theme.windowGapRight)
        : Theme.windowGapBottom
    readonly property int minSideOffset: Math.max(12, dockWindow.sideGapSetting + Theme.windowBorderSize * 2, Config.floatSnapGap)
    readonly property int measuredWindowGap: {
        const list = ShellState.dockClients || [];
        const wsId = dockWindow.activeWsId;
        const monW = dockWindow.screen ? dockWindow.screen.width : 0;
        const monH = dockWindow.screen ? dockWindow.screen.height : 0;
        const monX = Number(dockWindow.screen && dockWindow.screen.x) || 0;
        const monY = Number(dockWindow.screen && dockWindow.screen.y) || 0;
        if (monW <= 0 || monH <= 0) return -1;
        let best = -1;
        for (let i = 0; i < list.length; i++) {
            const c = list[i];
            if (!c || c.floating || c.fullscreen || c.minimized) continue;
            if (wsId > 0 && Number(c.wsId) !== wsId) continue;
            if (c.at && c.size) {
                let gap;
                if (dockWindow.vertical && dockWindow.dockPosition === "left") {
                    gap = Math.round(Number(c.at[0]) - monX);
                } else if (dockWindow.vertical) {
                    gap = Math.round((monX + monW) - (Number(c.at[0]) + Number(c.size[0])));
                } else {
                    gap = Math.round((monY + monH) - (Number(c.at[1]) + Number(c.size[1])));
                }
                if (gap >= 0 && gap <= 48 && (best < 0 || gap < best)) best = gap;
            }
        }
        return best;
    }
    readonly property int windowOffset: {
        if (!dockWindow.offsetEnabled) return 0;
        if (dockWindow.activeWsFullscreen) return dockWindow.minSideOffset;
        if (dockWindow.measuredWindowGap > 0) return Math.max(dockWindow.measuredWindowGap, dockWindow.minSideOffset);
        return dockWindow.minSideOffset;
    }

    Component.onCompleted: {
        restorePinnedIconCache();
        refreshFileThumbs();
        ShellState.scheduleOcclusionRefresh();
        publishDockInset();
        syncDockModel();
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

    // Derived per-monitor from ShellState.dockClients (zero hyprctl subprocess forks).
    readonly property bool activeWsFullscreen: {
        const list = ShellState.dockClients || [];
        const wsId = dockWindow.activeWsId;
        const monName = dockWindow.screen ? dockWindow.screen.name : "";
        for (let i = 0; i < list.length; i++) {
            const c = list[i];
            if (!c || c.minimized || !c.fullscreen) continue;
            const onWs = (wsId > 0 && Number(c.wsId) === wsId)
                || (wsId <= 0 && monName && c.monitorName === monName);
            if (onWs) return true;
        }
        return false;
    }

    readonly property bool hasBlockingWindow: {
        if (dockWindow.activeWsFullscreen) return true;
        const list = ShellState.dockClients || [];
        const wsId = dockWindow.activeWsId;
        const monName = dockWindow.screen ? dockWindow.screen.name : "";
        const monW = dockWindow.screen ? dockWindow.screen.width : 0;
        const monH = dockWindow.screen ? dockWindow.screen.height : 0;
        const monX = Number(dockWindow.screen && dockWindow.screen.x) || 0;
        const monY = Number(dockWindow.screen && dockWindow.screen.y) || 0;
        if (monW <= 0 || monH <= 0) return false;
        const offset = dockWindow.windowOffset;
        const thickness = dockWindow.dockThickness;
        const bandBottom = monH - thickness - offset;
        const bandSide = thickness + offset;
        for (let i = 0; i < list.length; i++) {
            const c = list[i];
            if (!c || c.minimized) continue;
            const onWs = (wsId > 0 && Number(c.wsId) === wsId)
                || (wsId <= 0 && monName && c.monitorName === monName);
            if (!onWs) continue;
            if (c.fullscreen) return true;
            if (!c.at || !c.size) continue;
            const wx = Number(c.at[0]) - monX;
            const wy = Number(c.at[1]) - monY;
            const ww = Number(c.size[0]);
            const wh = Number(c.size[1]);
            if (dockWindow.vertical) {
                if (dockWindow.dockPosition === "left") {
                    if (wx < bandSide) return true;
                } else {
                    if (wx + ww > monW - bandSide) return true;
                }
            } else if (wy + wh > bandBottom) {
                return true;
            }
        }
        return false;
    }

    readonly property bool autoHideActive: Config.dockAutoHide
        || dockWindow.activeWsFullscreen
        || (Config.dockDodgeWindows && dockWindow.hasBlockingWindow)

    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.layer: (autoHideActive || activeWsFullscreen || peekActive) ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.keyboardFocus: dockWindow.peekActive ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-dock"

    mask: Region { item: dockHitbox }

    readonly property bool pointerInside: hoverSensor.hovered
    readonly property real pointerX: hoverSensor.hovered ? hoverSensor.point.position.x : -1
    readonly property real pointerY: hoverSensor.hovered ? hoverSensor.point.position.y : -1
    readonly property bool softwareRendering: String(Quickshell.env("QT_QUICK_BACKEND") || "").trim().toLowerCase() === "software"
        || GraphicsInfo.api === GraphicsInfo.Software

    // Drag-to-reorder state
    property string draggingKind: ""
    property int draggingIndex: -1
    property int dragTargetIndex: -1

    // Right-click app context menu state
    property var contextMenuItem: null
    property real contextMenuX: 0
    property real contextMenuY: 0

    property bool dockShown: !autoHideActive
    property bool peekActive: false

    function activateDockSlot(slotNumber) {
        const idx = Number(slotNumber);
        if (isNaN(idx) || idx < 1 || idx > 9) return false;
        const items = dockWindow.dockItems || [];
        let pos = 0;
        for (let i = 0; i < items.length; i++) {
            const it = items[i];
            if (!it || it.kind === "divider") continue;
            pos++;
            if (pos === idx) {
                dockWindow.dismissPeek();
                dockWindow.activateItem(it, false);
                return true;
            }
        }
        dockWindow.dismissPeek();
        return false;
    }

    function peek(durationMs) {
        if (!Config.showDock) return;
        if (dockWindow.peekActive && dockWindow.contextMenuItem === null) {
            dockWindow.dismissPeek();
            return;
        }
        hideTimer.stop();
        dockWindow.dockShown = true;
        dockWindow.peekActive = true;
        ShellState.scheduleOcclusionRefresh();
        const ms = Math.max(800, Math.min(10000, Math.round(Number(durationMs) || 3500)));
        peekTimer.interval = ms;
        peekTimer.restart();
        Qt.callLater(() => dockPeekKeyScope.forceActiveFocus());
    }

    function dismissPeek() {
        peekTimer.stop();
        dockWindow.peekActive = false;
        if (dockWindow.autoHideActive && !dockWindow.pointerInside && dockWindow.contextMenuItem === null) {
            dockWindow.dockShown = false;
        }
    }

    // Publish the visible bottom dock inset so OSD and notifications stack above it.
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
            if (!pointerInside && contextMenuItem === null && !peekActive) dockShown = false;
        } else {
            hideTimer.stop();
            peekTimer.stop();
            peekActive = false;
            dockShown = true;
        }
    }

    onContextMenuItemChanged: {
        if (contextMenuItem !== null) {
            hideTimer.stop();
            peekTimer.stop();
            peekActive = false;
        } else if (dockWindow.autoHideActive && !dockWindow.pointerInside) {
            hideTimer.restart();
        }
    }

    Timer {
        id: hideTimer
        interval: 350
        repeat: false
        onTriggered: if (dockWindow.autoHideActive && !dockWindow.pointerInside && dockWindow.contextMenuItem === null && !dockWindow.peekActive) dockWindow.dockShown = false
    }

    Timer {
        id: peekTimer
        interval: 2600
        repeat: false
        onTriggered: {
            dockWindow.peekActive = false;
            if (dockWindow.autoHideActive && !dockWindow.pointerInside && dockWindow.contextMenuItem === null) {
                dockWindow.dockShown = false;
            }
        }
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
                    dockWindow._schedulePinnedIconCacheSave();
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
        function onDockPinnedFilesChanged() {
            dockWindow.refreshFileThumbs();
            dockWindow._schedulePinnedIconCacheSave();
        }
        function onDockPinnedAppsChanged() { dockWindow._schedulePinnedIconCacheSave(); }
    }

    // ---- Persistent pinned item icon cache (RuntimeState cache_dock_pinned_*) ----
    // Pinned app icons require a full icon-theme lookup from disk via Quickshell.iconPath
    // and pinned file icons require theme lookups/thumbnail stats. Persist the resolved
    // paths so the dock renders from cache at startup and refreshes in memory.
    property bool _pinnedIconCacheReady: false
    property int _pinnedIconCacheRev: 0
    readonly property var _pinnedIconCacheState: ({
        apps: {},
        files: {},
        savedIconsJson: "",
        savedThumbsJson: ""
    })

    Timer {
        id: pinnedIconCacheSaveTimer
        interval: 500
        repeat: false
        onTriggered: dockWindow.savePinnedIconCache()
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() {
            if (RuntimeState.isLoaded) dockWindow.restorePinnedIconCache();
        }
    }

    function restorePinnedIconCache() {
        if (dockWindow._pinnedIconCacheReady || !RuntimeState.isLoaded) return;
        const state = dockWindow._pinnedIconCacheState;
        const cachedIcons = RuntimeState.getCache("dock_pinned_icons", 30 * 24 * 60 * 60 * 1000, "v1");
        if (cachedIcons && cachedIcons.hit && cachedIcons.data && typeof cachedIcons.data === "object") {
            const data = cachedIcons.data;
            const apps = (data.apps && typeof data.apps === "object") ? data.apps : {};
            for (const id in apps) {
                if (!Object.prototype.hasOwnProperty.call(state.apps, id)) {
                    state.apps[id] = apps[id];
                }
            }
            const files = (data.files && typeof data.files === "object") ? data.files : {};
            for (const path in files) {
                if (!Object.prototype.hasOwnProperty.call(state.files, path)) {
                    state.files[path] = files[path];
                }
            }
            state.savedIconsJson = JSON.stringify({ apps: apps, files: files });
        }
        const cachedThumbs = RuntimeState.getCache("dock_pinned_thumbs", 30 * 24 * 60 * 60 * 1000, "v1");
        if (cachedThumbs && cachedThumbs.hit && cachedThumbs.data && typeof cachedThumbs.data === "object") {
            const current = dockWindow.fileThumbCache || {};
            const merged = Object.assign({}, current);
            let added = false;
            for (const path in cachedThumbs.data) {
                const url = String(cachedThumbs.data[path] || "");
                if (url.length > 0 && !merged[path]) {
                    merged[path] = url;
                    added = true;
                }
            }
            if (added) {
                dockWindow.fileThumbCache = merged;
                dockWindow._thumbRev++;
            }
            state.savedThumbsJson = JSON.stringify(cachedThumbs.data);
        }
        dockWindow._pinnedIconCacheReady = true;
        dockWindow._pinnedIconCacheRev++;
    }

    function _schedulePinnedIconCacheSave() {
        if (!RuntimeState.isLoaded || !dockWindow._pinnedIconCacheReady) return;
        pinnedIconCacheSaveTimer.restart();
    }

    function savePinnedIconCache() {
        if (!RuntimeState.isLoaded || !dockWindow._pinnedIconCacheReady) return;
        const state = dockWindow._pinnedIconCacheState;
        const pinnedApps = Config.dockPinnedApps || [];
        const pinnedFiles = Config.dockPinnedFiles || [];
        const allowedApps = {};
        for (let i = 0; i < pinnedApps.length; i++) {
            const id = normalizeId(pinnedApps[i]);
            if (id) allowedApps[id] = true;
        }
        const allowedFiles = {};
        for (let i = 0; i < pinnedFiles.length; i++) {
            const path = String(pinnedFiles[i] || "").trim();
            if (path) allowedFiles[path] = true;
        }
        const apps = {};
        for (const id in state.apps) {
            if (allowedApps[id]) apps[id] = state.apps[id];
        }
        const files = {};
        for (const path in state.files) {
            if (allowedFiles[path]) files[path] = state.files[path];
        }
        state.apps = apps;
        state.files = files;
        const iconsJson = JSON.stringify({ apps: apps, files: files });
        if (iconsJson !== state.savedIconsJson) {
            state.savedIconsJson = iconsJson;
            RuntimeState.setCache("dock_pinned_icons", { apps: apps, files: files }, "v1");
        }
        const thumbs = {};
        const fileThumbs = dockWindow.fileThumbCache || {};
        for (const path in allowedFiles) {
            const url = String(fileThumbs[path] || "");
            if (url.length > 0) thumbs[path] = url;
        }
        const thumbsJson = JSON.stringify(thumbs);
        if (thumbsJson !== state.savedThumbsJson) {
            state.savedThumbsJson = thumbsJson;
            RuntimeState.setCache("dock_pinned_thumbs", thumbs, "v1");
        }
    }

    function normalizeId(raw) {
        return String(raw || "").trim().toLowerCase().replace(/\.desktop$/, "");
    }

    function resolveEntry(appId) {
        if (!appId || typeof DesktopEntries === "undefined") return null;
        return DesktopEntries.heuristicLookup(appId) || null;
    }

    function canonicalKey(raw, entry) {
        if (entry) {
            if (entry.id) return normalizeId(entry.id);
            if (entry.name) return normalizeId(entry.name);
        }
        return normalizeId(raw);
    }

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

    readonly property var _desktopEntries: (typeof DesktopEntries !== "undefined" && DesktopEntries && DesktopEntries.applications)
        ? DesktopEntries.applications.values
        : []

    function resolvePinnedAppIcon(appId, entry) {
        const id = normalizeId(appId);
        const state = dockWindow._pinnedIconCacheState;
        const iconName = (entry && entry.icon) ? String(entry.icon) : "";
        const rec = id ? state.apps[id] : null;
        if (rec && typeof rec === "object") {
            const cachedPath = String(rec.path || "");
            const cachedIcon = String(rec.icon || "");
            if (cachedPath.length > 0 && (!iconName || cachedIcon === iconName)) {
                return cachedPath;
            }
        }
        const resolved = dockWindow.resolveIcon(appId, entry);
        if (id && resolved) {
            state.apps[id] = { icon: iconName, path: resolved };
            dockWindow._schedulePinnedIconCacheSave();
        }
        return resolved;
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
        const state = dockWindow._pinnedIconCacheState;
        const cachedIcon = String(state.files[path] || "");
        if (isImageFile(lower)) {
            const imageUrl = "file://" + path;
            if (cachedIcon === imageUrl) return imageUrl;
            state.files[path] = imageUrl;
            dockWindow._schedulePinnedIconCacheSave();
            return imageUrl;
        }
        if (dockWindow.fileThumbCache && dockWindow.fileThumbCache[path]) return dockWindow.fileThumbCache[path];
        if (cachedIcon.length > 0) return cachedIcon;
        const name = fileDisplayName(path);
        let resolved = "";
        if (isFolderPath(path)) {
            const n = name.toLowerCase();
            if (n === "downloads") resolved = firstThemeIcon(["folder-download", "folder", "inode-directory"]);
            else if (n === "documents") resolved = firstThemeIcon(["folder-documents", "folder", "inode-directory"]);
            else if (n === "pictures") resolved = firstThemeIcon(["folder-pictures", "folder", "inode-directory"]);
            else if (n === "music") resolved = firstThemeIcon(["folder-music", "folder", "inode-directory"]);
            else if (n === "videos") resolved = firstThemeIcon(["folder-videos", "folder", "inode-directory"]);
            else if (n === "desktop") resolved = firstThemeIcon(["user-desktop", "folder", "inode-directory"]);
            else resolved = firstThemeIcon(["folder", "inode-directory", "folder-symbolic"]);
        } else if (/\.(mp4|mkv|webm|mov)$/.test(lower)) {
            resolved = firstThemeIcon(["video-x-generic", "media-playback-start"]);
        } else if (/\.(mp3|flac|ogg|wav)$/.test(lower)) {
            resolved = firstThemeIcon(["audio-x-generic"]);
        } else if (/\.(zip|tar|gz|xz|zst|7z)$/.test(lower)) {
            resolved = firstThemeIcon(["package-x-generic", "application-x-archive"]);
        } else if (/\.(csv|xls|xlsx|ods)$/.test(lower)) {
            resolved = firstThemeIcon(["x-office-spreadsheet", "text-x-generic"]);
        } else {
            resolved = firstThemeIcon(["x-office-document", "text-x-generic", "application-x-generic"]);
        }
        if (resolved) {
            state.files[path] = resolved;
            dockWindow._schedulePinnedIconCacheSave();
        }
        return resolved;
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
        if (path.startsWith("file://")) {
            const rawPath = path.slice(7);
            try { path = decodeURIComponent(rawPath); } catch (e) { path = rawPath; }
        }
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

    function formatHyprAddr(raw) {
        const hex = String(raw || "").trim().replace(/^0x/i, "").replace(/[^0-9a-fA-F]/g, "").toLowerCase();
        return hex.length > 0 ? ("0x" + hex) : "";
    }

    readonly property var runningGroups: {
        const _de = dockWindow._desktopEntries;
        const map = {};
        const groups = [];
        const list = ShellState.dockClients || [];
        const focusedAddr = formatHyprAddr(ShellState.activeWindowAddress);

        for (let i = 0; i < list.length; i++) {
            const c = list[i];
            if (!c) continue;
            const cls = c.className || c.initialClass || c.title || "";
            if (!cls) continue;
            const entry = resolveEntry(cls) || (c.initialClass && c.initialClass !== cls ? resolveEntry(c.initialClass) : null);
            const key = canonicalKey(cls, entry);
            if (!key) continue;
            const aliases = appAliasKeys(cls, entry);
            if (c.initialClass && c.initialClass !== cls) {
                const initAliases = appAliasKeys(c.initialClass, entry);
                for (let k = 0; k < initAliases.length; k++) {
                    if (aliases.indexOf(initAliases[k]) < 0) aliases.push(initAliases[k]);
                }
            }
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
            group.windows.push(c);
            if (focusedAddr.length > 0 && formatHyprAddr(c.address) === focusedAddr) {
                group.focused = true;
            }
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

    readonly property var runningTrayItems: {
        const _de = dockWindow._desktopEntries;
        const vals = (SystemTray.items && SystemTray.items.values) ? SystemTray.items.values : [];
        const out = [];
        for (let i = 0; i < vals.length; i++) {
            const it = vals[i];
            if (!it) continue;
            const rawId = String(it.id || "").trim();
            const rawTitle = String(it.title || "").trim();
            const primary = rawId || rawTitle;
            if (!primary) continue;
            const entry = resolveEntry(primary) || (rawTitle && rawTitle !== primary ? resolveEntry(rawTitle) : null);
            const aliases = appAliasKeys(primary, entry);
            if (rawTitle && rawTitle !== primary) {
                const ta = appAliasKeys(rawTitle, entry);
                for (let k = 0; k < ta.length; k++) {
                    if (aliases.indexOf(ta[k]) < 0) aliases.push(ta[k]);
                }
            }
            out.push({ item: it, aliases: aliases });
        }
        return out;
    }

    function trayItemForAliases(aliases) {
        const list = dockWindow.runningTrayItems || [];
        for (let i = 0; i < list.length; i++) {
            if (aliasSetsOverlap(list[i].aliases || [], aliases)) return list[i].item;
        }
        return null;
    }

    readonly property var dockItems: {
        if (!dockWindow._pinnedIconCacheReady) return [];
        const _de = dockWindow._desktopEntries;
        const _tr = dockWindow._thumbRev;
        const _ir = dockWindow._pinnedIconCacheRev;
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
            const trayIt = !run ? dockWindow.trayItemForAliases(aliases) : null;
            out.push({
                kind: "app",
                key: key,
                appId: raw,
                name: entry ? entry.name : raw,
                entry: entry,
                icon: resolvePinnedAppIcon(raw, entry),
                running: !!run || !!trayIt,
                focused: !!(run && run.focused),
                windows: run ? run.windows : [],
                trayItem: trayIt,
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

    // Incremental ListModel backing dock Repeaters so window focus/count changes
    // update properties in-place without destroying/re-decoding icon delegates.
    ListModel { id: dockModel }
    property var _dockItemMap: ({})
    property int _dockDataRev: 0
    readonly property var _emptyDockItem: ({
        kind: "divider", key: "", appId: "", path: "", name: "",
        entry: null, icon: "", fallbackGlyph: "description",
        running: false, focused: false, windows: [], trayItem: null,
        pinned: false, pinnedIndex: -1
    })

    function syncDockModel() {
        const items = dockWindow.dockItems || [];
        const nextMap = {};
        const nextKeys = [];
        for (let i = 0; i < items.length; i++) {
            const it = items[i];
            if (!it || !it.key) continue;
            nextMap[it.key] = it;
            nextKeys.push(it.key);
        }
        dockWindow._dockItemMap = nextMap;
        dockWindow._dockDataRev++;

        // Fast path: identical key order -> zero Repeater mutations
        if (dockModel.count === nextKeys.length) {
            let same = true;
            for (let i = 0; i < nextKeys.length; i++) {
                if (dockModel.get(i).key !== nextKeys[i]) { same = false; break; }
            }
            if (same) return;
        }

        // Remove keys no longer present
        for (let i = dockModel.count - 1; i >= 0; i--) {
            if (!nextMap[dockModel.get(i).key]) dockModel.remove(i, 1);
        }
        // Insert or move keys into target order
        for (let i = 0; i < nextKeys.length; i++) {
            const want = nextKeys[i];
            if (i < dockModel.count && dockModel.get(i).key === want) continue;
            let found = -1;
            for (let j = i + 1; j < dockModel.count; j++) {
                if (dockModel.get(j).key === want) { found = j; break; }
            }
            if (found >= 0) dockModel.move(found, i, 1);
            else dockModel.insert(i, { key: want });
        }
    }

    onDockItemsChanged: syncDockModel()

    // Strip Quickshell-only service env vars (especially QT_QUICK_BACKEND=software,
    // which crashes GPU/Skia QtQuick apps like Scrivano) before launching child apps.
    readonly property var _scrubEnvArgs: [
        "env",
        "-u", "QT_QUICK_BACKEND",
        "-u", "QSG_RENDER_LOOP",
        "-u", "QT_LOGGING_RULES",
        "-u", "MALLOC_CONF",
        "-u", "MALLOC_TRIM_THRESHOLD_",
        "-u", "MEMORY_PRESSURE_WATCH",
        "-u", "MEMORY_PRESSURE_WRITE",
        "--"
    ]

    function terminalExecArgs(cmd) {
        const term = String(Config.terminalCmd || "ghostty").trim() || "ghostty";
        const base = term.slice(term.lastIndexOf("/") + 1).toLowerCase();
        if (base === "wezterm") return [term, "start", "--"].concat(cmd);
        if (base === "kitty") return [term, "--"].concat(cmd);
        return [term, "-e"].concat(cmd);
    }

    function _cleanDesktopArgs(args) {
        const cleaned = [];
        for (let i = 0; i < args.length; i++) {
            const tok = String(args[i] || "");
            if (tok === "%u" || tok === "%U" || tok === "%f" || tok === "%F"
                    || tok === "%i" || tok === "%c" || tok === "%k"
                    || tok === "@@" || tok === "@@u") continue;
            cleaned.push(tok);
        }
        return cleaned;
    }

    function spawnScoped(args, workDir) {
        if (!args || args.length === 0) return;
        const cleaned = dockWindow._cleanDesktopArgs(args);
        if (cleaned.length === 0) return;
        const isFlatpak = cleaned.some(a => {
            const s = String(a || "").toLowerCase();
            return s === "flatpak" || s.endsWith("/flatpak");
        });
        const isAppImage = cleaned.some(a => /\.appimage$/i.test(String(a || "")));
        if (isFlatpak) {
            const fpCmd = [
                "sh", "-c",
                "if [ -n \"$XDG_RUNTIME_DIR\" ] && [ -d \"$XDG_RUNTIME_DIR/.flatpak-helper\" ]; then " +
                "  _fp_ok=0; for _fp_p in \"$XDG_RUNTIME_DIR/.flatpak-helper\"/pkcs11-flatpak-*; do [ -e \"$_fp_p\" ] && _fp_ok=1 && break; done; " +
                "  [ \"$_fp_ok\" -eq 1 ] || systemctl --user restart flatpak-session-helper.service >/dev/null 2>&1 || true; " +
                "fi; exec \"$@\"",
                "_"
            ];
            for (let i = 0; i < dockWindow._scrubEnvArgs.length; i++) fpCmd.push(dockWindow._scrubEnvArgs[i]);
            for (let i = 0; i < cleaned.length; i++) fpCmd.push(cleaned[i]);
            Quickshell.execDetached(fpCmd);
            return;
        }
        if (isAppImage) {
            const direct = [];
            for (let i = 0; i < dockWindow._scrubEnvArgs.length; i++) direct.push(dockWindow._scrubEnvArgs[i]);
            for (let i = 0; i < cleaned.length; i++) direct.push(cleaned[i]);
            Quickshell.execDetached(direct);
            return;
        }
        const cmd = ["systemd-run", "--user", "--scope", "--slice=app.slice", "--collect"];
        if (workDir && String(workDir).length > 0) cmd.push("--working-directory=" + String(workDir));
        cmd.push("--");
        for (let i = 0; i < dockWindow._scrubEnvArgs.length; i++) cmd.push(dockWindow._scrubEnvArgs[i]);
        for (let i = 0; i < cleaned.length; i++) cmd.push(cleaned[i]);
        Quickshell.execDetached(cmd);
    }

    function launchApp(item) {
        if (item.kind === "file") {
            const p = String(item.path || "");
            if (/\.appimage$/i.test(p)) {
                Quickshell.execDetached(
                    dockWindow._scrubEnvArgs.concat([
                        "sh", "-c",
                        "if [ -x \"$1\" ]; then exec \"$1\"; elif command -v gio >/dev/null 2>&1; then exec gio open -- \"$1\"; else exec xdg-open \"$1\"; fi",
                        "_", p
                    ])
                );
                return;
            }
            dockWindow.spawnScoped([
                "sh", "-c",
                'if command -v gio >/dev/null 2>&1; then exec gio open "$1"; else exec xdg-open "$1"; fi',
                "_", p
            ]);
            return;
        }
        const entry = item.entry || dockWindow.resolveEntry(item.appId);
        const cmd = (entry && entry.command && entry.command.length > 0) ? Array.from(entry.command) : null;
        if (cmd) {
            dockWindow.spawnScoped(entry.runInTerminal ? dockWindow.terminalExecArgs(cmd) : cmd, entry.workingDirectory || "");
        } else {
            dockWindow.spawnScoped(["gtk-launch", String(item.appId || "")]);
        }
    }

    function focusWindowAddr(addr, isMin) {
        const cleanAddr = formatHyprAddr(addr);
        if (!cleanAddr) return;
        if (isMin) {
            Quickshell.execDetached([
                "hyprctl", "eval",
                "if hypr_floating_layout and hypr_floating_layout.restore_minimized then "
                    + "hypr_floating_layout.restore_minimized('" + cleanAddr + "') "
                    + "else hl.dispatch(hl.dsp.focus({ window = 'address:" + cleanAddr + "' })); "
                    + "hl.dispatch(hl.dsp.window.bring_to_top()) end"
            ]);
        } else {
            Quickshell.execDetached([
                "hyprctl", "eval",
                "hl.dispatch(hl.dsp.focus({ window = 'address:" + cleanAddr + "' })); "
                    + "hl.dispatch(hl.dsp.window.bring_to_top())"
            ]);
        }
        ShellState.scheduleOcclusionRefresh();
    }

    function minimizeWindowAddr(addr) {
        const cleanAddr = formatHyprAddr(addr);
        if (!cleanAddr) return;
        Quickshell.execDetached([
            "hyprctl", "eval",
            "local w = hl.get_window('address:" + cleanAddr + "'); "
                + "if w and hypr_floating_layout and hypr_floating_layout.minimize_window then "
                + "hypr_floating_layout.minimize_window(w) end"
        ]);
        ShellState.scheduleOcclusionRefresh();
    }

    function closeAppWindows(item) {
        if (!item || !item.windows || item.windows.length === 0) return;
        const cmds = [];
        for (let i = 0; i < item.windows.length; i++) {
            const cleanAddr = formatHyprAddr(item.windows[i] ? item.windows[i].address : "");
            if (cleanAddr) {
                cmds.push("hl.dispatch(hl.dsp.window.close({ window = 'address:" + cleanAddr + "' }))");
            }
        }
        if (cmds.length > 0) {
            Quickshell.execDetached(["hyprctl", "eval", cmds.join("; ")]);
            ShellState.scheduleOcclusionRefresh();
        }
    }

    property string _pendingFocusAddr: ""
    property bool _pendingFocusMinimized: false

    Timer {
        id: activationCommitTimer
        interval: 24
        repeat: false
        onTriggered: {
            const addr = dockWindow._pendingFocusAddr;
            const isMin = dockWindow._pendingFocusMinimized;
            dockWindow._pendingFocusAddr = "";
            dockWindow._pendingFocusMinimized = false;
            if (!addr) return;
            dockWindow.focusWindowAddr(addr, isMin);
        }
    }

    function activateItem(item, deferForMenu) {
        if (item.kind === "file") {
            launchApp(item);
            return;
        }
        if (item.windows && item.windows.length > 0) {
            const focusedAddr = formatHyprAddr(ShellState.activeWindowAddress);
            let idx = 0;
            for (let i = 0; i < item.windows.length; i++) {
                if (item.windows[i] && formatHyprAddr(item.windows[i].address) === focusedAddr) {
                    idx = (i + 1) % item.windows.length;
                    break;
                }
            }
            const target = item.windows[idx];
            if (target) {
                const addr = formatHyprAddr(target.address);
                if (addr.length > 0) {
                    const minimized = !!target.minimized;
                    if (deferForMenu) {
                        dockWindow._pendingFocusAddr = addr;
                        dockWindow._pendingFocusMinimized = minimized;
                        activationCommitTimer.restart();
                    } else {
                        dockWindow.focusWindowAddr(addr, minimized);
                    }
                    return;
                }
            }
        }
        if (item.trayItem && typeof item.trayItem.activate === "function") {
            item.trayItem.activate();
            ShellState.scheduleOcclusionRefresh();
            return;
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
            dockWindow.spawnScoped(
                (entry && entry.runInTerminal) ? dockWindow.terminalExecArgs(cmd) : cmd,
                (entry && entry.workingDirectory) ? entry.workingDirectory : ""
            );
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
        if (item.running) {
            const firstWin = (item.windows && item.windows.length > 0) ? item.windows[0] : null;
            const anyMin = item.windows && item.windows.some(w => w && w.minimized);
            out.push({ label: anyMin ? "Restore" : "Focus", icon: "open_in_new", run: () => dockWindow.activateItem(item, true) });
            if (firstWin && !firstWin.minimized && firstWin.address) {
                out.push({ label: "Minimize", icon: "remove", run: () => dockWindow.minimizeWindowAddr(firstWin.address) });
            }
            out.push({ label: "New Window", icon: "add_box", run: () => dockWindow.launchApp(item) });
        } else {
            out.push({ label: "Open", icon: "open_in_new", run: () => dockWindow.launchApp(item) });
        }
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
        if (item.running) {
            const closeLabel = (item.windows && item.windows.length > 1)
                ? ("Close All (" + item.windows.length + ")")
                : "Close";
            out.push({ label: closeLabel, icon: "close", run: () => dockWindow.closeAppWindows(item) });
        }
        if (item.pinned) {
            out.push({ label: "Unpin from Dock", icon: "push_pin", run: () => dockWindow.togglePinApp(pinId) });
        } else {
            out.push({ label: "Pin to Dock", icon: "pin", run: () => dockWindow.togglePinApp(pinId) });
        }
        return out;
    }

    FocusScope {
        id: dockPeekKeyScope
        width: 0
        height: 0
        focus: dockWindow.peekActive
        Keys.onPressed: (ev) => {
            if (!dockWindow.peekActive) return;
            if (ev.key === Qt.Key_Escape) {
                ev.accepted = true;
                dockWindow.dismissPeek();
                return;
            }
            if (ev.key >= Qt.Key_1 && ev.key <= Qt.Key_9) {
                ev.accepted = true;
                dockWindow.activateDockSlot(ev.key - Qt.Key_0);
                return;
            }
            if (ev.key === Qt.Key_Super_L || ev.key === Qt.Key_Super_R
                || ev.key === Qt.Key_Meta || ev.key === Qt.Key_Control
                || ev.key === Qt.Key_Alt || ev.key === Qt.Key_Shift
                || ev.key === Qt.Key_Space) {
                return;
            }
            dockWindow.dismissPeek();
        }
    }

    Item {
        id: dockHitbox
        x: {
            if (!dockWindow.dockShown) {
                return (dockWindow.vertical && dockWindow.dockPosition === "right") ? parent.width - 4 : 0;
            }
            if (!dockWindow.vertical) {
                return dockWindow.edgeToEdge ? 0 : Math.max(0, Math.min(parent.width - width, dockPill.x - 8));
            }
            return dockWindow.dockPosition === "left" ? 0 : Math.max(0, parent.width - width);
        }
        y: {
            if (!dockWindow.dockShown) {
                return dockWindow.vertical ? 0 : parent.height - 4;
            }
            if (dockWindow.vertical) {
                return dockWindow.edgeToEdge ? 0 : Math.max(0, Math.min(parent.height - height, dockPill.y - 8));
            }
            return Math.max(0, parent.height - height);
        }
        width: {
            if (!dockWindow.dockShown) return dockWindow.vertical ? 4 : parent.width;
            if (dockWindow.vertical) {
                return dockWindow.edgeToEdge ? dockPill.width : Math.min(parent.width, dockPill.width + dockWindow.windowOffset + 22);
            }
            return dockWindow.edgeToEdge ? parent.width : Math.min(parent.width, dockPill.width + 16);
        }
        height: {
            if (!dockWindow.dockShown) return dockWindow.vertical ? parent.height : 4;
            if (dockWindow.vertical) {
                return dockWindow.edgeToEdge ? parent.height : Math.min(parent.height, dockPill.height + 16);
            }
            return dockWindow.edgeToEdge ? dockPill.height : Math.min(parent.height, dockPill.height + dockWindow.windowOffset + 22);
        }
        z: 10

        HoverHandler {
            id: hoverSensor
            onHoveredChanged: {
                if (hovered) {
                    hideTimer.stop();
                    peekTimer.stop();
                    dockWindow.peekActive = false;
                    dockWindow.dockShown = true;
                    ShellState.scheduleOcclusionRefresh();
                } else if (dockWindow.autoHideActive) {
                    dockWindow.peekActive = false;
                    peekTimer.stop();
                    if (dockWindow.contextMenuItem === null) hideTimer.restart();
                }
            }
        }
    }

    // Dock surface (Windows 11-style edge-to-edge bar OR floating pill)
    Rectangle {
        id: dockPill
        width: dockWindow.vertical
            ? dockWindow.dockThickness
            : (dockWindow.edgeToEdge ? dockWindow.width : iconRow.implicitWidth + 16)
        height: dockWindow.vertical
            ? (dockWindow.edgeToEdge ? dockWindow.height : iconColumn.implicitHeight + 16)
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
            if (dockWindow.edgeToEdge) return 0;
            const off = dockWindow.windowOffset;
            if (dockWindow.dockAlignment === "left") return off;
            if (dockWindow.dockAlignment === "right") return Math.max(off, dockWindow.height - height - off);
            return Math.round((dockWindow.height - height) / 2);
        }
        radius: dockWindow.edgeToEdge ? 0 : Theme.popupRadius
        Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }
        color: Theme.alpha(Theme.surfaceContainer, dockWindow.surfaceOpacity)
        border.width: dockWindow.edgeToEdge
            ? (dropArea.containsDrag ? Theme.popupBorderWidth + 1 : 0)
            : (dropArea.containsDrag ? Theme.popupBorderWidth + 1 : Theme.popupBorderWidth)
        border.color: dropArea.containsDrag
            ? Theme.primary
            : (dockWindow.surfaceOpacity < 0.05 ? "transparent" : Theme.popupBorderColor)
        opacity: dockWindow.dockShown ? 1.0 : 0.0

        // Inner edge hairline for Windows 11-style edge-to-edge dock
        Rectangle {
            visible: dockWindow.edgeToEdge && !dropArea.containsDrag
            color: Theme.popupBorderColor
            x: (dockWindow.vertical && dockWindow.dockPosition === "left") ? parent.width - 1 : 0
            y: 0
            width: dockWindow.vertical ? 1 : parent.width
            height: dockWindow.vertical ? parent.height : 1
        }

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

        MouseArea {
            anchors.fill: parent
            enabled: dockWindow.contextMenuItem !== null
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            onClicked: dockWindow.closeContextMenu()
        }

        // Delegate: NO anchors.* on root `slot` so Row and Column never warn or break.
        Component {
            id: dockItemComponent

            Item {
                id: slot
                required property string key
                readonly property var modelData: {
                    const _r = dockWindow._dockDataRev;
                    return (dockWindow._dockItemMap && dockWindow._dockItemMap[slot.key]) || dockWindow._emptyDockItem;
                }
                readonly property bool isDivider: modelData.kind === "divider"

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
                    if (dockWindow.edgeToEdge) return dockWindow.baseIconSize;
                    if (!dockWindow.pointerInside || pointerPos < 0) return dockWindow.baseIconSize;
                    const dist = Math.abs(pointerPos - centerPosInHitbox);
                    if (dist >= dockWindow.magnifyRadius) return dockWindow.baseIconSize;
                    const t = Math.cos((dist / dockWindow.magnifyRadius) * (Math.PI * 0.5));
                    return Math.round(dockWindow.baseIconSize + (dockWindow.maxIconSize - dockWindow.baseIconSize) * t);
                }
                readonly property bool isHovered: !isDivider
                    && dockWindow.pointerInside
                    && Math.abs(pointerPos - centerPosInHitbox) < ((dockWindow.vertical ? height : width) * 0.52)

                property real animatedSize: targetSize
                Behavior on animatedSize {
                    NumberAnimation {
                        duration: Theme.motionFastEffectsDuration
                        easing.type: Easing.OutCubic
                    }
                }

                width: dockWindow.vertical ? (isDivider ? dockWindow.baseIconSize : animatedSize) : animatedSize
                height: dockWindow.vertical ? animatedSize : (isDivider ? dockWindow.baseIconSize : animatedSize)

                // Edge alignment via x/y (safe inside Row and Column)
                x: dockWindow.vertical
                    ? (dockWindow.dockPosition === "left" ? 0 : (iconColumn.width - width))
                    : 0
                y: dockWindow.vertical
                    ? 0
                    : (iconRow.height - height)

                // Divider
                Rectangle {
                    visible: slot.isDivider
                    anchors.centerIn: parent
                    width: dockWindow.vertical ? dockWindow.baseIconSize - 12 : 1
                    height: dockWindow.vertical ? 1 : dockWindow.baseIconSize - 12
                    color: Theme.outline_variant
                }

                // Floating tooltip & multi-window preview list positioned via x/y
                Rectangle {
                    id: tipCard
                    readonly property var slotWins: (!slot.isDivider && slot.modelData && Array.isArray(slot.modelData.windows)) ? slot.modelData.windows : []
                    readonly property bool showWinList: slotWins.length > 0
                    visible: Config.dockShowTooltips && slot.isHovered && dockWindow.draggingIndex < 0 && !slot.isDivider
                    width: showWinList ? Math.max(tipText.implicitWidth + 16, Math.min(220, tipWinCol.implicitWidth + 16)) : (tipText.implicitWidth + 14)
                    height: showWinList ? (tipCol.implicitHeight + 10) : 22
                    x: dockWindow.vertical
                        ? (dockWindow.dockPosition === "left" ? (slot.width + 8) : -(width + 8))
                        : Math.round((slot.width - width) / 2)
                    y: dockWindow.vertical
                        ? Math.round((slot.height - height) / 2)
                        : -(height + 8)
                    radius: Theme.cardRadius
                    color: Theme.surfaceContainer
                    border.width: Theme.popupBorderWidth
                    border.color: Theme.popupBorderColor
                    z: 30

                    Column {
                        id: tipCol
                        anchors.centerIn: parent
                        width: parent.width - 12
                        spacing: 3

                        Text {
                            id: tipText
                            anchors.horizontalCenter: tipCard.showWinList ? undefined : parent.horizontalCenter
                            width: tipCard.showWinList ? parent.width : implicitWidth
                            elide: Text.ElideRight
                            text: {
                                if (slot.isDivider) return "";
                                const winCount = tipCard.slotWins.length;
                                return winCount > 1 ? (slot.modelData.name + " (" + winCount + ")") : slot.modelData.name;
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: tipCard.showWinList
                            color: Theme.foreground
                        }

                        Rectangle {
                            visible: tipCard.showWinList
                            width: parent.width
                            height: 1
                            color: Theme.outline_variant
                        }

                        Column {
                            id: tipWinCol
                            visible: tipCard.showWinList
                            width: parent.width
                            spacing: 2

                            Repeater {
                                model: tipCard.slotWins.slice(0, 4)
                                delegate: Row {
                                    required property var modelData
                                    width: tipWinCol.width
                                    spacing: 5

                                    Text {
                                        text: (modelData && modelData.workspace && modelData.workspace.id) ? ("[" + modelData.workspace.id + "]") : "[·]"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(8)
                                        font.bold: true
                                        color: Theme.primary
                                    }

                                    Text {
                                        width: Math.max(40, parent.width - 28)
                                        elide: Text.ElideRight
                                        text: String(modelData && (modelData.title || modelData.class) || "Window")
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(9)
                                        color: Theme.on_surface_variant
                                    }
                                }
                            }
                        }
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
                    radius: Theme.shapeFull
                    color: Theme.primary
                    z: 20
                }

                // Themed icon tile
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
                    border.width: Theme.popupBorderWidth
                    border.color: slot.modelData.focused ? Theme.primary : Theme.outline_variant
                    opacity: (dockWindow.draggingIndex === slot.modelData.pinnedIndex
                            && dockWindow.draggingKind === slot.modelData.kind)
                        ? 0.55 : 1.0

                    readonly property bool isEdgeToEdgeThumb: !slot.isDivider
                        && slot.modelData.kind === "file"
                        && !dockWindow.isFolderPath(slot.modelData.path)
                        && (dockWindow.isImageFile(slot.modelData.path)
                            || !!(dockWindow.fileThumbCache && dockWindow.fileThumbCache[slot.modelData.path]))

                    Rectangle {
                        id: thumbMask
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: Math.max(0, iconTile.radius - 1)
                        visible: false
                        layer.enabled: iconTile.isEdgeToEdgeThumb && !dockWindow.softwareRendering
                    }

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

                    Image {
                        id: thumbSourceImg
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

                // Active / running indicator (dot for running, pill for focused)
                Rectangle {
                    readonly property bool isRunning: !slot.isDivider && !!slot.modelData.running
                    readonly property bool isFocused: !slot.isDivider && !!slot.modelData.focused
                    readonly property bool multiWin: isRunning && slot.modelData.windows && slot.modelData.windows.length > 1
                    visible: isRunning
                    x: dockWindow.vertical
                        ? (dockWindow.dockPosition === "left" ? -4 : parent.width + 1)
                        : Math.round((parent.width - width) / 2)
                    y: dockWindow.vertical ? Math.round((parent.height - height) / 2) : parent.height + 1
                    width: dockWindow.vertical
                        ? 2
                        : (isFocused ? (dockWindow.edgeToEdge ? 14 : 12) : (multiWin ? 8 : 5))
                    height: dockWindow.vertical
                        ? (isFocused ? 16 : (multiWin ? 10 : 5))
                        : (Theme.expressive ? 3 : 2)
                    radius: Theme.shapeFull
                    color: isFocused ? Theme.primary : Theme.alpha(Theme.foreground, 0.65)
                    Behavior on width { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
                    Behavior on height { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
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

                    onCanceled: {
                        if (didDrag) {
                            didDrag = false;
                            dockWindow.draggingKind = "";
                            dockWindow.draggingIndex = -1;
                            dockWindow.dragTargetIndex = -1;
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

        // Horizontal icon strip (Bottom dock)
        Row {
            id: iconRow
            visible: !dockWindow.vertical
            height: dockWindow.edgeToEdge ? dockWindow.baseIconSize : dockWindow.maxIconSize
            x: {
                if (!dockWindow.edgeToEdge) return 8;
                if (dockWindow.dockAlignment === "left") return 10;
                if (dockWindow.dockAlignment === "right") return Math.max(10, dockPill.width - implicitWidth - 10);
                return Math.round((dockPill.width - implicitWidth) / 2);
            }
            y: dockPill.height - height - (dockWindow.edgeToEdge ? 7 : 6)
            spacing: dockWindow.edgeToEdge ? 6 : 4

            Repeater {
                model: dockWindow.vertical ? null : dockModel
                delegate: dockItemComponent
            }
        }

        // Vertical icon strip (Left / Right dock)
        Column {
            id: iconColumn
            visible: dockWindow.vertical
            width: dockWindow.edgeToEdge ? dockWindow.baseIconSize : dockWindow.maxIconSize
            x: dockWindow.dockPosition === "left"
                ? (dockWindow.edgeToEdge ? 7 : 6)
                : (dockPill.width - width - (dockWindow.edgeToEdge ? 7 : 6))
            y: {
                if (!dockWindow.edgeToEdge) return 8;
                if (dockWindow.dockAlignment === "left") return 10;
                if (dockWindow.dockAlignment === "right") return Math.max(10, dockPill.height - implicitHeight - 10);
                return Math.round((dockPill.height - implicitHeight) / 2);
            }
            spacing: dockWindow.edgeToEdge ? 6 : 4

            Repeater {
                model: dockWindow.vertical ? dockModel : null
                delegate: dockItemComponent
            }
        }
    }

    // Right-click app context menu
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
            margins.left: {
                if (dockWindow.vertical) {
                    return (dockWindow.dockPosition === "left")
                        ? (dockWindow.windowOffset + dockWindow.dockThickness + 8)
                        : 0;
                }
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
                const minY = dockWindow.barTopClearance + 8;
                const maxY = Math.max(minY, sh - h - 8);
                return Math.round(Math.max(minY, Math.min(maxY, dockWindow.contextMenuY + dockWindow.barTopClearance - h / 2)));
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
                    color: Theme.surfaceContainer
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
