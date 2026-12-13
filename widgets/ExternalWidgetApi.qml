import QtQuick
import "WidgetUtils.js" as WidgetUtils
import ".."

// Capability-gated host API injected as `widgetApi` into hosted Widget.qml packages.
QtObject {
    id: api

    required property var host
    required property var processes
    required property var sysApis

    readonly property string widgetId: host.widgetId
    readonly property int revision: WidgetRegistry.revision + host._widgetKvRevision
    readonly property bool expanded: host.expanded
    readonly property bool isCompact: host.isCompact
    readonly property bool isWide: host.isWide
    readonly property bool isTall: host.isTall
    readonly property bool liveActive: host.liveActive
    readonly property bool isStackTop: host.isStackTop
    readonly property string sizeClass: host.sizeClass
    readonly property real width: host.width
    readonly property real height: host.height
    readonly property real contentWidth: host.contentWidth
    readonly property real contentHeight: host.contentHeight

    // Live theme snapshot so widgets never need relative imports to Theme.qml
    readonly property var theme: ({
        background: Theme.background,
        foreground: Theme.foreground,
        surface: Theme.surface,
        surface_variant: Theme.surface_variant,
        on_surface: Theme.on_surface,
        on_surface_variant: Theme.on_surface_variant,
        primary: Theme.primary,
        on_primary: Theme.on_primary,
        secondary: Theme.secondary,
        on_secondary: Theme.on_secondary,
        warning: Theme.warning,
        on_warning: Theme.on_warning,
        error: Theme.error,
        on_error: Theme.on_error,
        success: Theme.success,
        on_success: Theme.on_success,
        outline: Theme.outline,
        outline_variant: Theme.outline_variant,
        color0: Theme.color0,
        color1: Theme.color1,
        color2: Theme.color2,
        color3: Theme.color3,
        color4: Theme.color4,
        color5: Theme.color5,
        color6: Theme.color6,
        color7: Theme.color7,
        color8: Theme.color8,
        surfaceContainerLowest: Theme.surfaceContainerLowest,
        surfaceContainerLow: Theme.surfaceContainerLow,
        surfaceContainer: Theme.surfaceContainer,
        surfaceContainerHigh: Theme.surfaceContainerHigh,
        surfaceContainerHighest: Theme.surfaceContainerHighest,
        primaryContainer: Theme.primaryContainer,
        onPrimaryContainer: Theme.on_primary_container,
        fontFamily: Theme.fontFamily,
        iconFontFamily: Theme.iconFontFamily,
        fontSize: Theme.fontSize,
        fontSizeSmall: Theme.fontSizeSmall,
        fontSizeLarge: Theme.fontSizeLarge,
        fontScale: Config.fontScale,
        cornerRadius: Theme.controlRadius,
        cardRadius: Theme.cardRadius,
        controlRadius: Theme.controlRadius,
        popupRadius: Theme.popupRadius,
        radiusSm: Theme.radiusSm,
        isBrutalist: Theme.isBrutalist,
        isExpressive: Theme.isExpressive,
        isDark: Theme.isDark,
        wallpaperRevision: Theme.wallpaperRevision
    })

    // Delegated capability-gated system controllers
    readonly property QtObject media: sysApis.media
    readonly property QtObject audio: sysApis.audio
    readonly property QtObject battery: sysApis.battery
    readonly property QtObject bluetooth: sysApis.bluetooth
    readonly property QtObject brightness: sysApis.brightness
    readonly property QtObject caffeine: sysApis.caffeine
    readonly property QtObject display: sysApis.display
    readonly property QtObject network: sysApis.network
    readonly property QtObject workspaces: sysApis.workspaces
    readonly property var system: sysApis.system

    function icon(str) { return Theme.icon(str); }
    function iconFontFor(str) { return Theme.iconFontFor(str); }

    function alpha(c, a) {
        return Theme.alpha(c, a);
    }

    function sf(px) {
        return Theme.sf(px);
    }

    function toggleThemeMode() {
        Theme.toggleMode();
    }

    function setAsync(isAsync) {
        host.isAsyncWidget = !!isAsync;
    }

    function setHasData(ready) {
        host.hasData = !!ready;
    }

    function setWantsKeyboardFocus(wants) {
        host.wantsKeyboardFocus = !!wants;
    }

    // Top-bar focus timer integration (Pomodoro / QuickTimer / FocusScore)
    function syncBarTimer(source, running, label, remainingSecs, totalSecs) {
        const src = String(source || host.widgetId);
        if (running) {
            ShellState.timerSource = src;
            ShellState.timerLabel = String(label || "");
            ShellState.timerTotalSecs = Math.max(1, Math.round(Number(totalSecs) || 0));
            ShellState.timerRemainingSecs = Math.max(0, Math.round(Number(remainingSecs) || 0));
            ShellState.timerRunning = true;
        } else {
            ShellState.clearTimerIfSource(src);
        }
    }

    function clearBarTimer(source) {
        ShellState.clearTimerIfSource(String(source || host.widgetId));
    }

    function hasPermission(permId) {
        return WidgetRegistry.hasPermission(host.widgetId, permId);
    }

    function getSetting(key, fallback) {
        const _r = host._widgetKvRevision;
        const map = WidgetRegistry.peekExternalSettings(host.widgetId);
        if (map && map.hasOwnProperty(key)) return map[key];
        if (host.liveMeta && Array.isArray(host.liveMeta.settingsSchema)) {
            for (let i = 0; i < host.liveMeta.settingsSchema.length; i++) {
                if (host.liveMeta.settingsSchema[i].key === key) {
                    return host.liveMeta.settingsSchema[i].fallback;
                }
            }
        }
        return fallback;
    }

    function setSetting(key, value) {
        const obj = {};
        obj[String(key)] = value;
        return WidgetRegistry.saveExternalSettings(host.widgetId, obj);
    }

    function setSettings(obj) {
        if (!obj || typeof obj !== "object") return false;
        return WidgetRegistry.saveExternalSettings(host.widgetId, obj);
    }

    function getData(key, fallback) {
        const _r = host._widgetKvRevision;
        if (!hasPermission("storage")) return fallback;
        const map = WidgetRegistry.peekExternalData(host.widgetId);
        return (map && map.hasOwnProperty(key)) ? map[key] : fallback;
    }

    function setData(key, value) {
        if (!hasPermission("storage")) return false;
        return WidgetRegistry.saveExternalData(host.widgetId, key, value);
    }

    function getSystemStats(includeProcs, callback) {
        if (!hasPermission("system.cpu")) {
            if (typeof callback === "function") {
                callback({ ok: false, denied: true, permission: "system.cpu", error: "Permission 'system.cpu' is not granted" });
            }
            return false;
        }
        const cmd = [Config.helperBin, "widget", "sys-stats", host.widgetId];
        if (includeProcs) cmd.push("--procs");
        return processes.spawnJsonBridge(cmd, "system stats", callback);
    }

    function httpGet(url, callback, opts) {
        if (!hasPermission("network")) {
            if (typeof callback === "function") {
                callback({ ok: false, denied: true, permission: "network", error: "Permission 'network' is not granted" });
            }
            return false;
        }
        const cmd = [Config.helperBin, "widget", "net", host.widgetId, String(url || "")];
        if (opts && typeof opts === "object") {
            if (opts.method) { cmd.push("--method"); cmd.push(String(opts.method)); }
            if (opts.body !== undefined && opts.body !== null) { cmd.push("--body"); cmd.push(String(opts.body)); }
            if (opts.timeout) { cmd.push("--timeout"); cmd.push(String(opts.timeout)); }
            if (Array.isArray(opts.headers)) {
                for (let i = 0; i < opts.headers.length; i++) {
                    cmd.push("--header");
                    cmd.push(String(opts.headers[i]));
                }
            }
        }
        return processes.spawnJsonBridge(cmd, "network bridge", callback);
    }

    function runWorker(script, args, callback) {
        if (!hasPermission("exec")) {
            if (typeof callback === "function") {
                callback({ ok: false, denied: true, permission: "exec", error: "Permission 'exec' is not granted" });
            }
            return false;
        }
        const cmd = [Config.helperBin, "widget", "exec", host.widgetId, String(script || "")];
        if (Array.isArray(args)) {
            for (let i = 0; i < args.length; i++) cmd.push(String(args[i]));
        }
        return processes.spawnJsonBridge(cmd, "worker bridge", callback);
    }

    function runHostWorker(script, args, callback) {
        if (!hasPermission("host_exec")) {
            if (typeof callback === "function") {
                callback({ ok: false, denied: true, permission: "host_exec", error: "Permission 'host_exec' is not granted" });
            }
            return false;
        }
        const cmd = [Config.helperBin, "widget", "host-exec", host.widgetId, String(script || "")];
        if (Array.isArray(args)) {
            for (let i = 0; i < args.length; i++) cmd.push(String(args[i]));
        }
        return processes.spawnJsonBridge(cmd, "host worker bridge", callback);
    }

    function notify(message) {
        if (!hasPermission("notifications")) return false;
        const msg = String(message || "").trim();
        if (!msg) return false;
        Notify.status(msg);
        return true;
    }

    function copy(text) {
        if (!hasPermission("clipboard")) return false;
        return processes.copy(text);
    }

    function copySensitive(text) {
        if (!hasPermission("clipboard")) return false;
        return processes.copySensitive(text);
    }

    function _spawnScoped(argv) {
        processes.spawnScoped(argv);
    }

    function openUrl(url) {
        if (!hasPermission("open_url")) return false;
        const u = String(url || "").trim();
        if (u.indexOf("http://") !== 0 && u.indexOf("https://") !== 0) return false;
        processes.spawnScoped(["xdg-open", u]);
        return true;
    }

    function launchCommand(argv) {
        if (!hasPermission("launch")) return false;
        if (!Array.isArray(argv) || argv.length === 0) return false;
        const clean = [];
        for (let i = 0; i < argv.length; i++) clean.push(String(argv[i]));
        processes.spawnScoped(clean);
        return true;
    }

    function launchTerminal(cmdArgs) {
        if (!hasPermission("launch")) return false;
        const args = Array.isArray(cmdArgs) ? cmdArgs : [];
        processes.spawnScoped(WidgetUtils.terminalExecArgs(Config.terminalCmd, args));
        return true;
    }

    function launchBrowser() {
        if (!hasPermission("launch")) return false;
        processes.spawnScoped(WidgetUtils.browserLaunchCmd(typeof Config.browserCmd !== "undefined" ? Config.browserCmd : ""));
        return true;
    }

    function launchFileManager() {
        if (!hasPermission("launch")) return false;
        processes.spawnScoped(WidgetUtils.fileManagerLaunchCmd(Config.homeDir));
        return true;
    }

    function openPermissions() {
        WidgetRegistry.requestReview(host.widgetId);
    }
}
