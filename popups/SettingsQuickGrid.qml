import QtQuick
import QtQuick.Layouts
import ".."

// Quick Settings Tiles (2x4) grid for SettingsPopup with keyboard navigation support.
GridLayout {
    id: gridRoot

    required property bool keyboardNavActive
    required property bool dndOn
    required property var notifDaemon
    property Item upTarget: null
    property Item downTarget: null

    readonly property alias tileNetworkItem: tileNetwork
    readonly property alias tileBtItem: tileBt
    readonly property alias tilePowerItem: tilePower
    readonly property alias tileCaptureItem: tileCapture

    signal openViewRequested(string name)
    signal toggleDndRequested()
    signal captureRequested(string mode)

    function focusPrimaryTile() {
        tileNetwork.forceActiveFocus();
    }

    columns: 2
    columnSpacing: Theme.spaceS
    rowSpacing: Theme.spaceS

    QuickTile {
        id: tileNetwork
        showFocusRing: gridRoot.keyboardNavActive
        glyph: WifiState.networkIcon
        title: WifiState.wiredConnected && !WifiState.isConnected ? "Ethernet" : (WifiState.wiredConnected ? "Network" : "Wi-Fi")
        subtitle: {
            const tags = [];
            if (WifiState.hotspotActive) tags.push("Hotspot");
            if (WifiState.anyVpnActive) tags.push("VPN");
            const suffix = tags.length > 0 ? (" · " + tags.join(" · ")) : "";
            if (WifiState.wiredConnected) {
                const w = WifiState.wiredIp || WifiState.wiredConnection || "Wired";
                return w + suffix;
            }
            if (WifiState.hotspotActive && !WifiState.isConnected) {
                const hs = WifiState.hotspotSsid || "Hotspot";
                const c = WifiState.hotspotClientCount;
                return hs + " · " + (c === 1 ? "1 client" : (c + " clients"));
            }
            if (!WifiState.wifiOn) return "Off";
            const s = WifiState.ssid || "On";
            return s + suffix;
        }
        active: WifiState.hasInternet || WifiState.hotspotActive || WifiState.wifiOn
        hasDetail: true
        onClicked: gridRoot.openViewRequested("wifi")
        onDetailClicked: gridRoot.openViewRequested("wifi")
        KeyNavigation.up: gridRoot.upTarget
        KeyNavigation.right: tileBt
        KeyNavigation.down: tileDnd
    }

    QuickTile {
        id: tileBt
        showFocusRing: gridRoot.keyboardNavActive
        glyph: BluetoothPower.enabled ? "bluetooth" : "bluetooth-off"
        title: "Bluetooth"
        subtitle: BluetoothPower.subtitle
        active: BluetoothPower.enabled
        hasDetail: true
        onClicked: gridRoot.openViewRequested("bluetooth")
        onDetailClicked: gridRoot.openViewRequested("bluetooth")
        KeyNavigation.up: gridRoot.upTarget
        KeyNavigation.left: tileNetwork
        KeyNavigation.down: tileNightLight
    }

    QuickTile {
        id: tileDnd
        showFocusRing: gridRoot.keyboardNavActive
        glyph: gridRoot.dndOn ? "bell-off" : "bell"
        title: "Do Not Disturb"
        subtitle: gridRoot.dndOn ? "Silenced" : (gridRoot.notifDaemon && gridRoot.notifDaemon.history.count > 0 ? (gridRoot.notifDaemon.history.count + " saved") : "Off")
        active: gridRoot.dndOn
        hasDetail: true
        onClicked: gridRoot.toggleDndRequested()
        onDetailClicked: gridRoot.openViewRequested("notifications")
        KeyNavigation.up: tileNetwork
        KeyNavigation.right: tileNightLight
        KeyNavigation.down: tileCaffeine
    }

    QuickTile {
        id: tileNightLight
        showFocusRing: gridRoot.keyboardNavActive
        glyph: NightLight.enabled ? "moon" : "sun"
        title: "Night Light"
        subtitle: NightLight.enabled ? NightLight.temp : "Off"
        active: NightLight.enabled
        onClicked: NightLight.toggle()
        KeyNavigation.up: tileBt
        KeyNavigation.left: tileDnd
        KeyNavigation.down: tileTheme
    }

    QuickTile {
        id: tileCaffeine
        showFocusRing: gridRoot.keyboardNavActive
        glyph: "coffee"
        title: "Caffeine"
        subtitle: Caffeine.active ? "Keep awake" : "Off"
        active: Caffeine.active
        onClicked: Caffeine.toggle()
        KeyNavigation.up: tileDnd
        KeyNavigation.right: tileTheme
        KeyNavigation.down: tilePower
    }

    QuickTile {
        id: tileTheme
        showFocusRing: gridRoot.keyboardNavActive
        glyph: Theme.isDark ? "moon" : "sun"
        title: "Dark Mode"
        subtitle: Theme.isDark ? "On" : "Off"
        active: Theme.isDark
        onClicked: Theme.toggleMode()
        KeyNavigation.up: tileNightLight
        KeyNavigation.left: tileCaffeine
        KeyNavigation.down: tileCapture
    }

    QuickTile {
        id: tilePower
        showFocusRing: gridRoot.keyboardNavActive
        glyph: Battery.powerProfileGlyph
        title: "Power Mode"
        subtitle: Battery.powerProfileLabel
        active: Battery.powerProfile === "performance"
        hasDetail: true
        onClicked: gridRoot.openViewRequested("battery")
        onDetailClicked: gridRoot.openViewRequested("battery")
        KeyNavigation.up: tileCaffeine
        KeyNavigation.right: tileCapture
        KeyNavigation.down: gridRoot.downTarget
    }

    QuickTile {
        id: tileCapture
        showFocusRing: gridRoot.keyboardNavActive
        glyph: ShellState.recording ? "disc" : "camera"
        title: ShellState.recording ? "Recording" : "Capture"
        subtitle: {
            if (ShellState.recording) {
                const s = Math.max(0, Math.floor(Number(ShellState.recordingSeconds) || 0));
                const m = Math.floor(s / 60);
                const r = s % 60;
                return (m < 10 ? "0" : "") + m + ":" + (r < 10 ? "0" : "") + r + " · Stop";
            }
            return "Snap · Record";
        }
        active: ShellState.recording
        hasDetail: !ShellState.recording
        onClicked: gridRoot.captureRequested(ShellState.recording ? "stop" : "smart")
        onDetailClicked: gridRoot.captureRequested("record")
        KeyNavigation.up: tileTheme
        KeyNavigation.left: tilePower
        KeyNavigation.down: gridRoot.downTarget
    }
}
