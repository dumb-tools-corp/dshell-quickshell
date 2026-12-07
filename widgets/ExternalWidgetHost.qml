import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "WidgetUtils.js" as WidgetUtils
import ".."

// Host container for SQLite-registered widget packages (both migrated built-ins and external packages).
// Wraps Widget.qml inside the standard WidgetFrame, enforces `unrestricted_qml` at load time,
// and injects the capability-gated `widgetApi` + reactive `theme` palette.
WidgetFrame {
    id: host

    property var widgetMeta: null

    readonly property var liveMeta: {
        const _r = WidgetRegistry.revision;
        const wid = widgetMeta ? String(widgetMeta.id || "") : "";
        return wid.length > 0 ? (WidgetRegistry.byId(wid) || widgetMeta) : widgetMeta;
    }

    widgetId: liveMeta ? String(liveMeta.id || "") : ""
    title: liveMeta ? String(liveMeta.name || "WIDGET").toUpperCase() : "WIDGET"
    icon: liveMeta ? String(liveMeta.icon || "󰕮") : "󰕮"
    compactWidth: liveMeta ? Math.max(generalMinWidth, Number(liveMeta.cw || 280)) : 280
    compactHeight: liveMeta ? Math.max(generalMinHeight, Number(liveMeta.ch || 160)) : 160
    expandedWidth: liveMeta ? Math.max(generalExpandedWidth, Number(liveMeta.ew || 380)) : 380
    expandedHeight: liveMeta ? Math.max(generalExpandedHeight, Number(liveMeta.eh || 280)) : 280

    readonly property bool requiresUnrestricted: {
        if (!liveMeta || !Array.isArray(liveMeta.auditFlags)) return false;
        const f = liveMeta.auditFlags;
        return f.indexOf("quickshell_io") >= 0 || f.indexOf("direct_process") >= 0
            || f.indexOf("direct_fileview") >= 0 || f.indexOf("exec_detached") >= 0;
    }
    readonly property bool blockedByAudit: requiresUnrestricted && !WidgetRegistry.hasPermission(host.widgetId, "unrestricted_qml")
    readonly property bool blockedByStatus: !liveMeta || liveMeta.status !== "approved"
    readonly property bool canMountQml: !blockedByAudit && !blockedByStatus && !!liveMeta && String(liveMeta.sourceUrl || "").length > 0

    // Forward focus release into hosted widget (for TextInput/TextEdit widgets)
    function releaseFocus() {
        if (extLoader.item && typeof extLoader.item.releaseFocus === "function") {
            extLoader.item.releaseFocus();
        }
        host.wantsKeyboardFocus = false;
    }

    // Optional widget-supplied header badge & up to two header action buttons
    readonly property string _hdrBadge: (extLoader.item && extLoader.item.headerBadgeText !== undefined) ? String(extLoader.item.headerBadgeText || "") : ""
    readonly property color _hdrBadgeColor: (extLoader.item && extLoader.item.headerBadgeColor !== undefined) ? extLoader.item.headerBadgeColor : Theme.on_surface_variant
    readonly property string _hdrAction: (extLoader.item && extLoader.item.headerActionText !== undefined) ? String(extLoader.item.headerActionText || "") : ""
    readonly property string _hdrAction2: (extLoader.item && extLoader.item.headerAction2Text !== undefined) ? String(extLoader.item.headerAction2Text || "") : ""

    headerActions: [
        Rectangle {
            visible: host._hdrAction2.length > 0
            width: Math.max(20, hdrAct2Lbl.implicitWidth + 10)
            height: 20
            radius: Math.min(3, Config.cornerRadius)
            anchors.verticalCenter: parent.verticalCenter
            color: hdrAct2M.containsMouse ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.surface_variant, 0.65)
            Accessible.role: Accessible.Button
            Accessible.name: host.title + " secondary action"

            Text {
                id: hdrAct2Lbl
                anchors.centerIn: parent
                text: host._hdrAction2
                color: hdrAct2M.containsMouse ? Theme.primary : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: host._hdrAction2.length > 2 ? 9 : 12
            }

            MouseArea {
                id: hdrAct2M
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (extLoader.item && typeof extLoader.item.onHeaderAction2 === "function") {
                        extLoader.item.onHeaderAction2();
                    }
                }
            }
        },
        Rectangle {
            visible: host._hdrAction.length > 0
            width: Math.max(20, hdrActLbl.implicitWidth + 10)
            height: 20
            radius: Math.min(3, Config.cornerRadius)
            anchors.verticalCenter: parent.verticalCenter
            color: hdrActM.containsMouse ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.surface_variant, 0.65)
            Accessible.role: Accessible.Button
            Accessible.name: host.title + " action"

            Text {
                id: hdrActLbl
                anchors.centerIn: parent
                text: host._hdrAction
                color: hdrActM.containsMouse ? Theme.primary : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: host._hdrAction.length > 2 ? 9 : 12
            }

            MouseArea {
                id: hdrActM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (extLoader.item && typeof extLoader.item.onHeaderAction === "function") {
                        extLoader.item.onHeaderAction();
                    }
                }
            }
        },
        Text {
            visible: host._hdrBadge.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: host._hdrBadge
            color: host._hdrBadgeColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            leftPadding: 2
            rightPadding: 4
        },
        Rectangle {
            width: 20
            height: 20
            radius: Config.cornerRadius
            anchors.verticalCenter: parent.verticalCenter
            color: permGearM.containsMouse ? Theme.alpha(Theme.primary, 0.20) : "transparent"
            Accessible.role: Accessible.Button
            Accessible.name: "Manage permissions for " + host.title

            Text {
                anchors.centerIn: parent
                text: "󰌾"
                color: permGearM.containsMouse ? Theme.primary : Theme.outline
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }

            MouseArea {
                id: permGearM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: WidgetRegistry.requestReview(host.widgetId)
            }
        }
    ]

    // ---- Reactive permission flags ----
    readonly property bool _mediaPerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.media");
    }
    readonly property bool _audioPerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.audio");
    }
    readonly property bool _batteryPerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.battery");
    }
    readonly property bool _btPerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.bluetooth");
    }
    readonly property bool _brightPerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.brightness");
    }
    readonly property bool _displayPerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.display");
    }
    readonly property bool _netStatePerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.network");
    }
    readonly property bool _wsPerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.workspaces");
    }
    readonly property bool _caffeinePerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.caffeine");
    }

    // Per-widget KV revision: only bumps when THIS widget's KV changes (avoids cross-widget invalidation).
    property int _widgetKvRevision: 0

    Connections {
        target: WidgetRegistry
        function onWidgetKvChanged(wid) {
            if (wid === host.widgetId) host._widgetKvRevision += 1;
        }
    }

    // ---- MPRIS state owned by Media singleton (exposed through widgetApi.media when `system.media` is granted) ----
    property real _mediaPosition: 0
    readonly property var _mprisPlayers: host._mediaPerm ? Media.players : []
    readonly property var _activePlayer: host._mediaPerm ? Media.activePlayer : null

    on_ActivePlayerChanged: _mediaPosition = _activePlayer ? (Number(_activePlayer.position) || 0) : 0
    onIsStackTopChanged: if (isStackTop && _activePlayer) _mediaPosition = Number(_activePlayer.position) || 0

    Timer {
        interval: 1000
        running: host.liveActive && host._mediaPerm && !!host._activePlayer && host._activePlayer.isPlaying
        repeat: true
        onTriggered: if (host._activePlayer) host._mediaPosition = Number(host._activePlayer.position) || 0
    }

    // Forward top-bar focus timer click to active timer widget (Pomodoro / QuickTimer / FocusScore)
    Connections {
        target: ShellState
        function onToggleTimerRequested() {
            if (extLoader.item && typeof extLoader.item.onBarTimerToggle === "function") {
                extLoader.item.onBarTimerToggle(String(ShellState.timerSource || ""));
            }
        }
    }

    // ---- Concurrent JSON-process bridge component (never drops overlapping requests) ----
    Component {
        id: jsonProcComp
        Process {
            id: dynProc
            property var callback: null
            property string errLabel: "bridge"
            property bool _streamHandled: false
            property int _exitCode: 0
            property Timer _cleanupFallback: Timer {
                interval: 80
                repeat: false
                onTriggered: {
                    if (dynProc._streamHandled) return;
                    const cb = dynProc.callback;
                    dynProc.callback = null;
                    if (typeof cb === "function") {
                        cb({ ok: false, error: dynProc.errLabel + " exited with code " + dynProc._exitCode });
                    }
                    dynProc.destroy();
                }
            }
            stdout: StdioCollector {
                onStreamFinished: {
                    dynProc._streamHandled = true;
                    dynProc._cleanupFallback.stop();
                    const cb = dynProc.callback;
                    dynProc.callback = null;
                    if (typeof cb === "function") {
                        try {
                            cb(JSON.parse(String(text || "{}")));
                        } catch (e) {
                            cb({ ok: false, error: "Invalid " + dynProc.errLabel + " response" });
                        }
                    }
                    dynProc.destroy();
                }
            }
            onExited: (code) => {
                dynProc._exitCode = code;
                if (!dynProc._streamHandled) {
                    dynProc._cleanupFallback.start();
                }
            }
        }
    }

    function _spawnJsonBridge(cmd, errLabel, callback) {
        const proc = jsonProcComp.createObject(host, {
            command: cmd,
            callback: callback,
            errLabel: errLabel
        });
        if (!proc) {
            if (typeof callback === "function") {
                callback({ ok: false, error: "Failed to spawn " + errLabel + " process" });
            }
            return false;
        }
        proc.running = true;
        return true;
    }

    Process {
        id: clipProc
        command: ["sh", "-c", "printf '%s' \"$QS_CLIP\" | wl-copy"]
        onExited: clipProc.environment = ({})
    }

    Process {
        id: clipSensitiveProc
        command: ["sh", "-c", "printf '%s' \"$QS_CLIP\" | wl-copy --sensitive -n"]
        onExited: clipSensitiveProc.environment = ({})
    }

    // ---- Capability-Gated Host API injected into Widget.qml ----
    QtObject {
        id: api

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
            fontFamily: Theme.fontFamily,
            fontSize: Theme.fontSize,
            fontSizeSmall: Theme.fontSizeSmall,
            fontSizeLarge: Theme.fontSizeLarge,
            fontScale: Config.fontScale,
            cornerRadius: Config.cornerRadius,
            popupRadius: Config.popupRadius,
            isDark: Theme.isDark,
            wallpaperRevision: Theme.wallpaperRevision
        })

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

        // ---- Gated MPRIS media controller (`system.media`) ----
        readonly property QtObject media: QtObject {
            readonly property bool permitted: host._mediaPerm
            readonly property bool hasPlayer: host._mediaPerm && host._activePlayer !== null
            readonly property int playerCount: host._mediaPerm ? host._mprisPlayers.length : 0
            readonly property string identity: (hasPlayer && host._activePlayer.identity) ? String(host._activePlayer.identity) : ""
            readonly property bool isPlaying: hasPlayer && !!host._activePlayer.isPlaying
            readonly property string title: (hasPlayer && host._activePlayer.trackTitle) ? String(host._activePlayer.trackTitle) : ""
            readonly property string artist: (hasPlayer && host._activePlayer.trackArtist) ? String(host._activePlayer.trackArtist) : ""
            readonly property string album: (hasPlayer && host._activePlayer.trackAlbum) ? String(host._activePlayer.trackAlbum) : ""
            readonly property string artUrl: (hasPlayer && host._activePlayer.trackArtUrl) ? String(host._activePlayer.trackArtUrl) : ""
            readonly property real position: hasPlayer ? host._mediaPosition : 0
            readonly property real length: hasPlayer ? (Number(host._activePlayer.length) || 0) : 0
            readonly property bool lengthSupported: hasPlayer && !!host._activePlayer.lengthSupported
            readonly property bool canGoPrevious: hasPlayer && !!host._activePlayer.canGoPrevious
            readonly property bool canGoNext: hasPlayer && !!host._activePlayer.canGoNext

            function togglePlaying() { if (hasPlayer) host._activePlayer.togglePlaying(); }
            function next() { if (hasPlayer) host._activePlayer.next(); }
            function previous() { if (hasPlayer) host._activePlayer.previous(); }
            function cyclePlayer() {
                if (!host._mediaPerm) return;
                Media.cyclePlayer();
            }
        }

        // ---- Gated PipeWire audio controller (`system.audio`) ----
        readonly property QtObject audio: QtObject {
            readonly property bool permitted: host._audioPerm
            readonly property bool hasSink: host._audioPerm && !!Audio.sink
            readonly property real volume: host._audioPerm ? Audio.sinkVolume : 0
            readonly property int percent: Math.round(volume * 100)
            readonly property bool muted: host._audioPerm ? Audio.sinkMuted : false
            readonly property string icon: host._audioPerm ? Audio.volumeIcon : "󰕾"
            readonly property string sinkName: (host._audioPerm && Audio.sink && Audio.sink.description) ? String(Audio.sink.description) : "Default Output"

            function setVolume(v) {
                if (!host._audioPerm || !Audio.sink) return;
                Audio.setNodeVolume(Audio.sink, Math.max(0.0, Math.min(1.5, Number(v) || 0)));
            }
            function toggleMute() {
                if (!host._audioPerm || !Audio.sink) return;
                Audio.toggleNodeMute(Audio.sink);
            }
            function step(delta) {
                if (!host._audioPerm) return;
                Audio.stepSinkVolume(Number(delta) || 0);
            }
        }

        // ---- Gated Battery & power profile controller (`system.battery`) ----
        readonly property QtObject battery: QtObject {
            readonly property bool permitted: host._batteryPerm
            readonly property bool available: host._batteryPerm && Battery.hasBattery
            readonly property int percentage: host._batteryPerm ? Battery.percentage : 0
            readonly property bool charging: host._batteryPerm && Battery.charging
            readonly property bool full: host._batteryPerm && Battery.full
            readonly property bool plugged: host._batteryPerm && Battery.plugged
            readonly property string statusText: host._batteryPerm ? Battery.statusText : ""
            readonly property string statusSubtitle: host._batteryPerm ? Battery.statusSubtitle : ""
            readonly property real powerWatts: host._batteryPerm ? Battery.powerWatts : 0
            readonly property string powerProfile: host._batteryPerm ? Battery.powerProfile : "balanced"
            readonly property string powerProfileLabel: host._batteryPerm ? Battery.powerProfileLabel : "Balanced"
            readonly property string powerProfileGlyph: host._batteryPerm ? Battery.powerProfileGlyph : "󰾅"

            function setPowerProfile(profile) {
                if (!host._batteryPerm) return;
                Battery.setPowerProfile(String(profile || "balanced"));
            }
        }

        // ---- Gated Bluetooth controller (`system.bluetooth`) ----
        readonly property QtObject bluetooth: QtObject {
            readonly property bool permitted: host._btPerm
            readonly property bool enabled: host._btPerm && BluetoothPower.enabled
            readonly property bool hasConnected: host._btPerm && BluetoothPower.hasConnectedDevice
            readonly property string connectedName: (host._btPerm && BluetoothPower.connectedDevice)
                ? String(BluetoothPower.connectedDevice.name || BluetoothPower.connectedDevice.address || "")
                : ""
            readonly property var devices: host._btPerm ? BluetoothPower.pairedDevices : []
            readonly property string subtitle: host._btPerm ? BluetoothPower.subtitle : ""
            readonly property string icon: host._btPerm ? BluetoothPower.icon : "󰂯"

            function toggle() {
                if (!host._btPerm) return;
                BluetoothPower.toggle();
            }
            function toggleDevice(idx) {
                if (!host._btPerm) return;
                const list = BluetoothPower.pairedDevices;
                if (!list || idx < 0 || idx >= list.length) return;
                const dev = list[idx];
                if (!dev) return;
                if (dev.connected) dev.disconnect();
                else dev.connect();
            }
        }

        // ---- Gated Brightness controller (`system.brightness`) ----
        readonly property QtObject brightness: QtObject {
            readonly property bool permitted: host._brightPerm
            readonly property bool available: host._brightPerm && Brightness.available
            readonly property int percent: host._brightPerm ? Brightness.percent : 100

            function set(p) {
                if (!host._brightPerm) return;
                Brightness.set(Math.max(5, Math.min(100, Math.round(Number(p) || 50))));
            }
            function step(delta) {
                if (!host._brightPerm) return;
                Brightness.step(Number(delta) || 0);
            }
            function refresh() {
                if (!host._brightPerm) return;
                Brightness.refresh();
            }
        }

        // ---- Gated Caffeine controller (`system.caffeine`) ----
        readonly property QtObject caffeine: QtObject {
            readonly property bool permitted: host._caffeinePerm
            readonly property bool active: host._caffeinePerm && Caffeine.active

            function toggle() {
                if (!host._caffeinePerm) return;
                Caffeine.toggle();
            }
            function setEnabled(on) {
                if (!host._caffeinePerm) return;
                Caffeine.setEnabled(!!on);
            }
            function refresh() {
                if (!host._caffeinePerm) return;
                Caffeine.refresh();
            }
        }

        // ---- Gated Display info (`system.display`) ----
        readonly property QtObject display: QtObject {
            readonly property bool permitted: host._displayPerm
            readonly property var monitors: host._displayPerm ? Display.monitors : []
            readonly property int count: host._displayPerm ? Display.count : 0
            readonly property int enabledCount: host._displayPerm ? Display.enabledCount : 0
            readonly property string primarySummary: host._displayPerm ? Display.primarySummary : ""

            function formatMode(mon) {
                if (!host._displayPerm || !mon) return "—";
                return Display.formatMode(mon);
            }
            function refresh() {
                if (!host._displayPerm) return;
                Display.refresh();
            }
        }

        // ---- Gated Network / Wi-Fi state (`system.network`) ----
        readonly property QtObject network: QtObject {
            readonly property bool permitted: host._netStatePerm
            readonly property bool wifiOn: host._netStatePerm && WifiState.wifiOn
            readonly property bool isConnected: host._netStatePerm && WifiState.isConnected
            readonly property string ssid: host._netStatePerm ? WifiState.ssid : ""
            readonly property real signalStrength: host._netStatePerm ? WifiState.signalStrength : 0.0
            readonly property string wifiIp: host._netStatePerm ? WifiState.wifiIp : ""
            readonly property bool wiredConnected: host._netStatePerm && WifiState.wiredConnected
            readonly property string wiredConnection: host._netStatePerm ? WifiState.wiredConnection : ""
            readonly property string wiredIp: host._netStatePerm ? WifiState.wiredIp : ""
            readonly property string wiredSpeed: host._netStatePerm ? WifiState.wiredSpeed : ""
            readonly property bool hotspotActive: host._netStatePerm && WifiState.hotspotActive
            readonly property string hotspotSsid: host._netStatePerm ? WifiState.hotspotSsid : ""
            readonly property bool anyVpnActive: host._netStatePerm && WifiState.anyVpnActive
            readonly property string activeVpnName: host._netStatePerm ? WifiState.activeVpnName : ""
            readonly property bool tailscaleActive: host._netStatePerm && WifiState.tailscaleActive

            function toggleWifi() {
                if (!host._netStatePerm) return;
                WifiState.toggleWifi();
            }
        }

        // ---- Gated Hyprland workspaces (`system.workspaces`) ----
        readonly property QtObject workspaces: QtObject {
            readonly property bool permitted: host._wsPerm
            readonly property int focusedId: (host._wsPerm && Hyprland.focusedWorkspace) ? Hyprland.focusedWorkspace.id : 1
            readonly property string activeTitle: (host._wsPerm && Hyprland.activeToplevel && Hyprland.activeToplevel.title)
                ? String(Hyprland.activeToplevel.title).trim()
                : ""
            readonly property string focusedMonitor: (host._wsPerm && Hyprland.focusedMonitor) ? String(Hyprland.focusedMonitor.name || "") : ""
            readonly property var occupiedIds: {
                if (!host._wsPerm || !Hyprland.workspaces || !Hyprland.workspaces.values) return [];
                const vals = Hyprland.workspaces.values;
                const ids = [];
                for (let i = 0; i < vals.length; i++) {
                    if (vals[i]) ids.push(vals[i].id);
                }
                return ids;
            }

            function isOccupied(wsId) {
                return occupiedIds.indexOf(Number(wsId)) >= 0;
            }
            function focus(wsId) {
                if (!host._wsPerm) return;
                const id = parseInt(wsId);
                if (!isNaN(id) && id >= 1 && id <= 100) {
                    Hyprland.dispatch("workspace " + id);
                }
            }
        }

        // Backward-compatible read-only snapshot (fixes Audio/Battery property names)
        readonly property var system: ({
            battery: host._batteryPerm ? ({
                available: Battery.hasBattery,
                percentage: Battery.percentage,
                charging: Battery.charging,
                plugged: Battery.plugged,
                statusText: Battery.statusText
            }) : null,
            network: host._netStatePerm ? ({
                wifiOn: WifiState.wifiOn,
                isConnected: WifiState.isConnected,
                ssid: WifiState.ssid,
                wiredConnected: WifiState.wiredConnected,
                hotspotActive: WifiState.hotspotActive
            }) : null,
            audio: host._audioPerm ? ({
                volume: Audio.sinkVolume,
                muted: Audio.sinkMuted
            }) : null
        })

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
            return host._spawnJsonBridge(cmd, "system stats", callback);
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
            return host._spawnJsonBridge(cmd, "network bridge", callback);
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
            return host._spawnJsonBridge(cmd, "worker bridge", callback);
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
            return host._spawnJsonBridge(cmd, "host worker bridge", callback);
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
            const s = String(text || "");
            if (!s) return false;
            if (clipProc.running) clipProc.running = false;
            clipProc.environment = { QS_CLIP: s };
            clipProc.running = true;
            return true;
        }

        function copySensitive(text) {
            if (!hasPermission("clipboard")) return false;
            const s = String(text || "");
            if (!s) return false;
            if (clipSensitiveProc.running) clipSensitiveProc.running = false;
            clipSensitiveProc.environment = { QS_CLIP: s };
            clipSensitiveProc.running = true;
            return true;
        }

        function _spawnScoped(argv) {
            if (!Array.isArray(argv) || argv.length === 0) return;
            const first = String(argv[0] || "");
            if (first === "quickshell" || first === "qs") {
                Quickshell.execDetached(argv);
                return;
            }
            const cmd = ["systemd-run", "--user", "--scope", "--slice=app.slice", "--collect", "--"];
            for (let i = 0; i < argv.length; i++) cmd.push(String(argv[i]));
            Quickshell.execDetached(cmd);
        }

        function openUrl(url) {
            if (!hasPermission("open_url")) return false;
            const u = String(url || "").trim();
            if (u.indexOf("http://") !== 0 && u.indexOf("https://") !== 0) return false;
            _spawnScoped(["xdg-open", u]);
            return true;
        }

        function launchCommand(argv) {
            if (!hasPermission("launch")) return false;
            if (!Array.isArray(argv) || argv.length === 0) return false;
            const clean = [];
            for (let i = 0; i < argv.length; i++) clean.push(String(argv[i]));
            _spawnScoped(clean);
            return true;
        }

        function launchTerminal(cmdArgs) {
            if (!hasPermission("launch")) return false;
            const args = Array.isArray(cmdArgs) ? cmdArgs : [];
            _spawnScoped(WidgetUtils.terminalExecArgs(Config.terminalCmd, args));
            return true;
        }

        function launchBrowser() {
            if (!hasPermission("launch")) return false;
            _spawnScoped(WidgetUtils.browserLaunchCmd(typeof Config.browserCmd !== "undefined" ? Config.browserCmd : ""));
            return true;
        }

        function launchFileManager() {
            if (!hasPermission("launch")) return false;
            _spawnScoped(WidgetUtils.fileManagerLaunchCmd(Config.homeDir));
            return true;
        }

        function openPermissions() {
            WidgetRegistry.requestReview(host.widgetId);
        }
    }

    // ---- Body: Widget QML Loader OR Graceful Blocked/Error State ----
    Loader {
        id: extLoader
        anchors.fill: parent
        active: host.canMountQml
        source: active ? (String(host.liveMeta.sourceUrl) + "?v=" + String(host.liveMeta.qmlSha256 || "1")) : ""

        onLoaded: {
            if (!item) return;
            if (item.widgetApi !== undefined) item.widgetApi = api;
            if (item.widgetMeta !== undefined) item.widgetMeta = host.liveMeta;
        }
    }

    // Blocked (Privileged QML denied or widget needs re-review)
    ColumnLayout {
        visible: host.blockedByAudit || host.blockedByStatus
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: "󰀪"
                color: Theme.warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(16)
            }

            Text {
                Layout.fillWidth: true
                text: host.blockedByAudit ? "Privileged QML blocked" : "Widget requires review"
                color: Theme.warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: host.blockedByAudit
                ? "This widget uses direct Quickshell I/O APIs and cannot load until 'Privileged Direct QML I/O' is granted."
                : "Permissions changed or approval is pending."
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
        }

        Item { Layout.fillHeight: true }

        Rectangle {
            implicitWidth: mgLbl.implicitWidth + 18
            implicitHeight: 26
            radius: Config.cornerRadius
            color: mgM.containsMouse ? Qt.lighter(Theme.warning, 1.08) : Theme.warning
            Accessible.role: Accessible.Button
            Accessible.name: "Manage widget permissions"

            Text {
                id: mgLbl
                anchors.centerIn: parent
                text: "Manage Permissions"
                color: Theme.on_warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
            }

            MouseArea {
                id: mgM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: WidgetRegistry.requestReview(host.widgetId)
            }
        }
    }

    // Load error fallback
    ColumnLayout {
        visible: host.canMountQml && extLoader.status === Loader.Error
        anchors.fill: parent
        anchors.margins: 12
        spacing: 6

        Text {
            text: "Failed to load widget QML"
            color: Theme.error
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: host.liveMeta ? Config.tildePath(host.liveMeta.path + "/" + host.liveMeta.file) : ""
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
        }
    }
}
