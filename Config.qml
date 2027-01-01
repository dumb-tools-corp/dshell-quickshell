pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "BarLayoutConfig.js" as BarLayout
import "DesktopLayoutConfig.js" as DesktopLayout
import "ConfigDesktopHelper.js" as DesktopHelper
import "ConfigSettingsHelper.js" as SettingsHelper
import "ConfigStackHelper.js" as StackHelper

// User preferences persisted to ~/.config/quickshell/settings.json.
Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string configDir: homeDir + "/.config/quickshell"
    readonly property string configPath: configDir + "/settings.json"
    readonly property string widgetDataPath: homeDir + "/.local/state/quickshell/widget-data.json"
    readonly property string helperBin: homeDir + "/.local/bin/dctl"
    property bool isLoaded: false
    property string _lastSavedJson: ""
    property string _lastSavedWidgetDataJson: ""
    property double _selfSaveGuardUntil: 0
    property bool _startupResyncScheduled: false

    property bool _widgetDataLoaded: false
    property bool _widgetDataFileExists: false
    property var _legacyWidgetDataFromConfig: null
    property var _legacySnoozeFromConfig: null

    // Appearance (Base UI shape system)
    property bool soloWindowNoBorders: true
    property string fontFamily: "JetBrainsMono Nerd Font Propo"
    property real fontScale: 1.0
    // Legacy alias synchronized from Theme.windowRounding at runtime.
    property int cornerRadius: 0

    // Screen Corner Shortcuts (top-right defaults to Control Center, matching status bar corner shortcut)
    property string cornerTopLeft: "none"
    property string cornerTopRight: "control_center"
    property string cornerBottomLeft: "none"
    property string cornerBottomRight: "none"
    property string cornerTriggerMode: "click"   // "click" | "hover"
    property int cornerHoverDwellMs: 220
    property bool themeMatchWallpaper: true
    property bool borderMatchTheme: true
    property string borderColor: "#7d8e82"
    property var customWorkspaceRules: []
    property var customKeybinds: []
    property var keybindOverrides: ({})
    property var customGestures: [
        { id: "g_overview",  fingers: 3, direction: "up",    action: "overview",     enabled: true,  customCmd: "" },
        { id: "g_move_next", fingers: 4, direction: "right", action: "move_ws_next", enabled: true,  customCmd: "" },
        { id: "g_move_prev", fingers: 4, direction: "left",  action: "move_ws_prev", enabled: true,  customCmd: "" }
    ]

    // Bar
    property int barHeight: 22
    property int barMargin: 0
    property int barMarginLeft: 0
    property int barMarginRight: 0
    readonly property var barModuleCatalog: BarLayout.BAR_MODULE_CATALOG
    readonly property var defaultBar: BarLayout.DEFAULT_BAR
    readonly property var allBarModules: BarLayout.ALL_BAR_MODULES
    property var bar: BarLayout.defaultBarCopy()
    readonly property bool showLayout: barZoneOf("layout") !== ""
    readonly property bool showActivityPill: barZoneOf("activity") !== ""
    property bool showDock: true
    property bool dockPinned: false
    property bool dockAutoHide: false
    property bool dockDodgeWindows: true
    property bool dockOffset: true
    property string dockStyle: "panel"       // "panel" (full-edge) | "floating"
    property string dockPosition: "bottom"   // "bottom" | "left" | "right"
    property string dockAlignment: "center"  // "left" | "center" | "right"
    property int dockIconSize: 40
    property bool dockTransparent: false
    property bool dockShowTooltips: true
    property bool dockShowPreviews: true
    property bool dockShowActiveBox: true
    property var dockPinnedApps: ["helium-browser", "com.mitchellh.ghostty", "org.gnome.Nautilus"]
    property var dockPinnedFiles: []
    // Canonical 2-way chrome layout mode ("bar_and_dock" | "bar_only"), backed by showDock.
    readonly property string chromeMode: showDock ? "bar_and_dock" : "bar_only"
    function setChromeMode(mode) {
        const m = String(mode || "bar_and_dock").toLowerCase();
        root.set("showDock", m !== "bar_only");
    }
    property bool barTransparent: false
    property real barOpacity: 1.0
    property bool barDynamicOpacity: true
    property int workspaceCount: 5
    property bool folderSmartContrast: true
    property bool trayCollapsible: false
    property var trayHiddenApps: []
    property bool notificationSounds: false
    property bool notificationAutoDndFullscreen: true
    property bool notificationAutoDndRecording: true
    property var notificationMutedApps: []
    property var notificationPriorityApps: []
    property var notificationSnoozedUntil: ({})
    property bool reducedMotion: false
    property bool highContrast: false
    property string clockFormat: "weekday"

    // Floating layout Windows 11-style Snap
    property bool floatSnapEnabled: true
    property bool floatSnapTopBar: true
    property bool floatSnapDirectional: true
    property bool floatSnapAssist: true
    property bool floatSnapUnsnapOnDrag: true
    property string floatSnapSideMode: "halves"    // "halves" | "thirds" | "columns"
    property string floatSnapTopAction: "layouts"  // "layouts" | "maximize" | "top_half"
    property int floatSnapEdgeThreshold: 24
    property int floatSnapGap: 8
    property int floatSnapAutoCommitMs: 1500
    // Pointer focus policy per layout ("hover" | "loose" | "click"), applied by conf/focus_policy.lua
    property string focusTiled: "hover"
    property string focusFloatingTiled: "hover"
    property string focusFloatingFree: "loose"

    // Auto Power Profile rules (BatteryMonitor)
    property bool autoPowerProfile: false
    property string acPowerProfile: "balanced"
    property string batteryPowerProfile: "power-saver"
    property int lowBatteryPowerSaverThreshold: 20

    // Launcher: show only the search bar until the user types or navigates
    property bool launcherCollapsible: true

    // Launcher file search filters (synced alongside dsearch config)
    property var launcherExcludedExtensions: ["bak", "backup", "fos", "tmp", "part", "swp", "lock"]
    property var launcherAllowedExtensions: []
    // Launcher behaviour (open actions). Commands are space-separated; placeholders {file} {line} {page} {find}.
    property string launcherSearchUrl: "https://duckduckgo.com/?q="
    property bool launcherEditorInTerminal: true
    property string launcherEditorCmd: "nvim +{line} {file}"
    property string launcherPdfViewerCmd: ""
    property var customWindowRules: []

    // Desktop widgets (legacy coordinates kept for backwards compatibility)
    property bool desktopWidgetsEnabled: true
    property bool showDesktopWidgetsButton: true
    property bool desktopGridSnap: true
    property bool nativeOsdEnabled: true
    property bool osdSuppressFullscreen: false
    property bool autoPresetOnFocusMode: false
    property int stackAutoRotateSeconds: 0
    property int desktopClockX: 36
    property int desktopClockY: 84
    property int desktopSystemX: 36
    property int desktopSystemY: 232

    // Modular desktop widget configs, per-monitor maps, named presets & pinned folders
    property var desktopWidgets: ({})
    property var desktopWidgetsByMonitor: ({})
    property var desktopLayoutPresets: ({})
    property string activeLayoutPreset: ""
    property var desktopWidgetData: ({})
    property var desktopFolders: []
    property var desktopWidgetStacks: []
    property string desktopWeatherCity: ""
    property string desktopWeatherUnits: "c"
    property int desktopLayoutRevision: 0

    // Built-in desktop layout presets
    readonly property var builtinPresets: DesktopLayout.BUILTIN_PRESETS

    // Apps, Wallpaper, Capture & Auto Day/Night Cycle
    property string terminalCmd: "ghostty"
    property string wallpaperDir: homeDir + "/Pictures/Wallpapers"
    property string captureSaveDir: homeDir + "/Pictures/Screenshots"
    property string recordingSaveDir: homeDir + "/Videos/Recordings"
    property bool nightLightEnabled: false
    property string nightLightTemp: "3400K"
    property bool autoThemeSchedule: false
    property int dayThemeHour: 7
    property int nightThemeHour: 19
    property string dayWallpaper: ""
    property string nightWallpaper: ""
    property int wallpaperSlideshowMinutes: 0
    property bool wallpaperSlideshowPauseBattery: true
    property bool lockScreenPrivacy: false
    property int lockScreenGraceSeconds: 0
    property bool lockScreenAllowPowerActions: true
    property bool audioOverAmplification: false

    // Adaptive app icon shapes, cursor theming, performance & new desktop features
    property string iconShape: "squircle"              // "original" | "square" | "rounded" | "squircle" | "circle"
    property bool iconShapePadding: true
    property string cursorTheme: ""                    // Installed XCursor base theme (empty = auto-detect)
    property int cursorSize: 32
    property bool cursorFollowTheme: false             // Repaint active cursor to follow wallpaper/theme palette
    property string cursorColorStyle: "accent"         // "accent" | "surface" | "duo"
    property bool keepSurfacesWarm: false
    property int calendarFirstDayOfWeek: 1             // 0 = Sunday, 1 = Monday
    property int calendarSyncIntervalMinutes: 15       // 0 = manual, 5, 15, 30, 60
    property int calendarSyncWindowDays: 60            // 14, 30, 60, 90, 180
    property bool calendarRemindersEnabled: true
    property int calendarReminderLeadMinutes: 10       // 5, 10, 15, 30, 60
    property bool calendarRemindAllDay: false
    property bool calendarMeetingLinksEnabled: true
    property bool calendarShowAllDayEvents: true
    property bool calendarShowWeekNumbers: false
    property string calendarDefaultAccountId: ""
    property string measurementUnits: "metric"         // "metric" | "imperial"
    property var notificationAppRules: ({})
    property bool notificationSummaryEnabled: false
    property var notificationSummaryTimes: ["09:00", "18:00"]
    property real a11yZoomFactor: 1.0
    property string a11yColorFilter: "none"
    property bool a11yShakeCursor: false
    property bool a11yMonoAudio: false
    property bool a11yScreenReader: false
    property bool monitorTopologyAutoRestore: true
    property string audioEqPreset: "flat"
    property bool audioVoiceIsolation: false

    // Voice Dictation (WhisperFlow powered by Telegram TinyASR)
    property string dictationModel: "en-es-it-pt"
    property string dictationLang: "en"                // "en" | "auto" | any code in active pack
    property string dictationInjectMode: "auto"        // "auto" | "paste" | "type" | "copy"
    property bool dictationPreserveClipboard: false
    property bool dictationCleanFillers: true
    property bool dictationVoiceCommands: true
    property bool dictationSelfCorrections: true
    property bool dictationAutoPara: true
    property bool dictationKeepWarm: true
    property bool dictationPauseMedia: false
    property int dictationAutoStopMs: 0                // 0 = manual stop; >0 = auto-stop after silence ms
    property var dictationVocabulary: ["Quickshell", "Hyprland", "TinyASR"]
    property var dictationSnippets: []                 // [{ trigger: "my email", value: "..." }]

    // Keys persisted to settings.json (legacy bar keys, transient snoozes & widget content are excluded).
    readonly property var persistedKeys: [
        "fontFamily", "fontScale",
        "cornerTopLeft", "cornerTopRight", "cornerBottomLeft", "cornerBottomRight", "cornerTriggerMode", "cornerHoverDwellMs",
        "themeMatchWallpaper", "borderMatchTheme", "borderColor",
        "barHeight", "barMargin", "barMarginLeft", "barMarginRight", "bar", "workspaceCount",
        "showDock", "dockPinned", "dockAutoHide", "dockDodgeWindows", "dockOffset", "dockStyle", "dockPosition", "dockAlignment",
        "dockIconSize", "dockTransparent", "dockShowTooltips", "dockShowPreviews", "dockShowActiveBox", "dockPinnedApps", "dockPinnedFiles",
        "barTransparent", "barOpacity", "barDynamicOpacity", "folderSmartContrast",
        "trayCollapsible", "trayHiddenApps",
        "notificationSounds", "notificationAutoDndFullscreen", "notificationAutoDndRecording",
        "notificationMutedApps", "notificationPriorityApps",
        "reducedMotion", "highContrast", "clockFormat",
        "floatSnapEnabled", "floatSnapTopBar", "floatSnapDirectional", "floatSnapAssist", "floatSnapUnsnapOnDrag", "floatSnapSideMode", "floatSnapTopAction", "floatSnapEdgeThreshold", "floatSnapGap", "floatSnapAutoCommitMs",
        "focusTiled", "focusFloatingTiled", "focusFloatingFree",
        "soloWindowNoBorders", "customGestures",
        "autoPowerProfile", "acPowerProfile", "batteryPowerProfile", "lowBatteryPowerSaverThreshold",
        "launcherCollapsible", "launcherExcludedExtensions", "launcherAllowedExtensions", "launcherSearchUrl", "launcherEditorInTerminal", "launcherEditorCmd", "launcherPdfViewerCmd", "customWindowRules", "customWorkspaceRules", "customKeybinds", "keybindOverrides",
        "desktopWidgetsEnabled", "showDesktopWidgetsButton", "desktopGridSnap", "nativeOsdEnabled", "osdSuppressFullscreen", "autoPresetOnFocusMode", "stackAutoRotateSeconds", "desktopClockX", "desktopClockY", "desktopSystemX", "desktopSystemY",
        "desktopWidgets", "desktopWidgetsByMonitor", "desktopLayoutPresets", "activeLayoutPreset",
        "desktopFolders", "desktopWidgetStacks", "desktopWeatherCity", "desktopWeatherUnits",
        "terminalCmd", "wallpaperDir", "captureSaveDir", "recordingSaveDir",
        "nightLightEnabled", "nightLightTemp",
        "autoThemeSchedule", "dayThemeHour", "nightThemeHour", "dayWallpaper", "nightWallpaper",
        "wallpaperSlideshowMinutes", "wallpaperSlideshowPauseBattery",
        "lockScreenPrivacy", "lockScreenGraceSeconds", "lockScreenAllowPowerActions",
        "audioOverAmplification",
        "dictationModel", "dictationLang", "dictationInjectMode", "dictationPreserveClipboard",
        "dictationCleanFillers", "dictationVoiceCommands", "dictationSelfCorrections",
        "dictationAutoPara", "dictationKeepWarm", "dictationPauseMedia", "dictationAutoStopMs",
        "dictationVocabulary", "dictationSnippets",
        "iconShape", "iconShapePadding", "keepSurfacesWarm",
        "cursorTheme", "cursorSize", "cursorFollowTheme", "cursorColorStyle",
        "calendarFirstDayOfWeek", "calendarSyncIntervalMinutes", "calendarSyncWindowDays",
        "calendarRemindersEnabled", "calendarReminderLeadMinutes", "calendarRemindAllDay",
        "calendarMeetingLinksEnabled", "calendarShowAllDayEvents", "calendarShowWeekNumbers",
        "calendarDefaultAccountId", "measurementUnits",
        "notificationAppRules", "notificationSummaryEnabled", "notificationSummaryTimes",
        "a11yZoomFactor", "a11yColorFilter", "a11yShakeCursor", "a11yMonoAudio", "a11yScreenReader",
        "monitorTopologyAutoRestore", "audioEqPreset", "audioVoiceIsolation"
    ]

    // Legacy keys still read on load for seamless one-way migration from older settings.json files.
    readonly property var legacyReadKeys: [
        "barLeftOrder", "barRightOrder",
        "showWorkspaces", "showLayout", "showMpris", "showDictation", "showCaffeine", "showDsearch", "showTray",
        "showNetwork", "showBluetooth", "showBattery", "showClock", "showNotificationsBell", "showActivityPill"
    ]

    // ---- Desktop layout, folders, presets & stacks (ConfigDesktopHelper.js) ----
    function _desktopState() {
        return DesktopHelper.desktopState(root);
    }
    function expandHome(p) {
        return DesktopHelper.expandHome(root, p);
    }
    function tildePath(p) {
        return DesktopHelper.tildePath(root, p);
    }
    function defaultWidgetConfig(id) {
        return DesktopHelper.defaultWidgetConfig(root, id);
    }
    function getWidgetData(id, fallback) {
        return DesktopHelper.getWidgetData(root, id, fallback);
    }
    function setWidgetData(id, value) {
        DesktopHelper.setWidgetData(root, id, value);
    }
    function removeWidgetData(id) {
        DesktopHelper.removeWidgetData(root, id);
    }
    function clearWidgetData(id) {
        DesktopHelper.clearWidgetData(root, id);
    }
    function defaultDesktopFolders() {
        return DesktopHelper.defaultDesktopFolders(root);
    }
    function getWidgetConfig(id) {
        return DesktopHelper.getWidgetConfig(root, id);
    }
    // Per-monitor widget lookup: uses screen-specific map when present, falling back to shared desktopWidgets.
    function getWidgetConfigForScreen(screenName, id) {
        return DesktopHelper.getWidgetConfigForScreen(root, screenName, id);
    }
    function updateWidgetForScreen(screenName, id, patch) {
        DesktopHelper.updateWidgetForScreen(root, screenName, id, patch);
    }
    // ---- Built-in & Custom Named Desktop Layout Presets ----
    function presetNames() {
        return DesktopHelper.presetNames(root);
    }
    function saveLayoutPreset(name, screenName) {
        return DesktopHelper.saveLayoutPreset(root, name, screenName);
    }
    function deleteLayoutPreset(name) {
        return DesktopHelper.deleteLayoutPreset(root, name);
    }
    function applyLayoutPreset(name, screenName) {
        return DesktopHelper.applyLayoutPreset(root, name, screenName);
    }
    function updateWidget(id, patch) {
        DesktopHelper.updateWidget(root, id, patch);
    }
    function findFreeDesktopSpot(w, h, excludeId, screenName, preferredX, preferredY) {
        return DesktopHelper.findFreeDesktopSpot(root, Quickshell.screens, w, h, excludeId, screenName, preferredX, preferredY);
    }
    function toggleWidget(id, screenName) {
        DesktopHelper.toggleWidget(root, Quickshell.screens, id, screenName);
    }
    function findFolderIndexByPath(rawPath) {
        return DesktopHelper.findFolderIndexByPath(root, rawPath);
    }
    function addDesktopFolder(rawPath, customLabel, customIcon, customColorKey, targetX, targetY, isFile, screenName) {
        return DesktopHelper.addDesktopFolder(root, Quickshell.screens, rawPath, customLabel, customIcon, customColorKey, targetX, targetY, isFile, screenName);
    }
    function updateDesktopFolder(id, patch) {
        DesktopHelper.updateDesktopFolder(root, id, patch);
    }
    function removeDesktopFolder(id) {
        DesktopHelper.removeDesktopFolder(root, id);
    }
    function syncDesktopDirEntries(entries, screenName) {
        return DesktopHelper.syncDesktopDirEntries(root, Quickshell.screens, entries, screenName);
    }
    // Atomic batch commit for multi-selected widgets & folders (single revision bump & save).
    function batchUpdateDesktopItems(screenName, widgetPatches, folderPatches) {
        DesktopHelper.batchUpdateDesktopItems(root, screenName, widgetPatches, folderPatches);
    }
    // Atomic batch removal of selected widgets (hidden) and folder references (unpinned; never deletes disk dirs).
    function batchRemoveDesktopItems(screenName, widgetIds, folderIds) {
        DesktopHelper.batchRemoveDesktopItems(root, screenName, widgetIds, folderIds);
    }
    function captureDesktopSnapshot() {
        return DesktopHelper.captureDesktopSnapshot(root);
    }
    function restoreDesktopSnapshot(snap) {
        return DesktopHelper.restoreDesktopSnapshot(root, snap);
    }
    function resetDesktopLayout() {
        DesktopHelper.resetDesktopLayout(root);
    }
    function ensureDesktopDefaults(hadFoldersKey) {
        DesktopHelper.ensureDesktopDefaults(root, hadFoldersKey);
    }

    // ---- Stackable desktop widgets (ConfigStackHelper.js) ----
    function findStackForWidget(widgetId, screenName) {
        return StackHelper.findStackForWidget(root, widgetId, screenName);
    }
    function pruneWidgetsFromStacks(widgetIds, silent, screenName) {
        return StackHelper.pruneWidgetsFromStacks(root, widgetIds, silent, screenName);
    }
    // Combines 2+ widgets (or merges existing stacks) into a single stack aligned to anchorId's geometry.
    function stackWidgets(screenName, widgetIds, anchorId) {
        return StackHelper.stackWidgets(root, screenName, widgetIds, anchorId);
    }
    function setStackActiveIndex(stackId, nextIndex, persist) {
        StackHelper.setStackActiveIndex(root, stackId, nextIndex, persist);
    }
    function shuffleStack(stackId, delta) {
        StackHelper.shuffleStack(root, stackId, delta);
    }
    function unstackWidget(screenName, widgetId) {
        return StackHelper.unstackWidget(root, screenName, widgetId);
    }
    function updateStackGeometry(screenName, widgetId, gx, gy, gw, gh, gExpanded) {
        StackHelper.updateStackGeometry(root, screenName, widgetId, gx, gy, gw, gh, gExpanded);
    }
    function unstackAll(screenName) {
        return StackHelper.unstackAll(root, screenName);
    }
    function equalizeAllStacks(screenName) {
        return StackHelper.equalizeAllStacks(root, screenName);
    }

    // ---- Settings, bar layout & startup (ConfigSettingsHelper.js) ----
    function save() {
        if (isLoaded) saveTimer.restart();
    }
    function saveWidgetData() {
        if (root._widgetDataLoaded || root.isLoaded) widgetDataSaveTimer.restart();
    }
    function flushWidgetDataNow() {
        widgetDataSaveTimer.stop();
        const s = JSON.stringify(root.desktopWidgetData || ({}), null, 2);
        if (s === root._lastSavedWidgetDataJson) return;
        root._lastSavedWidgetDataJson = s;
        widgetDataWriter.write(s);
    }
    function flushNow() {
        if (!isLoaded) return;
        saveTimer.stop();
        const s = SettingsHelper.serializeSettings(root);
        if (s === root._lastSavedJson) return;
        root._lastSavedJson = s;
        root._selfSaveGuardUntil = Date.now() + 800;
        configWriter.write(s);
    }
    function syncFloatingSnapToHypr() { floatSnapSyncTimer.restart(); }
    function resyncFloatingAfterStartup() {
        floatSnapSyncTimer.stop();
        SettingsHelper.resyncFloatingAfterStartup(root, Quickshell);
    }
    function set(key, value) {
        SettingsHelper.set(root, key, value);
    }
    function isTrayAppHidden(appKey) {
        return SettingsHelper.isTrayAppHidden(root, appKey);
    }
    function hideTrayApp(appKey) {
        SettingsHelper.hideTrayApp(root, appKey);
    }
    function unhideTrayApp(appKey) {
        SettingsHelper.unhideTrayApp(root, appKey);
    }

    function _normNotifApp(appName) {
        return String(appName || "").trim().toLowerCase();
    }
    function isNotificationAppMuted(appName) {
        const k = _normNotifApp(appName);
        return k.length > 0 && Array.isArray(root.notificationMutedApps)
            && root.notificationMutedApps.some(x => _normNotifApp(x) === k);
    }
    function toggleNotificationAppMuted(appName) {
        const raw = String(appName || "").trim();
        const k = raw.toLowerCase();
        if (!k) return;
        const cur = Array.isArray(root.notificationMutedApps) ? root.notificationMutedApps.slice() : [];
        const idx = cur.findIndex(x => _normNotifApp(x) === k);
        if (idx >= 0) cur.splice(idx, 1);
        else cur.push(raw);
        root.set("notificationMutedApps", cur);
    }
    function isNotificationAppPriority(appName) {
        const k = _normNotifApp(appName);
        return k.length > 0 && Array.isArray(root.notificationPriorityApps)
            && root.notificationPriorityApps.some(x => _normNotifApp(x) === k);
    }
    function toggleNotificationAppPriority(appName) {
        const raw = String(appName || "").trim();
        const k = raw.toLowerCase();
        if (!k) return;
        const cur = Array.isArray(root.notificationPriorityApps) ? root.notificationPriorityApps.slice() : [];
        const idx = cur.findIndex(x => _normNotifApp(x) === k);
        if (idx >= 0) cur.splice(idx, 1);
        else cur.push(raw);
        root.set("notificationPriorityApps", cur);
    }
    function _syncSnoozeFromRuntimeState() {
        SettingsHelper.syncSnoozeFromRuntimeState(root, RuntimeState);
    }
    function isNotificationAppSnoozed(appName) {
        return SettingsHelper.isNotificationAppSnoozed(root, appName);
    }
    function snoozeNotificationApp(appName, durationMs) {
        SettingsHelper.snoozeNotificationApp(root, RuntimeState, appName, durationMs);
    }
    function unsnoozeNotificationApp(appName) {
        SettingsHelper.unsnoozeNotificationApp(root, RuntimeState, appName);
    }
    // ---- Bar Layout Delegation (BarLayoutConfig.js) ----
    function barMeta(id) {
        return SettingsHelper.barMeta(root, id);
    }
    function _commitBarResult(res, shouldSave) {
        SettingsHelper.commitBarResult(root, res, shouldSave);
    }
    function _applyBarState(leftArr, centerArr, rightArr, shouldSave) {
        SettingsHelper.applyBarState(root, leftArr, centerArr, rightArr, shouldSave);
    }
    function normalizeBarState(hadBarKey, legacyPayload) {
        SettingsHelper.normalizeBarState(root, hadBarKey, legacyPayload);
    }
    function barZoneOf(id) {
        return SettingsHelper.barZoneOf(root, id);
    }
    function barAvailableModules() {
        return SettingsHelper.barAvailableModules(root);
    }
    function barInsertAt(zone, id, targetIndex) {
        SettingsHelper.barInsertAt(root, zone, id, targetIndex);
    }
    function barReorderInZone(zone, fromIdx, toIdx) {
        SettingsHelper.barReorderInZone(root, zone, fromIdx, toIdx);
    }
    function barRemoveAt(zone, idx) {
        SettingsHelper.barRemoveAt(root, zone, idx);
    }
    function barAddModule(id, targetZone) {
        SettingsHelper.barAddModule(root, id, targetZone);
    }
    function barRemoveModule(id) {
        SettingsHelper.barRemoveModule(root, id);
    }
    function barJumpModule(id, targetZone) {
        SettingsHelper.barJumpModule(root, id, targetZone);
    }
    function barCanMoveLeft(id, zone, index) {
        return SettingsHelper.barCanMoveLeft(root, id, zone, index);
    }
    function barCanMoveRight(id, zone, index) {
        return SettingsHelper.barCanMoveRight(root, id, zone, index);
    }
    function barMoveAt(zone, index, dir) {
        SettingsHelper.barMoveAt(root, zone, index, dir);
    }
    function barMoveModule(id, dir, zone, index) {
        SettingsHelper.barMoveModule(root, id, dir, zone, index);
    }
    function resetBarLayout() {
        SettingsHelper.resetBarLayout(root);
    }
    function _maybeMigrateWidgetData() {
        SettingsHelper.maybeMigrateWidgetData(root);
    }
    function loadFromJson(raw) {
        SettingsHelper.loadFromJson(root, raw, RuntimeState, startupFloatingResyncTimer);
    }

    Component.onDestruction: {
        if (saveTimer.running && isLoaded) {
            saveTimer.stop();
            configFile.setText(SettingsHelper.serializeSettings(root));
        }
        if (widgetDataSaveTimer.running) {
            widgetDataSaveTimer.stop();
            widgetDataFile.setText(JSON.stringify(root.desktopWidgetData || ({}), null, 2));
        }
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() {
            if (RuntimeState.isLoaded) root._syncSnoozeFromRuntimeState();
        }
    }

    AtomicFileWriter {
        id: configWriter
        helperBin: root.helperBin
        targetPath: root.configPath
        label: "Config (settings.json)"
        onFinished: {
            root._selfSaveGuardUntil = Math.max(root._selfSaveGuardUntil, Date.now() + 800);
        }
    }

    AtomicFileWriter {
        id: widgetDataWriter
        helperBin: root.helperBin
        targetPath: root.widgetDataPath
        label: "Config (widget-data.json)"
    }

    Timer {
        id: floatSnapSyncTimer
        interval: 80
        repeat: false
        onTriggered: SettingsHelper.syncFloatingSnapToHypr(root, Quickshell)
    }

    Timer {
        id: saveTimer
        interval: 300
        repeat: false
        onTriggered: root.flushNow()
    }

    Timer {
        id: widgetDataSaveTimer
        interval: 300
        repeat: false
        onTriggered: root.flushWidgetDataNow()
    }

    Timer {
        id: startupFloatingResyncTimer
        interval: 350
        repeat: false
        onTriggered: root.resyncFloatingAfterStartup()
    }

    FileView {
        id: widgetDataFile
        path: root.widgetDataPath
        watchChanges: false
        printErrors: false
        onLoaded: {
            try {
                const raw = String(text() || "").trim();
                const parsed = raw.length > 0 ? JSON.parse(raw) : ({});
                if (parsed && typeof parsed === "object") {
                    root.desktopWidgetData = parsed;
                    root._lastSavedWidgetDataJson = JSON.stringify(parsed, null, 2);
                    root._widgetDataFileExists = true;
                }
            } catch (e) {
                console.warn("Config: failed to parse widget-data.json:", e);
            }
            root._widgetDataLoaded = true;
            root._maybeMigrateWidgetData();
        }
        onLoadFailed: {
            root._widgetDataFileExists = false;
            root._widgetDataLoaded = true;
            root._maybeMigrateWidgetData();
        }
    }

    FileView {
        id: configFile
        path: root.configPath
        watchChanges: true
        onFileChanged: {
            if (Date.now() < root._selfSaveGuardUntil) return;
            reload();
        }
        onLoaded: root.loadFromJson(text())
        onLoadFailed: {
            root.normalizeBarState(false);
            root.ensureDesktopDefaults(false);
            root._syncSnoozeFromRuntimeState();
            SettingsHelper.finishStartupResync(root, startupFloatingResyncTimer);
        }
    }
}
