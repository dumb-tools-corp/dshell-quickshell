import QtQuick
import QtQuick.Layouts
import ".."

// Quick Settings Tiles (2x5) grid for SettingsPopup with keyboard navigation support.
GridLayout {
    id: gridRoot

    required property bool keyboardNavActive
    required property bool dndOn
    required property var notifDaemon
    property Item upTarget: null
    property Item downTarget: null

    readonly property alias tileNetworkItem: tileNetwork
    readonly property alias tileBtItem: tileBt
    readonly property alias tileGeneralItem: tileGeneral
    readonly property alias tileLauncher: tileLauncher

    signal openViewRequested(string name)
    signal toggleDndRequested()
    signal openNotifCenterRequested()

    function focusPrimaryTile() {
        tileNetwork.forceActiveFocus();
    }

    columns: 2
    columnSpacing: 8
    rowSpacing: 8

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
        glyph: BluetoothPower.enabled ? "󰂯" : "󰂲"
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
        glyph: gridRoot.dndOn ? "󰂛" : "󰂚"
        title: "Do Not Disturb"
        subtitle: gridRoot.dndOn ? "Silenced" : (gridRoot.notifDaemon && gridRoot.notifDaemon.history.count > 0 ? (gridRoot.notifDaemon.history.count + " saved") : "Off")
        active: gridRoot.dndOn
        hasDetail: true
        onClicked: gridRoot.toggleDndRequested()
        onDetailClicked: gridRoot.openNotifCenterRequested()
        KeyNavigation.up: tileNetwork
        KeyNavigation.right: tileNightLight
        KeyNavigation.down: tileCaffeine
    }

    QuickTile {
        id: tileNightLight
        showFocusRing: gridRoot.keyboardNavActive
        glyph: NightLight.enabled ? "󰖔" : "󰖨"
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
        glyph: Caffeine.active ? "󰅶" : "󰛊"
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
        glyph: Theme.isDark ? "󰖔" : "󰖙"
        title: Theme.isDark ? "Dark Mode" : "Light Mode"
        subtitle: "Appearance"
        active: !Theme.isDark
        hasDetail: true
        onClicked: Theme.toggleMode()
        onDetailClicked: gridRoot.openViewRequested("appearance")
        KeyNavigation.up: tileNightLight
        KeyNavigation.left: tileCaffeine
        KeyNavigation.down: tileDisplay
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
        KeyNavigation.right: tileDisplay
        KeyNavigation.down: tileGeneral
    }

    QuickTile {
        id: tileDisplay
        showFocusRing: gridRoot.keyboardNavActive
        glyph: Display.count >= 2 ? "󰍺" : "󰍹"
        title: "Displays"
        subtitle: Display.primarySummary
        active: Display.count >= 2
        hasDetail: true
        onClicked: gridRoot.openViewRequested("display")
        onDetailClicked: gridRoot.openViewRequested("display")
        KeyNavigation.up: tileTheme
        KeyNavigation.left: tilePower
        KeyNavigation.down: tileLauncher
    }

    QuickTile {
        id: tileGeneral
        showFocusRing: gridRoot.keyboardNavActive
        glyph: "󰒓"
        title: "Bar & Layout"
        subtitle: Config.barStyle === "sidebar" ? ("Sidebar (" + Config.sidebarPosition + ")") : (Config.barStyle === "classic" ? "Classic shelf" : "Minimal bar")
        active: false
        hasDetail: true
        onClicked: gridRoot.openViewRequested("general")
        onDetailClicked: gridRoot.openViewRequested("general")
        KeyNavigation.up: tilePower
        KeyNavigation.right: tileLauncher
        KeyNavigation.down: gridRoot.downTarget
    }

    QuickTile {
        id: tileLauncher
        showFocusRing: gridRoot.keyboardNavActive
        glyph: "search"
        title: "Launcher"
        subtitle: Config.launcherCollapsible ? "Collapsible" : "Expanded"
        active: false
        hasDetail: true
        onClicked: gridRoot.openViewRequested("launcher")
        onDetailClicked: gridRoot.openViewRequested("launcher")
        KeyNavigation.up: tileDisplay
        KeyNavigation.left: tileGeneral
        KeyNavigation.down: gridRoot.downTarget
    }
}
