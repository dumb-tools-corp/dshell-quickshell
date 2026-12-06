pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "BarLayoutConfig.js" as BarLayout
import "DesktopLayoutConfig.js" as DesktopLayout

// User preferences persisted to ~/.config/quickshell/settings.json.
Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string configDir: homeDir + "/.config/quickshell"
    readonly property string configPath: configDir + "/settings.json"
    readonly property string widgetDataPath: homeDir + "/.local/state/quickshell/widget-data.json"
    readonly property string helperBin: homeDir + "/.local/bin/dshell-ctl"
    property bool isLoaded: false
    property string _lastSavedJson: ""
    property double _selfSaveGuardUntil: 0
    property bool _startupResyncScheduled: false

    // Atomic writer queues
    property string _configWritePayload: ""
    property string _configQueuedPayload: ""
    property bool _hasQueuedConfigWrite: false
    property string _widgetDataWritePayload: ""
    property string _widgetDataQueuedPayload: ""
    property bool _hasQueuedWidgetDataWrite: false
    property bool _widgetDataLoaded: false
    property bool _widgetDataFileExists: false
    property var _legacyWidgetDataFromConfig: null
    property var _legacySnoozeFromConfig: null

    // Appearance
    property string fontFamily: "JetBrainsMono Nerd Font Propo"
    property real fontScale: 1.0
    property int cornerRadius: 0

    // Bar
    property int barHeight: 22
    property int barMargin: 0
    property int barMarginLeft: 0
    property int barMarginRight: 0
    property string barPosition: "top" // "top" | "bottom"
    readonly property var barModuleCatalog: BarLayout.BAR_MODULE_CATALOG
    readonly property var defaultBar: BarLayout.DEFAULT_BAR
    readonly property var defaultBarLeftOrder: BarLayout.DEFAULT_BAR_LEFT_ORDER
    readonly property var defaultBarRightOrder: BarLayout.DEFAULT_BAR_RIGHT_ORDER
    readonly property var allBarModules: BarLayout.ALL_BAR_MODULES
    property var bar: BarLayout.defaultBarCopy()
    property var barLeftOrder: ["ws", "layout", "mpris", "activity"]
    property var barRightOrder: ["tray", "bt", "caffeine", "net", "vol", "bell", "bat"]
    property bool autoHideBar: false
    property bool barTransparent: false
    property real barOpacity: 1.0
    property bool barDynamicOpacity: true
    property bool folderSmartContrast: true
    property bool showWorkspaces: true
    property bool showLayout: true
    property bool showMpris: true
    property bool showDictation: true
    property bool showCaffeine: true
    property bool showDsearch: true
    property bool showTray: true
    property bool trayCollapsible: false
    property var trayHiddenApps: []
    property bool showNetwork: true
    property bool showBluetooth: true
    property bool showBattery: true
    property bool showClock: true
    property bool showNotificationsBell: true
    property var mutedNotificationApps: []
    property bool notificationSounds: false
    property var notificationSnoozedUntil: ({})
    property bool showActivityPill: true
    property string clockFormat: "weekday"

    // Floating layout Windows 11-style Snap & Directional Split Tiling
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

    // Auto Power Profile rules (BatteryMonitor)
    property bool autoPowerProfile: false
    property string acPowerProfile: "balanced"
    property string batteryPowerProfile: "power-saver"
    property int lowBatteryPowerSaverThreshold: 20

    // Launcher file search filters (synced alongside dsearch config)
    property var launcherExcludedExtensions: ["bak", "backup", "fos", "tmp", "part", "swp", "lock"]
    property var launcherAllowedExtensions: []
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

    // Keys persisted to settings.json (legacy bar keys, transient snoozes & widget content are excluded).
    readonly property var persistedKeys: [
        "fontFamily", "fontScale", "cornerRadius",
        "barHeight", "barMargin", "barMarginLeft", "barMarginRight", "barPosition", "bar", "autoHideBar", "barTransparent", "barOpacity", "barDynamicOpacity", "folderSmartContrast",
        "trayCollapsible", "trayHiddenApps",
        "mutedNotificationApps", "notificationSounds", "clockFormat",
        "floatSnapEnabled", "floatSnapTopBar", "floatSnapDirectional", "floatSnapAssist", "floatSnapUnsnapOnDrag", "floatSnapSideMode", "floatSnapTopAction", "floatSnapEdgeThreshold", "floatSnapGap", "floatSnapAutoCommitMs",
        "autoPowerProfile", "acPowerProfile", "batteryPowerProfile", "lowBatteryPowerSaverThreshold",
        "launcherExcludedExtensions", "launcherAllowedExtensions", "customWindowRules",
        "desktopWidgetsEnabled", "showDesktopWidgetsButton", "desktopGridSnap", "nativeOsdEnabled", "osdSuppressFullscreen", "autoPresetOnFocusMode", "stackAutoRotateSeconds", "desktopClockX", "desktopClockY", "desktopSystemX", "desktopSystemY",
        "desktopWidgets", "desktopWidgetsByMonitor", "desktopLayoutPresets", "activeLayoutPreset",
        "desktopFolders", "desktopWidgetStacks", "desktopWeatherCity", "desktopWeatherUnits",
        "terminalCmd", "wallpaperDir", "captureSaveDir", "recordingSaveDir",
        "nightLightEnabled", "nightLightTemp",
        "autoThemeSchedule", "dayThemeHour", "nightThemeHour", "dayWallpaper", "nightWallpaper",
        "wallpaperSlideshowMinutes", "wallpaperSlideshowPauseBattery",
        "lockScreenPrivacy", "lockScreenGraceSeconds", "lockScreenAllowPowerActions",
        "audioOverAmplification"
    ]

    // Legacy keys still read on load for seamless one-way migration from older settings.json files.
    readonly property var legacyReadKeys: [
        "barLeftOrder", "barRightOrder",
        "showWorkspaces", "showLayout", "showMpris", "showDictation", "showCaffeine", "showDsearch", "showTray",
        "showNetwork", "showBluetooth", "showBattery", "showClock", "showNotificationsBell", "showActivityPill"
    ]

    function _desktopState() {
        return {
            desktopWidgets: root.desktopWidgets,
            desktopWidgetsByMonitor: root.desktopWidgetsByMonitor,
            desktopFolders: root.desktopFolders,
            desktopWidgetStacks: root.desktopWidgetStacks,
            desktopClockX: root.desktopClockX,
            desktopClockY: root.desktopClockY,
            desktopSystemX: root.desktopSystemX,
            desktopSystemY: root.desktopSystemY
        };
    }

    function expandHome(p) {
        return DesktopLayout.expandHome(p, root.homeDir);
    }

    function tildePath(p) {
        return DesktopLayout.tildePath(p, root.homeDir);
    }

    function defaultWidgetConfig(id) {
        return DesktopLayout.defaultWidgetConfig(id, root.desktopClockX, root.desktopClockY, root.desktopSystemX, root.desktopSystemY);
    }

    function getWidgetData(id, fallback) {
        if (desktopWidgetData && typeof desktopWidgetData === "object" && desktopWidgetData.hasOwnProperty(id)) {
            return desktopWidgetData[id];
        }
        return fallback;
    }

    function setWidgetData(id, value) {
        const next = Object.assign({}, desktopWidgetData || {});
        if (value === undefined || value === null) {
            delete next[id];
        } else {
            next[id] = value;
        }
        root.desktopWidgetData = next;
        saveWidgetData();
    }

    function removeWidgetData(id) {
        setWidgetData(id, null);
    }

    function clearWidgetData(id) {
        if (id === undefined || id === null || String(id).length === 0) {
            root.desktopWidgetData = ({});
            saveWidgetData();
            return;
        }
        setWidgetData(id, null);
    }

    function saveWidgetData() {
        if (root._widgetDataLoaded || root.isLoaded) widgetDataSaveTimer.restart();
    }

    function flushWidgetDataNow() {
        widgetDataSaveTimer.stop();
        const txt = JSON.stringify(root.desktopWidgetData || ({}), null, 2);
        if (widgetDataWriteProc.running) {
            root._widgetDataQueuedPayload = txt;
            root._hasQueuedWidgetDataWrite = true;
            return;
        }
        root._widgetDataWritePayload = txt;
        widgetDataWriteProc.stdinEnabled = true;
        widgetDataWriteProc.running = true;
    }

    function defaultDesktopFolders() {
        return DesktopLayout.defaultDesktopFolders(root.homeDir);
    }

    function getWidgetConfig(id) {
        return DesktopLayout.getWidgetConfig(id, _desktopState());
    }

    // Per-monitor widget lookup: uses screen-specific map when present, falling back to shared desktopWidgets.
    function getWidgetConfigForScreen(screenName, id) {
        return DesktopLayout.getWidgetConfigForScreen(screenName, id, _desktopState());
    }

    function updateWidgetForScreen(screenName, id, patch) {
        const sName = String(screenName || "");
        if (!sName) {
            updateWidget(id, patch);
            return;
        }
        const cur = getWidgetConfigForScreen(sName, id);
        const entry = DesktopLayout.makeWidgetEntry(cur, patch);
        const nextByMon = Object.assign({}, desktopWidgetsByMonitor || {});
        const prevMonMap = (nextByMon[sName] && typeof nextByMon[sName] === "object")
            ? Object.assign({}, nextByMon[sName])
            : {};
        prevMonMap[id] = entry;
        nextByMon[sName] = prevMonMap;
        root.desktopWidgetsByMonitor = nextByMon;

        if (patch && patch.enabled === false) {
            pruneWidgetsFromStacks([id], true, sName);
        }
        root.desktopLayoutRevision++;
        save();
    }

    // ---- Built-in & Custom Named Desktop Layout Presets ----
    function presetNames() {
        return DesktopLayout.presetNames(root.desktopLayoutPresets);
    }

    function saveLayoutPreset(name, screenName) {
        const clean = String(name || "").trim();
        if (!clean) return false;
        const snapshot = DesktopLayout.buildPresetSnapshot(screenName, _desktopState());
        const nextPresets = Object.assign({}, desktopLayoutPresets || {});
        nextPresets[clean] = { widgets: snapshot, savedAt: Date.now() };
        root.desktopLayoutPresets = nextPresets;
        root.activeLayoutPreset = clean;
        root.desktopLayoutRevision++;
        save();
        return true;
    }

    function deleteLayoutPreset(name) {
        const clean = String(name || "").trim();
        if (!clean || builtinPresets[clean]) return false;
        const nextPresets = Object.assign({}, desktopLayoutPresets || {});
        delete nextPresets[clean];
        root.desktopLayoutPresets = nextPresets;
        if (root.activeLayoutPreset === clean) root.activeLayoutPreset = "";
        root.desktopLayoutRevision++;
        save();
        return true;
    }

    function applyLayoutPreset(name, screenName) {
        const clean = String(name || "").trim();
        const custom = (desktopLayoutPresets && typeof desktopLayoutPresets === "object") ? desktopLayoutPresets : {};
        const preset = custom[clean] || builtinPresets[clean];
        if (!preset || !preset.widgets) return false;

        const nextMap = DesktopLayout.buildPresetWidgetMap(preset, _desktopState());
        if (screenName && String(screenName).length > 0) {
            const nextByMon = Object.assign({}, desktopWidgetsByMonitor || {});
            nextByMon[String(screenName)] = nextMap;
            root.desktopWidgetsByMonitor = nextByMon;
        } else {
            root.desktopWidgetsByMonitor = {};
            root.desktopWidgets = nextMap;
        }
        root.desktopWidgetsEnabled = true;
        root.activeLayoutPreset = clean;
        root.desktopLayoutRevision++;
        save();
        return true;
    }

    function updateWidget(id, patch) {
        const next = Object.assign({}, desktopWidgets || {});
        const cur = getWidgetConfig(id);
        const entry = DesktopLayout.makeWidgetEntry(cur, patch);
        next[id] = entry;
        // Propagate toggle/updates into any per-monitor maps too so widget picker toggles take immediate effect
        if (desktopWidgetsByMonitor && typeof desktopWidgetsByMonitor === "object") {
            const nextByMon = Object.assign({}, desktopWidgetsByMonitor);
            const mons = Object.keys(nextByMon);
            for (let i = 0; i < mons.length; i++) {
                const m = Object.assign({}, nextByMon[mons[i]] || {});
                m[id] = Object.assign({}, m[id] || entry, patch || {});
                nextByMon[mons[i]] = m;
            }
            root.desktopWidgetsByMonitor = nextByMon;
        }
        if (id === "clock") {
            root.desktopClockX = entry.x;
            root.desktopClockY = entry.y;
        } else if (id === "system") {
            root.desktopSystemX = entry.x;
            root.desktopSystemY = entry.y;
        }
        root.desktopWidgets = next;
        if (patch && patch.enabled === false) {
            pruneWidgetsFromStacks([id], true);
        }
        root.desktopLayoutRevision++;
        save();
    }

    function findFreeDesktopSpot(w, h, excludeId, screenName, preferredX, preferredY) {
        let screenW = 1600, screenH = 900;
        const screens = Quickshell.screens || [];
        let targetScreen = screens.length > 0 ? screens[0] : null;
        if (screenName && String(screenName).length > 0) {
            for (let s = 0; s < screens.length; s++) {
                if (screens[s] && screens[s].name === screenName) { targetScreen = screens[s]; break; }
            }
        }
        if (targetScreen && targetScreen.width > 300 && targetScreen.height > 200) {
            screenW = Math.round(targetScreen.width);
            screenH = Math.round(targetScreen.height);
        }
        return DesktopLayout.findFreeDesktopSpot(
            w, h, excludeId, screenName, preferredX, preferredY,
            screenW, screenH, root.barHeight, root.barMargin, _desktopState()
        );
    }

    function toggleWidget(id) {
        const cur = getWidgetConfig(id);
        const nextEnabled = !cur.enabled;
        if (nextEnabled) {
            if (!root.desktopWidgetsEnabled) root.desktopWidgetsEnabled = true;
            const spot = findFreeDesktopSpot(cur.width || cur.compactWidth, cur.height || cur.compactHeight, id, "", cur.x, cur.y);
            updateWidget(id, { enabled: true, x: spot.x, y: spot.y });
        } else {
            updateWidget(id, { enabled: false });
        }
    }

    function findFolderIndexByPath(rawPath) {
        return DesktopLayout.findFolderIndexByPath(root.desktopFolders, rawPath, root.homeDir);
    }

    function addDesktopFolder(rawPath, customLabel, customIcon, customColorKey, targetX, targetY, isFile, screenName) {
        // Support both 8-arg form (rawPath, label, icon, colorKey, x, y, isFile, screenName)
        // and short 4-arg form (rawPath, x, y, screenName).
        if (typeof customLabel === "number" && typeof customIcon === "number") {
            screenName = customColorKey;
            targetX = customLabel;
            targetY = customIcon;
            customLabel = "";
            customIcon = "";
            customColorKey = "";
            isFile = false;
        }
        const sName = String(screenName || "");
        const normalized = expandHome(rawPath).replace(/\/+$/, "") || "/";
        const list = Array.isArray(desktopFolders) ? desktopFolders.slice() : [];
        const hasPos = (typeof targetX === "number" && !isNaN(targetX) && typeof targetY === "number" && !isNaN(targetY));
        const existingIdx = findFolderIndexByPath(normalized);
        if (existingIdx >= 0) {
            const patch = { enabled: true };
            if (hasPos) {
                patch.x = Math.round(targetX);
                patch.y = Math.round(targetY);
            }
            if (sName.length > 0) patch.screen = sName;
            if (isFile !== undefined && isFile !== null) patch.isFile = !!isFile;
            if (customLabel && String(customLabel).trim().length > 0) patch.label = String(customLabel).trim();
            if (customIcon && String(customIcon).length > 0) patch.icon = String(customIcon);
            if (customColorKey && String(customColorKey).length > 0) patch.colorKey = String(customColorKey);
            list[existingIdx] = Object.assign({}, list[existingIdx], patch);
            root.desktopFolders = list;
            root.desktopLayoutRevision++;
            save();
            return list[existingIdx].id;
        }
        const parts = normalized.split("/").filter(s => s.length > 0);
        const fallbackLabel = parts.length > 0 ? parts[parts.length - 1] : "Root";
        const id = (isFile ? "file-" : "folder-") + Date.now() + "-" + Math.floor(Math.random() * 1000);
        const col = list.length % 4;
        const row = Math.floor(list.length / 4);
        const appearance = DesktopLayout.inferFolderAppearance(fallbackLabel, isFile);
        const freeSpot = hasPos ? { x: Math.round(targetX), y: Math.round(targetY) } : findFreeDesktopSpot(96, 102, id, sName, 360 + col * 108, 236 + row * 112);

        const folderObj = {
            id: id,
            label: (customLabel && String(customLabel).trim().length > 0) ? String(customLabel).trim() : fallbackLabel,
            path: normalized,
            icon: (customIcon && String(customIcon).length > 0) ? String(customIcon) : appearance.icon,
            colorKey: (customColorKey && String(customColorKey).length > 0) ? String(customColorKey) : appearance.colorKey,
            isFile: !!isFile,
            enabled: true,
            x: freeSpot.x,
            y: freeSpot.y,
            width: 96,
            height: 102,
            expanded: false
        };
        if (sName.length > 0) folderObj.screen = sName;
        list.push(folderObj);
        root.desktopFolders = list;
        root.desktopLayoutRevision++;
        save();
        return id;
    }

    function updateDesktopFolder(id, patch) {
        const list = Array.isArray(desktopFolders) ? desktopFolders.slice() : [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === id) {
                list[i] = DesktopLayout.normalizeFolderEntry(list[i], patch);
                root.desktopFolders = list;
                root.desktopLayoutRevision++;
                save();
                return;
            }
        }
    }

    function removeDesktopFolder(id) {
        root.desktopFolders = (Array.isArray(desktopFolders) ? desktopFolders : []).filter(f => f.id !== id);
        root.desktopLayoutRevision++;
        save();
    }

    // Atomic batch commit for multi-selected widgets & folders (single revision bump & save).
    function batchUpdateDesktopItems(screenName, widgetPatches, folderPatches) {
        const sName = String(screenName || "");
        let changed = false;

        if (Array.isArray(widgetPatches) && widgetPatches.length > 0) {
            if (sName.length > 0) {
                const nextByMon = Object.assign({}, desktopWidgetsByMonitor || {});
                const monMap = (nextByMon[sName] && typeof nextByMon[sName] === "object")
                    ? Object.assign({}, nextByMon[sName])
                    : {};
                for (let i = 0; i < widgetPatches.length; i++) {
                    const wp = widgetPatches[i];
                    if (!wp || !wp.id) continue;
                    const id = String(wp.id);
                    const cur = getWidgetConfigForScreen(sName, id);
                    monMap[id] = DesktopLayout.makeWidgetEntry(cur, wp.patch);
                    changed = true;
                }
                nextByMon[sName] = monMap;
                root.desktopWidgetsByMonitor = nextByMon;
            } else {
                const nextGlobal = Object.assign({}, desktopWidgets || {});
                for (let i = 0; i < widgetPatches.length; i++) {
                    const wp = widgetPatches[i];
                    if (!wp || !wp.id) continue;
                    const id = String(wp.id);
                    const cur = getWidgetConfig(id);
                    const entry = DesktopLayout.makeWidgetEntry(cur, wp.patch);
                    nextGlobal[id] = entry;
                    if (id === "clock") {
                        root.desktopClockX = entry.x;
                        root.desktopClockY = entry.y;
                    } else if (id === "system") {
                        root.desktopSystemX = entry.x;
                        root.desktopSystemY = entry.y;
                    }
                    changed = true;
                }
                root.desktopWidgets = nextGlobal;
            }
        }

        if (Array.isArray(folderPatches) && folderPatches.length > 0) {
            const list = Array.isArray(desktopFolders) ? desktopFolders.slice() : [];
            const patchById = {};
            for (let i = 0; i < folderPatches.length; i++) {
                const fp = folderPatches[i];
                if (fp && fp.id) patchById[String(fp.id)] = fp.patch || {};
            }
            let foldersChanged = false;
            for (let j = 0; j < list.length; j++) {
                const patch = patchById[String(list[j].id)];
                if (!patch) continue;
                list[j] = DesktopLayout.normalizeFolderEntry(list[j], patch);
                foldersChanged = true;
                changed = true;
            }
            if (foldersChanged) root.desktopFolders = list;
        }

        if (changed) {
            root.desktopLayoutRevision++;
            save();
        }
    }

    // Atomic batch removal of selected widgets (hidden) and folder references (unpinned; never deletes disk dirs).
    function batchRemoveDesktopItems(screenName, widgetIds, folderIds) {
        const sName = String(screenName || "");
        let changed = false;

        if (Array.isArray(widgetIds) && widgetIds.length > 0) {
            if (sName.length > 0) {
                const nextByMon = Object.assign({}, desktopWidgetsByMonitor || {});
                const monMap = (nextByMon[sName] && typeof nextByMon[sName] === "object")
                    ? Object.assign({}, nextByMon[sName])
                    : {};
                for (let i = 0; i < widgetIds.length; i++) {
                    const id = String(widgetIds[i] || "");
                    if (!id) continue;
                    const cur = getWidgetConfigForScreen(sName, id);
                    monMap[id] = DesktopLayout.makeWidgetEntry(cur, { enabled: false });
                    changed = true;
                }
                nextByMon[sName] = monMap;
                root.desktopWidgetsByMonitor = nextByMon;
            } else {
                const nextGlobal = Object.assign({}, desktopWidgets || {});
                for (let i = 0; i < widgetIds.length; i++) {
                    const id = String(widgetIds[i] || "");
                    if (!id) continue;
                    const cur = getWidgetConfig(id);
                    nextGlobal[id] = DesktopLayout.makeWidgetEntry(cur, { enabled: false });
                    changed = true;
                }
                root.desktopWidgets = nextGlobal;
            }
        }

        if (Array.isArray(folderIds) && folderIds.length > 0) {
            const removeSet = {};
            for (let i = 0; i < folderIds.length; i++) {
                const fid = String(folderIds[i] || "");
                if (fid) removeSet[fid] = true;
            }
            const prev = Array.isArray(desktopFolders) ? desktopFolders : [];
            const kept = prev.filter(f => !removeSet[String(f.id)]);
            if (kept.length !== prev.length) {
                root.desktopFolders = kept;
                changed = true;
            }
        }

        if (changed) {
            if (Array.isArray(widgetIds) && widgetIds.length > 0) {
                pruneWidgetsFromStacks(widgetIds, true, sName);
            }
            root.desktopLayoutRevision++;
            save();
        }
    }

    // ---- Stackable Desktop Widgets ----
    function findStackForWidget(widgetId, screenName) {
        return DesktopLayout.findStackForWidget(root.desktopWidgetStacks, widgetId, screenName);
    }

    function pruneWidgetsFromStacks(widgetIds, silent, screenName) {
        const res = DesktopLayout.pruneWidgetsFromStacks(root.desktopWidgetStacks, widgetIds, screenName);
        if (res.changed) {
            root.desktopWidgetStacks = res.stacks;
            if (!silent) {
                root.desktopLayoutRevision++;
                save();
            }
        }
        return res.changed;
    }

    // Combines 2+ widgets (or merges existing stacks) into a single stack aligned to anchorId's geometry.
    function stackWidgets(screenName, widgetIds, anchorId) {
        const res = DesktopLayout.computeStackWidgets(screenName, widgetIds, anchorId, _desktopState());
        if (!res) return "";
        root.desktopWidgetStacks = res.stacks;
        batchUpdateDesktopItems(String(screenName || ""), res.patches, []);
        return res.id;
    }

    function setStackActiveIndex(stackId, nextIndex) {
        const res = DesktopLayout.setStackActiveIndex(root.desktopWidgetStacks, stackId, nextIndex);
        if (res.changed) {
            root.desktopWidgetStacks = res.stacks;
            save();
        }
    }

    function shuffleStack(stackId, delta) {
        const sid = String(stackId || "");
        const prev = Array.isArray(desktopWidgetStacks) ? desktopWidgetStacks : [];
        for (let i = 0; i < prev.length; i++) {
            if (prev[i] && String(prev[i].id) === sid && Array.isArray(prev[i].members) && prev[i].members.length > 1) {
                const cur = Number(prev[i].activeIndex) || 0;
                setStackActiveIndex(sid, cur + (Number(delta) || 1));
                return;
            }
        }
    }

    function unstackWidget(screenName, widgetId) {
        const wid = String(widgetId || "");
        const sName = String(screenName || "");
        const info = findStackForWidget(wid, sName);
        if (!info) return false;
        const curCfg = sName.length > 0 ? getWidgetConfigForScreen(sName, wid) : getWidgetConfig(wid);
        pruneWidgetsFromStacks([wid], true, sName);
        const w = Math.max(215, Math.round(Number(curCfg.width) || 215));
        const nx = Math.round(Number(curCfg.x) || 36) + w + 14;
        batchUpdateDesktopItems(sName, [{
            id: wid,
            patch: { x: nx, y: Math.round(Number(curCfg.y) || 84) }
        }], []);
        return true;
    }

    function updateStackGeometry(screenName, widgetId, gx, gy, gw, gh, gExpanded) {
        const sName = String(screenName || "");
        const info = findStackForWidget(widgetId, sName);
        if (!info) {
            updateWidgetForScreen(sName, widgetId, {
                x: gx, y: gy, width: gw, height: gh, expanded: gExpanded
            });
            return;
        }
        const patches = [];
        for (let i = 0; i < info.stack.members.length; i++) {
            patches.push({
                id: String(info.stack.members[i]),
                patch: { x: gx, y: gy, width: gw, height: gh, expanded: !!gExpanded }
            });
        }
        batchUpdateDesktopItems(sName, patches, []);
    }

    function unstackAll(screenName) {
        const sName = String(screenName || "");
        const prev = Array.isArray(desktopWidgetStacks) ? desktopWidgetStacks : [];
        if (prev.length === 0) return false;
        const patches = [];
        const remaining = [];
        for (let i = 0; i < prev.length; i++) {
            const st = prev[i];
            if (!st || !Array.isArray(st.members)) continue;
            const stScreen = st.screen ? String(st.screen) : "";
            if (sName.length > 0 && stScreen.length > 0 && stScreen !== sName) {
                remaining.push(st);
                continue;
            }
            for (let m = 1; m < st.members.length; m++) {
                const wid = String(st.members[m]);
                const c = sName.length > 0 ? getWidgetConfigForScreen(sName, wid) : getWidgetConfig(wid);
                patches.push({
                    id: wid,
                    patch: { x: Math.round(Number(c.x) || 36) + m * (Math.max(215, Number(c.width) || 215) + 12) }
                });
            }
        }
        root.desktopWidgetStacks = remaining;
        if (patches.length > 0) {
            batchUpdateDesktopItems(sName, patches, []);
        } else {
            root.desktopLayoutRevision++;
            save();
        }
        return true;
    }

    function equalizeAllStacks(screenName) {
        const sName = String(screenName || "");
        const prev = Array.isArray(desktopWidgetStacks) ? desktopWidgetStacks : [];
        if (prev.length === 0) return false;
        const patches = [];
        for (let i = 0; i < prev.length; i++) {
            const st = prev[i];
            if (!st || !Array.isArray(st.members) || st.members.length < 2) continue;
            const stScreen = st.screen ? String(st.screen) : "";
            if (sName.length > 0 && stScreen.length > 0 && stScreen !== sName) continue;
            const activeIdx = Math.max(0, Math.min(st.members.length - 1, Number(st.activeIndex) || 0));
            const anchor = String(st.members[activeIdx]);
            const c = sName.length > 0 ? getWidgetConfigForScreen(sName, anchor) : getWidgetConfig(anchor);
            const w = Math.max(215, Math.round(Number(c.width) || 215));
            const h = Math.max(112, Math.round(Number(c.height) || 112));
            for (let m = 0; m < st.members.length; m++) {
                patches.push({
                    id: String(st.members[m]),
                    patch: { x: Math.round(Number(c.x) || 36), y: Math.round(Number(c.y) || 84), width: w, height: h, expanded: !!c.expanded }
                });
            }
        }
        if (patches.length > 0) batchUpdateDesktopItems(sName, patches, []);
        return patches.length > 0;
    }

    function captureDesktopSnapshot() {
        return JSON.parse(JSON.stringify({
            widgets: root.desktopWidgets || ({}),
            byMon: root.desktopWidgetsByMonitor || ({}),
            folders: Array.isArray(root.desktopFolders) ? root.desktopFolders : [],
            stacks: Array.isArray(root.desktopWidgetStacks) ? root.desktopWidgetStacks : []
        }));
    }

    function restoreDesktopSnapshot(snap) {
        if (!snap || typeof snap !== "object") return false;
        root.desktopWidgets = snap.widgets || ({});
        root.desktopWidgetsByMonitor = snap.byMon || ({});
        root.desktopFolders = Array.isArray(snap.folders) ? snap.folders : [];
        root.desktopWidgetStacks = Array.isArray(snap.stacks) ? snap.stacks : [];
        root.desktopLayoutRevision++;
        save();
        return true;
    }

    function resetDesktopLayout() {
        const res = DesktopLayout.computeResetDesktopLayout(_desktopState(), root.homeDir);
        root.desktopClockX = 36;
        root.desktopClockY = 84;
        root.desktopSystemX = 36;
        root.desktopSystemY = 232;
        root.desktopWidgets = res.widgets;
        root.desktopWidgetsByMonitor = {};
        root.activeLayoutPreset = "";
        root.desktopFolders = res.folders;
        root.desktopLayoutRevision++;
        save();
    }

    function ensureDesktopDefaults(hadFoldersKey) {
        if (!hadFoldersKey || !Array.isArray(root.desktopFolders)) {
            root.desktopFolders = defaultDesktopFolders();
        }
        if (!root.desktopWidgets || typeof root.desktopWidgets !== "object") {
            root.desktopWidgets = {};
        }
        root.desktopLayoutRevision++;
    }

    function save() {
        if (isLoaded) saveTimer.restart();
    }

    function flushNow() {
        if (!isLoaded) return;
        saveTimer.stop();
        const st = _desktopState();
        const compactGlobal = DesktopLayout.compactWidgetMap(root.desktopWidgets, st);
        const compactByMon = {};
        const rawByMon = (root.desktopWidgetsByMonitor && typeof root.desktopWidgetsByMonitor === "object")
            ? root.desktopWidgetsByMonitor
            : {};
        const monKeys = Object.keys(rawByMon);
        for (let m = 0; m < monKeys.length; m++) {
            const mk = monKeys[m];
            const cm = DesktopLayout.compactMonitorWidgetMap(rawByMon[mk], compactGlobal, st);
            if (Object.keys(cm).length > 0) compactByMon[mk] = cm;
        }
        const out = {};
        for (let i = 0; i < root.persistedKeys.length; i++) {
            const k = root.persistedKeys[i];
            if (k === "desktopWidgets") out[k] = compactGlobal;
            else if (k === "desktopWidgetsByMonitor") out[k] = compactByMon;
            else out[k] = root[k];
        }
        const txt = JSON.stringify(out, null, 2);
        root._lastSavedJson = txt;
        root._selfSaveGuardUntil = Date.now() + 800;
        if (configWriteProc.running) {
            root._configQueuedPayload = txt;
            root._hasQueuedConfigWrite = true;
            return;
        }
        root._configWritePayload = txt;
        configWriteProc.stdinEnabled = true;
        configWriteProc.running = true;
    }

    Component.onDestruction: {
        if (saveTimer.running && isLoaded) {
            saveTimer.stop();
            const st = _desktopState();
            const compactGlobal = DesktopLayout.compactWidgetMap(root.desktopWidgets, st);
            const compactByMon = {};
            const rawByMon = (root.desktopWidgetsByMonitor && typeof root.desktopWidgetsByMonitor === "object")
                ? root.desktopWidgetsByMonitor
                : {};
            const monKeys = Object.keys(rawByMon);
            for (let m = 0; m < monKeys.length; m++) {
                const mk = monKeys[m];
                const cm = DesktopLayout.compactMonitorWidgetMap(rawByMon[mk], compactGlobal, st);
                if (Object.keys(cm).length > 0) compactByMon[mk] = cm;
            }
            const out = {};
            for (let i = 0; i < root.persistedKeys.length; i++) {
                const k = root.persistedKeys[i];
                if (k === "desktopWidgets") out[k] = compactGlobal;
                else if (k === "desktopWidgetsByMonitor") out[k] = compactByMon;
                else out[k] = root[k];
            }
            configFile.setText(JSON.stringify(out, null, 2));
        }
        if (widgetDataSaveTimer.running) {
            widgetDataSaveTimer.stop();
            widgetDataFile.setText(JSON.stringify(root.desktopWidgetData || ({}), null, 2));
        }
    }

    function syncFloatingSnapToHypr() {
        const safeSide = String(root.floatSnapSideMode || "halves").replace(/[^a-z0-9_]/g, "");
        const safeTop = String(root.floatSnapTopAction || "layouts").replace(/[^a-z0-9_]/g, "");
        const edge = Math.max(8, Math.min(80, Math.round(Number(root.floatSnapEdgeThreshold) || 24)));
        const gap = Math.max(0, Math.min(32, Math.round(Number(root.floatSnapGap) || 8)));
        const autoMs = Math.max(0, Math.min(6000, Math.round(Number(root.floatSnapAutoCommitMs) || 0)));
        const lua = "if hypr_floating_layout and hypr_floating_layout.configure_snap then hypr_floating_layout.configure_snap({"
            + "enabled=" + (root.floatSnapEnabled ? "true" : "false")
            + ",top_bar=" + (root.floatSnapTopBar ? "true" : "false")
            + ",directional=" + (root.floatSnapDirectional ? "true" : "false")
            + ",assist=" + (root.floatSnapAssist ? "true" : "false")
            + ",unsnap_on_drag=" + (root.floatSnapUnsnapOnDrag ? "true" : "false")
            + ",side_mode='" + safeSide + "'"
            + ",top_action='" + safeTop + "'"
            + ",edge_threshold=" + edge
            + ",gap=" + gap
            + ",auto_commit_ms=" + autoMs
            + "}) end";
        Quickshell.execDetached(["hyprctl", "eval", lua]);
    }

    function resyncFloatingAfterStartup() {
        Quickshell.execDetached([
            "hyprctl", "eval",
            "if hypr_floating_layout and hypr_floating_layout.resync_after_shell_restart then hypr_floating_layout.resync_after_shell_restart() end"
        ]);
        syncFloatingSnapToHypr();
    }

    function set(key, value) {
        if (key === "barDynamicOpacity" && value && !root.barTransparent) return;
        if (key === "trayCollapsible" && value && root.barZoneOf("tray") === "") return;
        if (root[key] === value) return;
        root[key] = value;
        save();
        if (String(key || "").indexOf("floatSnap") === 0) {
            syncFloatingSnapToHypr();
        }
    }

    function isTrayAppHidden(appKey) {
        const k = String(appKey || "").trim().toLowerCase();
        if (!k || !Array.isArray(root.trayHiddenApps)) return false;
        for (let i = 0; i < root.trayHiddenApps.length; i++) {
            if (String(root.trayHiddenApps[i] || "").trim().toLowerCase() === k) return true;
        }
        return false;
    }

    function hideTrayApp(appKey) {
        const k = String(appKey || "").trim();
        if (!k || isTrayAppHidden(k)) return;
        const next = Array.isArray(root.trayHiddenApps) ? root.trayHiddenApps.slice() : [];
        next.push(k);
        root.trayHiddenApps = next;
        save();
    }

    function unhideTrayApp(appKey) {
        const k = String(appKey || "").trim().toLowerCase();
        if (!k || !Array.isArray(root.trayHiddenApps)) return;
        root.trayHiddenApps = root.trayHiddenApps.filter(x => String(x || "").trim().toLowerCase() !== k);
        save();
    }

    function isNotificationAppMuted(appName) {
        const k = String(appName || "").trim().toLowerCase();
        if (!k || !Array.isArray(root.mutedNotificationApps)) return false;
        for (let i = 0; i < root.mutedNotificationApps.length; i++) {
            if (String(root.mutedNotificationApps[i] || "").trim().toLowerCase() === k) return true;
        }
        return false;
    }

    function toggleMutedNotificationApp(appName) {
        const k = String(appName || "").trim();
        if (!k) return;
        const low = k.toLowerCase();
        const cur = Array.isArray(root.mutedNotificationApps) ? root.mutedNotificationApps.slice() : [];
        const filtered = cur.filter(x => String(x || "").trim().toLowerCase() !== low);
        if (filtered.length === cur.length) filtered.push(k);
        root.mutedNotificationApps = filtered;
        save();
    }

    function _syncSnoozeFromRuntimeState() {
        if (!RuntimeState.isLoaded) return;
        const stored = RuntimeState.get("notificationSnoozedUntil", null);
        const now = Date.now();
        let src = (stored && typeof stored === "object") ? stored : null;
        if (!src && root._legacySnoozeFromConfig && typeof root._legacySnoozeFromConfig === "object") {
            src = root._legacySnoozeFromConfig;
            root._legacySnoozeFromConfig = null;
        }
        const cleaned = {};
        if (src) {
            const keys = Object.keys(src);
            for (let i = 0; i < keys.length; i++) {
                const k = String(keys[i] || "").trim().toLowerCase();
                const until = Number(src[keys[i]]) || 0;
                if (k && until > now) cleaned[k] = until;
            }
        }
        root.notificationSnoozedUntil = cleaned;
        if (stored === null && Object.keys(cleaned).length > 0) {
            RuntimeState.set("notificationSnoozedUntil", cleaned, false);
        }
    }

    function isNotificationAppSnoozed(appName) {
        const k = String(appName || "").trim().toLowerCase();
        if (!k || !root.notificationSnoozedUntil || typeof root.notificationSnoozedUntil !== "object") return false;
        const until = Number(root.notificationSnoozedUntil[k]) || 0;
        return until > Date.now();
    }

    function snoozeNotificationApp(appName, durationMs) {
        const k = String(appName || "").trim().toLowerCase();
        if (!k) return;
        const dur = Math.max(0, Number(durationMs) || 0);
        if (dur <= 0) {
            unsnoozeNotificationApp(k);
            return;
        }
        const now = Date.now();
        const prev = (root.notificationSnoozedUntil && typeof root.notificationSnoozedUntil === "object")
            ? root.notificationSnoozedUntil
            : {};
        const next = {};
        const keys = Object.keys(prev);
        for (let i = 0; i < keys.length; i++) {
            const key = keys[i];
            if (Number(prev[key]) > now) next[key] = Number(prev[key]);
        }
        next[k] = now + dur;
        root.notificationSnoozedUntil = next;
        RuntimeState.set("notificationSnoozedUntil", next, false);
    }

    function unsnoozeNotificationApp(appName) {
        const k = String(appName || "").trim().toLowerCase();
        if (!k || !root.notificationSnoozedUntil || typeof root.notificationSnoozedUntil !== "object") return;
        if (!root.notificationSnoozedUntil.hasOwnProperty(k)) return;
        const next = Object.assign({}, root.notificationSnoozedUntil);
        delete next[k];
        root.notificationSnoozedUntil = next;
        RuntimeState.set("notificationSnoozedUntil", next, false);
    }

    // ---- Bar Layout Delegation (BarLayoutConfig.js) ----
    function barMeta(id) {
        return BarLayout.barMeta(id);
    }

    function _commitBarResult(res, shouldSave) {
        root.bar = res.bar;
        if (root.barZoneOf("tray") === "" && root.trayCollapsible) root.trayCollapsible = false;
        root.barLeftOrder = res.barLeftOrder;
        root.barRightOrder = res.barRightOrder;
        const flags = res.legacyFlags || {};
        const fKeys = Object.keys(flags);
        for (let i = 0; i < fKeys.length; i++) {
            const lk = fKeys[i];
            if (root[lk] !== flags[lk]) root[lk] = flags[lk];
        }
        if (shouldSave) save();
    }

    function _applyBarState(leftArr, centerArr, rightArr, shouldSave) {
        _commitBarResult(BarLayout.sanitizeBarZones(leftArr, centerArr, rightArr), shouldSave);
    }

    function normalizeBarState(hadBarKey) {
        const legacyValues = {};
        for (let i = 0; i < root.barModuleCatalog.length; i++) {
            const lk = root.barModuleCatalog[i].legacyKey;
            if (lk && lk.length > 0) legacyValues[lk] = !!root[lk];
        }
        _commitBarResult(
            BarLayout.normalizeBarState(hadBarKey, root.bar, root.barLeftOrder, root.barRightOrder, legacyValues),
            false
        );
    }

    function barZoneOf(id) {
        return BarLayout.barZoneOf(root.bar, id);
    }

    function barAvailableModules() {
        return BarLayout.barAvailableModules(root.bar);
    }

    function barInsertAt(zone, id, targetIndex) {
        const zones = BarLayout.barInsertAt(root.bar, zone, id, targetIndex);
        if (zones) _applyBarState(zones.left, zones.center, zones.right, true);
    }

    function barReorderInZone(zone, fromIdx, toIdx) {
        const zones = BarLayout.barReorderInZone(root.bar, zone, fromIdx, toIdx);
        if (zones) _applyBarState(zones.left, zones.center, zones.right, true);
    }

    function barRemoveAt(zone, idx) {
        const zones = BarLayout.barRemoveAt(root.bar, zone, idx);
        if (zones) _applyBarState(zones.left, zones.center, zones.right, true);
    }

    function barAddModule(id, targetZone) {
        barInsertAt(targetZone, id, -1);
    }

    function barRemoveModule(id) {
        const zones = BarLayout.barRemoveModule(root.bar, id);
        _applyBarState(zones.left, zones.center, zones.right, true);
    }

    function barJumpModule(id, targetZone) {
        barAddModule(id, targetZone);
    }

    function barCanMoveLeft(id, zone, index) {
        return BarLayout.barCanMoveLeft(root.bar, id, zone, index);
    }

    function barCanMoveRight(id, zone, index) {
        return BarLayout.barCanMoveRight(root.bar, id, zone, index);
    }

    function barMoveAt(zone, index, dir) {
        const zones = BarLayout.barMoveAt(root.bar, zone, index, dir);
        if (zones) _applyBarState(zones.left, zones.center, zones.right, true);
    }

    function barMoveModule(id, dir, zone, index) {
        const zones = BarLayout.barMoveModule(root.bar, id, dir, zone, index);
        if (zones) _applyBarState(zones.left, zones.center, zones.right, true);
    }

    function resetBarLayout() {
        const d = BarLayout.defaultBarCopy();
        _applyBarState(d.left, d.center, d.right, true);
    }

    function _maybeMigrateWidgetData() {
        if (!root._widgetDataLoaded) return;
        if (root._widgetDataFileExists) {
            root._legacyWidgetDataFromConfig = null;
            return;
        }
        if (root._legacyWidgetDataFromConfig && typeof root._legacyWidgetDataFromConfig === "object") {
            const migrated = Object.assign({}, root._legacyWidgetDataFromConfig, root.desktopWidgetData || ({}));
            root.desktopWidgetData = migrated;
            root._legacyWidgetDataFromConfig = null;
            root._widgetDataFileExists = true;
            flushWidgetDataNow();
        }
    }

    function loadFromJson(raw) {
        const txt = String(raw || "");
        if (root.isLoaded && root._lastSavedJson.length > 0 && txt === root._lastSavedJson) {
            return;
        }
        let hadFoldersKey = false;
        let hadBarKey = false;
        let needsMigrationSave = false;
        try {
            if (txt.trim().length > 0) {
                const parsed = JSON.parse(txt);
                for (let i = 0; i < persistedKeys.length; i++) {
                    const k = persistedKeys[i];
                    if (parsed.hasOwnProperty(k)) {
                        root[k] = parsed[k];
                        if (k === "desktopFolders") hadFoldersKey = true;
                        if (k === "bar") hadBarKey = true;
                    }
                }
                if (!parsed.hasOwnProperty("barMarginLeft")) root.barMarginLeft = root.barMargin;
                if (!parsed.hasOwnProperty("barMarginRight")) root.barMarginRight = root.barMargin;
                for (let j = 0; j < legacyReadKeys.length; j++) {
                    const lk = legacyReadKeys[j];
                    if (parsed.hasOwnProperty(lk)) {
                        root[lk] = parsed[lk];
                        needsMigrationSave = true;
                    }
                }
                if (parsed.hasOwnProperty("desktopWidgetData") && parsed.desktopWidgetData && typeof parsed.desktopWidgetData === "object") {
                    root._legacyWidgetDataFromConfig = parsed.desktopWidgetData;
                    needsMigrationSave = true;
                }
                if (parsed.hasOwnProperty("notificationSnoozedUntil") && parsed.notificationSnoozedUntil && typeof parsed.notificationSnoozedUntil === "object") {
                    root._legacySnoozeFromConfig = parsed.notificationSnoozedUntil;
                    needsMigrationSave = true;
                }
            }
        } catch (e) {
            console.warn("Config: failed to parse settings.json:", e);
        }
        normalizeBarState(hadBarKey);
        if (root.barZoneOf("tray") === "") root.trayCollapsible = false;
        ensureDesktopDefaults(hadFoldersKey);
        _maybeMigrateWidgetData();
        _syncSnoozeFromRuntimeState();
        root._lastSavedJson = txt;
        isLoaded = true;
        if (!hadBarKey || needsMigrationSave) save();
        if (!root._startupResyncScheduled) {
            root._startupResyncScheduled = true;
            startupFloatingResyncTimer.restart();
        } else {
            syncFloatingSnapToHypr();
        }
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() {
            if (RuntimeState.isLoaded) root._syncSnoozeFromRuntimeState();
        }
    }

    Process {
        id: configWriteProc
        command: [root.helperBin, "atomic-write", root.configPath]
        stdinEnabled: true
        onStarted: {
            configWriteProc.write(root._configWritePayload);
            configWriteProc.stdinEnabled = false;
        }
        onExited: function (exitCode) {
            if (exitCode !== 0) {
                console.warn("Config: atomic_write settings.json failed with exit", exitCode);
            }
            if (root._hasQueuedConfigWrite) {
                root._hasQueuedConfigWrite = false;
                root._configWritePayload = root._configQueuedPayload;
                root._configQueuedPayload = "";
                configWriteProc.stdinEnabled = true;
                configWriteProc.running = true;
            }
        }
    }

    Process {
        id: widgetDataWriteProc
        command: [root.helperBin, "atomic-write", root.widgetDataPath]
        stdinEnabled: true
        onStarted: {
            widgetDataWriteProc.write(root._widgetDataWritePayload);
            widgetDataWriteProc.stdinEnabled = false;
        }
        onExited: function (exitCode) {
            if (exitCode !== 0) {
                console.warn("Config: atomic_write widget-data.json failed with exit", exitCode);
            }
            if (root._hasQueuedWidgetDataWrite) {
                root._hasQueuedWidgetDataWrite = false;
                root._widgetDataWritePayload = root._widgetDataQueuedPayload;
                root._widgetDataQueuedPayload = "";
                widgetDataWriteProc.stdinEnabled = true;
                widgetDataWriteProc.running = true;
            }
        }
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
            root.isLoaded = true;
            if (!root._startupResyncScheduled) {
                root._startupResyncScheduled = true;
                startupFloatingResyncTimer.restart();
            } else {
                root.syncFloatingSnapToHypr();
            }
        }
    }
}
