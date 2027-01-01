import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "LauncherHelpers.js" as Helpers
import "LauncherConstants.js" as Constants
import "LauncherFileItems.js" as FileItems
import "LauncherItemsBuilder.js" as ItemsBuilder
import "LauncherKeyHandler.js" as KeyHandler
import "LauncherModeLogic.js" as ModeLogic
import "LauncherResultLogic.js" as ResultLogic
import "LauncherActionLogic.js" as ActionLogic
import ".."

// Launcher: keyboard-first search and actions, with mode switching via sigils, shortcuts, and IPC.
//
//   quickshell ipc call launcher toggle <all|files|clipboard|emoji|hidden>
//   quickshell ipc call launcher dmenu "" "" ""
//
// Sigils in All mode:
//   "/" files   ";" clipboard   "'" emoji   ">" shell   "=" calc   "!" bangs (!ask, !ocr, !web, !cal, !sh, !sl, !yt...)
PanelWindow {
    id: root

    // ------------------------------------------------------------------ config
    property string searchUrl: Config.launcherSearchUrl || "https://duckduckgo.com/?q="
    property string terminal: Config.terminalCmd || "ghostty"

    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ""
    readonly property string stateDir: homeDir + "/.local/state/quickshell-launcher"
    readonly property string dsearchStateDir: homeDir + "/.local/state/dsearch"
    readonly property string fileCachePath: dsearchStateDir + "/file-index.txt"
    readonly property string bangConfigPath: homeDir + "/.config/quickshell/data/bangs.json"
    readonly property string dsearchBin: "dsearch"
    property var pdfViewerCmd: String(Config.launcherPdfViewerCmd || "").trim().length > 0 ? String(Config.launcherPdfViewerCmd).trim().split(/\s+/) : []
    property var editorCmd: String(Config.launcherEditorCmd || "").trim().length > 0 ? String(Config.launcherEditorCmd).trim().split(/\s+/) : ["nvim", "+{line}", "{file}"]
    property bool editorInTerminal: Config.launcherEditorInTerminal

    readonly property var modeOrder: Constants.MODE_ORDER
    readonly property var modeMeta: Constants.MODE_META
    readonly property var sigils: Constants.SIGILS
    readonly property var bangConfig: bangCalc.bangConfig
    readonly property var sysCommands: Constants.SYS_COMMANDS
    readonly property var settingsCatalog: Constants.SETTINGS_CATALOG

    // Expose the search header to the extracted .pragma library controllers.
    property alias searchHeaderItem: searchHeader
    property alias dsearchItem: dsearch
    property alias bangCalcItem: bangCalc
    property alias clipboardProviderItem: clipboardProvider
    property alias emojiSnippetItem: emojiSnippet
    property alias sysActionsItem: sysActions
    property alias launcherStoreItem: launcherStore
    property alias fileProviderItem: fileProvider
    property alias wallpaperProviderItem: wallpaperProvider
    property alias previewControllerItem: previewController
    property alias launcherBodyItem: launcherBody
    property alias actionsSheetItem: actionsSheet
    property alias focusTimerItem: focusTimer
    property alias confirmTimerItem: confirmTimer
    property alias clipboardRefreshTimerItem: clipboardRefreshTimer

    // ------------------------------------------------------------------ state
    property bool open: false
    property string mode: "all"
    property string query: ""
    property int selected: 0
    property bool actionsOpen: false
    property string lastNonWidgetDataMode: "all"
    property bool widgetDataCtxOpen: false
    property string widgetDataCtxTitle: ""
    property var widgetDataCtxActions: []
    property int widgetDataCtxIndex: 0
    property int actionIndex: 0
    property string confirmKey: ""
    property int gridCols: 12
    property int wallGridCols: 3
    property bool wallpaperSearchActive: false
    property var targetScreen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    property int providerRevision: 0
    property real _openedAtMs: 0
    property bool _everOpened: false
    property bool navExpanded: false

    // Ignore hover selection caused by the launcher appearing or scrolling under a
    // stationary cursor. Hover is armed again only after real pointer movement.
    property bool hoverArmed: false
    property real _hoverBaselineX: 0
    property real _hoverBaselineY: 0
    property bool _hoverBaselineSet: false

    // Universal dmenu state
    property var dmenuLines: []
    property string dmenuPrompt: "Select…"
    property string dmenuOutPath: ""

    // Forwarded provider state properties
    readonly property var store: launcherStore.store
    readonly property var emojiData: emojiSnippet.emojiData
    readonly property var clipLines: clipboardProvider.lines
    readonly property var cachedFiles: fileProvider.cachedFiles
    readonly property bool fileIndexing: fileProvider.fileIndexing
    readonly property bool imageIndexing: fileProvider.imageIndexing
    readonly property bool semanticSearchEnabled: dsearch.semanticSearchEnabled
    readonly property bool semanticSetupRunning: fileProvider.semanticSetupRunning
    readonly property var openWindows: sysActions.openWindows
    readonly property string previousWindowAddress: sysActions.previousWindowAddress
    readonly property string previousWindowClass: sysActions.previousWindowClass
    readonly property var wallpaperData: wallpaperProvider.wallpaperData
    readonly property string activeWallpaperPath: wallpaperProvider.activeWallpaperPath
    readonly property string wallpaperTargetMonitor: wallpaperProvider.wallpaperTargetMonitor
    readonly property bool wallpaperLoading: wallpaperProvider.loading || wallpaperProvider.searching
    readonly property var previewData: previewController.previewData
    readonly property bool busy: fileProvider.busy || wallpaperProvider.loading || wallpaperProvider.searching || launcherStore.busy || sysActions.pasteBusy

    // ------------------------------------------------------------------ providers & controllers
    DsearchProvider {
        id: dsearch
        onSearchUpdated: {
            if (root.open && (root.mode === "files" || (root.mode === "all" && (root.query.trim().length >= 2 || root.query.trim().charAt(0) === "!")))) {
                root.providerRevision++;
            }
        }
    }

    ClipboardProvider {
        id: clipboardProvider
        onUpdated: if (root.open && root.mode === "clipboard") root.providerRevision++
        onCleared: {
            previewController.clear();
            root.selected = 0;
        }
    }

    EmojiSnippetProvider {
        id: emojiSnippet
        onUpdated: if (root.open && root.mode === "emoji") root.providerRevision++
    }

    BangCalcProvider {
        id: bangCalc
        onUpdated: if (root.open && root.mode === "all" && root.query.trim().charAt(0) === "!") root.providerRevision++
    }

    LauncherSystemActions {
        id: sysActions
        terminal: root.terminal
        homeDir: root.homeDir
        dsearchBin: root.dsearchBin
        pdfViewerCmd: root.pdfViewerCmd
        editorCmd: root.editorCmd
        editorInTerminal: root.editorInTerminal
        onWindowsUpdated: if (root.open && root.mode === "all" && root.query.trim().length > 0) root.providerRevision++
    }

    LauncherStore {
        id: launcherStore
        stateDir: root.stateDir
        onClipboardPinToggled: if (root.open && root.mode === "clipboard") root.providerRevision++
    }

    LauncherFileProvider {
        id: fileProvider
        dsearchStateDir: root.dsearchStateDir
        fileCachePath: root.fileCachePath
        dsearchBin: root.dsearchBin
        watchIndexRev: root.open && (root.mode === "files" || root.mode === "all")
        dsearch: dsearch
        runCaptureFn: sysActions.runCapture
        onUpdated: if (root.open && (root.mode === "files" || (root.mode === "all" && root.query.trim().length >= 2))) root.providerRevision++
        onQueryRefreshRequested: {
            if (root.open && (root.mode === "files" || root.mode === "all") && root.query.trim().length >= 2) {
                root.dispatchDsearchForQuery(root.query);
            }
        }
    }

    LauncherWallpaperProvider {
        id: wallpaperProvider
        runCaptureFn: sysActions.runCapture
        launcherStore: launcherStore
        dsearchBin: root.dsearchBin
        onUpdated: if (root.open && root.mode === "wallpapers") root.providerRevision++
        onSelectIndexRequested: (idx) => { root.selected = idx; }
        onDismissRequested: root.dismiss()
    }

    LauncherPreviewController {
        id: previewController
        showPreview: root.showPreview
        currentItem: root.current
        results: root.results
        currentIndex: root.selected
        runCaptureFn: sysActions.runCapture
        dsearch: dsearch
        clipboardProvider: clipboardProvider
    }

    // ------------------------------------------------------------------ logic API
    readonly property var _modeApi: ({ constants: Constants, shellState: ShellState, hyprland: Hyprland, quickshell: Quickshell })
    readonly property var _resultApi: ({
        helpers: Helpers, itemsBuilder: ItemsBuilder, fileItems: FileItems, constants: Constants,
        config: Config, desktopEntries: DesktopEntries, notify: Notify, theme: Theme,
        caffeine: Caffeine, focusModes: FocusModes, quickshell: Quickshell
    })
    readonly property var _actionApi: ({ keyHandler: KeyHandler, helpers: Helpers, theme: Theme, quickshell: Quickshell, notify: Notify })

    // ------------------------------------------------------------------ window geometry
    screen: targetScreen
    visible: (open || card.opacity > 0.01) && !ShellState.nativePickerActive
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: Math.min(760, screen ? Math.max(360, screen.width - 32) : 760)
    readonly property int fullHeight: Math.min(520, screen ? Math.max(320, screen.height - 80) : 520)
    readonly property int searchRowHeight: 50
    readonly property bool collapsed: Config.launcherCollapsible && !navExpanded && mode !== "wallpapers" && mode !== "widgets" && mode !== "widgetdata"
        && mode !== "emoji" && mode !== "clipboard" && mode !== "dmenu" && query.trim().length === 0
        && !actionsOpen && confirmKey.length === 0
    implicitHeight: collapsed ? searchRowHeight + 2 * card.border.width : fullHeight
    anchors { top: true }
    margins.top: screen ? Math.max(24, Math.round((screen.height - fullHeight) / 2)) : 120

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-launcher"
    WlrLayershell.keyboardFocus: (open && !ShellState.nativePickerActive) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Defer heavy background warms (file cache, dsearch config, emoji catalog) until
    // after the open animation finishes so Frame 0 stays completely unblocked.
    Timer {
        id: deferredWarmTimer
        interval: 320
        repeat: false
        onTriggered: {
            fileProvider.ensureFileCache();
            dsearch.loadConfig();
        }
    }
    Timer {
        id: deferredEmojiWarmTimer
        interval: 1200
        repeat: false
        onTriggered: emojiSnippet.loadEmoji()
    }

    Component.onCompleted: {
        deferredWarmTimer.start();
        deferredEmojiWarmTimer.start();
    }

    onOpenChanged: {
        if (!open) navExpanded = false;
        resetHoverArming();
    }

    function resetHoverArming() {
        hoverArmed = false;
        _hoverBaselineSet = false;
    }

    function notePointerPosition(x, y) {
        if (!open) return;
        if (!_hoverBaselineSet) {
            _hoverBaselineX = x;
            _hoverBaselineY = y;
            _hoverBaselineSet = true;
            return;
        }
        if (!hoverArmed && (Math.abs(x - _hoverBaselineX) > 0.5 || Math.abs(y - _hoverBaselineY) > 0.5)) {
            hoverArmed = true;
        }
    }

    // ------------------------------------------------------------------ public API & lifecycle
    function normalizeMode(m) { return ModeLogic.normalizeMode(root, m, _modeApi); }

    function enterMode(m) { ModeLogic.enterMode(root, m); }

    function setMode(m) { ModeLogic.setMode(root, m, _modeApi); }

    function cycleMode(dir) { ModeLogic.cycleMode(root, dir, _modeApi); }

    function present(m) { ModeLogic.present(root, m, _modeApi); }

    function presentDmenu(prompt, inPath, outPath) { ModeLogic.presentDmenu(root, prompt, inPath, outPath, _modeApi); }

    function dmenu(prompt, inPath, outPath) { presentDmenu(prompt, inPath, outPath); }

    function finishDmenu(value) { ModeLogic.finishDmenu(root, value); }

    function dismiss() { ModeLogic.dismiss(root); }

    function toggle(m) { ModeLogic.toggle(root, m, _modeApi); }

    function rebuildFileCache(force) { fileProvider.rebuildFileCache(force); }
    function reindex() { fileProvider.rebuildFileCache(true); }
    function loadBangConfig() { bangCalc.loadBangConfig(); }
    function reloadConfig() { bangCalc.loadBangConfig(); }
    function applyRandomWallpaper(closeAfter) { wallpaperProvider.applyRandom(mode, results, closeAfter); }
    function randomWallpaper() { wallpaperProvider.applyRandom(mode, results, true); }

    function pasteIntoPreviousApp(text, skipHistory) { ModeLogic.pasteIntoPreviousApp(root, text, skipHistory); }

    function dispatchDsearchForQuery(rawQuery) {
        if (mode === "wallpapers") {
            wallpaperProvider.scheduleSearch(rawQuery);
            return;
        }
        fileProvider.dispatchDsearchForQuery(rawQuery, mode, bangCalc);
    }
    function currentBangType() { return bangCalc.currentBangType(query); }
    function loadPreview() { previewController.load(); }
    function tilde(p) { return p.indexOf(homeDir) === 0 ? "~" + p.slice(homeDir.length) : p; }
    function highlight(text, hits, color) { return Helpers.highlight(text, hits, color); }

    function iconSrc(name, fallback) { return ModeLogic.iconSrc(root, name, fallback, _modeApi); }

    function _maybeDismissOutside() { ModeLogic.maybeDismissOutside(root, _modeApi); }

    Timer { id: outsideDismissTimer; interval: 60; repeat: false; onTriggered: root._maybeDismissOutside() }
    Timer { id: focusTimer; interval: 30; onTriggered: searchHeader.focusInput() }
    Timer { id: confirmTimer; interval: 12000; onTriggered: root.confirmKey = "" }
    Timer {
        id: clipboardRefreshTimer; interval: 180; repeat: false
        onTriggered: if (root.open && root.mode === "clipboard") clipboardProvider.refresh()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!root.open || !event) return;
            const n = String(event.name || "");
            if (n === "activewindow" || n === "activewindowv2") outsideDismissTimer.restart();
        }
    }
    Connections {
        target: Qt.application
        function onStateChanged() { if (root.open && Qt.application.state !== Qt.ApplicationActive) outsideDismissTimer.restart(); }
    }

    // ------------------------------------------------------------------ result computation
    function launchApp(e) { ActionLogic.launchApp(root, e); }

    function _fileCtx() { return ResultLogic.fileCtx(root, _resultApi); }

    function _itemCtx() { return ResultLogic.itemCtx(root, _resultApi); }

    function computeResults() { return ResultLogic.computeResults(root, _resultApi); }

    readonly property var results: computeResults()
    readonly property var current: results.length > 0 ? results[Math.max(0, Math.min(selected, results.length - 1))] : null
    readonly property bool grid: mode === "emoji"
    readonly property bool wallpaperGrid: mode === "wallpapers"
    readonly property bool widgetsMode: mode === "widgets"
    readonly property bool widgetDataMode: mode === "widgetdata"
    readonly property bool showPreview: !wallpaperGrid && !widgetsMode && !widgetDataMode
        && ((mode === "clipboard" || mode === "files") || (mode === "all" && current !== null && current.preview !== undefined)) && results.length > 0

    onResultsChanged: {
        if (selected >= results.length) selected = Math.max(0, results.length - 1);
        Qt.callLater(ensureVisible);
    }
    onSelectedChanged: ensureVisible()
    function ensureVisible() { launcherBody.ensureVisible(selected); }

    function emptyText() { return ResultLogic.emptyText(root, _resultApi); }

    // ------------------------------------------------------------------ actions & keyboard
    function _recordActionUsage(item, action) { ActionLogic.recordActionUsage(root, item, action); }

    function runAction(item, action) { ActionLogic.runAction(root, item, action); }

    function confirmPendingAction() { ActionLogic.confirmPendingAction(root); }

    function move(delta) { ActionLogic.move(root, delta); }

    function handleKey(ev) { ActionLogic.handleKey(root, ev, _actionApi, Qt); }

    // ------------------------------------------------------------------ UI
    Rectangle {
        id: card
        anchors.fill: parent
        radius: Theme.launcherRadius
        color: Theme.bg1
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor
        clip: true

        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : 0.96
        transformOrigin: Item.Top
        transform: Translate {
            id: cardShift
            y: root.open ? 0 : -8
            Behavior on y {
                NumberAnimation {
                    duration: Theme.durationNormal
                    easing.type: Theme.easingDecelerate
                }
            }
        }
        Behavior on radius {
            NumberAnimation {
                duration: Theme.durationFaster
                easing.type: Theme.easingEasyEase
            }
        }
        Behavior on opacity { NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.durationNormal
                easing.type: Theme.easingDecelerate
            }
        }

        MouseArea { anchors.fill: parent }

        HoverHandler {
            id: pointerHover
            // Use scene coordinates so the open scale/translate animations and list
            // scrolling never look like pointer movement.
            onPointChanged: root.notePointerPosition(point.scenePosition.x, point.scenePosition.y)
            onHoveredChanged: if (hovered) root.notePointerPosition(point.scenePosition.x, point.scenePosition.y)
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            LauncherSearchHeader {
                id: searchHeader
                Layout.fillWidth: true
                Layout.preferredHeight: root.searchRowHeight
                mode: root.mode
                query: root.query
                modeMeta: root.modeMeta
                sigils: root.sigils
                dmenuPrompt: root.dmenuPrompt
                wallpaperGrid: root.wallpaperGrid
                wallpaperSearchActive: root.wallpaperSearchActive
                currentBangType: root.currentBangType()
                onModeRequested: (m) => root.setMode(m)
                onQueryEdited: (txt) => {
                    root.query = txt;
                    root.selected = 0;
                    root.actionsOpen = false;
                    root.dispatchDsearchForQuery(txt);
                }
                onKeyPressed: (ev) => root.handleKey(ev)
                onWallpaperSearchToggled: (active) => { root.wallpaperSearchActive = active; }
            }

            BaseDivider {}

            LauncherStatusBanners {
                showDsearchError: dsearch.lastError.length > 0 && (
                    root.mode === "files"
                    || (root.mode === "all" && (root.query.trim().length >= 2 || root.currentBangType() === "dsearch-filter"))
                )
                dsearchErrorText: dsearch.lastError
                onStartDsearchDaemonRequested: fileProvider.startDsearchDaemon()
                onRetryDsearchRequested: { dsearch.loadConfig(); root.dispatchDsearchForQuery(root.query); }
            }

            LauncherBody {
                id: launcherBody
                Layout.fillWidth: true
                Layout.fillHeight: true
                results: root.results
                selected: root.selected
                query: root.query
                grid: root.grid
                wallpaperGrid: root.wallpaperGrid
                widgetsMode: root.widgetsMode
                widgetDataMode: root.widgetDataMode
                showPreview: root.showPreview
                hoverArmed: root.hoverArmed
                previewData: previewController.previewData
                emptyText: root.emptyText()
                highlightFn: root.highlight
                iconSrcFn: root.iconSrc
                widgetDataCtxOpen: root.widgetDataCtxOpen
                widgetDataCtxTitle: root.widgetDataCtxTitle
                widgetDataCtxActions: root.widgetDataCtxActions
                widgetDataCtxIndex: root.widgetDataCtxIndex
                onItemHovered: (idx) => { if (root.hoverArmed) root.selected = idx; }
                onItemActivated: (item, actIdx) => {
                    if (!item) return;
                    if (item.isWallpaper && actIdx === 1 && item.applyAndCloseAction) {
                        root.runAction(item, item.applyAndCloseAction);
                        return;
                    }
                    if (item.actions && item.actions[actIdx]) root.runAction(item, item.actions[actIdx]);
                }
                onItemContextRequested: (idx) => { root.selected = idx; root.actionsOpen = true; root.actionIndex = 0; }
                onGridColsChanged: (cols) => { root.gridCols = cols; }
                onWallGridColsChanged: (cols) => { root.wallGridCols = cols; }
                onWidgetDataContextRequested: (title, actions) => {
                    root.widgetDataCtxTitle = title; root.widgetDataCtxActions = actions;
                    root.widgetDataCtxIndex = 0; root.widgetDataCtxOpen = true;
                }
                onWidgetDataContextClosed: root.widgetDataCtxOpen = false
                onWidgetDataContextIndexHovered: (idx) => { root.widgetDataCtxIndex = idx; }
                onWidgetDataContextActionTriggered: (act) => {
                    const fn = act ? act.run : null;
                    root.widgetDataCtxOpen = false;
                    if (typeof fn === "function") fn();
                }
            }

            BaseDivider {}
        }

        LauncherActionsSheet {
            id: actionsSheet
            open: root.actionsOpen && root.current !== null
            actions: root.current ? root.current.actions : []
            actionIndex: root.actionIndex
            onDismissed: root.actionsOpen = false
            onHoveredIndexChanged: (idx) => { root.actionIndex = idx; }
            onActionTriggered: (action) => { root.actionsOpen = false; root.runAction(root.current, action); }
        }
    }

    LauncherConfirmDialog {
        id: launcherConfirmOverlay
        active: root.open && root.confirmKey.length > 0
        message: "" + root.confirmKey.slice(root.confirmKey.lastIndexOf("|") + 1)
        onCancelled: root.confirmKey = ""
        onConfirmed: root.confirmPendingAction()
    }
}
