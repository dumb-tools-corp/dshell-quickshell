import QtQuick
import "WidgetUtils.js" as WidgetUtils
import ".."

// Capability-gated host API wrapper; exposes ONLY `publicApi` to hosted Widget.qml packages
// so internal host/process/system controllers are never reachable on `widgetApi`.
Item {
    id: wrapper
    visible: false
    width: 0
    height: 0

    required property var host
    required property var processes
    required property var sysApis

    readonly property QtObject publicApi: QtObject {
        id: api

        readonly property string widgetId: wrapper.host.widgetId
        readonly property int revision: WidgetRegistry.revision + wrapper.host._widgetKvRevision
        readonly property bool expanded: wrapper.host.expanded
        readonly property bool isCompact: wrapper.host.isCompact
        readonly property bool isWide: wrapper.host.isWide
        readonly property bool isTall: wrapper.host.isTall
        readonly property bool liveActive: wrapper.host.liveActive
        readonly property bool isStackTop: wrapper.host.isStackTop
        readonly property string sizeClass: wrapper.host.sizeClass
        readonly property real width: wrapper.host.width
        readonly property real height: wrapper.host.height
        readonly property real contentWidth: wrapper.host.contentWidth
        readonly property real contentHeight: wrapper.host.contentHeight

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
        fontFamily: Theme.widgetFontFamily,
        monoFontFamily: Theme.widgetFontFamily,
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
        isBrutalist: Theme.windowRounding === 0,
        isExpressive: false,
        isDark: Theme.isDark,
        wallpaperRevision: Theme.wallpaperRevision
    })

    // Delegated capability-gated system controllers
    readonly property QtObject media: wrapper.sysApis.media
    readonly property QtObject audio: wrapper.sysApis.audio
    readonly property QtObject battery: wrapper.sysApis.battery
    readonly property QtObject bluetooth: wrapper.sysApis.bluetooth
    readonly property QtObject brightness: wrapper.sysApis.brightness
    readonly property QtObject caffeine: wrapper.sysApis.caffeine
    readonly property QtObject display: wrapper.sysApis.display
    readonly property QtObject network: wrapper.sysApis.network
    readonly property QtObject workspaces: wrapper.sysApis.workspaces
    readonly property var system: wrapper.sysApis.system

    function icon(str) { return Theme.icon(str); }
    function iconFontFor(str) { return Theme.iconFontFor(str); }
    function iconLabel(str, label) { return Theme.iconLabel(str, label); }

    function alpha(c, a) {
        return Theme.alpha(c, a);
    }

    function sf(px) {
        return Theme.sf(px);
    }

    function toggleThemeMode() {
        if (!wrapper.host.liveMeta || wrapper.host.liveMeta.source !== "builtin") return false;
        Theme.toggleMode();
        return true;
    }

    function setAsync(isAsync) {
        wrapper.host.isAsyncWidget = !!isAsync;
    }

    function setHasData(ready) {
        wrapper.host.hasData = !!ready;
    }

    function setWantsKeyboardFocus(wants) {
        wrapper.host.wantsKeyboardFocus = !!wants;
    }

    // Top-bar focus timer integration (scoped strictly to this widget's own ID)
    function syncBarTimer(source, running, label, remainingSecs, totalSecs) {
        const src = String(wrapper.host.widgetId || "");
        if (!src) return;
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
        const src = String(wrapper.host.widgetId || "");
        if (src) ShellState.clearTimerIfSource(src);
    }

    function hasPermission(permId) {
        return WidgetRegistry.hasPermission(wrapper.host.widgetId, permId);
    }

    function getSetting(key, fallback) {
        const _r = wrapper.host._widgetKvRevision;
        const map = WidgetRegistry.peekExternalSettings(wrapper.host.widgetId);
        if (map && map.hasOwnProperty(key)) return map[key];
        if (wrapper.host.liveMeta && Array.isArray(wrapper.host.liveMeta.settingsSchema)) {
            for (let i = 0; i < wrapper.host.liveMeta.settingsSchema.length; i++) {
                if (wrapper.host.liveMeta.settingsSchema[i].key === key) {
                    return wrapper.host.liveMeta.settingsSchema[i].fallback;
                }
            }
        }
        return fallback;
    }

    function setSetting(key, value) {
        const obj = {};
        obj[String(key)] = value;
        return WidgetRegistry.saveExternalSettings(wrapper.host.widgetId, obj);
    }

    function setSettings(obj) {
        if (!obj || typeof obj !== "object") return false;
        return WidgetRegistry.saveExternalSettings(wrapper.host.widgetId, obj);
    }

    function getData(key, fallback) {
        const _r = wrapper.host._widgetKvRevision;
        if (!hasPermission("storage")) return fallback;
        const map = WidgetRegistry.peekExternalData(wrapper.host.widgetId);
        return (map && map.hasOwnProperty(key)) ? map[key] : fallback;
    }

    function setData(key, value) {
        if (!hasPermission("storage")) return false;
        return WidgetRegistry.saveExternalData(wrapper.host.widgetId, key, value);
    }

    function getSystemStats(includeProcs, callback) {
        if (!hasPermission("system.cpu")) {
            if (typeof callback === "function") {
                callback({ ok: false, denied: true, permission: "system.cpu", error: "Permission 'system.cpu' is not granted" });
            }
            return false;
        }
        const cmd = [Config.helperBin, "widget", "sys-stats", wrapper.host.widgetId];
        if (includeProcs) cmd.push("--procs");
        return wrapper.processes.spawnJsonBridge(cmd, "system stats", callback);
    }

    function httpGet(url, callback, opts) {
        if (!hasPermission("network")) {
            if (typeof callback === "function") {
                callback({ ok: false, denied: true, permission: "network", error: "Permission 'network' is not granted" });
            }
            return false;
        }
        const cmd = [Config.helperBin, "widget", "net", wrapper.host.widgetId, String(url || "")];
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
        return wrapper.processes.spawnJsonBridge(cmd, "network bridge", callback);
    }

    function runWorker(script, args, callback) {
        if (!hasPermission("exec")) {
            if (typeof callback === "function") {
                callback({ ok: false, denied: true, permission: "exec", error: "Permission 'exec' is not granted" });
            }
            return false;
        }
        const cmd = [Config.helperBin, "widget", "exec", wrapper.host.widgetId, String(script || "")];
        if (Array.isArray(args)) {
            for (let i = 0; i < args.length; i++) cmd.push(String(args[i]));
        }
        return wrapper.processes.spawnJsonBridge(cmd, "worker bridge", callback);
    }

    function runHostWorker(script, args, callback) {
        if (!hasPermission("host_exec")) {
            if (typeof callback === "function") {
                callback({ ok: false, denied: true, permission: "host_exec", error: "Permission 'host_exec' is not granted" });
            }
            return false;
        }
        const cmd = [Config.helperBin, "widget", "host-exec", wrapper.host.widgetId, String(script || "")];
        if (Array.isArray(args)) {
            for (let i = 0; i < args.length; i++) cmd.push(String(args[i]));
        }
        return wrapper.processes.spawnJsonBridge(cmd, "host worker bridge", callback);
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
        return wrapper.processes.copy(text);
    }

    function copySensitive(text) {
        if (!hasPermission("clipboard")) return false;
        return wrapper.processes.copySensitive(text);
    }

    function openUrl(url) {
        if (!hasPermission("open_url")) return false;
        const u = String(url || "").trim();
        if (u.indexOf("http://") !== 0 && u.indexOf("https://") !== 0) return false;
        wrapper.processes.spawnScoped(["xdg-open", u]);
        return true;
    }

    function launchCommand(argv) {
        if (!hasPermission("launch")) return false;
        if (!Array.isArray(argv) || argv.length === 0) return false;
        const clean = [];
        for (let i = 0; i < argv.length; i++) clean.push(String(argv[i]));
        wrapper.processes.spawnScoped(clean);
        return true;
    }

    function launchTerminal(cmdArgs) {
        if (!hasPermission("launch")) return false;
        const args = Array.isArray(cmdArgs) ? cmdArgs : [];
        wrapper.processes.spawnScoped(WidgetUtils.terminalExecArgs(Config.terminalCmd, args));
        return true;
    }

    function launchBrowser() {
        if (!hasPermission("launch")) return false;
        wrapper.processes.spawnScoped(WidgetUtils.browserLaunchCmd(typeof Config.browserCmd !== "undefined" ? Config.browserCmd : ""));
        return true;
    }

    function launchFileManager() {
        if (!hasPermission("launch")) return false;
        wrapper.processes.spawnScoped(WidgetUtils.fileManagerLaunchCmd(Config.homeDir));
        return true;
    }

    function openPermissions() {
        WidgetRegistry.requestReview(wrapper.host.widgetId);
    }
    }
}
