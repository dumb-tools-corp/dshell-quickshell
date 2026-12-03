import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import "LauncherHelpers.js" as Helpers
import ".."

// Launcher: apps, dsearch HTTP/SSE lexical/OCR/web/calendar/RAG search, modular preview pane, clipboard, emoji, calculator, unit conversion, configurable !bangs, and dmenu IPC.
//
//   quickshell ipc call launcher toggle <all|files|clipboard|emoji|hidden>
//   quickshell ipc call launcher dmenu "" "" ""
//
// Sigils in All mode:
//   "/" files   ";" clipboard   "'" emoji   ">" shell   "=" calc   "!" bangs (!ask, !ocr, !web, !cal, !sh, !sl, !yt...)
PanelWindow {
    id: root

    // ------------------------------------------------------------------ config
    property string searchUrl: "https://duckduckgo.com/?q="
    property string terminal: Config.terminalCmd || "ghostty"

    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string stateDir: homeDir + "/.local/state/quickshell-launcher"
    readonly property string dsearchStateDir: homeDir + "/.local/state/dsearch"
    readonly property string fileCachePath: dsearchStateDir + "/file-index.txt"
    readonly property string bangConfigPath: homeDir + "/.config/quickshell/data/bangs.json"
    readonly property string dsearchBin: "dsearch"
    // Open-at-match commands. Placeholders: {file} {page} {line} {find}. Empty pdfViewerCmd = auto-detect
    // (zathura, okular, evince, mupdf, then xdg-open).
    property var pdfViewerCmd: []
    property var editorCmd: ["nvim", "+{line}", "{file}"]
    property bool editorInTerminal: true

    readonly property var modeOrder: ["all", "files", "clipboard", "emoji", "snippets", "wallpapers", "widgets"]
    readonly property var modeMeta: ({
        widgetdata: { label: "Widget Data", shortLabel: "Data",    sigil: "",  glyph: "󰆼", hint: "Filter widget data (↑/↓ navigate, ↵ JSON, Del clear)…" },
        hidden:     { label: "Hidden",     shortLabel: "Hidden",   sigil: "",  glyph: "󰈉", hint: "Hidden applications (Ctrl+B to unhide)…" },
        dmenu:      { label: "Select",     shortLabel: "Select",   sigil: "",  glyph: "󰘳", hint: "Filter options…" }
    })
    // typed as the very first character in "All" mode to jump to a mode
    readonly property var sigils: ({ "/": "files", ";": "clipboard", "'": "emoji", ",": "snippets" })
    readonly property var bangConfig: bangCalc.bangConfig

    readonly property var sysCommands: [
        { id: "powermenu", title: "Power / Session Menu",              kw: "power session menu shutdown reboot sleep lock logout", glyph: "󰐥", cmd: ["quickshell", "ipc", "call", "powermenu", "toggle"] },
        { id: "lock",      title: "Lock Screen",                       kw: "lock hyprlock screen",                        glyph: "󰌾", cmd: ["quickshell", "ipc", "call", "lockscreen", "lock"] },
        { id: "sleep",     title: "Sleep",                             kw: "suspend sleep",                               glyph: "󰒲", cmd: ["systemctl", "suspend"] },
        { id: "logout",    title: "Log Out",                           kw: "logout sign out exit",                        glyph: "󰍃", confirm: true, cmd: ["sh", "-c", "if [ -n \"$XDG_SESSION_ID\" ]; then loginctl terminate-session \"$XDG_SESSION_ID\"; else hyprctl dispatch exit; fi"] },
        { id: "reboot",    title: "Restart",                           kw: "reboot restart",                              glyph: "󰜉", confirm: true, cmd: ["systemctl", "reboot"] },
        { id: "poweroff",  title: "Shut Down",                         kw: "poweroff shutdown power off",                 glyph: "󰐥", confirm: true, cmd: ["systemctl", "poweroff"] },
        { id: "theme",     title: "Toggle Theme",                      kw: "theme dark light mode",                       glyph: "󰏘", fn: () => Theme.toggleMode() },
        { id: "wall",      title: "Choose Wallpaper",                  kw: "wallpaper background picker",                 glyph: "󰸉", mode: "wallpapers" },
        { id: "widgets",   title: "Desktop Widgets",                   kw: "widgets desktop customize settings",          glyph: "󰕮", mode: "widgets" },
        { id: "wdata",     title: "Widget Data",                       kw: "widget data inspector json notes todos habits", glyph: "󰆼", mode: "widgetdata" },
        { id: "caf",       title: "Toggle Caffeine",                   kw: "caffeine awake idle inhibit",                 glyph: "󰅶", fn: () => Caffeine.toggle() },
        { id: "shot",      title: "Capture Screenshot (Region / Window)", kw: "screenshot snip capture region window",    glyph: "󰄀", cmd: ["quickshell", "ipc", "call", "capture", "toggle", "smart"] },
        { id: "fullshot",  title: "Capture Fullscreen (Ctrl+A)",          kw: "fullscreen screenshot capture monitor all", glyph: "󰍹", cmd: ["quickshell", "ipc", "call", "capture", "fullscreen"] },
        { id: "scroll",    title: "Capture Scrolling Screenshot",         kw: "scroll screenshot long page stitch capture", glyph: "󰹑", cmd: ["quickshell", "ipc", "call", "capture", "scroll"] },
        { id: "record",    title: "Record Screen (MP4)",                  kw: "record video screen mp4 wf-recorder",      glyph: "󰑋", cmd: ["quickshell", "ipc", "call", "capture", "record"] },
        { id: "color",     title: "Screen Color Picker (Eyedropper)",     kw: "color picker eyedropper hex rgb oklch swatch", glyph: "󰈊", cmd: ["quickshell", "ipc", "call", "capture", "colorpicker"] },
        { id: "mode-foc",  title: "Toggle Focus Mode",                    kw: "focus mode dnd pomodoro work",             glyph: "󰔟", cmd: ["quickshell", "ipc", "call", "mode", "toggle", "focus"] },
        { id: "mode-pre",  title: "Toggle Presentation Mode",             kw: "presentation screen share dnd caffeine",   glyph: "󰐨", cmd: ["quickshell", "ipc", "call", "mode", "toggle", "presentation"] },
        { id: "mode-ngt",  title: "Toggle Night Mode",                    kw: "night mode dark warm light dnd",           glyph: "󰖔", cmd: ["quickshell", "ipc", "call", "mode", "toggle", "night"] },
        { id: "sys-settings", title: "General & System Settings",          kw: "settings system general hyprland gaps blur input appearance bar omasettings preferences directories", glyph: "󰒓", cmd: ["quickshell", "ipc", "call", "settings", "openSection", "overview"] },
        { id: "search-cfg", title: "Launcher & Search Settings",           kw: "dsearch settings filetypes extensions exclude filter bar theme", glyph: "󰒓", cmd: ["quickshell", "ipc", "call", "settings", "openSection", "launcher"] },
        { id: "wifi",      title: "Wi-Fi Panel",                          kw: "wifi wi-fi network internet",              glyph: "󰖩", cmd: ["quickshell", "ipc", "call", "popup", "toggle", "wifi"] },
        { id: "bluetooth", title: "Bluetooth Panel",                      kw: "bluetooth devices pair",                   glyph: "󰂯", cmd: ["quickshell", "ipc", "call", "popup", "toggle", "bluetooth"] },
        { id: "reidx",     title: "Refresh File & Vector Index",       kw: "reindex refresh files vector fts5 cache",       glyph: "󰑓", keepOpen: true, fn: () => root.rebuildFileCache(true) },
        { id: "reidx-img", title: "Index Images (Rust OCR + Vision)", kw: "reindex images ocr vision captions photos", glyph: "󰋩", keepOpen: true, fn: () => root.rebuildImageIndex() },
        { id: "semantic", title: "Build Semantic & Visual Index", kw: "semantic vector embeddings minilm clip visual search", glyph: "󰍉", keepOpen: true, fn: () => root.buildSemanticIndex() },
        { id: "semantic-off", title: "Disable Semantic & Visual Search", kw: "disable semantic vector embeddings visual search", glyph: "󰍉", keepOpen: true, fn: () => root.disableSemanticSearch() },
        { id: "m-hidden",  title: "Show Hidden Apps",                  kw: "hidden unhide apps invisible",                glyph: "󰈉", mode: "hidden" },
        { id: "m-files",   title: "Search Files",                      kw: "files find search vector content",            glyph: "󰈔", mode: "files" },
        { id: "m-clip",    title: "Clipboard History",                 kw: "clipboard history paste copy",             glyph: "󰅌", mode: "clipboard" },
        { id: "m-emoji",   title: "Emoji Picker",                      kw: "emoji emoticon smiley",                       glyph: "󰞅", mode: "emoji" }
    ]

    // ------------------------------------------------------------------ state
    property bool open: false
    property string mode: "all"
    property string query: ""
    property int selected: 0
    property string previousWindowAddress: ""
    property string previousWindowClass: ""
    property var openWindows: []
    property string pendingPasteText: ""
    property int presentGeneration: 0
    property bool actionsOpen: false
    property string lastNonWidgetDataMode: "all"
    property bool widgetDataCtxOpen: false
    property string widgetDataCtxTitle: ""
    property var widgetDataCtxActions: []
    property int widgetDataCtxIndex: 0
    property bool snippetEditorOpen: false
    property int actionIndex: 0
    property string confirmKey: ""
    property int gridCols: 12
    property int wallGridCols: 3
    property var wallpaperData: []
    property string activeWallpaperPath: ""
    property string wallpaperTargetMonitor: ""
    property bool wallpaperLoading: false
    property bool wallpaperSearchActive: false

    property var targetScreen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    property var store: ({ apps: ({}), usage: ({}), emoji: [], hidden: [], pinned: [], pinnedClips: [] })
    readonly property var emojiData: emojiSnippet.emojiData
    readonly property var clipLines: clipboardProvider.lines

    // Cached file index + dsearch HTTP/SSE provider state
    property var cachedFiles: []
    property double fileCacheTime: 0
    property bool fileIndexing: false
    property bool imageIndexing: false
    property bool semanticSearchEnabled: dsearch.semanticSearchEnabled
    property string answerModel: dsearch.answerModel
    property bool semanticSetupRunning: false
    readonly property bool busy: fileIndexing || imageIndexing || semanticSetupRunning || wallpaperLoading || dsearch.ragStreaming || storeSaveProc.running || pasteTimer.running || emojiSnippet.saving
    property int providerRevision: 0

    DsearchProvider {
        id: dsearch
        onSearchUpdated: root.providerRevision++
        onRagUpdated: {
            root.providerRevision++;
            if (root.isRagBangActive()) {
                root.previewData = ({
                    kind: "rag",
                    key: "rag:" + dsearch.ragQuery,
                    status: dsearch.ragStatus,
                    answer: dsearch.ragAnswer,
                    sources: dsearch.ragSources,
                    error: dsearch.ragError
                });
            }
        }
    }

    ClipboardProvider {
        id: clipboardProvider
        onUpdated: root.providerRevision++
        onCleared: {
            root.previewData = ({ kind: "none", key: "" });
            root.selected = 0;
        }
    }

    EmojiSnippetProvider {
        id: emojiSnippet
        onUpdated: root.providerRevision++
    }

    BangCalcProvider {
        id: bangCalc
        onUpdated: root.providerRevision++
    }

    // Universal dmenu state
    property var dmenuLines: []
    property string dmenuPrompt: "Select…"
    property string dmenuOutPath: ""

    property var previewData: ({ kind: "none", key: "" })
    property int previewSeq: 0
    property string observedIndexRevision: ""
    property bool indexRevisionCheckRunning: false

    screen: targetScreen
    visible: (open || card.opacity > 0.01) && !ShellState.nativePickerActive
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-launcher"
    WlrLayershell.keyboardFocus: (open && !ShellState.nativePickerActive) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // ------------------------------------------------------------------ process helper
    Component {
        id: capComp
        Process {
            id: cap
            property var cb: null
            property string outText: ""
            property string errText: ""
            property int exitCodeVal: 0
            property bool outDone: false
            property bool errDone: false
            property bool exitedDone: false
            property bool cbFired: false

            function maybeFinish() {
                if (cbFired || !exitedDone || !outDone || !errDone) return;
                cbFired = true;
                if (cap.cb) cap.cb(outText, exitCodeVal, errText);
                cap.destroy(500);
            }

            property Timer finishFallbackTimer: Timer {
                id: finishFallback
                interval: 300
                repeat: false
                onTriggered: {
                    cap.outDone = true;
                    cap.errDone = true;
                    cap.maybeFinish();
                }
            }

            stdout: StdioCollector {
                onStreamFinished: {
                    cap.outText = text;
                    cap.outDone = true;
                    cap.maybeFinish();
                }
            }
            stderr: StdioCollector {
                onStreamFinished: {
                    cap.errText = text;
                    if (text && text.trim().length > 0) {
                        console.warn("launcher process stderr:", text.trim());
                    }
                    cap.errDone = true;
                    cap.maybeFinish();
                }
            }
            onExited: (code) => {
                cap.exitCodeVal = code;
                cap.exitedDone = true;
                cap.maybeFinish();
                if (!cap.cbFired) finishFallback.start();
            }
        }
    }

    function runCapture(cmd, cb) {
        return capComp.createObject(root, { command: cmd, cb: cb, running: true });
    }

    function sh(script, args) {
        Quickshell.execDetached(["sh", "-c", script, "_"].concat(args || []));
    }

    function terminalBaseName() {
        const raw = String(root.terminal || "ghostty").trim();
        const slash = raw.lastIndexOf("/");
        return (slash >= 0 ? raw.slice(slash + 1) : raw).toLowerCase();
    }

    function terminalExecArgs(argv) {
        const t = String(root.terminal || "ghostty").trim() || "ghostty";
        const base = terminalBaseName();
        if (base === "wezterm") return [t, "start", "--"].concat(argv);
        if (base === "kitty") return [t, "--"].concat(argv);
        return [t, "-e"].concat(argv);
    }

    function terminalDirArgs(dirPath) {
        const t = String(root.terminal || "ghostty").trim() || "ghostty";
        const base = terminalBaseName();
        const d = String(dirPath || root.homeDir);
        if (base === "ghostty") return [t, "--working-directory=" + d];
        if (base === "kitty") return [t, "--directory", d];
        if (base === "foot" || base === "alacritty") return [t, "--working-directory", d];
        if (base === "wezterm") return [t, "start", "--cwd", d];
        return ["sh", "-c", "cd \"$1\" && exec \"$2\"", "_", d, t];
    }

    // ------------------------------------------------------------------ persistence & file cache
    property bool _storeSavePending: false

    Process {
        id: storeSaveProc
        command: [
            "python3", "-c",
            "import os, tempfile\n" +
            "d = os.environ['QS_STORE_DIR']\n" +
            "os.makedirs(d, exist_ok=True)\n" +
            "fd, tmp = tempfile.mkstemp(prefix='.state.', suffix='.tmp', dir=d)\n" +
            "try:\n" +
            "    with os.fdopen(fd, 'w', encoding='utf-8') as f:\n" +
            "        f.write(os.environ['QS_STORE_JSON'])\n" +
            "    os.replace(tmp, os.path.join(d, 'state.json'))\n" +
            "except Exception:\n" +
            "    try:\n" +
            "        os.unlink(tmp)\n" +
            "    except OSError:\n" +
            "        pass\n" +
            "    raise\n"
        ]
        onExited: {
            if (root._storeSavePending) {
                root._storeSavePending = false;
                root.saveStore();
            }
        }
    }

    function loadStore() {
        runCapture(["cat", stateDir + "/state.json"], function (t) {
            try {
                const s = JSON.parse(t);
                root.store = {
                    apps: (s.apps && typeof s.apps === "object") ? s.apps : ({}),
                    usage: (s.usage && typeof s.usage === "object") ? s.usage : ({}),
                    emoji: Array.isArray(s.emoji) ? s.emoji : [],
                    hidden: Array.isArray(s.hidden) ? s.hidden : [],
                    pinned: Array.isArray(s.pinned) ? s.pinned : [],
                    pinnedClips: Array.isArray(s.pinnedClips) ? s.pinnedClips : []
                };
            } catch (e) { /* first run */ }
            root.loadDsearchConfig();
        });
    }

    // dsearch owns indexing and model preferences. Loaded via HTTP (/api/settings).
    function loadDsearchConfig() {
        dsearch.loadConfig();
    }

    function saveStore() {
        if (storeSaveProc.running) {
            root._storeSavePending = true;
            return;
        }
        storeSaveProc.environment = ({
            QS_STORE_DIR: stateDir,
            QS_STORE_JSON: JSON.stringify({
                apps: store.apps || ({}),
                usage: store.usage || ({}),
                emoji: store.emoji || [],
                hidden: store.hidden || [],
                pinned: store.pinned || [],
                pinnedClips: store.pinnedClips || []
            })
        });
        storeSaveProc.running = true;
    }

    function _updateStore(patch) {
        store = Object.assign({
            apps: store.apps || ({}),
            usage: store.usage || ({}),
            emoji: store.emoji || [],
            hidden: store.hidden || [],
            pinned: store.pinned || [],
            pinnedClips: store.pinnedClips || []
        }, patch);
        saveStore();
    }

    function frecencyBoost(key) {
        const k = String(key || "");
        if (!k) return 0;
        const map = store.usage || ({});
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
        const usage = Object.assign({}, store.usage || ({}));
        const r = usage[k] || { n: 0, t: 0 };
        usage[k] = { n: (Number(r.n) || 0) + 1, t: Date.now() };
        // Keep usage map bounded to the 400 most recent entries
        const keys = Object.keys(usage);
        if (keys.length > 400) {
            keys.sort((a, b) => (usage[b].t || 0) - (usage[a].t || 0));
            for (let i = 400; i < keys.length; i++) delete usage[keys[i]];
        }
        _updateStore({ usage: usage });
    }

    function bumpApp(id) {
        const apps = Object.assign({}, store.apps || ({}));
        const r = apps[id] || { n: 0, t: 0 };
        apps[id] = { n: r.n + 1, t: Date.now() };
        _updateStore({ apps: apps });
    }

    function bumpEmoji(g) {
        const list = [g].concat((store.emoji || []).filter(x => x !== g)).slice(0, 32);
        _updateStore({ emoji: list });
    }

    function isAppHidden(id) {
        return (store.hidden || []).indexOf(id) >= 0;
    }

    function setAppHidden(id, hide) {
        let list = (store.hidden || []).filter(x => x !== id);
        if (hide) list.push(id);
        _updateStore({ hidden: list });
    }

    function isPinned(key) {
        const list = store.pinned || [];
        return list.indexOf(String(key || "")) >= 0;
    }

    function togglePinned(key) {
        const k = String(key || "");
        if (!k) return;
        const cur = Array.isArray(store.pinned) ? store.pinned : [];
        const exists = cur.indexOf(k) >= 0;
        const next = exists ? cur.filter(x => x !== k) : cur.concat([k]);
        _updateStore({ pinned: next });
        Notify.status(exists ? "Unpinned from Launcher" : "Pinned to Launcher top");
    }

    function toggleClipboardPin(info) {
        if (!info) return;
        const cur = Array.isArray(store.pinnedClips) ? store.pinnedClips : [];
        if (info.isPinnedClip) {
            const pid = String(info.pinnedClipId || "");
            const next = cur.filter(p => p && String(p.id) !== pid);
            if (info.imagePath) {
                sh("rm -f \"$1\"", [String(info.imagePath)]);
            }
            _updateStore({ pinnedClips: next });
            root.providerRevision++;
            Notify.status("Unpinned clipboard entry");
            return;
        }
        if (info.entry) {
            clipboardProvider.captureForPin(info.entry, root.stateDir, function (pinObj) {
                const latest = Array.isArray(root.store.pinnedClips) ? root.store.pinnedClips : [];
                const deduped = latest.filter(p => p && p.title !== pinObj.title);
                root._updateStore({ pinnedClips: [pinObj].concat(deduped).slice(0, 50) });
                root.providerRevision++;
                Notify.status("Pinned clipboard entry");
            });
        }
    }

    function copyDesktopPath(id) {
        const file = id.endsWith(".desktop") ? id : (id + ".desktop");
        const script =
            "for d in \"$HOME/.local/share/applications\" " +
            "\"$HOME/.local/share/flatpak/exports/share/applications\" " +
            "\"/var/lib/flatpak/exports/share/applications\" " +
            "\"/usr/local/share/applications\" " +
            "\"/usr/share/applications\"; do " +
            "  if [ -f \"$d/$1\" ]; then printf '%s' \"$d/$1\" | wl-copy; exit 0; fi; " +
            "done; " +
            "found=$(find /usr/share/applications \"$HOME/.local/share/applications\" -name \"$1\" 2>/dev/null | head -n1); " +
            "[ -n \"$found\" ] && printf '%s' \"$found\" | wl-copy || printf '%s' \"$1\" | wl-copy";
        sh(script, [file]);
    }

    // dsearch updates index.rev after every successful sync. Keep the local filename
    // cache coherent with the daemon (zero subprocesses via FileView).
    FileView {
        id: indexRevFile
        path: root.dsearchStateDir + "/index.rev"
        watchChanges: root.open && (root.mode === "files" || root.mode === "all")
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const rev = String(text() || "").trim();
            if (!rev || rev === root.observedIndexRevision) return;
            root.observedIndexRevision = rev;
            fileCacheView.reload();
        }
    }

    FileView {
        id: fileCacheView
        path: root.fileCachePath
        printErrors: false
        onLoaded: {
            root.cachedFiles = String(text() || "").split("\n").filter(l => l.length > 0 && l.charAt(l.length - 1) !== "/");
            root.fileCacheTime = Date.now();
            if ((root.mode === "files" || root.mode === "all") && root.query.trim().length >= 2) {
                root.dispatchDsearchForQuery(root.query);
            }
        }
    }

    function ensureFileCache() {
        const now = Date.now();
        if (fileCacheTime > 0 && (now - fileCacheTime) < 600000) return;
        fileCacheView.reload();
    }

    function clearFileCache() {
        cachedFiles = [];
        fileCacheTime = 0;
        dsearch.clearSearch();
    }

    function _firstErrLine(errText, fallback) {
        const s = String(errText || "").trim();
        if (!s) return fallback;
        const ln = s.split("\n")[0].trim();
        return ln.length > 90 ? (ln.slice(0, 90) + "…") : ln;
    }

    function rebuildFileCache(force) {
        if (fileIndexing) return;
        const now = Date.now();
        if (!force && cachedFiles.length > 0 && (now - fileCacheTime) < 600000) return;

        fileIndexing = true;
        runCapture([dsearchBin, "index", "sync"], function (syncOut, exitCode, errText) {
            root.fileIndexing = false;
            if (exitCode !== 0) {
                Notify.status("Reindex failed: " + root._firstErrLine(errText, "dsearch unavailable"));
                return;
            }
            try {
                const info = JSON.parse(syncOut);
                if (info && info.image_worker_started) root.imageIndexing = true;
            } catch (e) {}
            fileCacheView.reload();
            if (force) Notify.status("File index refreshed");
        });
    }

    function rebuildImageIndex() {
        if (imageIndexing) return;
        imageIndexing = true;
        runCapture([dsearchBin, "index", "sync-images"], function (_out, exitCode, errText) {
            root.imageIndexing = false;
            if (exitCode !== 0) {
                Notify.status("Image index failed: " + root._firstErrLine(errText, "dsearch unavailable"));
                return;
            }
            Notify.status("Image index refreshed");
            if ((root.mode === "files" || root.mode === "all") && root.query.trim().length >= 2) {
                root.dispatchDsearchForQuery(root.query);
            }
        });
    }

    function buildSemanticIndex() {
        if (semanticSetupRunning) return;
        semanticSetupRunning = true;
        fileIndexing = true;
        const script = "\"$1\" config set indexing.embeddings_enabled true && \"$1\" index sync && \"$1\" index embed";
        runCapture(["sh", "-c", script, "_", dsearchBin], function (_raw, exitCode, errText) {
            root.semanticSetupRunning = false;
            root.fileIndexing = false;
            if (exitCode !== 0) {
                Notify.status("Semantic index failed: " + root._firstErrLine(errText, "dsearch unavailable"));
                return;
            }
            Notify.status("Semantic & visual index ready");
            dsearch.loadConfig();
            fileCacheView.reload();
        });
    }

    function disableSemanticSearch() {
        runCapture([dsearchBin, "config", "set", "indexing.embeddings_enabled", "false"], function (_raw, exitCode, errText) {
            if (exitCode !== 0) {
                Notify.status("Failed to disable semantic search: " + root._firstErrLine(errText, "dsearch unavailable"));
                return;
            }
            Notify.status("Semantic search disabled");
            dsearch.loadConfig();
            if (root.query.trim().length >= 2) root.dispatchDsearchForQuery(root.query);
        });
    }

    function startDsearchDaemon() {
        runCapture(["systemctl", "--user", "start", "dsearch-serve.service"], function (_out, exitCode, errText) {
            if (exitCode === 0) {
                Notify.status("Started dsearch-serve.service");
                dsearch.loadConfig();
                if (root.query.trim().length >= 2) root.dispatchDsearchForQuery(root.query);
            } else {
                Notify.status("Failed to start dsearch daemon: " + root._firstErrLine(errText, "check systemd unit"));
            }
        });
    }

    function requestImageSearch(imagePath) {
        if (!semanticSearchEnabled || !imagePath) return;
        runCapture([dsearchBin, "query", "--image", String(imagePath)], function (raw) {
            try {
                const parsed = JSON.parse(raw);
                dsearch.results = Array.isArray(parsed)
                    ? parsed.map(h => ({ title: h.name, path: h.path, kind: h.source || "image", snippet: h.snippet || "", score: h.score || 0 }))
                    : [];
                dsearch.activeQuery = root.query.trim();
                dsearch.activeFilter = "";
                root.providerRevision++;
            } catch (e) {
                console.warn("launcher: visual search returned invalid JSON:", e);
            }
        });
    }

    function parseDsearchBang(rawQuery) {
        return bangCalc.parseDsearchBang(rawQuery);
    }

    function isRagBangActive() {
        return bangCalc.isRagBangActive(query);
    }

    function dispatchDsearchForQuery(rawQuery) {
        const q = String(rawQuery || "").trim();
        const bangInfo = parseDsearchBang(q);
        if (bangInfo) {
            if (bangInfo.bang.type === "dsearch-filter") {
                dsearch.abortRag();
                dsearch.scheduleSearch(bangInfo.body, String(bangInfo.bang.filter || ""), 20);
            } else if (bangInfo.bang.type === "dsearch-rag") {
                dsearch.clearSearch();
                // Show RAG preview pane immediately; Enter triggers streaming (or streams if already started for this query).
                root.previewData = ({
                    kind: "rag",
                    key: "rag:" + bangInfo.body,
                    status: dsearch.ragQuery === bangInfo.body ? dsearch.ragStatus : "idle",
                    answer: dsearch.ragQuery === bangInfo.body ? dsearch.ragAnswer : "",
                    sources: dsearch.ragQuery === bangInfo.body ? dsearch.ragSources : [],
                    error: dsearch.ragQuery === bangInfo.body ? dsearch.ragError : ""
                });
            }
            return;
        }

        if ((mode !== "files" && mode !== "all") || q.length < 2 || q.charAt(0) === "!" || q.charAt(0) === ">" || q.charAt(0) === "=") {
            dsearch.clearSearch();
            return;
        }
        dsearch.scheduleSearch(q, "", mode === "files" ? 24 : 12);
    }

    function requestAiAnswer(question) {
        const q = String(question || root.query || "").trim();
        if (q.length < 3) return;
        dsearch.startRagStream(q);
        root.previewData = ({
            kind: "rag",
            key: "rag:" + q,
            status: dsearch.ragStatus,
            answer: dsearch.ragAnswer,
            sources: dsearch.ragSources,
            error: dsearch.ragError
        });
    }

    function loadBangConfig() {
        bangCalc.loadBangConfig();
        emojiSnippet.loadSnippets();
    }

    function findBang(name) {
        return bangCalc.findBang(name);
    }

    function currentBangType() {
        return bangCalc.currentBangType(query);
    }

    Component.onCompleted: {
        loadStore();
        ensureFileCache();
    }

    // ------------------------------------------------------------------ open / close
    function normalizeMode(m) {
        if (m === "hidden" || m === "dmenu" || m === "widgetdata" || m === "snippets") return m;
        return (m && modeOrder.indexOf(m) >= 0) ? m : "all";
    }

    function enterMode(m) {
        wallpaperSearchActive = false;
        snippetEditorOpen = false;
        if (m === "clipboard") loadClipboard();
        else if (m === "files" || m === "all") ensureFileCache();
        else if (m === "emoji") loadEmoji();
        else if (m === "snippets") emojiSnippet.loadSnippets();
        else if (m === "wallpapers") loadWallpapers();
    }

    function setMode(m) {
        const nextMode = normalizeMode(m);
        if (mode === "dmenu" && nextMode !== "dmenu" && dmenuOutPath) finishDmenu("");
        const changed = nextMode !== mode;
        mode = nextMode;
        if (changed) {
            query = "";
            if (searchInput.text.length > 0) searchInput.text = "";
            previewData = ({ kind: "none", key: "" });
        }
        selected = 0;
        actionsOpen = false;
        widgetDataCtxOpen = false;
        snippetEditorOpen = false;
        confirmKey = "";
        enterMode(mode);
        if (mode === "clipboard") clipboardRefreshTimer.restart();
        focusTimer.restart();
    }

    function cycleMode(dir) {
        if (mode === "dmenu") return;
        const idx = modeOrder.indexOf(mode);
        if (idx < 0) {
            setMode("all");
            return;
        }
        setMode(modeOrder[(idx + dir + modeOrder.length) % modeOrder.length]);
    }

    function refreshOpenWindows() {
        runCapture(["hyprctl", "clients", "-j"], function (raw, code) {
            if (code !== 0) return;
            try {
                const arr = JSON.parse(raw);
                if (!Array.isArray(arr)) return;
                const list = [];
                for (let i = 0; i < arr.length; i++) {
                    const c = arr[i];
                    if (!c || !c.mapped || !c.address || c.address === "0x0") continue;
                    const wsName = c.workspace ? String(c.workspace.name || c.workspace.id || "") : "";
                    const isMin = wsName === "special:minimized";
                    if (c.hidden && !isMin) continue;
                    list.push({
                        address: String(c.address),
                        title: String(c.title || c.initialTitle || c.class || "Window"),
                        className: String(c.class || ""),
                        initialClass: String(c.initialClass || ""),
                        wsId: c.workspace ? (Number(c.workspace.id) || 0) : 0,
                        wsName: wsName,
                        minimized: isMin,
                        focusHistoryID: (c.focusHistoryID !== undefined && c.focusHistoryID !== null) ? Number(c.focusHistoryID) : 999
                    });
                }
                list.sort((a, b) => a.focusHistoryID - b.focusHistoryID);
                root.openWindows = list;
                if (!root.previousWindowAddress && list.length > 0) {
                    root.previousWindowAddress = list[0].address;
                    root.previousWindowClass = list[0].className || list[0].initialClass || "";
                }
                root.providerRevision++;
            } catch (e) {}
        });
    }

    function focusWindow(address, minimized) {
        const addr = String(address || "").replace(/[^0-9a-fxA-FX]/g, "");
        if (!addr) return;
        if (minimized) {
            sh(
                "hyprctl eval \"if hypr_floating_layout and hypr_floating_layout.restore_minimized then hypr_floating_layout.restore_minimized('$1') end\" >/dev/null 2>&1 || " +
                "hyprctl dispatch focuswindow \"address:$1\" >/dev/null 2>&1 || true",
                [addr]
            );
        } else {
            sh(
                "hyprctl dispatch focuswindow \"address:$1\" >/dev/null 2>&1 || " +
                "hyprctl eval \"hl.dispatch(hl.dsp.focus({ window = 'address:$1' }))\" >/dev/null 2>&1 || true",
                [addr]
            );
        }
    }

    function closeWindow(address) {
        const addr = String(address || "").replace(/[^0-9a-fxA-FX]/g, "");
        if (!addr) return;
        sh(
            "hyprctl dispatch closewindow \"address:$1\" >/dev/null 2>&1 || " +
            "hyprctl eval \"hl.dispatch(hl.dsp.window.close({ window = 'address:$1' }))\" >/dev/null 2>&1 || true",
            [addr]
        );
        root.openWindows = (root.openWindows || []).filter(w => w.address !== address);
        root.providerRevision++;
    }

    function present(m) {
        if (mode === "dmenu" && dmenuOutPath) finishDmenu("");
        const wasOpen = open;
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) targetScreen = Quickshell.screens[i];
        }
        searchInput.text = "";
        query = "";
        mode = normalizeMode(m);
        selected = 0;
        actionsOpen = false;
        widgetDataCtxOpen = false;
        snippetEditorOpen = false;
        confirmKey = "";
        enterMode(mode);

        // Open immediately without blocking on hyprctl; capture active window & open clients in parallel.
        root.open = true;
        focusTimer.restart();
        if (wasOpen) return;

        const request = ++presentGeneration;
        runCapture(["hyprctl", "-j", "activewindow"], function (raw, code) {
            if (request !== root.presentGeneration) return;
            if (code !== 0) return;
            try {
                const active = JSON.parse(raw);
                root.previousWindowAddress = active && active.address ? String(active.address) : "";
                root.previousWindowClass = active ? String(active.class || active.initialClass || "") : "";
            } catch (e) {
                root.previousWindowAddress = "";
                root.previousWindowClass = "";
            }
        });
        refreshOpenWindows();
    }

    function presentDmenu(prompt, inPath, outPath) {
        if (dmenuOutPath) finishDmenu("");
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) targetScreen = Quickshell.screens[i];
        }
        dmenuPrompt = (prompt && prompt.trim().length > 0) ? prompt.trim() : "Select…";
        dmenuOutPath = String(outPath || "");
        dmenuLines = [];
        searchInput.text = "";
        query = "";
        mode = "dmenu";
        selected = 0;
        actionsOpen = false;
        widgetDataCtxOpen = false;
        confirmKey = "";

        runCapture(["cat", String(inPath || "")], function (raw) {
            root.dmenuLines = String(raw || "").split("\n").filter(l => l.length > 0);
            root.open = true;
            focusTimer.restart();
        });
    }

    function finishDmenu(value) {
        const out = dmenuOutPath;
        dmenuOutPath = "";
        dmenuLines = [];
        if (out) {
            sh("mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1.tmp\" && mv \"$1.tmp\" \"$1\"", [out, String(value || "")]);
        }
        open = false;
        actionsOpen = false;
        widgetDataCtxOpen = false;
        confirmKey = "";
        mode = "all";
    }

    function pasteIntoPreviousApp(text) {
        const content = String(text || "");
        if (!content.length) return;
        pendingPasteText = content;
        dismiss();
        pasteTimer.restart();
    }

    function dismiss() {
        dsearch.abortAll();
        if (mode === "dmenu" && dmenuOutPath) {
            finishDmenu("");
            return;
        }
        open = false;
        actionsOpen = false;
        widgetDataCtxOpen = false;
        snippetEditorOpen = false;
        confirmKey = "";
    }

    function toggle(m) {
        const nm = normalizeMode(m);
        if (open && mode === nm) dismiss();
        else present(nm);
    }

    Timer { id: focusTimer; interval: 30; onTriggered: searchInput.forceActiveFocus() }
    Timer {
        id: pasteTimer
        interval: 220
        repeat: false
        onTriggered: {
            const text = root.pendingPasteText;
            const address = String(root.previousWindowAddress || "").replace(/[^0-9a-fxA-FX]/g, "");
            const isTerm = Helpers.isTerminalClass(root.previousWindowClass);
            const pasteCmd = isTerm ? "wtype -M ctrl -M shift v -m shift -m ctrl" : "wtype -M ctrl v -m ctrl";
            root.pendingPasteText = "";
            if (!text.length) return;
            root.sh(
                "printf '%s' \"$2\" | wl-copy --type text/plain;charset=utf-8; " +
                "if [ -n \"$1\" ]; then " +
                "  hyprctl dispatch focuswindow \"address:$1\" >/dev/null 2>&1 || " +
                "  hyprctl eval \"hl.dispatch(hl.dsp.focus({ window = 'address:$1' }))\" >/dev/null 2>&1 || true; " +
                "fi; " +
                "sleep 0.18; " + pasteCmd,
                [address, text]
            );
        }
    }
    Timer { id: confirmTimer; interval: 12000; onTriggered: root.confirmKey = "" }
    Timer { id: previewDebounce; interval: 90; onTriggered: root.loadPreview() }
    Timer {
        id: clipboardRefreshTimer
        interval: 180
        repeat: false
        onTriggered: if (root.open && root.mode === "clipboard") root.loadClipboard()
    }

    // ------------------------------------------------------------------ text scoring / highlight / math (delegated to LauncherHelpers.js)
    function scoreText(text, terms, fuzzy) { return Helpers.scoreText(text, terms, fuzzy); }
    function esc(s) { return Helpers.esc(s); }
    function highlight(text, hits, color) { return Helpers.highlight(text, hits, color); }

    function iconSrc(name, fallback) {
        if (name && name.charAt(0) === "/") return "file://" + name;
        if (name) {
            const p = Quickshell.iconPath(name, true);
            if (p !== "") return p;
        }
        if (fallback) {
            if (fallback.charAt(0) === "/") return "file://" + fallback;
            const fp = Quickshell.iconPath(fallback, true);
            if (fp !== "") return fp;
        }
        return "";
    }

    function fmtNum(v) { return Helpers.fmtNum(v); }
    function humanSize(b) { return Helpers.humanSize(b); }
    function tilde(p) { return p.indexOf(homeDir) === 0 ? "~" + p.slice(homeDir.length) : p; }
    function calcEval(src) { return bangCalc.calcEval(src); }
    function calcItem(q) { return bangCalc.calcItem(q); }
    function baseItem(q) { return bangCalc.baseItem(q); }
    function unitItem(q) { return bangCalc.unitItem(q); }

    // ------------------------------------------------------------------ item builders
    function openUrl(u) { Quickshell.execDetached(["xdg-open", u]); }

    function urlItem(q) {
        const t = q.trim();
        if (/\s/.test(t)) return null;
        if (!/^(https?:\/\/\S+|www\.\S+|[a-z0-9-]+(\.[a-z0-9-]+)*\.(com|org|net|io|dev|app|co|ai|me|edu|gov|xyz|tv|sh|bw|za|uk|de|fr|info|wiki|gg|ly|to)(\/\S*)?)$/i.test(t)) return null;
        const url = /^https?:\/\//i.test(t) ? t : "https://" + t;
        return {
            key: "url", section: "Web", title: "Open " + t, subtitle: url, glyph: "󰌷", badge: "URL", hits: [],
            actions: [{ label: "Open in Browser", run: () => root.openUrl(url) },
                      { label: "Copy URL", run: () => Quickshell.execDetached(["wl-copy", url]) }]
        };
    }

    function webItems(q) {
        const url = searchUrl + encodeURIComponent(q.trim());
        return [{ key: "web", section: "Web", title: "Search the web for “" + q.trim() + "”", subtitle: "", glyph: "󰖟",
                  badge: "Web", hits: [], actions: [{ label: "Search", run: () => root.openUrl(url) }] }];
    }

    function bangItems(q) {
        return bangCalc.bangItems(q, {
            dsearch: dsearch,
            answerModel: root.answerModel,
            dsearchBin: root.dsearchBin,
            frecencyBoost: root.frecencyBoost,
            setSearchText: (txt) => {
                searchInput.text = txt;
                searchInput.cursorPosition = searchInput.text.length;
                searchInput.forceActiveFocus();
            },
            openUrl: root.openUrl,
            requestAiAnswer: root.requestAiAnswer,
            openRagSource: root.openRagSource,
            openInNeovim: root.openInNeovim,
            dsearchHitToItem: root.dsearchHitToItem,
            terminalExecArgs: root.terminalExecArgs
        });
    }

    function runItem(q) {
        return bangCalc.runItem(q, root.terminalExecArgs);
    }

    function launchApp(e) {
        bumpApp(e.id);
        e.execute();
    }

    function buildAppActions(e, hiddenState) {
        const key = "app:" + e.id;
        const pinnedState = isPinned(key);
        const acts = [{ label: "Open", run: () => root.launchApp(e) }];
        if (!hiddenState) {
            acts.push({
                label: pinnedState ? "Unpin Favorite (Alt+P)" : "Pin Favorite (Alt+P)",
                keepOpen: true,
                run: () => root.togglePinned(key)
            });
        }
        const da = e.actions || [];
        for (let k = 0; k < da.length; k++) {
            const a = da[k];
            acts.push({ label: a.name, run: () => { root.bumpApp(e.id); a.execute(); } });
        }
        acts.push({
            label: "Copy .desktop Path",
            run: () => root.copyDesktopPath(e.id)
        });
        acts.push({
            label: "Copy Desktop ID",
            run: () => Quickshell.execDetached(["wl-copy", e.id])
        });
        if (e.execString) {
            acts.push({
                label: "Copy Exec Command",
                run: () => Quickshell.execDetached(["wl-copy", e.execString])
            });
        }
        acts.push({
            label: hiddenState ? "Unhide from Launcher" : "Hide from Launcher",
            keepOpen: true,
            run: () => root.setAppHidden(e.id, !hiddenState)
        });
        return acts;
    }

    function appItems(terms, onlyHidden) {
        const entries = DesktopEntries.applications.values;
        const out = [];
        const now = Date.now();
        for (let i = 0; i < entries.length; i++) {
            const e = entries[i];
            if (e.noDisplay) continue;
            const hidden = isAppHidden(e.id);
            if (onlyHidden ? !hidden : hidden) continue;

            const rec = store.apps[e.id];
            let boost = 0;
            if (rec) {
                boost = Math.min(rec.n, 30) * 12;
                const days = (now - rec.t) / 86400000;
                if (days < 7) boost += Math.round((7 - days) * 8);
            }
            let s = 0;
            let hits = [];
            if (terms.length > 0) {
                const m = scoreText(e.name, terms, true);
                if (m) { s = m.s; hits = m.hits; }
                else {
                    const extra = ((e.genericName || "") + " " + (e.keywords ? e.keywords.join(" ") : "") + " " + (e.comment || "") + " " + e.id).toLowerCase();
                    let ok = true;
                    for (let t = 0; t < terms.length; t++) if (extra.indexOf(terms[t]) < 0) { ok = false; break; }
                    if (!ok) continue;
                    s = 60;
                }
            }
            out.push({
                key: "app:" + e.id,
                section: onlyHidden ? "Hidden Applications" : "Applications",
                title: e.name,
                subtitle: e.genericName || e.comment || e.id,
                icon: e.icon,
                iconFb: "application-x-executable",
                glyph: "󰣆",
                badge: onlyHidden ? "Hidden" : "Application",
                pinned: !onlyHidden && isPinned("app:" + e.id),
                hits: hits,
                score: s + boost,
                boost: boost,
                actions: buildAppActions(e, hidden)
            });
        }
        out.sort((a, b) => (b.score - a.score) || a.title.localeCompare(b.title));
        return out;
    }

    function buildCommandEntry(c, s, hits) {
        const key = "cmd:" + c.id;
        const pinnedState = isPinned(key);
        const act = c.fn
            ? { label: c.title, keepOpen: !!c.keepOpen, run: c.fn }
            : (c.mode
                ? { label: "Open", keepOpen: true, run: () => root.setMode(c.mode) }
                : { label: c.title, confirm: !!c.confirm, run: () => Quickshell.execDetached(c.cmd) });
        return {
            key: key,
            section: "Commands",
            title: c.title,
            subtitle: c.confirm ? "Asks for confirmation" : "",
            glyph: c.glyph,
            badge: "Command",
            pinned: pinnedState,
            hits: hits || [],
            score: s || 0,
            actions: [
                act,
                {
                    label: pinnedState ? "Unpin Favorite (Alt+P)" : "Pin Favorite (Alt+P)",
                    keepOpen: true,
                    run: () => root.togglePinned(key)
                }
            ]
        };
    }

    function windowItems(terms, limit) {
        const list = root.openWindows || [];
        if (!terms || terms.length === 0 || list.length === 0) return [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const w = list[i];
            const mt = scoreText(w.title, terms, true);
            const mc = scoreText(w.className || w.initialClass, terms, true);
            let s = 0;
            let hits = [];
            if (mt && (!mc || mt.s >= mc.s)) {
                s = mt.s;
                hits = mt.hits;
            } else if (mc) {
                s = mc.s * 0.95;
            } else {
                const hay = (w.title + " " + w.className + " " + w.initialClass + " " + w.wsName).toLowerCase();
                let ok = true;
                for (let t = 0; t < terms.length; t++) {
                    if (hay.indexOf(terms[t]) < 0) { ok = false; break; }
                }
                if (!ok) continue;
                s = 70;
            }
            const recency = Math.max(0, 40 - (w.focusHistoryID || 0) * 5);
            const cls = w.className || w.initialClass || "";
            const wsTxt = w.wsName ? ("Workspace " + w.wsName) : "";
            const sub = cls && wsTxt ? (cls + " · " + wsTxt) : (cls || wsTxt);
            const addr = w.address;
            const isMin = !!w.minimized;
            out.push({
                key: "win:" + addr,
                section: "Open Windows",
                title: w.title,
                subtitle: sub,
                icon: cls.toLowerCase(),
                iconFb: "preferences-system-windows",
                glyph: "󰖯",
                badge: isMin ? "Minimized" : "Window",
                hits: hits,
                score: s + recency,
                actions: [
                    { label: "Switch to Window", run: () => root.focusWindow(addr, isMin) },
                    { label: "Close Window", confirm: true, run: () => root.closeWindow(addr) }
                ]
            });
        }
        out.sort((a, b) => b.score - a.score);
        return out.slice(0, limit || 4);
    }

    function commandItems(terms, limit) {
        const out = [];
        for (let i = 0; i < sysCommands.length; i++) {
            const c = sysCommands[i];
            const m = scoreText(c.title, terms, true);
            let s;
            let hits = [];
            if (m) { s = m.s; hits = m.hits; }
            else {
                let ok = true;
                for (let t = 0; t < terms.length; t++) if (c.kw.indexOf(terms[t]) < 0) { ok = false; break; }
                if (!ok) continue;
                s = 80;
            }
            const boost = frecencyBoost("cmd:" + c.id);
            out.push(buildCommandEntry(c, s + boost, hits));
        }
        out.sort((a, b) => b.score - a.score);
        return out.slice(0, limit);
    }

    // ---- file format visuals (live image thumbnails + XDG icon lookup + Nerd Font format glyphs)
    function isImageName(name) { return Helpers.isImageName(name); }

    function fileFormatInfo(name, isDir, fullPath) {
        if (isDir) {
            return { icon: "folder", iconFb: "inode-directory", glyph: "󰉋", fmtBadge: "Folder" };
        }
        const dot = name.lastIndexOf(".");
        const ext = dot > 0 ? name.slice(dot + 1).toLowerCase() : "";

        if (isImageName(name)) {
            return { icon: fullPath, iconFb: "image-x-generic", glyph: "󰋩", fmtBadge: ext.toUpperCase() };
        }

        const table = {
            pdf:      { icon: "application-pdf",        fb: "x-office-document",     glyph: "󰈦" },
            md:       { icon: "text-x-markdown",        fb: "text-x-generic",        glyph: "󰍔" },
            markdown: { icon: "text-x-markdown",        fb: "text-x-generic",        glyph: "󰍔" },
            rst:      { icon: "text-x-generic",         fb: "",                      glyph: "󰍔" },
            org:      { icon: "text-x-generic",         fb: "",                      glyph: "󰍔" },
            tex:      { icon: "text-x-tex",             fb: "text-x-generic",        glyph: "󰙩" },
            typ:      { icon: "text-x-generic",         fb: "",                      glyph: "󰙩" },
            txt:      { icon: "text-x-generic",         fb: "",                      glyph: "󰈙" },
            log:      { icon: "text-x-log",             fb: "text-x-generic",        glyph: "󰈙" },
            doc:      { icon: "x-office-document",      fb: "",                      glyph: "󰈬" },
            docx:     { icon: "x-office-document",      fb: "",                      glyph: "󰈬" },
            odt:      { icon: "x-office-document",      fb: "",                      glyph: "󰈬" },
            rtf:      { icon: "x-office-document",      fb: "",                      glyph: "󰈬" },
            epub:     { icon: "application-epub+zip",   fb: "x-office-document",     glyph: "󰂺" },
            xls:      { icon: "x-office-spreadsheet",   fb: "",                      glyph: "󰈛" },
            xlsx:     { icon: "x-office-spreadsheet",   fb: "",                      glyph: "󰈛" },
            ods:      { icon: "x-office-spreadsheet",   fb: "",                      glyph: "󰈛" },
            csv:      { icon: "text-csv",               fb: "x-office-spreadsheet",  glyph: "󰈛" },
            tsv:      { icon: "text-csv",               fb: "x-office-spreadsheet",  glyph: "󰈛" },
            ppt:      { icon: "x-office-presentation",  fb: "",                      glyph: "󰈧" },
            pptx:     { icon: "x-office-presentation",  fb: "",                      glyph: "󰈧" },
            odp:      { icon: "x-office-presentation",  fb: "",                      glyph: "󰈧" },
            mp4:      { icon: "video-x-generic",        fb: "",                      glyph: "󰕧" },
            mkv:      { icon: "video-x-generic",        fb: "",                      glyph: "󰕧" },
            webm:     { icon: "video-x-generic",        fb: "",                      glyph: "󰕧" },
            mov:      { icon: "video-x-generic",        fb: "",                      glyph: "󰕧" },
            avi:      { icon: "video-x-generic",        fb: "",                      glyph: "󰕧" },
            mp3:      { icon: "audio-x-generic",        fb: "",                      glyph: "󰎆" },
            flac:     { icon: "audio-x-generic",        fb: "",                      glyph: "󰎆" },
            wav:      { icon: "audio-x-generic",        fb: "",                      glyph: "󰎆" },
            ogg:      { icon: "audio-x-generic",        fb: "",                      glyph: "󰎆" },
            m4a:      { icon: "audio-x-generic",        fb: "",                      glyph: "󰎆" },
            opus:     { icon: "audio-x-generic",        fb: "",                      glyph: "󰎆" },
            zip:      { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            tar:      { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            gz:       { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            xz:       { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            zst:      { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            tgz:      { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            bz2:      { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            "7z":     { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            rar:      { icon: "package-x-generic",      fb: "",                      glyph: "󰗀" },
            iso:      { icon: "application-x-cd-image", fb: "package-x-generic",     glyph: "󰗮" },
            py:       { icon: "text-x-python",          fb: "text-x-script",         glyph: "󰌠" },
            ipynb:    { icon: "text-x-python",          fb: "text-x-script",         glyph: "󰌠" },
            rs:       { icon: "text-x-rust",            fb: "text-x-source",         glyph: "󱘗" },
            c:        { icon: "text-x-csrc",            fb: "",                      glyph: "󰙱" },
            h:        { icon: "text-x-chdr",            fb: "",                      glyph: "󰙱" },
            cpp:      { icon: "text-x-c++src",          fb: "",                      glyph: "󰙲" },
            hpp:      { icon: "text-x-c++hdr",          fb: "",                      glyph: "󰙲" },
            js:       { icon: "text-x-javascript",      fb: "text-x-script",         glyph: "󰌞" },
            jsx:      { icon: "text-x-javascript",      fb: "text-x-script",         glyph: "󰌞" },
            ts:       { icon: "text-x-typescript",      fb: "text-x-script",         glyph: "󰛦" },
            tsx:      { icon: "text-x-typescript",      fb: "text-x-script",         glyph: "󰛦" },
            qml:      { icon: "text-x-qml",             fb: "text-x-script",         glyph: "󰘳" },
            sh:       { icon: "text-x-script",          fb: "",                      glyph: "󰆍" },
            fish:     { icon: "text-x-script",          fb: "",                      glyph: "󰆍" },
            zsh:      { icon: "text-x-script",          fb: "",                      glyph: "󰆍" },
            bash:     { icon: "text-x-script",          fb: "",                      glyph: "󰆍" },
            html:     { icon: "text-html",              fb: "",                      glyph: "󰖟" },
            htm:      { icon: "text-html",              fb: "",                      glyph: "󰖟" },
            css:      { icon: "text-css",               fb: "",                      glyph: "󰌜" },
            scss:     { icon: "text-css",               fb: "",                      glyph: "󰌜" },
            json:     { icon: "application-json",       fb: "text-x-generic",        glyph: "󰘦" },
            toml:     { icon: "text-x-generic",         fb: "",                      glyph: "󰘦" },
            yaml:     { icon: "application-x-yaml",     fb: "text-x-generic",        glyph: "󰘦" },
            yml:      { icon: "application-x-yaml",     fb: "text-x-generic",        glyph: "󰘦" },
            xml:      { icon: "application-xml",        fb: "text-x-generic",        glyph: "󰗀" },
            cur:      { icon: "application-x-theme",    fb: "",                      glyph: "󰇀" },
            ani:      { icon: "application-x-theme",    fb: "",                      glyph: "󰇀" }
        };

        const entry = table[ext];
        if (entry) {
            return {
                icon: entry.icon,
                iconFb: entry.fb,
                glyph: entry.glyph,
                fmtBadge: ext ? ext.toUpperCase() : ""
            };
        }
        return {
            icon: "text-x-generic",
            iconFb: "",
            glyph: "󰈔",
            fmtBadge: ext ? ext.toUpperCase() : ""
        };
    }

    function ocrImageFile(filePath, math) {
        if (!filePath) return;
        const args = [dsearchBin, "ocr", "file", String(filePath)];
        if (root.previousWindowAddress) args.push("--window", root.previousWindowAddress);
        if (math) args.push("--math");
        Quickshell.execDetached(args);
    }

    function openInNeovim(filePath, line) {
        if (!filePath) return;
        const ln = Number(line) > 0 ? Number(line) : 1;
        const cmd = ln > 1 ? ["nvim", "+" + ln, String(filePath)] : ["nvim", String(filePath)];
        Quickshell.execDetached(editorInTerminal ? root.terminalExecArgs(cmd) : cmd);
    }

    function openRagSource(source) {
        if (!source) return;
        const url = String(source.url || "");
        const p = String(source.path || "");
        if (url.length > 0) {
            root.openUrl(url);
            dismiss();
        } else if (p.length > 0) {
            const pg = Number(source.page) || 0;
            const ln = Number(source.line) || 0;
            if (pg > 0 || ln > 0) root.openAtMatch(p, { page: pg, line: ln, needle: dsearch.ragQuery });
            else Quickshell.execDetached(["xdg-open", p]);
            dismiss();
        }
    }

    function fillCmd(tpl, vars) {
        return tpl.map(a => String(a).replace(/\{(file|page|line|find)\}/g, (_m, k) => String(vars[k])));
    }

    // Search string handed to the viewer: the whole query for a phrase hit, else the longest word.
    function matchNeedle(cr) {
        const q = query.trim();
        if (cr && cr.phrase) return q;
        const words = q.split(/\s+/).filter(w => w.length > 0).sort((a, b) => b.length - a.length);
        return words.length > 0 ? words[0] : q;
    }

    function openAtMatch(p, jump) {
        if (jump.page) {
            const vars = { file: p, page: jump.page, line: jump.line || 1, find: jump.needle };
            if (pdfViewerCmd.length > 0) { Quickshell.execDetached(fillCmd(pdfViewerCmd, vars)); return; }
            root.sh(
                'f="$1"; pg="$2"; n="$3"; ' +
                'if command -v zathura >/dev/null 2>&1; then zathura -P "$pg" -f "$n" "$f" 2>/dev/null || zathura -P "$pg" "$f"; ' +
                'elif command -v okular >/dev/null 2>&1; then okular --page "$pg" --find "$n" "$f" 2>/dev/null || okular --page "$pg" "$f"; ' +
                'elif command -v evince >/dev/null 2>&1; then evince --page-index="$pg" --find="$n" "$f" 2>/dev/null || evince --page-index="$pg" "$f"; ' +
                'elif command -v mupdf >/dev/null 2>&1; then mupdf "$f" "$pg"; ' +
                'else xdg-open "$f"; fi',
                [p, String(jump.page), jump.needle]);
        } else if (jump.line) {
            const cmd = fillCmd(editorCmd, { file: p, page: 1, line: jump.line, find: jump.needle });
            Quickshell.execDetached(editorInTerminal ? root.terminalExecArgs(cmd) : cmd);
        } else {
            Quickshell.execDetached(["xdg-open", p]);
        }
    }

    function showInFolder(filePath) {
        if (!filePath) return;
        Quickshell.execDetached([
            "python3", "-c",
            "import os, subprocess, sys, urllib.parse\n" +
            "p = os.path.abspath(sys.argv[1])\n" +
            "uri = 'file://' + urllib.parse.quote(p, safe='/')\n" +
            "gvar = \"['\" + uri.replace(\"'\", \"\\\\'\") + \"']\"\n" +
            "r = subprocess.run(['gdbus', 'call', '--session', '--dest', 'org.freedesktop.FileManager1', " +
            "'--object-path', '/org/freedesktop/FileManager1', '--method', 'org.freedesktop.FileManager1.ShowItems', gvar, ''], " +
            "stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)\n" +
            "if r.returncode != 0:\n" +
            "    subprocess.Popen(['xdg-open', os.path.dirname(p) or '/'])\n",
            String(filePath)
        ]);
    }

    function buildFileActions(p, dir, isDir, name, jump) {
        const acts = [
            jump && (jump.page || jump.line)
                ? { label: jump.page ? ("Open at page " + jump.page) : ("Open at line " + jump.line), run: () => root.openAtMatch(p, jump) }
                : { label: "Open", run: () => Quickshell.execDetached(["xdg-open", p]) },
            { label: "Show in Folder", run: () => root.showInFolder(p) }
        ];
        if (jump && (jump.page || jump.line)) {
            acts.push({ label: "Open (no jump)", run: () => Quickshell.execDetached(["xdg-open", p]) });
        }
        if (!isDir && isImageName(name)) {
            acts.push(
                { label: "Extract Printed Text (Rust OCR)", run: () => root.ocrImageFile(p, false) },
                { label: "Recognise Formula as LaTeX", run: () => root.ocrImageFile(p, true) }
            );
            if (semanticSearchEnabled) {
                acts.push({ label: "Find Visually Similar Images", run: () => root.requestImageSearch(p) });
            }
        }
        acts.push(
            { label: "Open in Neovim (Ctrl+E)", run: () => root.openInNeovim(p, jump ? jump.line : 0) },
            { label: "Copy Path (Ctrl+C)", run: () => { Quickshell.execDetached(["wl-copy", p]); Notify.status("Copied path"); } },
            { label: "Open Terminal Here", run: () => Quickshell.execDetached(root.terminalDirArgs(isDir ? p : dir)) }
        );
        return acts;
    }

    function dsearchHitToItem(cr, terms, sectionOverride) {
        if (!cr) return null;
        const kind = String(cr.kind || "file");
        const p = String(cr.path || "");
        const snip = String(cr.snippet || "").trim();
        const score = Number(cr.score) || 0;

        if (kind === "calendar") {
            const title = String(cr.title || "Calendar event");
            const dateOnly = p.length >= 10 ? p.slice(0, 10) : "";
            return {
                key: "cal:" + p + ":" + title,
                section: sectionOverride || "dsearch · Calendar",
                title: title,
                subtitle: snip || p,
                glyph: "󰃭",
                badge: "Calendar",
                hits: [],
                score: 9000 + score,
                copyPath: p,
                copySnippet: title + (snip ? (" · " + snip) : ""),
                preview: { type: "dsearch", kind: "calendar", id: p, path: p, title: title, snippet: snip },
                actions: [
                    { label: "Open in Calendar", run: () => Quickshell.execDetached(dateOnly ? [root.dsearchBin, "calendar", "open", dateOnly] : [root.dsearchBin, "calendar", "open"]) },
                    { label: "Copy Event", run: () => { Quickshell.execDetached(["wl-copy", title + " · " + snip]); Notify.status("Copied event"); } }
                ]
            };
        }

        if (kind === "conversation" || kind === "answer" || kind === "web_page" || kind === "article") {
            const isConv = kind === "conversation" || kind === "answer";
            const id = String(cr.id || p || "").trim();
            const url = isConv ? "" : (p.indexOf("http") === 0 ? p : String(cr.url || ""));
            const title = String(cr.title || (isConv ? "Saved conversation" : "Saved article")).trim();
            const targetFlag = isConv ? "--conversation" : "--page";
            return {
                key: (isConv ? "conv:" : "web:") + id + ":" + title,
                section: sectionOverride || (isConv ? "dsearch · Conversations" : "dsearch · Web Captures"),
                title: title,
                subtitle: snip || (url || "Saved in dsearch"),
                glyph: isConv ? "󰭻" : "󰖟",
                badge: isConv ? (kind === "answer" ? "Answer" : "Chat") : "Web",
                hits: [],
                score: 8000 + score,
                copyPath: url || id,
                copySnippet: snip || title,
                preview: { type: "dsearch", kind: kind, id: id, path: p, title: title, snippet: snip },
                actions: [
                    url
                        ? { label: "Open URL in Browser", run: () => root.openUrl(url) }
                        : { label: "Open in dsearch Web UI", run: () => Quickshell.execDetached([root.dsearchBin, "--frontend", targetFlag, id]) },
                    { label: "Copy URL / ID", run: () => { Quickshell.execDetached(["wl-copy", url || id]); Notify.status("Copied"); } },
                    { label: "Copy Snippet", run: () => { Quickshell.execDetached(["wl-copy", snip || title]); Notify.status("Copied snippet"); } }
                ]
            };
        }

        if (kind === "dir" || kind === "directory" || kind === "folder") return null;
        if (p.length > 1 && p.charAt(p.length - 1) === "/") return null;
        if (!p) return null;
        const slash = p.lastIndexOf("/");
        const name = String(cr.title || (slash >= 0 ? p.slice(slash + 1) : p));
        const dir = slash > 0 ? p.slice(0, slash) : "/";
        const m = scoreText(name, terms, false);
        const hh = m ? m.hits : [];
        const fmt = fileFormatInfo(name, false, p);
        const sub = snip ? (snip + " · " + tilde(dir)) : tilde(dir);
        const dsBoost = Math.min(550, Math.round(Math.log1p(Math.max(0, score)) * 120));
        const freq = frecencyBoost("file:" + p);
        const finalScore = (m ? (m.s * 2.2 + dsBoost) : (400 + dsBoost)) + freq;
        return {
            key: "file:" + p,
            section: sectionOverride || "dsearch · Files & Content",
            title: name,
            subtitle: sub,
            icon: fmt.icon,
            iconFb: fmt.iconFb,
            glyph: fmt.glyph,
            badge: kind === "image" ? "OCR" : (fmt.fmtBadge || "File"),
            hits: hh,
            score: finalScore,
            filePath: p,
            fileLine: 0,
            copyPath: p,
            copySnippet: snip || name,
            preview: { type: "dsearch", kind: kind, id: p, path: p, title: name, snippet: snip, isDir: false },
            actions: buildFileActions(p, dir, false, name, null)
        };
    }

    function isFilePathAllowed(filePath) {
        const p = String(filePath || "");
        if (!p) return true;
        const slash = p.lastIndexOf("/");
        const name = (slash >= 0 ? p.slice(slash + 1) : p).toLowerCase();
        const dot = name.lastIndexOf(".");
        const ext = (dot > 0 && dot < name.length - 1) ? name.slice(dot + 1) : "";

        const excl = Config.launcherExcludedExtensions;
        if (Array.isArray(excl) && excl.length > 0 && ext.length > 0) {
            for (let i = 0; i < excl.length; i++) {
                if (String(excl[i] || "").toLowerCase().replace(/^\.+/, "") === ext) return false;
            }
        }
        const allow = Config.launcherAllowedExtensions;
        if (Array.isArray(allow) && allow.length > 0) {
            if (!ext) return false;
            for (let j = 0; j < allow.length; j++) {
                if (String(allow[j] || "").toLowerCase().replace(/^\.+/, "") === ext) return true;
            }
            return false;
        }
        return true;
    }

    // ---- fast lexical dsearch (/api/launcher) + local filename cache
    function fileItemsFromCache(terms, limit) {
        const _excl = Config.launcherExcludedExtensions;
        const _allow = Config.launcherAllowedExtensions;
        const out = [];
        const seen = {};
        const qTrim = query.trim();

        // 1. dsearch `/api/launcher` lexical/BM25 results (fetched via XMLHttpRequest)
        if (terms.length > 0 && dsearch.activeFilter === "" && dsearch.results.length > 0) {
            for (let i = 0; i < dsearch.results.length; i++) {
                const cr = dsearch.results[i];
                const idKey = String(cr.path || cr.title || i);
                if (seen[idKey]) continue;
                if (cr.path && !isFilePathAllowed(cr.path)) continue;
                seen[idKey] = true;
                const mapped = dsearchHitToItem(cr, terms, "");
                if (mapped) out.push(mapped);
            }
        }

        // 2. Filename / path cache (deduplicated against /api/launcher hits; folders excluded)
        const src = cachedFiles;
        for (let i = 0; i < src.length; i++) {
            let p = src[i];
            if (p.length > 1 && p.charAt(p.length - 1) === "/") continue;
            if (!isFilePathAllowed(p)) continue;
            const isDir = false;
            if (seen[p]) continue;

            const slash = p.lastIndexOf("/");
            const name = p.slice(slash + 1) || p;
            const dir = slash > 0 ? p.slice(0, slash) : "/";

            const freq = frecencyBoost("file:" + p);
            let s = (1000 - i) + freq;
            let hh = [];
            if (terms.length > 0) {
                const m = scoreText(name, terms, false);
                if (m) {
                    s = m.s * 2.2 + freq;
                    hh = m.hits;
                } else {
                    const lp = p.toLowerCase();
                    let ok = true;
                    for (let t = 0; t < terms.length; t++) if (lp.indexOf(terms[t]) < 0) { ok = false; break; }
                    if (!ok) continue;
                    s = 120 + freq;
                }
                if (isDir) s += 10;
            }
            seen[p] = true;
            const fmt = fileFormatInfo(name, isDir, p);
            out.push({
                key: "file:" + p,
                section: "Files",
                title: name,
                subtitle: tilde(dir),
                icon: fmt.icon,
                iconFb: fmt.iconFb,
                glyph: fmt.glyph,
                badge: fmt.fmtBadge,
                hits: hh,
                score: s,
                filePath: isDir ? "" : p,
                fileLine: 0,
                copyPath: p,
                copySnippet: name,
                preview: { type: "dsearch", kind: isDir ? "dir" : "file", id: p, path: p, title: name, snippet: "", isDir: isDir },
                actions: buildFileActions(p, dir, isDir, name, null)
            });
            if (terms.length === 0 && out.length >= limit) break;
        }
        if (terms.length > 0) out.sort((a, b) => b.score - a.score);
        return out.slice(0, limit);
    }

    // ---- universal dmenu
    function dmenuItems(terms) {
        const out = [];
        for (let i = 0; i < dmenuLines.length; i++) {
            const line = dmenuLines[i];
            let s = 10000 - i;
            let hits = [];
            if (terms.length > 0) {
                const m = scoreText(line, terms, true);
                if (!m) continue;
                s = m.s;
                hits = m.hits;
            }
            out.push({
                key: "dmenu:" + i + ":" + line,
                section: dmenuPrompt,
                title: line,
                subtitle: "",
                glyph: "󰘳",
                badge: "",
                hits: hits,
                score: s,
                actions: [
                    { label: "Select", run: () => root.finishDmenu(line) },
                    { label: "Copy & Select", run: () => { Quickshell.execDetached(["wl-copy", line]); root.finishDmenu(line); } }
                ]
            });
        }
        if (terms.length > 0) out.sort((a, b) => b.score - a.score);
        return out.slice(0, 250);
    }

    // ---- clipboard (delegated to ClipboardProvider.qml)
    function loadClipboard() {
        clipboardProvider.refresh();
    }

    function deleteClipboardEntry(rawLine) {
        if (!rawLine) return;
        root.previewData = ({ kind: "none", key: "" });
        clipboardProvider.deleteEntry(rawLine);
    }

    function clearClipboardHistory() {
        clipboardProvider.wipe();
    }

    function clipboardItems(terms) {
        return clipboardProvider.buildItems(terms, {
            pinnedClips: store.pinnedClips || [],
            openUrl: root.openUrl,
            onDelete: root.deleteClipboardEntry,
            onWipe: root.clearClipboardHistory,
            onTogglePin: root.toggleClipboardPin,
            getPasteTarget: () => ({ address: root.previousWindowAddress, className: root.previousWindowClass })
        });
    }

    // ---- emoji & snippets (delegated to EmojiSnippetProvider.qml)
    function loadEmoji() {
        emojiSnippet.loadEmoji();
    }

    function emojiItems(terms) {
        return emojiSnippet.emojiItems(terms, store.emoji, root.bumpEmoji, root.pasteIntoPreviousApp);
    }

    function snippetItems(terms, limit) {
        return emojiSnippet.snippetItems(terms, root.pasteIntoPreviousApp, limit);
    }

    // ---- wallpapers
    function loadWallpapers() {
        wallpaperLoading = true;
        const script = Quickshell.shellPath("scripts/list_wallpapers.py");
        const dir = Config.expandHome(Config.wallpaperDir || "~/Pictures/Wallpapers");
        runCapture(["python3", script, dir], function (raw) {
            root.wallpaperLoading = false;
            try {
                const parsed = JSON.parse(raw);
                root.activeWallpaperPath = String(parsed.active || "");
                root.wallpaperData = Array.isArray(parsed.items) ? parsed.items : [];
                if (root.mode === "wallpapers" && root.query.trim().length === 0 && root.activeWallpaperPath.length > 0) {
                    for (let i = 0; i < root.wallpaperData.length; i++) {
                        if (root.wallpaperData[i].path === root.activeWallpaperPath) {
                            root.selected = i;
                            break;
                        }
                    }
                }
            } catch (e) {
                root.wallpaperData = [];
            }
        });
    }

    function applyRandomWallpaper(closeAfter) {
        const list = (mode === "wallpapers" && results.length > 0) ? results : wallpaperData;
        if (list.length > 0) {
            const idx = Math.floor(Math.random() * list.length);
            const target = list[idx];
            const path = target.wallPath || target.path;
            if (mode === "wallpapers") root.selected = idx;
            root.activeWallpaperPath = path;
            Theme.applyWallpaper(path, root.wallpaperTargetMonitor);
            if (closeAfter) dismiss();
            return;
        }
        const script = Quickshell.shellPath("scripts/list_wallpapers.py");
        const dir = Config.expandHome(Config.wallpaperDir || "~/Pictures/Wallpapers");
        runCapture(["python3", script, dir, "random"], function (raw) {
            const p = String(raw || "").trim();
            if (p.length > 0) {
                root.activeWallpaperPath = p;
                Theme.applyWallpaper(p, root.wallpaperTargetMonitor);
            }
        });
    }

    function wallpaperItems(terms) {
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
            const curTarget = root.wallpaperTargetMonitor || "";
            const actions = [
                {
                    label: curTarget ? ("Apply (" + curTarget + ")") : "Apply (All Monitors)",
                    keepOpen: true,
                    run: () => {
                        if (!root.wallpaperTargetMonitor) root.activeWallpaperPath = wpPath;
                        Theme.applyWallpaper(wpPath, root.wallpaperTargetMonitor);
                    }
                },
                {
                    label: "Apply & Close",
                    run: () => {
                        if (!root.wallpaperTargetMonitor) root.activeWallpaperPath = wpPath;
                        Theme.applyWallpaper(wpPath, root.wallpaperTargetMonitor);
                    }
                },
                {
                    label: (curTarget === "" ? "● " : "") + "Target: All Monitors",
                    keepOpen: true,
                    run: () => {
                        root.wallpaperTargetMonitor = "";
                        root.activeWallpaperPath = wpPath;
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
                        root.wallpaperTargetMonitor = monName;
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
                    root.providerRevision++;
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
                subtitle: tilde(wpPath),
                glyph: "󰸉",
                isWallpaper: true,
                wallPath: wpPath,
                thumbPath: String(w.thumb || wpPath),
                isActive: root.activeWallpaperPath.length > 0 && wpPath === root.activeWallpaperPath,
                copyPath: wpPath,
                actions: actions
            });
        }
        return out;
    }

    // ------------------------------------------------------------------ root search
    function rootItems(q, terms) {
        if (q.charAt(0) === "!") return bangItems(q);
        if (q.charAt(0) === ">") return runItem(q);
        if (q.charAt(0) === "=") { const c = calcItem(q); return c ? [c] : []; }

        const pinned = [];
        const calc = calcItem(q); if (calc) pinned.push(calc);
        const base = baseItem(q); if (base) pinned.push(base);
        const unit = unitItem(q); if (unit) pinned.push(unit);
        const url = urlItem(q); if (url) pinned.push(url);

        const apps = appItems(terms, false);
        if (terms.length === 0) {
            const out = pinned.slice();
            const pinKeys = Array.isArray(store.pinned) ? store.pinned : [];
            const pinnedAppSet = {};
            if (pinKeys.length > 0) {
                const appByKey = {};
                for (let i = 0; i < apps.length; i++) appByKey[apps[i].key] = apps[i];
                const cmdByKey = {};
                for (let i = 0; i < sysCommands.length; i++) cmdByKey["cmd:" + sysCommands[i].id] = sysCommands[i];
                for (let i = 0; i < pinKeys.length; i++) {
                    const k = pinKeys[i];
                    if (appByKey[k]) {
                        const copy = Object.assign({}, appByKey[k], { section: "Pinned", pinned: true });
                        out.push(copy);
                        pinnedAppSet[k] = true;
                    } else if (cmdByKey[k]) {
                        const entry = buildCommandEntry(cmdByKey[k], 1000, []);
                        entry.section = "Pinned";
                        entry.pinned = true;
                        out.push(entry);
                    }
                }
            }
            let fr = 0;
            for (let i = 0; i < apps.length; i++) {
                const a = apps[i];
                if (pinnedAppSet[a.key]) continue;
                if (a.boost > 0 && fr < 6) { a.section = "Frequently Used"; fr++; }
                out.push(a);
            }
            return out;
        }

        const topApps = apps.slice(0, 6);
        const wins = windowItems(terms, 4);
        const cmds = commandItems(terms, 4);
        const snips = emojiSnippet.snippets.length > 0 ? snippetItems(terms, 4) : [];
        // Include dsearch fast lexical/BM25 matches in All mode.
        const files = q.length >= 2 ? fileItemsFromCache(terms, 24) : [];

        // Score-aware ranking: strong app/window/command matches come first, while exact/prefix
        // filename matches rank ahead of weak fuzzy app/command hits so exact files aren't buried.
        const strongApps = topApps.filter(a => (a.score - (a.boost || 0)) >= 250);
        const weakApps = topApps.filter(a => (a.score - (a.boost || 0)) < 250);
        const strongWins = wins.filter(w => w.score >= 250);
        const weakWins = wins.filter(w => w.score < 250);
        const strongCmds = cmds.filter(c => c.score >= 250);
        const weakCmds = cmds.filter(c => c.score < 250);
        const exactFiles = files.filter(f => f.score >= 1400);
        const otherFiles = files.filter(f => f.score < 1400);

        let out = pinned.slice();
        out = out.concat(strongApps, strongWins, strongCmds, exactFiles, weakApps, weakWins, weakCmds, snips, otherFiles);
        if (!url) out = out.concat(webItems(q));
        return out;
    }

    function computeResults() {
        const _rev = root.providerRevision;
        if (!root.visible) return [];
        const q = query.trim();
        const terms = q.toLowerCase().split(/\s+/).filter(t => t.length > 0);
        if (mode === "dmenu") return dmenuItems(terms);
        if (mode === "hidden") return appItems(terms, true);
        if (mode === "clipboard") return clipboardItems(terms);
        if (mode === "files") return fileItemsFromCache(terms, 80);
        if (mode === "emoji") return emojiItems(terms);
        if (mode === "snippets") return snippetItems(terms, 150);
        if (mode === "wallpapers") return wallpaperItems(terms);
        if (mode === "widgets" || mode === "widgetdata") return [];
        return rootItems(q, terms);
    }

    readonly property var results: computeResults()
    readonly property var current: results.length > 0 ? results[Math.max(0, Math.min(selected, results.length - 1))] : null
    readonly property bool grid: mode === "emoji"
    readonly property bool wallpaperGrid: mode === "wallpapers"
    readonly property bool widgetsMode: mode === "widgets"
    readonly property bool widgetDataMode: mode === "widgetdata"
    readonly property bool showPreview: !wallpaperGrid && !widgetsMode && !widgetDataMode && (root.isRagBangActive() || ((mode === "clipboard" || mode === "files" || mode === "snippets") || (mode === "all" && current !== null && current.preview !== undefined))) && results.length > 0

    onResultsChanged: {
        if (selected >= results.length) selected = Math.max(0, results.length - 1);
        Qt.callLater(ensureVisible);
    }
    onCurrentChanged: previewDebounce.restart()

    function ensureVisible() {
        if (wallpaperGrid) wallGridView.ensureVisible(selected);
        else if (grid) gridView.positionViewAtIndex(selected, GridView.Contain);
        else if (selected === 0) listView.positionViewAtBeginning();
        else listView.positionViewAtIndex(selected, ListView.Contain);
    }

    onSelectedChanged: ensureVisible()

    function emptyText() {
        if (mode === "dmenu") return "No matching options";
        if (mode === "hidden") return "No hidden apps";
        if (mode === "clipboard") return clipboardProvider.paused
            ? "Clipboard recording is paused (Incognito).\nClick Resume or press Ctrl+I to resume recording."
            : "No clipboard history yet.\nEnable the cliphist watcher: wl-paste --type text --watch cliphist store";
        if (mode === "files") {
            if (dsearch.lastError.length > 0) return dsearch.lastError;
            return fileIndexing ? "Indexing files, vectors & FTS5…" : "No matching files, images, or contents";
        }
        if (mode === "emoji") return emojiData.length === 0 ? "Loading emoji…" : "No emoji found";
        if (mode === "snippets") return emojiSnippet.snippets.length === 0 ? "No snippets yet.\nClick + New Snippet (or press Alt+N) to create one." : "No matching snippets";
        if (mode === "wallpapers") return wallpaperLoading ? "Scanning wallpapers…" : "No matching wallpapers in " + tilde(Config.wallpaperDir || "~/Pictures/Wallpapers");
        return "No results";
    }

    // ------------------------------------------------------------------ actions
    function _recordActionUsage(item, action) {
        if (!item || !item.key) return;
        const k = String(item.key);
        if (k.indexOf("cmd:") === 0 || k.indexOf("file:") === 0) {
            if (!action.keepOpen) bumpUsage(k);
        } else if (k.indexOf("bang-cmd:") === 0 || k.indexOf("bang-url:") === 0 || k.indexOf("bang-sh:") === 0 || k.indexOf("bang-rag:") === 0) {
            const parts = k.split(":");
            if (parts.length >= 2 && parts[1]) bumpUsage("bang:" + parts[1].toLowerCase());
        } else if (k.indexOf("bang-hint:") === 0) {
            const name = k.slice("bang-hint:".length).toLowerCase();
            if (name) bumpUsage("bang:" + name);
        }
    }

    function runAction(item, action) {
        if (!item || !action) return;
        const ck = item.key + "|" + action.label;
        if (action.confirm && confirmKey !== ck) {
            confirmKey = ck;
            confirmTimer.restart();
            return;
        }
        confirmKey = "";
        _recordActionUsage(item, action);
        action.run();
        if (!action.keepOpen) dismiss();
    }

    function confirmPendingAction() {
        if (!confirmKey) return;
        const split = confirmKey.indexOf("|");
        const itemKey = split >= 0 ? confirmKey.slice(0, split) : confirmKey;
        const actionLabel = split >= 0 ? confirmKey.slice(split + 1) : "";
        if (actionLabel.indexOf("Clear All History") === 0) {
            confirmKey = "";
            if (confirmTimer.running) confirmTimer.stop();
            clearClipboardHistory();
            return;
        }
        let item = null;
        for (let i = 0; i < results.length; i++) if (results[i].key === itemKey) { item = results[i]; break; }
        if (!item) { confirmKey = ""; return; }
        const actions = item.actions || [];
        for (let i = 0; i < actions.length; i++) {
            if (actions[i].label !== actionLabel) continue;
            const action = actions[i];
            confirmKey = "";
            if (confirmTimer.running) confirmTimer.stop();
            action.run();
            if (!action.keepOpen) dismiss();
            return;
        }
        confirmKey = "";
    }

    function move(delta) {
        if (actionsOpen) {
            const n = current ? current.actions.length : 0;
            if (n > 0) actionIndex = (actionIndex + delta + n) % n;
            return;
        }
        const n = results.length;
        if (n === 0) return;
        if (grid || wallpaperGrid) selected = Math.max(0, Math.min(n - 1, selected + delta));
        else selected = (selected + delta + n) % n;
    }

    function handleKey(ev) {
        const ctrl = (ev.modifiers & Qt.ControlModifier) !== 0;
        const alt = (ev.modifiers & Qt.AltModifier) !== 0;
        const shift = (ev.modifiers & Qt.ShiftModifier) !== 0;
        ev.accepted = true;
        if (confirmKey.length > 0) {
            if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Y) confirmPendingAction();
            else if (ev.key === Qt.Key_Escape || ev.key === Qt.Key_N) confirmKey = "";
            return;
        }
        if (snippetEditorOpen) {
            if (ev.key === Qt.Key_Escape) {
                snippetEditorOpen = false;
                focusTimer.restart();
                return;
            }
            ev.accepted = false;
            return;
        }
        // Mode shortcuts & global switching stay active even inside Widgets / Widget Data views
        if (ev.key === Qt.Key_Tab) { cycleMode(1); return; }
        if (ev.key === Qt.Key_Backtab) { cycleMode(-1); return; }
        if (alt && mode !== "dmenu" && ev.key >= Qt.Key_1 && ev.key <= Qt.Key_7 && (ev.key - Qt.Key_1) < modeOrder.length) {
            setMode(modeOrder[ev.key - Qt.Key_1]);
            return;
        }
        if (ctrl && ev.key === Qt.Key_Comma && mode !== "dmenu") {
            dismiss();
            Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "openSection", "overview"]);
            return;
        }
        // Delegate keyboard navigation inside Widgets view
        if (widgetsMode && widgetsViewLoader.item) {
            if (widgetsViewLoader.item.handleKey(ev)) return;
            if (ev.key === Qt.Key_Escape) { dismiss(); return; }
            if (ev.key === Qt.Key_Backspace && searchInput.text.length === 0) { setMode("all"); return; }
            ev.accepted = false;
            return;
        }
        // Delegate keyboard navigation inside Widget Data view (and its context menu)
        if (widgetDataMode) {
            if (widgetDataCtxOpen) {
                const cn = widgetDataCtxActions.length;
                if (ev.key === Qt.Key_Escape) { widgetDataCtxOpen = false; return; }
                if ((ev.key === Qt.Key_Down || (ctrl && ev.key === Qt.Key_N)) && cn > 0) {
                    widgetDataCtxIndex = (widgetDataCtxIndex + 1) % cn;
                    return;
                }
                if ((ev.key === Qt.Key_Up || (ctrl && ev.key === Qt.Key_P)) && cn > 0) {
                    widgetDataCtxIndex = (widgetDataCtxIndex - 1 + cn) % cn;
                    return;
                }
                if ((ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) && cn > 0) {
                    const act = widgetDataCtxActions[Math.max(0, Math.min(widgetDataCtxIndex, cn - 1))];
                    widgetDataCtxOpen = false;
                    if (act && typeof act.run === "function") act.run();
                    return;
                }
                return;
            }
            if (widgetDataLoader.item && widgetDataLoader.item.handleKey(ev)) return;
            if (ev.key === Qt.Key_Escape) { dismiss(); return; }
            if (ev.key === Qt.Key_Backspace && searchInput.text.length === 0) { setMode("all"); return; }
            ev.accepted = false;
            return;
        }
        // Dedicated keyboard-first bindings for integrated Wallpaper mode
        if (wallpaperGrid && !actionsOpen) {
            if (ctrl && ev.key === Qt.Key_T) {
                Theme.toggleMode();
                return;
            }
            if (ctrl && ev.key === Qt.Key_F) {
                wallpaperSearchActive = true;
                return;
            }
            if (!wallpaperSearchActive) {
                if (ev.key === Qt.Key_Slash) {
                    wallpaperSearchActive = true;
                    return;
                }
                if (ev.key === Qt.Key_Q) {
                    dismiss();
                    return;
                }
                if (ev.key === Qt.Key_H) { move(-1); return; }
                if (ev.key === Qt.Key_L) { move(1); return; }
                if (ev.key === Qt.Key_J) { move(wallGridCols); return; }
                if (ev.key === Qt.Key_K) { move(-wallGridCols); return; }
                if (ev.key === Qt.Key_R && !ctrl && !alt) { applyRandomWallpaper(false); return; }
                if (ev.key === Qt.Key_Space && current) {
                    runAction(current, current.actions[shift ? 1 : 0]);
                    return;
                }
                // Typing any other printable character immediately enters filter mode
                if (!ctrl && !alt && ev.text && ev.text.length === 1 && ev.text.charCodeAt(0) >= 33) {
                    wallpaperSearchActive = true;
                    searchInput.text = searchInput.text + ev.text;
                    searchInput.cursorPosition = searchInput.text.length;
                    return;
                }
            } else {
                if (ev.key === Qt.Key_Escape) {
                    if (searchInput.text.length > 0) searchInput.text = "";
                    wallpaperSearchActive = false;
                    return;
                }
                if (ev.key === Qt.Key_Down && searchInput.text.length === 0) {
                    wallpaperSearchActive = false;
                    move(wallGridCols);
                    return;
                }
            }
            if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                if (current) {
                    wallpaperSearchActive = false;
                    runAction(current, current.actions[shift ? 1 : 0]);
                }
                return;
            }
            if (ev.key === Qt.Key_Down) { move(wallGridCols); return; }
            if (ev.key === Qt.Key_Up) { move(-wallGridCols); return; }
            if (ev.key === Qt.Key_Left && (!wallpaperSearchActive || searchInput.text.length === 0)) { move(-1); return; }
            if (ev.key === Qt.Key_Right && (!wallpaperSearchActive || searchInput.text.length === 0)) { move(1); return; }
            if (ev.key === Qt.Key_Home && !wallpaperSearchActive) { selected = 0; return; }
            if (ev.key === Qt.Key_End && !wallpaperSearchActive && results.length > 0) { selected = results.length - 1; return; }
            if (ev.key === Qt.Key_PageDown) { move(wallGridCols * 2); return; }
            if (ev.key === Qt.Key_PageUp) { move(-wallGridCols * 2); return; }
        }
        switch (ev.key) {
        case Qt.Key_Delete:
            if (!actionsOpen && mode === "clipboard" && current && current.rawLine) {
                deleteClipboardEntry(current.rawLine);
                return;
            }
            if (!actionsOpen && mode === "snippets" && current && current.snippetId) {
                const delAct = (current.actions || []).find(a => a.label.indexOf("Delete Snippet") === 0);
                if (delAct) { runAction(current, delAct); return; }
            }
            break;
        case Qt.Key_I:
            if (ctrl && mode === "clipboard") {
                clipboardProvider.togglePaused();
                return;
            }
            break;
        case Qt.Key_D:
            if (ctrl && mode === "clipboard" && clipLines.length > 0) {
                actionsOpen = false;
                runAction(current || { key: "clip:all" }, {
                    label: "Clear All History (Ctrl+D)",
                    confirm: true,
                    keepOpen: true,
                    run: () => root.clearClipboardHistory()
                });
                return;
            }
            break;
        case Qt.Key_Escape:
            if (actionsOpen) actionsOpen = false; else dismiss();
            return;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            if (current) {
                if (actionsOpen) {
                    const a = current.actions[actionIndex];
                    actionsOpen = false;
                    runAction(current, a);
                } else {
                    const idx = ctrl ? 1 : (alt ? 2 : 0);
                    runAction(current, current.actions[idx] || current.actions[0]);
                }
            }
            return;
        case Qt.Key_Down:
            move(grid ? gridCols : 1);
            return;
        case Qt.Key_Up:
            move(grid ? -gridCols : -1);
            return;
        case Qt.Key_PageDown: move(8); return;
        case Qt.Key_PageUp: move(-8); return;
        case Qt.Key_Left: if (grid && !actionsOpen) { move(-1); return; } break;
        case Qt.Key_Right: if (grid && !actionsOpen) { move(1); return; } break;
        case Qt.Key_E:
            if (ctrl && current) {
                const targetPath = current.filePath || (current.preview && current.preview.path) || "";
                if (targetPath && targetPath.charAt(0) === "/") {
                    actionsOpen = false;
                    openInNeovim(targetPath, current.fileLine || 0);
                    dismiss();
                    return;
                }
            }
            break;
        case Qt.Key_C:
            if (ctrl && searchInput.selectedText.length === 0 && current) {
                const pathToCopy = current.copyPath || current.filePath || (current.preview && current.preview.path) || current.title || "";
                if (pathToCopy) {
                    Quickshell.execDetached(["wl-copy", String(pathToCopy)]);
                    Notify.status("Copied path: " + String(pathToCopy).slice(0, 60));
                    return;
                }
            }
            break;
        case Qt.Key_Y:
            if (ctrl && current) {
                const snippetToCopy = current.copySnippet || current.subtitle || current.title || "";
                if (snippetToCopy) {
                    Quickshell.execDetached(["wl-copy", String(snippetToCopy)]);
                    Notify.status("Copied snippet");
                    return;
                }
            }
            break;
        case Qt.Key_O:
            if (ctrl && current && current.preview) {
                const imgPath = current.preview.path || current.filePath || "";
                if (imgPath && !current.preview.isDir && isImageName(imgPath)) {
                    actionsOpen = false;
                    ocrImageFile(imgPath);
                    dismiss();
                    return;
                }
            }
            break;
        case Qt.Key_B:
        case Qt.Key_K:
            if (ctrl) { actionsOpen = !actionsOpen; actionIndex = 0; return; }
            break;
        case Qt.Key_N:
            if (ctrl) { move(1); return; }
            if (alt && mode === "snippets") {
                root.openNewSnippetEditor();
                return;
            }
            break;
        case Qt.Key_P:
            // Ctrl+P ALWAYS navigates up (matching Ctrl+N down); Alt+P or Ctrl+Shift+P toggles pin.
            if (ctrl && !shift && !alt) {
                move(-1);
                return;
            }
            if ((alt || (ctrl && shift)) && !actionsOpen && current) {
                if (mode === "all" && current.key && (current.key.indexOf("app:") === 0 || current.key.indexOf("cmd:") === 0)) {
                    togglePinned(current.key);
                    return;
                }
                if (mode === "clipboard") {
                    if (current.isPinnedClip) {
                        toggleClipboardPin({ isPinnedClip: true, pinnedClipId: current.pinnedClipId, imagePath: current.pinnedClipImagePath || "" });
                    } else if (current.clipEntryMeta) {
                        toggleClipboardPin({ isPinnedClip: false, entry: current.clipEntryMeta });
                    }
                    return;
                }
            }
            break;
        case Qt.Key_Backspace:
            if (searchInput.text.length === 0 && mode !== "all" && mode !== "dmenu") { setMode("all"); return; }
            break;
        }
        ev.accepted = false;
    }

    function openNewSnippetEditor() {
        snipTitleIn.text = "";
        snipTriggerIn.text = "";
        snipCatIn.text = "Snippets";
        snipBodyIn.text = "";
        snippetEditorOpen = true;
        Qt.callLater(() => snipTitleIn.forceActiveFocus());
    }

    function isRichDocName(p) { return Helpers.isRichDocName(p); }

    function loadRichDocPreview(path, pageNum, itKey, fallbackSnippet, extraMeta, setFn) {
        const scriptPath = Quickshell.shellPath("scripts/doc_preview.py");
        const pg = Math.max(1, Number(pageNum) || 1);
        runCapture(["python3", scriptPath, "file", String(path), "--page", String(pg), "--scale", "600"], function (raw) {
            try {
                const doc = JSON.parse(raw);
                if (!doc || doc.kind === "missing") return;
                const meta = [
                    ["Kind", String(doc.format || doc.kind || "Document")],
                    ["Size", String(doc.sizeText || "—")]
                ];
                if (doc.pageCount > 0) {
                    const unit = (doc.format === "PPTX" || doc.format === "ODP") ? "Slides"
                        : ((doc.format === "XLSX" || doc.format === "ODS") ? "Sheets" : "Pages");
                    meta.push([unit, String(doc.pageCount)]);
                }
                if (doc.mtime > 0) {
                    meta.push(["Modified", new Date(Number(doc.mtime) * 1000).toLocaleString()]);
                }
                if (Array.isArray(extraMeta)) {
                    for (let i = 0; i < extraMeta.length; i++) meta.push(extraMeta[i]);
                }
                meta.push(["Path", tilde(String(path))]);

                const body = String(doc.excerpt || fallbackSnippet || "");
                if (doc.thumbPath && doc.thumbPath.length > 0) {
                    setFn({
                        kind: "image",
                        isPage: doc.kind === "pdf",
                        key: itKey,
                        source: "file://" + doc.thumbPath,
                        ocrText: body,
                        meta: meta
                    });
                } else if (body.length > 0) {
                    setFn({
                        kind: "text",
                        key: itKey,
                        text: body,
                        meta: meta
                    });
                } else {
                    setFn({ kind: "info", key: itKey, meta: meta });
                }
            } catch (e) {}
        });
    }

    // ------------------------------------------------------------------ richer preview
    function loadPreview() {
        const it = current;
        if (!showPreview || !it || !it.preview) return;
        if (previewData.key === it.key) return;
        const pv = it.preview;
        const my = ++previewSeq;
        const set = (d) => { if (my === root.previewSeq) root.previewData = d; };

        if (pv.kind === "rag") {
            set({
                kind: "rag",
                key: it.key,
                status: pv.status || dsearch.ragStatus,
                answer: pv.answer !== undefined ? pv.answer : dsearch.ragAnswer,
                sources: Array.isArray(pv.sources) ? pv.sources : dsearch.ragSources,
                error: pv.error || dsearch.ragError
            });
        } else if (pv.type === "dsearch") {
            if (pv.kind === "calendar") {
                set({
                    kind: "text",
                    key: it.key,
                    text: String(pv.title || "") + "\n\n" + String(pv.snippet || pv.path || ""),
                    meta: [["Kind", "Calendar Event"], ["When", String(pv.path || "")]]
                });
                return;
            }
            const immediateMeta = [
                ["Kind", String(pv.kind || "file")],
                ["Path", tilde(String(pv.path || pv.id || ""))]
            ];
            const pvPath = String(pv.path || "");
            if (!pv.isDir && isImageName(pvPath)) {
                set({ kind: "image", key: it.key, source: "file://" + pvPath, ocrText: String(pv.snippet || ""), meta: immediateMeta });
            } else if (!pv.isDir && isRichDocName(pvPath)) {
                set({ kind: "text", key: it.key, text: String(pv.snippet || "Rendering document preview…"), meta: immediateMeta });
                loadRichDocPreview(pvPath, pv.page || 1, it.key, String(pv.snippet || ""), pv.page ? [["Match", "Page " + pv.page]] : [], set);
                return;
            } else {
                set({ kind: "text", key: it.key, text: String(pv.snippet || "Loading preview…"), meta: immediateMeta });
            }
            dsearch.fetchPreview(pv, function (data) {
                if (!data) return;
                const resolvedPath = String(data.path || data.url || pv.path || "");
                if (!data.isDir && isRichDocName(resolvedPath)) {
                    loadRichDocPreview(resolvedPath, pv.page || 1, it.key, String(data.excerpt || pv.snippet || ""), [], set);
                    return;
                }
                const meta = [["Kind", String(data.kind || pv.kind || "file")]];
                if (data.size) meta.push(["Size", humanSize(Number(data.size))]);
                if (data.mtime || data.updated_at) {
                    meta.push(["Updated", new Date(Number(data.mtime || data.updated_at) * 1000).toLocaleString()]);
                }
                if (data.site_name) meta.push(["Site", String(data.site_name)]);
                if (data.author) meta.push(["Author", String(data.author)]);
                meta.push(["Path", tilde(resolvedPath)]);

                const ocrCombined = [data.caption_text ? ("[Caption] " + data.caption_text) : "", data.ocr_text || ""].filter(s => s.length > 0).join("\n\n");
                if (!data.isDir && isImageName(resolvedPath)) {
                    set({ kind: "image", key: it.key, source: "file://" + resolvedPath, ocrText: ocrCombined || String(pv.snippet || ""), meta: meta });
                } else {
                    const body = String(data.excerpt || ocrCombined || pv.snippet || "");
                    set({ kind: body.length > 0 ? "text" : "info", key: it.key, text: body, meta: meta });
                }
            });
        } else if (pv.type === "clip") {
            clipboardProvider.fetchPreview(pv, it.key, set);
        } else if (pv.type === "snippet") {
            const meta = [["Type", "Snippet"]];
            if (pv.trigger) meta.push(["Trigger", String(pv.trigger)]);
            if (pv.category) meta.push(["Category", String(pv.category)]);
            set({ kind: "text", key: it.key, text: String(pv.text || ""), meta: meta });
        }
    }

    // ------------------------------------------------------------------ UI
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.42)
        opacity: root.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        MouseArea { anchors.fill: parent; onClicked: root.dismiss() }
    }

    // Constant 760x520 frame across all modes using Theme.popupRadius
    Rectangle {
        id: card
        width: 760
        height: 520
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.14)
        radius: Theme.popupRadius
        color: Theme.surface
        border.width: 1
        border.color: Theme.outline_variant
        clip: true

        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : 0.98
        transformOrigin: Item.Top
        Behavior on opacity { NumberAnimation { duration: 130 } }
        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // ---- search row
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 50

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 10

                    Text {
                        text: root.mode === "dmenu" ? "󰘳"
                            : (root.mode === "snippets" ? "󰅍"
                            : (root.mode === "wallpapers" ? "󰸉"
                            : (root.mode === "widgets" ? "󰕮"
                            : (root.mode === "widgetdata" ? "󰆼"
                            : (root.mode === "clipboard" ? "󰅌"
                            : (root.mode === "emoji" ? "󰞅"
                            : (root.mode === "files" ? "󰈔"
                            : (root.query.charAt(0) === "!"
                                ? (root.currentBangType() === "dsearch-rag" ? "󰚩"
                                : (root.currentBangType() === "dsearch-filter" ? "󰍉"
                                : ((["cmd", "command", "sh", "shell"].indexOf(root.currentBangType()) >= 0) ? "󰆍" : "󰖟")))
                                : "󰍉"))))))))
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(15, Math.round(18 * Config.fontScale))
                        color: Theme.primary
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        readOnly: root.wallpaperGrid && !root.wallpaperSearchActive
                        color: Theme.on_surface
                        selectionColor: Theme.primary
                        selectedTextColor: Theme.on_primary
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(13, Math.round(15 * Config.fontScale))
                        clip: true
                        Accessible.role: Accessible.EditableText
                        Accessible.name: root.mode === "dmenu" ? root.dmenuPrompt : ("Launcher search (" + (root.modeMeta[root.mode] ? root.modeMeta[root.mode].label : root.mode) + ")")

                        MouseArea {
                            anchors.fill: parent
                            visible: root.wallpaperGrid && !root.wallpaperSearchActive
                            cursorShape: Qt.IBeamCursor
                            onClicked: {
                                root.wallpaperSearchActive = true;
                                searchInput.forceActiveFocus();
                            }
                        }

                        onTextChanged: {
                            if (root.mode === "all" && text.length === 1 && root.sigils[text] !== undefined) {
                                const m = root.sigils[text];
                                text = "";
                                root.setMode(m);
                                return;
                            }
                            root.query = text;
                            root.selected = 0;
                            root.actionsOpen = false;
                            root.dispatchDsearchForQuery(text);
                        }
                        Keys.onPressed: (ev) => root.handleKey(ev)

                        Text {
                            visible: searchInput.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.mode === "dmenu" ? root.dmenuPrompt : (root.modeMeta[root.mode] ? root.modeMeta[root.mode].hint : "Search…")
                            color: Theme.on_surface_variant
                            font: searchInput.font
                            elide: Text.ElideRight
                            width: parent.width
                        }
                    }

                    // Wallpaper navigation / search mode indicator pill
                    Rectangle {
                        visible: root.wallpaperGrid
                        Layout.preferredWidth: wpModeLbl.implicitWidth + 14
                        Layout.preferredHeight: 22
                        radius: Config.cornerRadius
                        color: root.wallpaperSearchActive ? Theme.alpha(Theme.primary, 0.20) : Theme.surface_variant
                        border.width: 1
                        border.color: root.wallpaperSearchActive ? Theme.primary : Theme.outline_variant
                        Accessible.role: Accessible.Button
                        Accessible.name: root.wallpaperSearchActive ? "Exit wallpaper filter mode" : "Filter wallpapers"
                        Text {
                            id: wpModeLbl
                            anchors.centerIn: parent
                            text: root.wallpaperSearchActive ? "FILTER · Esc nav" : "NAV · / filter"
                            color: root.wallpaperSearchActive ? Theme.primary : Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                            font.bold: root.wallpaperSearchActive
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.wallpaperSearchActive = !root.wallpaperSearchActive;
                                if (!root.wallpaperSearchActive && searchInput.text.length > 0) searchInput.text = "";
                                searchInput.forceActiveFocus();
                            }
                        }
                    }

                    Rectangle {
                        visible: searchInput.text.length > 0
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        radius: Config.cornerRadius
                        color: clearMouse.containsMouse ? Theme.alpha(Theme.foreground, 0.14) : Theme.surface_variant
                        border.width: 1
                        border.color: Theme.outline_variant
                        Accessible.role: Accessible.Button
                        Accessible.name: "Clear search query"
                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                            color: Theme.on_surface_variant
                        }
                        MouseArea {
                            id: clearMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { searchInput.text = ""; searchInput.forceActiveFocus(); }
                        }
                    }
                }
            }

            // ---- compact mode tab bar / shortcut hint strip (Alt+1..7 & sigils)
            Rectangle {
                visible: root.mode !== "dmenu" && root.mode !== "hidden"
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                color: Theme.alpha(Theme.surface_variant, 0.35)

                Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Theme.outline_variant }

                Flickable {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    contentWidth: modeTabRow.implicitWidth
                    contentHeight: height
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Row {
                        id: modeTabRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Repeater {
                            model: root.modeOrder
                            delegate: Rectangle {
                                id: mTab
                                required property string modelData
                                required property int index
                                readonly property var meta: root.modeMeta[modelData] || ({ shortLabel: modelData, glyph: "", sigil: "" })
                                readonly property bool active: root.mode === modelData

                                width: mTabContent.implicitWidth + 14
                                height: 22
                                radius: Config.cornerRadius
                                color: active
                                    ? Theme.alpha(Theme.primary, 0.18)
                                    : (mTabMouse.containsMouse ? Theme.alpha(Theme.foreground, 0.08) : "transparent")
                                border.width: active ? 1 : 0
                                border.color: Theme.alpha(Theme.primary, 0.55)
                                Accessible.role: Accessible.PageTab
                                Accessible.name: (meta.label || modelData) + " mode (Alt+" + (index + 1) + ")"

                                Row {
                                    id: mTabContent
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: mTab.meta.glyph || ""
                                        color: mTab.active ? Theme.primary : Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: mTab.meta.shortLabel || mTab.modelData
                                        color: mTab.active ? Theme.on_surface : Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                                        font.bold: mTab.active
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: mTab.meta.sigil ? mTab.meta.sigil : ("⌥" + (mTab.index + 1))
                                        color: mTab.active ? Theme.primary : Theme.outline
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                                    }
                                }

                                MouseArea {
                                    id: mTabMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setMode(mTab.modelData)
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.outline_variant }

            // ---- inline dsearch daemon error / offline warning banner
            Rectangle {
                visible: dsearch.lastError.length > 0 && (
                    root.mode === "files"
                    || (root.mode === "all" && (root.query.trim().length >= 2 || root.isRagBangActive() || root.currentBangType() === "dsearch-filter"))
                )
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                color: Theme.alpha(Theme.warning, 0.14)

                Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Theme.alpha(Theme.warning, 0.45) }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 8

                    Text {
                        text: "󰀦"
                        color: Theme.warning
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                    }
                    Text {
                        Layout.fillWidth: true
                        text: dsearch.lastError
                        elide: Text.ElideRight
                        color: Theme.on_surface
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                    Rectangle {
                        width: startDsLbl.implicitWidth + 12
                        height: 22
                        radius: Config.cornerRadius
                        color: startDsM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.18)
                        border.width: 1
                        border.color: Theme.primary
                        Accessible.role: Accessible.Button
                        Accessible.name: "Start dsearch daemon"
                        Text {
                            id: startDsLbl
                            anchors.centerIn: parent
                            text: "Start Daemon"
                            color: startDsM.containsMouse ? Theme.on_primary : Theme.primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                            font.bold: true
                        }
                        MouseArea {
                            id: startDsM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.startDsearchDaemon()
                        }
                    }
                    Rectangle {
                        width: retryDsLbl.implicitWidth + 12
                        height: 22
                        radius: Config.cornerRadius
                        color: retryDsM.containsMouse ? Theme.surface_variant : "transparent"
                        border.width: 1
                        border.color: Theme.outline_variant
                        Accessible.role: Accessible.Button
                        Accessible.name: "Retry search"
                        Text {
                            id: retryDsLbl
                            anchors.centerIn: parent
                            text: "Retry"
                            color: Theme.on_surface
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                        }
                        MouseArea {
                            id: retryDsM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                dsearch.loadConfig();
                                root.dispatchDsearchForQuery(root.query);
                            }
                        }
                    }
                }
            }

            // ---- inline Clipboard Incognito / Pause strip
            Rectangle {
                visible: root.mode === "clipboard"
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                color: clipboardProvider.paused ? Theme.alpha(Theme.warning, 0.14) : Theme.alpha(Theme.surface_variant, 0.25)

                Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: clipboardProvider.paused ? Theme.alpha(Theme.warning, 0.45) : Theme.outline_variant }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 8

                    Text {
                        text: clipboardProvider.paused ? "󰈉" : "󰅌"
                        color: clipboardProvider.paused ? Theme.warning : Theme.primary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                    Text {
                        Layout.fillWidth: true
                        text: clipboardProvider.paused
                            ? "Incognito active · new copies are not recorded"
                            : (((root.store.pinnedClips || []).length > 0 ? ((root.store.pinnedClips || []).length + " pinned · ") : "") + "Alt+P Pin · Del Delete · Ctrl+D Clear")
                        elide: Text.ElideRight
                        color: clipboardProvider.paused ? Theme.on_surface : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        font.bold: clipboardProvider.paused
                    }
                    Rectangle {
                        width: clipPauseLbl.implicitWidth + 14
                        height: 22
                        radius: Config.cornerRadius
                        color: clipboardProvider.paused
                            ? (clipPauseM.containsMouse ? Theme.warning : Theme.alpha(Theme.warning, 0.22))
                            : (clipPauseM.containsMouse ? Theme.surface_variant : "transparent")
                        border.width: 1
                        border.color: clipboardProvider.paused ? Theme.warning : Theme.outline_variant
                        Accessible.role: Accessible.Button
                        Accessible.name: clipboardProvider.paused ? "Resume clipboard recording" : "Pause clipboard recording (Incognito)"
                        Text {
                            id: clipPauseLbl
                            anchors.centerIn: parent
                            text: clipboardProvider.pauseBusy
                                ? "Updating…"
                                : (clipboardProvider.paused ? "󰐊 Resume (^I)" : "󰏤 Pause / Incognito (^I)")
                            color: clipboardProvider.paused
                                ? (clipPauseM.containsMouse ? Theme.on_warning : Theme.warning)
                                : Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                            font.bold: clipboardProvider.paused
                        }
                        MouseArea {
                            id: clipPauseM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: clipboardProvider.togglePaused()
                        }
                    }
                }
            }

            // ---- inline Snippets toolbar
            Rectangle {
                visible: root.mode === "snippets"
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                color: Theme.alpha(Theme.surface_variant, 0.25)

                Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Theme.outline_variant }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: root.snippetEditorOpen
                            ? "New Snippet · Variables: {date} {time} {datetime} {iso} {clipboard}"
                            : "Variables: {date} {time} {clipboard} · Del delete"
                        elide: Text.ElideRight
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                    }
                    Rectangle {
                        width: newSnipLbl.implicitWidth + 14
                        height: 22
                        radius: Config.cornerRadius
                        color: root.snippetEditorOpen
                            ? Theme.surface_variant
                            : (newSnipM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.18))
                        border.width: 1
                        border.color: root.snippetEditorOpen ? Theme.outline_variant : Theme.primary
                        Accessible.role: Accessible.Button
                        Accessible.name: root.snippetEditorOpen ? "Cancel new snippet" : "Create new snippet"
                        Text {
                            id: newSnipLbl
                            anchors.centerIn: parent
                            text: root.snippetEditorOpen ? "✕ Cancel (Esc)" : "+ New Snippet (Alt+N)"
                            color: root.snippetEditorOpen
                                ? Theme.on_surface
                                : (newSnipM.containsMouse ? Theme.on_primary : Theme.primary)
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                            font.bold: !root.snippetEditorOpen
                        }
                        MouseArea {
                            id: newSnipM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.snippetEditorOpen) {
                                    root.snippetEditorOpen = false;
                                    focusTimer.restart();
                                } else {
                                    root.openNewSnippetEditor();
                                }
                            }
                        }
                    }
                }
            }

            // ---- body
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    ListView {
                        id: listView
                        anchors.fill: parent
                        anchors.margins: 6
                        visible: !root.grid && !root.wallpaperGrid && !root.widgetsMode && !root.widgetDataMode && !(root.mode === "snippets" && root.snippetEditorOpen) && root.results.length > 0
                        clip: true
                        model: root.results
                        boundsBehavior: Flickable.StopAtBounds
                        reuseItems: false

                        delegate: ResultDelegate {
                            width: listView.width
                            selectedIndex: root.selected
                            showSectionHeader: index === 0 || root.results[index - 1].section !== modelData.section
                            highlightFn: root.highlight
                            iconSrcFn: root.iconSrc
                            onHovered: (rowIndex) => root.selected = rowIndex
                            onActivated: (item) => root.runAction(item, item.actions[0])
                            onContextRequested: (rowIndex) => {
                                root.selected = rowIndex;
                                root.actionsOpen = true;
                                root.actionIndex = 0;
                            }
                        }
                    }

                    GridView {
                        id: gridView
                        anchors.fill: parent
                        anchors.margins: 8
                        visible: root.grid && !root.wallpaperGrid && root.results.length > 0
                        clip: true
                        model: root.results
                        boundsBehavior: Flickable.StopAtBounds
                        cellWidth: Math.floor(width / Math.max(1, Math.floor(width / 54)))
                        cellHeight: 52
                        onWidthChanged: root.gridCols = Math.max(1, Math.floor(width / 54))

                        delegate: Item {
                            id: cell
                            required property var modelData
                            required property int index
                            width: gridView.cellWidth
                            height: gridView.cellHeight

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 2
                                radius: 0
                                color: index === root.selected ? Theme.alpha(Theme.primary, 0.20) : "transparent"
                                border.width: index === root.selected ? 1 : 0
                                border.color: Theme.alpha(Theme.primary, 0.6)
                                Text {
                                    anchors.centerIn: parent
                                    text: cell.modelData.glyph
                                    font.pixelSize: Math.max(20, Math.round(26 * Config.fontScale))
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onPositionChanged: root.selected = cell.index
                                    onClicked: (m) => {
                                        root.selected = cell.index;
                                        if (m.button === Qt.RightButton) {
                                            root.actionsOpen = true;
                                            root.actionIndex = 0;
                                        } else {
                                            root.runAction(cell.modelData, cell.modelData.actions[0]);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---- Integrated Wallpaper Picker Grid (extracted to WallpaperPickerView.qml)
                    WallpaperPickerView {
                        id: wallGridView
                        anchors.fill: parent
                        anchors.margins: 8
                        visible: root.wallpaperGrid && root.results.length > 0
                        items: root.wallpaperGrid ? root.results : []
                        selectedIndex: root.selected
                        onWidthChanged: root.wallGridCols = cols
                        onItemHovered: (idx) => { root.selected = idx; }
                        onItemActivated: (item, actIdx) => {
                            if (item && item.actions && item.actions[actIdx]) {
                                root.runAction(item, item.actions[actIdx]);
                            }
                        }
                        onItemContextRequested: (idx) => {
                            root.selected = idx;
                            root.actionsOpen = true;
                            root.actionIndex = 0;
                        }
                    }

                    // ---- Integrated Desktop Widgets View (same 760x520 Launcher frame; lazy-loaded)
                    Loader {
                        id: widgetsViewLoader
                        anchors.fill: parent
                        active: root.widgetsMode
                        visible: root.widgetsMode
                        sourceComponent: WidgetsView {
                            anchors.fill: parent
                            searchQuery: root.widgetsMode ? root.query : ""
                        }
                    }

                    // ---- Inline New Snippet Editor (Snippets mode)
                    Rectangle {
                        visible: root.mode === "snippets" && root.snippetEditorOpen
                        anchors.fill: parent
                        anchors.margins: 12
                        radius: Config.cornerRadius
                        color: Theme.alpha(Theme.surface_variant, 0.45)
                        border.width: 1
                        border.color: Theme.outline_variant

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3
                                    Text { text: "Title"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                                    Rectangle {
                                        Layout.fillWidth: true; height: 30; radius: Config.cornerRadius
                                        color: Theme.surface; border.width: 1; border.color: snipTitleIn.activeFocus ? Theme.primary : Theme.outline_variant
                                        TextInput {
                                            id: snipTitleIn
                                            anchors.fill: parent; anchors.margins: 7
                                            verticalAlignment: Text.AlignVCenter
                                            color: Theme.on_surface; selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; selectByMouse: true; clip: true
                                            Accessible.role: Accessible.EditableText; Accessible.name: "Snippet title"
                                            Keys.onEscapePressed: { root.snippetEditorOpen = false; focusTimer.restart(); }
                                            Keys.onTabPressed: snipTriggerIn.forceActiveFocus()
                                            Text { visible: snipTitleIn.text.length === 0; anchors.verticalCenter: parent.verticalCenter; text: "e.g. Email Signature"; color: Theme.outline; font: snipTitleIn.font }
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.preferredWidth: 140
                                    spacing: 3
                                    Text { text: "Trigger"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                                    Rectangle {
                                        Layout.fillWidth: true; height: 30; radius: Config.cornerRadius
                                        color: Theme.surface; border.width: 1; border.color: snipTriggerIn.activeFocus ? Theme.primary : Theme.outline_variant
                                        TextInput {
                                            id: snipTriggerIn
                                            anchors.fill: parent; anchors.margins: 7
                                            verticalAlignment: Text.AlignVCenter
                                            color: Theme.on_surface; selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; selectByMouse: true; clip: true
                                            Accessible.role: Accessible.EditableText; Accessible.name: "Snippet trigger keyword"
                                            Keys.onEscapePressed: { root.snippetEditorOpen = false; focusTimer.restart(); }
                                            Keys.onTabPressed: snipCatIn.forceActiveFocus()
                                            Text { visible: snipTriggerIn.text.length === 0; anchors.verticalCenter: parent.verticalCenter; text: "e.g. sig"; color: Theme.outline; font: snipTriggerIn.font }
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.preferredWidth: 140
                                    spacing: 3
                                    Text { text: "Category"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                                    Rectangle {
                                        Layout.fillWidth: true; height: 30; radius: Config.cornerRadius
                                        color: Theme.surface; border.width: 1; border.color: snipCatIn.activeFocus ? Theme.primary : Theme.outline_variant
                                        TextInput {
                                            id: snipCatIn
                                            anchors.fill: parent; anchors.margins: 7
                                            verticalAlignment: Text.AlignVCenter
                                            color: Theme.on_surface; selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; selectByMouse: true; clip: true
                                            Accessible.role: Accessible.EditableText; Accessible.name: "Snippet category"
                                            Keys.onEscapePressed: { root.snippetEditorOpen = false; focusTimer.restart(); }
                                            Keys.onTabPressed: snipBodyIn.forceActiveFocus()
                                        }
                                    }
                                }
                            }

                            Text { text: "Snippet Text (supports {date}, {time}, {datetime}, {iso}, {clipboard})"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Config.cornerRadius
                                color: Theme.surface
                                border.width: 1
                                border.color: snipBodyIn.activeFocus ? Theme.primary : Theme.outline_variant
                                clip: true

                                Flickable {
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    contentWidth: width
                                    contentHeight: Math.max(height, snipBodyIn.implicitHeight)
                                    clip: true

                                    TextEdit {
                                        id: snipBodyIn
                                        width: parent.width
                                        color: Theme.on_surface
                                        selectionColor: Theme.primary
                                        selectedTextColor: Theme.on_primary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize
                                        wrapMode: TextEdit.Wrap
                                        selectByMouse: true
                                        Accessible.role: Accessible.EditableText
                                        Accessible.name: "Snippet body text"
                                        Keys.onEscapePressed: { root.snippetEditorOpen = false; focusTimer.restart(); }
                                        Text {
                                            visible: snipBodyIn.text.length === 0
                                            text: "Enter snippet content here…\ne.g. Reviewed on {date}: {clipboard}"
                                            color: Theme.outline
                                            font: snipBodyIn.font
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    width: 84; height: 30; radius: Config.cornerRadius
                                    color: snipCancelM.containsMouse ? Theme.surface_variant : Theme.surface
                                    border.width: 1; border.color: Theme.outline_variant
                                    Accessible.role: Accessible.Button; Accessible.name: "Cancel snippet creation"
                                    Text { anchors.centerIn: parent; text: "Cancel"; color: Theme.on_surface; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall }
                                    MouseArea {
                                        id: snipCancelM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: { root.snippetEditorOpen = false; focusTimer.restart(); }
                                    }
                                }

                                Rectangle {
                                    width: 112; height: 30; radius: Config.cornerRadius
                                    color: snipBodyIn.text.trim().length > 0 ? Theme.primary : Theme.surface_variant
                                    border.width: 1; border.color: snipBodyIn.text.trim().length > 0 ? Theme.primary : Theme.outline_variant
                                    Accessible.role: Accessible.Button; Accessible.name: "Save new snippet"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "Save Snippet"
                                        color: snipBodyIn.text.trim().length > 0 ? Theme.on_primary : Theme.on_surface_variant
                                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (emojiSnippet.addSnippet(snipTitleIn.text, snipTriggerIn.text, snipCatIn.text, snipBodyIn.text)) {
                                                root.snippetEditorOpen = false;
                                                focusTimer.restart();
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---- Integrated Agnostic Widget Data Inspector View (lazy-loaded)
                    Item {
                        anchors.fill: parent
                        visible: root.widgetDataMode

                        Flickable {
                            id: widgetDataFlick
                            anchors.fill: parent
                            anchors.margins: 12
                            contentWidth: width
                            contentHeight: widgetDataLoader.item ? widgetDataLoader.item.implicitHeight : 0
                            boundsBehavior: Flickable.StopAtBounds
                            clip: true

                            Loader {
                                id: widgetDataLoader
                                width: parent.width
                                active: root.widgetDataMode
                                sourceComponent: WidgetDataView {
                                    width: parent ? parent.width : 0
                                    searchQuery: root.widgetDataMode ? root.query : ""
                                    onContextRequested: (title, actions) => {
                                        root.widgetDataCtxTitle = title;
                                        root.widgetDataCtxActions = actions;
                                        root.widgetDataCtxIndex = 0;
                                        root.widgetDataCtxOpen = true;
                                    }
                                    onEnsureVisibleY: (yPos, hVal) => {
                                        if (yPos < widgetDataFlick.contentY) {
                                            widgetDataFlick.contentY = Math.max(0, yPos - 6);
                                        } else if (yPos + hVal > widgetDataFlick.contentY + widgetDataFlick.height) {
                                            widgetDataFlick.contentY = Math.max(0, yPos + hVal - widgetDataFlick.height + 6);
                                        }
                                    }
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            visible: root.widgetDataCtxOpen
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            z: 98
                            onClicked: root.widgetDataCtxOpen = false
                        }

                        Rectangle {
                            visible: root.widgetDataCtxOpen && root.widgetDataCtxActions.length > 0
                            z: 99
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.rightMargin: 14
                            anchors.bottomMargin: 10
                            width: 240
                            height: wdCtxCol.implicitHeight + 12
                            radius: Theme.popupRadius
                            color: Theme.surface_variant
                            border.width: 1
                            border.color: Theme.outline

                            Column {
                                id: wdCtxCol
                                anchors.fill: parent
                                anchors.margins: 6
                                spacing: 2

                                Text {
                                    visible: root.widgetDataCtxTitle.length > 0
                                    leftPadding: 10
                                    topPadding: 3
                                    bottomPadding: 4
                                    text: root.widgetDataCtxTitle.toUpperCase()
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                                    font.bold: true
                                }

                                Repeater {
                                    model: root.widgetDataCtxActions
                                    delegate: Rectangle {
                                        id: wdAct
                                        required property var modelData
                                        required property int index
                                        readonly property bool hi: index === root.widgetDataCtxIndex || wdActM.containsMouse
                                        width: wdCtxCol.width
                                        height: 30
                                        radius: Config.cornerRadius
                                        color: hi ? Theme.alpha(Theme.primary, 0.22) : "transparent"
                                        border.width: hi ? 1 : 0
                                        border.color: Theme.alpha(Theme.primary, 0.5)
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.left: parent.left
                                            anchors.leftMargin: 10
                                            text: wdAct.modelData.label
                                            color: wdAct.modelData.danger ? Theme.error : Theme.on_surface
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSize
                                        }
                                        MouseArea {
                                            id: wdActM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: root.widgetDataCtxIndex = wdAct.index
                                            onClicked: {
                                                const fn = wdAct.modelData.run;
                                                root.widgetDataCtxOpen = false;
                                                if (typeof fn === "function") fn();
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: !root.widgetsMode && !root.widgetDataMode && !(root.mode === "snippets" && root.snippetEditorOpen) && root.results.length === 0
                        horizontalAlignment: Text.AlignHCenter
                        text: root.emptyText()
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                    }
                }

                // ---- modular preview pane (file/image/OCR/web/streamed RAG SSE)
                PreviewPane {
                    visible: root.showPreview && !(root.mode === "snippets" && root.snippetEditorOpen)
                    Layout.preferredWidth: 295
                    Layout.fillHeight: true
                    previewData: root.previewData
                    onSourceClicked: (source) => root.openRagSource(source)
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.outline_variant }

            // ---- footer
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                spacing: 14

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.widgetDataMode
                          ? "Widget data · right-click for options · Esc Close"
                          : (root.widgetsMode
                          ? "Widgets · right-click for options · Esc Close"
                          : (root.wallpaperGrid
                          ? (root.results.length + " wallpapers · right-click Options · R Random · ^T " + (Theme.isDark ? "Light" : "Dark") + " · / Search")
                          : (root.grid && root.current ? (root.current.glyph + "  " + root.current.title)
                          : (root.results.length + (root.results.length === 1 ? " result" : " results")
                             + (root.fileIndexing ? " · indexing…" : (root.imageIndexing ? " · indexing images…" : ""))))))
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
                Text {
                    visible: root.current !== null
                    text: "↵  " + (root.current ? root.current.actions[0].label : "")
                    color: Theme.on_surface
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
                Text {
                    visible: root.current !== null && root.current.actions.length > 1
                    text: "⌃B  Options"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
                Text {
                    visible: root.mode !== "dmenu"
                    text: "󰆼  Widget Data"
                    color: (root.widgetDataMode || footerWidgetDataM.containsMouse) ? Theme.primary : Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: root.widgetDataMode
                    Accessible.role: Accessible.Button
                    Accessible.name: "Toggle Widget Data inspector"
                    MouseArea {
                        id: footerWidgetDataM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.widgetDataMode) {
                                root.setMode(root.lastNonWidgetDataMode || "all");
                            } else {
                                root.lastNonWidgetDataMode = root.mode;
                                root.setMode("widgetdata");
                            }
                        }
                    }
                }
                Text {
                    visible: root.mode !== "dmenu"
                    text: "⌃,  Settings"
                    color: footerSettingsM.containsMouse ? Theme.primary : Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    Accessible.role: Accessible.Button
                    Accessible.name: "Open Settings Center"
                    MouseArea {
                        id: footerSettingsM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.dismiss();
                            Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "openSection", "overview"]);
                        }
                    }
                }
            }
        }

        // Dismiss backdrop when options menu is open
        MouseArea {
            anchors.fill: parent
            visible: root.actionsOpen && root.current !== null
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            z: 98
            onClicked: root.actionsOpen = false
        }

        // ---- actions panel (Ctrl+B / Ctrl+K / right click)
        Rectangle {
            visible: root.actionsOpen && root.current !== null
            z: 99
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 14
            anchors.bottomMargin: 44
            width: 280
            height: actionCol.implicitHeight + 12
            radius: 0
            color: Theme.surface_variant
            border.width: 1
            border.color: Theme.outline

            Column {
                id: actionCol
                anchors.fill: parent
                anchors.margins: 6
                spacing: 2

                Repeater {
                    model: root.current ? root.current.actions : []
                    delegate: Rectangle {
                        id: act
                        required property var modelData
                        required property int index
                        width: actionCol.width
                        height: 30
                        radius: 0
                        color: index === root.actionIndex ? Theme.alpha(Theme.primary, 0.22) : "transparent"
                        border.width: index === root.actionIndex ? 1 : 0
                        border.color: Theme.alpha(Theme.primary, 0.5)
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            text: act.modelData.label
                            color: act.modelData.confirm ? Theme.warning : Theme.on_surface
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onPositionChanged: root.actionIndex = act.index
                            onClicked: { root.actionsOpen = false; root.runAction(root.current, act.modelData); }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: launcherConfirmOverlay
        anchors.fill: parent
        visible: root.open && root.confirmKey.length > 0
        z: 1000
        color: Qt.rgba(0, 0, 0, 0.58)
        opacity: visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 130 } }
        MouseArea { anchors.fill: parent; onClicked: root.confirmKey = "" }

        Rectangle {
            anchors.centerIn: parent
            width: 320
            height: confirmColumn.implicitHeight + 34
            radius: Theme.popupRadius
            color: Theme.surface
            border.width: 1
            border.color: Theme.outline
            scale: launcherConfirmOverlay.visible ? 1 : 0.96
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: confirmColumn
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12
                Text { Layout.alignment: Qt.AlignHCenter; text: "󰀦"; font.family: Theme.fontFamily; font.pixelSize: Math.max(22, Math.round(28 * Config.fontScale)); color: Theme.warning }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Confirm action?"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; font.bold: true; color: Theme.foreground
                }
                Text {
                    Layout.fillWidth: true
                    text: "" + root.confirmKey.slice(root.confirmKey.indexOf("|") + 1)
                    wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 10
                    Rectangle {
                        Layout.preferredWidth: 100; Layout.preferredHeight: 32
                        color: Theme.surface_variant; border.width: 1; border.color: Theme.outline_variant
                        Text { anchors.centerIn: parent; text: "Cancel"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
                        MouseArea { anchors.fill: parent; onClicked: root.confirmKey = "" }
                    }
                    Rectangle {
                        Layout.preferredWidth: 100; Layout.preferredHeight: 32
                        color: Theme.alpha(Theme.error, 0.18); border.width: 1; border.color: Theme.error
                        Text { anchors.centerIn: parent; text: "Confirm"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.error }
                        MouseArea { anchors.fill: parent; onClicked: root.confirmPendingAction() }
                    }
                }
            }
        }
    }
}
