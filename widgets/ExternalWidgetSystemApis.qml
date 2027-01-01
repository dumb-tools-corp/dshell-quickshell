import QtQuick
import Quickshell.Hyprland
import ".."

// Capability-gated system sub-controllers exposed on `widgetApi`
// (media, audio, battery, bluetooth, brightness, caffeine, display, network, workspaces, system).
Item {
    id: sys
    visible: false
    width: 0
    height: 0

    required property var host

    // ---- Reactive permission flags ----
    readonly property bool mediaPerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.media");
    }
    readonly property bool audioPerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.audio");
    }
    readonly property bool batteryPerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.battery");
    }
    readonly property bool btPerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.bluetooth");
    }
    readonly property bool brightPerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.brightness");
    }
    readonly property bool displayPerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.display");
    }
    readonly property bool netStatePerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.network");
    }
    readonly property bool wsPerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.workspaces");
    }
    readonly property bool caffeinePerm: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.hasPermission(host.widgetId, "system.caffeine");
    }

    // ---- MPRIS state owned by Media singleton (exposed through widgetApi.media when `system.media` is granted) ----
    property real _mediaPosition: 0
    readonly property var _mprisPlayers: sys.mediaPerm ? Media.players : []
    readonly property var _activePlayer: sys.mediaPerm ? Media.activePlayer : null

    on_ActivePlayerChanged: _mediaPosition = _activePlayer ? (Number(_activePlayer.position) || 0) : 0

    Connections {
        target: sys.host
        function onIsStackTopChanged() {
            if (sys.host.isStackTop && sys._activePlayer) {
                sys._mediaPosition = Number(sys._activePlayer.position) || 0;
            }
        }
    }

    Timer {
        interval: 1000
        running: sys.host.liveActive && sys.mediaPerm && !!sys._activePlayer && sys._activePlayer.isPlaying
        repeat: true
        onTriggered: if (sys._activePlayer) sys._mediaPosition = Number(sys._activePlayer.position) || 0
    }

    // ---- Gated MPRIS media controller (`system.media`) ----
    readonly property QtObject media: QtObject {
        readonly property bool permitted: sys.mediaPerm
        readonly property bool hasPlayer: sys.mediaPerm && sys._activePlayer !== null
        readonly property int playerCount: sys.mediaPerm ? sys._mprisPlayers.length : 0
        readonly property string identity: (hasPlayer && sys._activePlayer.identity) ? String(sys._activePlayer.identity) : ""
        readonly property bool isPlaying: hasPlayer && !!sys._activePlayer.isPlaying
        readonly property string title: (hasPlayer && sys._activePlayer.trackTitle) ? String(sys._activePlayer.trackTitle) : ""
        readonly property string artist: (hasPlayer && sys._activePlayer.trackArtist) ? String(sys._activePlayer.trackArtist) : ""
        readonly property string album: (hasPlayer && sys._activePlayer.trackAlbum) ? String(sys._activePlayer.trackAlbum) : ""
        readonly property string artUrl: {
            if (!hasPlayer) return "";
            if (sys._activePlayer === Media.activePlayer) return Media.artUrl;
            const raw = sys._activePlayer.trackArtUrl ? String(sys._activePlayer.trackArtUrl) : "";
            return (raw.length > 0 && !/^https?:\/\//i.test(raw)) ? raw : "";
        }
        readonly property real position: hasPlayer ? sys._mediaPosition : 0
        readonly property real length: hasPlayer ? (Number(sys._activePlayer.length) || 0) : 0
        readonly property bool lengthSupported: hasPlayer && !!sys._activePlayer.lengthSupported
        readonly property bool canGoPrevious: hasPlayer && !!sys._activePlayer.canGoPrevious
        readonly property bool canGoNext: hasPlayer && !!sys._activePlayer.canGoNext

        function togglePlaying() { if (hasPlayer) sys._activePlayer.togglePlaying(); }
        function next() { if (hasPlayer) sys._activePlayer.next(); }
        function previous() { if (hasPlayer) sys._activePlayer.previous(); }
        function cyclePlayer() {
            if (!sys.mediaPerm) return;
            Media.cyclePlayer();
        }
    }

    // ---- Gated PipeWire audio controller (`system.audio`) ----
    readonly property QtObject audio: QtObject {
        readonly property bool permitted: sys.audioPerm
        readonly property bool hasSink: sys.audioPerm && !!Audio.sink
        readonly property real volume: sys.audioPerm ? Audio.sinkVolume : 0
        readonly property int percent: Math.round(volume * 100)
        readonly property bool muted: sys.audioPerm ? Audio.sinkMuted : false
        readonly property string icon: sys.audioPerm ? Audio.volumeIcon : "volume-2"
        readonly property string sinkName: (sys.audioPerm && Audio.sink && Audio.sink.description) ? String(Audio.sink.description) : "Default Output"

        function setVolume(v) {
            if (!sys.audioPerm || !Audio.sink) return;
            Audio.setNodeVolume(Audio.sink, Math.max(0.0, Math.min(1.5, Number(v) || 0)));
        }
        function toggleMute() {
            if (!sys.audioPerm || !Audio.sink) return;
            Audio.toggleNodeMute(Audio.sink);
        }
        function step(delta) {
            if (!sys.audioPerm) return;
            Audio.stepSinkVolume(Number(delta) || 0);
        }
    }

    // ---- Gated Battery & power profile controller (`system.battery`) ----
    readonly property QtObject battery: QtObject {
        readonly property bool permitted: sys.batteryPerm
        readonly property bool available: sys.batteryPerm && Battery.hasBattery
        readonly property int percentage: sys.batteryPerm ? Battery.percentage : 0
        readonly property bool charging: sys.batteryPerm && Battery.charging
        readonly property bool full: sys.batteryPerm && Battery.full
        readonly property bool plugged: sys.batteryPerm && Battery.plugged
        readonly property string statusText: sys.batteryPerm ? Battery.statusText : ""
        readonly property string statusSubtitle: sys.batteryPerm ? Battery.statusSubtitle : ""
        readonly property real powerWatts: sys.batteryPerm ? Battery.powerWatts : 0
        readonly property string powerProfile: sys.batteryPerm ? Battery.powerProfile : "balanced"
        readonly property string powerProfileLabel: sys.batteryPerm ? Battery.powerProfileLabel : "Balanced"
        readonly property string powerProfileGlyph: sys.batteryPerm ? Battery.powerProfileGlyph : "scale"

        function setPowerProfile(profile) {
            if (!sys.batteryPerm) return;
            Battery.setPowerProfile(String(profile || "balanced"));
        }
    }

    // ---- Gated Bluetooth controller (`system.bluetooth`) ----
    readonly property QtObject bluetooth: QtObject {
        readonly property bool permitted: sys.btPerm
        readonly property bool enabled: sys.btPerm && BluetoothPower.enabled
        readonly property bool hasConnected: sys.btPerm && BluetoothPower.hasConnectedDevice
        readonly property string connectedName: (sys.btPerm && BluetoothPower.connectedDevice)
            ? String(BluetoothPower.connectedDevice.name || BluetoothPower.connectedDevice.address || "")
            : ""
        readonly property var devices: sys.btPerm ? BluetoothPower.pairedDevices : []
        readonly property string subtitle: sys.btPerm ? BluetoothPower.subtitle : ""
        readonly property string icon: sys.btPerm ? BluetoothPower.icon : "bluetooth"

        function toggle() {
            if (!sys.btPerm) return;
            BluetoothPower.toggle();
        }
        function toggleDevice(idx) {
            if (!sys.btPerm) return;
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
        readonly property bool permitted: sys.brightPerm
        readonly property bool available: sys.brightPerm && Brightness.available
        readonly property int percent: sys.brightPerm ? Brightness.percent : 100

        function set(p) {
            if (!sys.brightPerm) return;
            Brightness.set(Math.max(5, Math.min(100, Math.round(Number(p) || 50))));
        }
        function step(delta) {
            if (!sys.brightPerm) return;
            Brightness.step(Number(delta) || 0);
        }
        function refresh() {
            if (!sys.brightPerm) return;
            Brightness.refresh();
        }
    }

    // ---- Gated Caffeine controller (`system.caffeine`) ----
    readonly property QtObject caffeine: QtObject {
        readonly property bool permitted: sys.caffeinePerm
        readonly property bool active: sys.caffeinePerm && Caffeine.active

        function toggle() {
            if (!sys.caffeinePerm) return;
            Caffeine.toggle();
        }
        function setEnabled(on) {
            if (!sys.caffeinePerm) return;
            Caffeine.setEnabled(!!on);
        }
        function refresh() {
            if (!sys.caffeinePerm) return;
            Caffeine.refresh();
        }
    }

    // ---- Gated Display info (`system.display`) ----
    readonly property QtObject display: QtObject {
        readonly property bool permitted: sys.displayPerm
        readonly property var monitors: sys.displayPerm ? Display.monitors : []
        readonly property int count: sys.displayPerm ? Display.count : 0
        readonly property int enabledCount: sys.displayPerm ? Display.enabledCount : 0
        readonly property string primarySummary: sys.displayPerm ? Display.primarySummary : ""

        function formatMode(mon) {
            if (!sys.displayPerm || !mon) return "—";
            return Display.formatMode(mon);
        }
        function refresh() {
            if (!sys.displayPerm) return;
            Display.refresh();
        }
    }

    // ---- Gated Network / Wi-Fi state (`system.network`) ----
    readonly property QtObject network: QtObject {
        readonly property bool permitted: sys.netStatePerm
        readonly property bool wifiOn: sys.netStatePerm && WifiState.wifiOn
        readonly property bool isConnected: sys.netStatePerm && WifiState.isConnected
        readonly property string ssid: sys.netStatePerm ? WifiState.ssid : ""
        readonly property real signalStrength: sys.netStatePerm ? WifiState.signalStrength : 0.0
        readonly property string wifiIp: sys.netStatePerm ? WifiState.wifiIp : ""
        readonly property bool wiredConnected: sys.netStatePerm && WifiState.wiredConnected
        readonly property string wiredConnection: sys.netStatePerm ? WifiState.wiredConnection : ""
        readonly property string wiredIp: sys.netStatePerm ? WifiState.wiredIp : ""
        readonly property string wiredSpeed: sys.netStatePerm ? WifiState.wiredSpeed : ""
        readonly property bool hotspotActive: sys.netStatePerm && WifiState.hotspotActive
        readonly property string hotspotSsid: sys.netStatePerm ? WifiState.hotspotSsid : ""
        readonly property bool anyVpnActive: sys.netStatePerm && WifiState.anyVpnActive
        readonly property string activeVpnName: sys.netStatePerm ? WifiState.activeVpnName : ""
        readonly property bool tailscaleActive: sys.netStatePerm && WifiState.tailscaleActive

        function toggleWifi() {
            if (!sys.netStatePerm) return;
            WifiState.toggleWifi();
        }
    }

    // ---- Gated Hyprland workspaces (`system.workspaces`) ----
    readonly property QtObject workspaces: QtObject {
        readonly property bool permitted: sys.wsPerm
        readonly property int focusedId: (sys.wsPerm && Hyprland.focusedWorkspace) ? Hyprland.focusedWorkspace.id : 1
        readonly property string activeTitle: (sys.wsPerm && Hyprland.activeToplevel && Hyprland.activeToplevel.title)
            ? String(Hyprland.activeToplevel.title).trim()
            : ""
        readonly property string focusedMonitor: (sys.wsPerm && Hyprland.focusedMonitor) ? String(Hyprland.focusedMonitor.name || "") : ""
        readonly property var occupiedIds: {
            if (!sys.wsPerm || !Hyprland.workspaces || !Hyprland.workspaces.values) return [];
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
            if (!sys.wsPerm) return;
            const id = parseInt(wsId);
            if (!isNaN(id) && id >= 1 && id <= 100) {
                Hyprland.dispatch("hl.dsp.focus({ workspace = " + id + " })");
            }
        }
    }

    // Backward-compatible read-only snapshot (fixes Audio/Battery property names)
    readonly property var system: ({
        battery: sys.batteryPerm ? ({
            available: Battery.hasBattery,
            percentage: Battery.percentage,
            charging: Battery.charging,
            plugged: Battery.plugged,
            statusText: Battery.statusText
        }) : null,
        network: sys.netStatePerm ? ({
            wifiOn: WifiState.wifiOn,
            isConnected: WifiState.isConnected,
            ssid: WifiState.ssid,
            wiredConnected: WifiState.wiredConnected,
            hotspotActive: WifiState.hotspotActive
        }) : null,
        audio: sys.audioPerm ? ({
            volume: Audio.sinkVolume,
            muted: Audio.sinkMuted
        }) : null
    })
}
