import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import ".."

PanelWindow {
    id: dockWindow

    required property var modelData
    screen: modelData

    anchors {
        bottom: true
        left: true
        right: true
    }
    margins.bottom: 0

    // Tall enough to fit magnified icons + floating label without clipping
    implicitHeight: 112
    color: "transparent"

    // Exact bottom offset: prefer live tiled window bottom gap, fallback to Hyprland gaps_out
    property int hyprBottomGap: Math.max(6, Config.floatSnapGap)
    readonly property int measuredWindowGap: {
        const _r = dockWindow._hyprRev;
        const list = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : [];
        const wsId = dockWindow.activeWsId;
        const monH = dockWindow.screen ? dockWindow.screen.height : 0;
        if (monH <= 0) return -1;
        let best = -1;
        for (let i = 0; i < list.length; i++) {
            const tl = list[i];
            const ipc = tl ? tl.lastIpcObject : null;
            if (!ipc || ipc.floating || ipc.fullscreen) continue;
            if (wsId > 0 && ipc.workspace && Number(ipc.workspace.id) !== wsId) continue;
            if (ipc.at && ipc.size) {
                const gap = Math.round(monH - (Number(ipc.at[1]) + Number(ipc.size[1])));
                if (gap >= 0 && gap <= 48 && (best < 0 || gap < best)) best = gap;
            }
        }
        return best;
    }
    readonly property int windowOffset: measuredWindowGap >= 0 ? measuredWindowGap : hyprBottomGap

    Process {
        id: gapsProc
        command: ["sh", "-c", "hyprctl getoption general:gaps_out -j 2>/dev/null || echo '{}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(text);
                    const raw = (typeof obj.custom === "string" && obj.custom.trim().length > 0)
                        ? obj.custom
                        : (typeof obj.str === "string" ? obj.str : "");
                    if (raw.trim().length > 0) {
                        const parts = raw.trim().split(/\s+/).map(Number).filter(n => !isNaN(n));
                        if (parts.length >= 3) dockWindow.hyprBottomGap = parts[2];
                        else if (parts.length >= 1) dockWindow.hyprBottomGap = parts[0];
                    } else if (obj && typeof obj.int === "number" && obj.int >= 0) {
                        dockWindow.hyprBottomGap = obj.int;
                    }
                } catch (e) {}
            }
        }
    }
    Component.onCompleted: {
        gapsProc.running = true;
        refreshFileThumbs();
        fsProc.running = true;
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
            if (n === "configreloaded" && !gapsProc.running) gapsProc.running = true;
            if (n === "fullscreen" || n === "openwindow" || n === "closewindow" || n === "movewindow"
                || n === "workspace" || n === "workspacev2" || n === "activewindow" || n === "changefloatingmode") {
                Hyprland.refreshToplevels();
                if (!fsProc.running) fsProc.running = true;
                dockWindow._hyprRev++;
            }
        }
    }

    // True when a fullscreen, tiled, or overlapping window occupies the active workspace
    readonly property bool hasBlockingWindow: {
        const _r = dockWindow._hyprRev;
        if (dockWindow.activeWsFullscreen) return true;
        const list = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : [];
        const wsId = dockWindow.activeWsId;
        const monName = dockWindow.screen ? dockWindow.screen.name : "";
        const monH = dockWindow.screen ? dockWindow.screen.height : 1080;
        const dockTopY = monH - (dockWindow.baseIconSize + 14 + dockWindow.windowOffset);
        for (let i = 0; i < list.length; i++) {
            const tl = list[i];
            const ipc = tl ? tl.lastIpcObject : null;
            if (!ipc) continue;
            const onWs = (wsId > 0 && ipc.workspace && Number(ipc.workspace.id) === wsId)
                || (wsId <= 0 && monName && tl.monitor && tl.monitor.name === monName);
            if (!onWs) continue;
            const fs = ipc.fullscreen === true || Number(ipc.fullscreen || 0) > 0;
            if (fs || !ipc.floating) return true;
            if (ipc.at && ipc.size && (Number(ipc.at[1]) + Number(ipc.size[1])) > dockTopY) return true;
        }
        return false;
    }

    readonly property bool autoHideActive: Config.dockAutoHide || dockWindow.hasBlockingWindow

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: autoHideActive ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.namespace: "quickshell-dock"

    mask: Region { item: dockHitbox }

    // Tuning constants
    readonly property int baseIconSize: 40
    readonly property int maxIconSize: 58
    readonly property real magnifyRadius: 110
    readonly property bool pointerInside: hoverSensor.hovered
    readonly property real pointerX: hoverSensor.hovered ? hoverSensor.point.position.x : -1

    property bool dockShown: !autoHideActive

    onAutoHideActiveChanged: {
        if (autoHideActive) {
            if (!pointerInside) dockShown = false;
        } else {
            hideTimer.stop();
            dockShown = true;
        }
    }

    Timer {
        id: hideTimer
        interval: 350
        repeat: false
        onTriggered: if (dockWindow.autoHideActive && !dockWindow.pointerInside) dockWindow.dockShown = false
    }

    // ---- File thumbnail generation (PDFs & videos -> /tmp/qs-dock-thumbs) ----
    property var fileThumbCache: ({})
    property int _thumbRev: 0

    Process {
        id: thumbProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split("\n");
                const next = Object.assign({}, dockWindow.fileThumbCache || {});
                let changed = false;
                for (let i = 0; i < lines.length; i++) {
                    const idx = lines[i].indexOf("\t");
                    if (idx <= 0) continue;
                    const src = lines[i].slice(0, idx);
                    const out = lines[i].slice(idx + 1).trim();
                    if (out.length > 0 && next[src] !== ("file://" + out)) {
                        next[src] = "file://" + out;
                        changed = true;
                    }
                }
                if (changed) {
                    dockWindow.fileThumbCache = next;
                    dockWindow._thumbRev++;
                }
            }
        }
    }

    function refreshFileThumbs() {
        const files = Config.dockPinnedFiles || [];
        const targets = [];
        for (let i = 0; i < files.length; i++) {
            const p = String(files[i] || "").trim();
            if (!p || isFolderPath(p) || isImageFile(p)) continue;
            if (dockWindow.fileThumbCache && dockWindow.fileThumbCache[p]) continue;
            if (/\.pdf$/i.test(p) || /\.(mp4|mkv|webm|mov)$/i.test(p)) targets.push(p);
        }
        if (targets.length === 0 || thumbProc.running) return;
        const script = [
            "mkdir -p /tmp/qs-dock-thumbs",
            "for f in \"$@\"; do",
            "  [ -f \"$f\" ] || continue",
            "  h=$(printf '%s' \"$f\" | md5sum | awk '{print $1}')",
            "  out=\"/tmp/qs-dock-thumbs/$h.png\"",
            "  if [ ! -s \"$out\" ]; then",
            "    case \"${f,,}\" in",
            "      *.pdf) command -v pdftoppm >/dev/null 2>&1 && pdftoppm -png -singlefile -f 1 -l 1 -scale-to 128 \"$f\" \"/tmp/qs-dock-thumbs/$h\" 2>/dev/null ;;",
            "      *.mp4|*.mkv|*.webm|*.mov) command -v ffmpegthumbnailer >/dev/null 2>&1 && ffmpegthumbnailer -i \"$f\" -o \"$out\" -s 128 2>/dev/null ;;",
            "    esac",
            "  fi",
            "  [ -s \"$out\" ] && printf '%s\\t%s\\n' \"$f\" \"$out\"",
            "done"
        ].join("\n");
        thumbProc.command = ["sh", "-c", script, "_"].concat(targets);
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
        if (lower.endsWith(".pdf")) return firstThemeIcon(["application-pdf", "x-office-document", "text-x-generic"]);
        if (/\.(mp4|mkv|webm|mov)$/.test(lower)) return firstThemeIcon(["video-x-generic", "media-playback-start"]);
        if (/\.(mp3|flac|ogg|wav)$/.test(lower)) return firstThemeIcon(["audio-x-generic"]);
        if (/\.(zip|tar|gz|xz|zst|7z)$/.test(lower)) return firstThemeIcon(["package-x-generic", "application-x-archive"]);
        if (/\.(csv|xls|xlsx|ods)$/.test(lower)) return firstThemeIcon(["x-office-spreadsheet", "text-x-generic"]);
        return firstThemeIcon(["x-office-document", "text-x-generic", "application-x-generic"]);
    }

    function resolveFileFallbackGlyph(path) {
        const lower = String(path || "").toLowerCase();
        if (isFolderPath(path)) return "folder";
        if (lower.endsWith(".pdf")) return "picture_as_pdf";
        if (isImageFile(lower)) return "image";
        if (/\.(mp4|mkv|webm|mov)$/.test(lower)) return "movie";
        if (/\.(mp3|flac|ogg|wav)$/.test(lower)) return "audio_file";
        if (/\.(zip|tar|gz|xz|zst|7z)$/.test(lower)) return "folder_zip";
        if (/\.(csv|xls|xlsx|ods)$/.test(lower)) return "table_chart";
        return "description";
    }

    function togglePinApp(appId) {
        const targetKey = canonicalKey(appId, resolveEntry(appId));
        if (!targetKey) return;
        const cur = (Config.dockPinnedApps || []).slice();
        const idx = cur.findIndex(x => canonicalKey(x, resolveEntry(x)) === targetKey);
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

    // Group running Hyprland windows by canonical app key
    readonly property var runningByApp: {
        const _r = dockWindow._hyprRev;
        const map = {};
        const list = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : [];
        const focusedAddr = Hyprland.activeToplevel ? Hyprland.activeToplevel.address : "";
        for (let i = 0; i < list.length; i++) {
            const tl = list[i];
            if (!tl || !tl.lastIpcObject) continue;
            const cls = tl.lastIpcObject.class || tl.lastIpcObject.initialClass || "";
            const entry = resolveEntry(cls);
            const key = canonicalKey(cls, entry);
            if (!key) continue;
            if (!map[key]) map[key] = { cls: cls, entry: entry, windows: [], focused: false };
            map[key].windows.push(tl);
            if (tl.address === focusedAddr) map[key].focused = true;
        }
        return map;
    }

    // Combined list: pinned apps -> unpinned running apps -> pinned files/documents
    readonly property var dockItems: {
        const _tr = dockWindow._thumbRev;
        const pinned = Config.dockPinnedApps || [];
        const files = Config.dockPinnedFiles || [];
        const running = dockWindow.runningByApp;
        const seen = {};
        const out = [];

        for (let i = 0; i < pinned.length; i++) {
            const raw = String(pinned[i] || "").trim();
            const entry = resolveEntry(raw);
            const key = canonicalKey(raw, entry);
            if (!key || seen[key]) continue;
            seen[key] = true;
            const run = running[key] || null;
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
                pinned: true
            });
        }

        const extra = [];
        const runKeys = Object.keys(running);
        for (let i = 0; i < runKeys.length; i++) {
            const key = runKeys[i];
            if (seen[key]) continue;
            const run = running[key];
            const entry = run.entry || resolveEntry(run.cls);
            extra.push({
                kind: "app",
                key: key,
                appId: run.cls,
                name: entry ? entry.name : run.cls,
                entry: entry,
                icon: resolveIcon(run.cls, entry),
                running: true,
                focused: run.focused,
                windows: run.windows,
                pinned: false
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
                    pinned: true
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
                if (typeof target.activate === "function") {
                    target.activate();
                    return;
                }
                if (target.address) {
                    const addr = String(target.address).replace(/^0x/i, "");
                    Quickshell.execDetached(["hyprctl", "dispatch", "focuswindow", "address:0x" + addr]);
                    return;
                }
            }
        }
        launchApp(item);
    }

    // Input mask region: either the dock pill or a full-width 4px bottom reveal edge
    Item {
        id: dockHitbox
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: dockWindow.dockShown ? (dockPill.width + 16) : parent.width
        height: dockWindow.dockShown ? dockWindow.height : 4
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

    // Dock pill surface
    Rectangle {
        id: dockPill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: dockWindow.dockShown ? dockWindow.windowOffset : -(height + dockWindow.windowOffset + 16)
        width: iconRow.implicitWidth + 16
        height: dockWindow.baseIconSize + 14
        radius: Theme.isBrutalist ? 0 : Theme.popupRadius
        color: Theme.alpha(Theme.surface, 0.90)
        border.width: dropArea.containsDrag ? 2 : Theme.popupBorderWidth
        border.color: dropArea.containsDrag ? Theme.primary : Theme.popupBorderColor
        opacity: dockWindow.dockShown ? 1.0 : 0.0

        Behavior on anchors.bottomMargin { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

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

        Row {
            id: iconRow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            spacing: 4

            Repeater {
                model: dockWindow.dockItems

                delegate: Item {
                    id: slot
                    required property var modelData
                    readonly property bool isDivider: modelData.kind === "divider"

                    // Cosine magnification driven by dockWindow.pointerX
                    readonly property real centerXInHitbox: {
                        const _px = dockWindow.pointerX;
                        const pt = slot.mapToItem(dockHitbox, dockWindow.baseIconSize * 0.5, 0);
                        return pt.x;
                    }
                    readonly property real targetSize: {
                        if (isDivider) return 10;
                        if (!dockWindow.pointerInside || dockWindow.pointerX < 0) return dockWindow.baseIconSize;
                        const dist = Math.abs(dockWindow.pointerX - centerXInHitbox);
                        if (dist >= dockWindow.magnifyRadius) return dockWindow.baseIconSize;
                        const t = Math.cos((dist / dockWindow.magnifyRadius) * (Math.PI * 0.5));
                        return Math.round(dockWindow.baseIconSize + (dockWindow.maxIconSize - dockWindow.baseIconSize) * t);
                    }
                    readonly property bool isHovered: !isDivider
                        && dockWindow.pointerInside
                        && Math.abs(dockWindow.pointerX - centerXInHitbox) < (width * 0.52)

                    width: animatedSize
                    height: isDivider ? dockWindow.baseIconSize : animatedSize
                    anchors.bottom: parent.bottom

                    property real animatedSize: targetSize
                    Behavior on animatedSize { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                    // Vertical divider
                    Rectangle {
                        visible: slot.isDivider
                        anchors.centerIn: parent
                        width: 1
                        height: dockWindow.baseIconSize - 12
                        color: Theme.outline_variant
                    }

                    // Floating name tooltip above hovered icon
                    Rectangle {
                        visible: slot.isHovered
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.top
                        anchors.bottomMargin: 8
                        width: tipText.implicitWidth + 14
                        height: 22
                        radius: Theme.isBrutalist ? 0 : 6
                        color: Theme.alpha(Theme.surface, 0.96)
                        border.width: 1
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

                    // Icon / real thumbnail
                    Image {
                        id: slotIconImg
                        visible: !slot.isDivider && status === Image.Ready
                        anchors.centerIn: parent
                        width: parent.width - 4
                        height: parent.height - 4
                        source: slot.isDivider ? "" : slot.modelData.icon
                        sourceSize: Qt.size(dockWindow.maxIconSize * 2, dockWindow.maxIconSize * 2)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        asynchronous: true
                    }

                    // Fallback icon (M3Icon for files/folders, monogram for apps)
                    Rectangle {
                        visible: !slot.isDivider && !slotIconImg.visible
                        anchors.centerIn: parent
                        width: parent.width - 6
                        height: parent.height - 6
                        radius: Theme.isBrutalist ? 0 : 8
                        color: Theme.alpha(Theme.primary, 0.18)
                        border.width: 1
                        border.color: Theme.alpha(Theme.primary, 0.45)

                        M3Icon {
                            visible: !slot.isDivider && slot.modelData.kind === "file"
                            anchors.centerIn: parent
                            icon: (!slot.isDivider && slot.modelData.fallbackGlyph) ? slot.modelData.fallbackGlyph : "description"
                            size: Math.round(parent.width * 0.56)
                            color: Theme.primary
                        }

                        Text {
                            visible: !slot.isDivider && slot.modelData.kind !== "file"
                            anchors.centerIn: parent
                            text: slot.isDivider ? "" : slot.modelData.name.charAt(0).toUpperCase()
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(parent.width * 0.42)
                            font.bold: true
                            color: Theme.primary
                        }
                    }

                    // Running / focused indicator
                    Rectangle {
                        visible: !slot.isDivider && slot.modelData.running
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.bottom
                        anchors.topMargin: 1
                        width: slot.modelData.focused ? 10 : 4
                        height: 3
                        radius: Theme.isBrutalist ? 0 : 2
                        color: slot.modelData.focused ? Theme.primary : Theme.on_surface_variant
                        Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }

                    MouseArea {
                        enabled: !slot.isDivider
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        onClicked: (mouse) => {
                            if (mouse.button === Qt.RightButton) {
                                if (slot.modelData.kind === "file") dockWindow.removePinnedFile(slot.modelData.path);
                                else dockWindow.togglePinApp(slot.modelData.appId);
                            } else if (mouse.button === Qt.MiddleButton) {
                                dockWindow.launchApp(slot.modelData);
                            } else {
                                dockWindow.activateItem(slot.modelData);
                            }
                        }
                    }
                }
            }
        }
    }
}
