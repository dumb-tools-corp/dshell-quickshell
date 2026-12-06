import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import ".."
import "./panels"

// Unified top-right Control Center composing the exact same shared domain panels
// (BatteryPanel, WifiPanel, BluetoothPanel, AudioPanel, DisplayPanel, GeneralSettingsPanel)
// used by the direct bar popups — lazy-loaded on demand inside a fixed-size Wayland layer
// window so GPU-animated card height and directional view slides have zero resize jitter.
PopupBase {
    id: root

    popupName: "settings"
    popupGravity: Edges.Bottom | Edges.Left
    // Constant layer-shell dimensions prevent Wayland buffer reallocations & reposition jitter,
    // clamped to screen height so low-resolution displays never clip the Control Center.
    readonly property int maxPopupHeight: Math.min(650, screen ? Math.max(260, screen.height - Theme.barHeight - 40) : 650)
    implicitWidth: 372
    implicitHeight: maxPopupHeight

    mask: Region {
        item: surfaceCard
    }

    // Active view: "main" | "general" | "appearance" | "power" | "wifi" | "bluetooth" | "battery" | "audio" | "display"
    property string activeView: "main"
    property var usbDrives: []
    property string uptimeSummary: ""
    readonly property string userName: Quickshell.env("USER") || "user"
    readonly property string avatarPath: {
        const home = Quickshell.env("HOME") || "";
        return home.length > 0 ? ("file://" + home + "/.face?v=" + ShellState.avatarRevision) : "";
    }

    // Focus rings stay hidden for mouse opens/clicks and appear only once the user navigates by keyboard.
    property bool keyboardNavActive: false

    // Directional view slide + fade animation (0 -> 1 on every view transition).
    property int viewDir: 1
    property real viewAnim: 1.0
    NumberAnimation {
        id: viewTransitionAnim
        target: root
        property: "viewAnim"
        from: 0.0
        to: 1.0
        duration: 195
        easing.type: Easing.OutCubic
    }

    readonly property var notifDaemon: parentBar ? parentBar.notifications : null
    readonly property bool dndOn: notifDaemon ? notifDaemon.dnd : false

    // Active MPRIS player for the compact Now-Playing card
    readonly property var activePlayer: {
        const list = (Mpris.players && Mpris.players.values) ? Mpris.players.values : [];
        if (list.length === 0) return null;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].isPlaying && list[i].trackTitle) return list[i];
        }
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].trackTitle) return list[i];
        }
        return null;
    }
    readonly property bool hasMedia: !!activePlayer && String(activePlayer.trackTitle || "").length > 0

    escapeCloses: root.activeView === "main"

    readonly property int activeColHeight: {
        if (activeView === "general") return generalLoader.item ? generalLoader.item.implicitHeight : mainCol.implicitHeight;
        if (activeView === "appearance") return appearanceLoader.item ? appearanceLoader.item.implicitHeight : mainCol.implicitHeight;
        if (activeView === "power") return powerLoader.item ? powerLoader.item.implicitHeight : mainCol.implicitHeight;
        if (activeView === "wifi") return wifiLoader.item ? wifiLoader.item.implicitHeight : mainCol.implicitHeight;
        if (activeView === "bluetooth") return btLoader.item ? btLoader.item.implicitHeight : mainCol.implicitHeight;
        if (activeView === "battery") return batteryLoader.item ? batteryLoader.item.implicitHeight : mainCol.implicitHeight;
        if (activeView === "audio") return audioLoader.item ? audioLoader.item.implicitHeight : mainCol.implicitHeight;
        if (activeView === "display") return displayLoader.item ? displayLoader.item.implicitHeight : mainCol.implicitHeight;
        return mainCol.implicitHeight;
    }

    function openView(name) {
        if (root.activeView === name) return;
        root.viewDir = (name === "main") ? -1 : 1;
        root.activeView = name;
        viewScroll.contentY = 0;
        viewTransitionAnim.restart();
        if (root.open) {
            if (name === "main") {
                Qt.callLater(() => { if (root.open && root.activeView === "main") tileNetwork.forceActiveFocus(); });
            } else {
                // Move focus off hidden main-view tiles so stray Return/Space cannot trigger them.
                Qt.callLater(() => { if (root.open && root.activeView !== "main") viewStage.forceActiveFocus(); });
            }
        }
    }

    function toggleDndAction() {
        if (root.notifDaemon) {
            root.notifDaemon.dnd = !root.notifDaemon.dnd;
            root.notifDaemon.announce("Do Not Disturb", root.notifDaemon.dnd ? "On" : "Off");
        } else {
            Quickshell.execDetached(["quickshell", "ipc", "call", "notifications", "toggleDnd"]);
        }
    }

    function parseUptimeSummary(raw) {
        const secs = Math.floor(parseFloat(String(raw || "").trim().split(/\s+/)[0]) || 0);
        if (secs <= 0) { root.uptimeSummary = ""; return; }
        const days = Math.floor(secs / 86400);
        const hrs = Math.floor((secs % 86400) / 3600);
        const mins = Math.floor((secs % 3600) / 60);
        if (days > 0) root.uptimeSummary = "up " + days + "d " + hrs + "h";
        else if (hrs > 0) root.uptimeSummary = "up " + hrs + "h " + mins + "m";
        else root.uptimeSummary = "up " + Math.max(1, mins) + "m";
    }

    FileView {
        id: headerUptimeFile
        path: "/proc/uptime"
        watchChanges: false
        onLoaded: root.parseUptimeSummary(text())
    }

    function ejectDrive(d) {
        if (!d || !d.dev) return;
        const dev = String(d.dev);
        const parentDev = String(d.parentDev || d.dev);
        Quickshell.execDetached(["sh", "-c", "udisksctl unmount -b \"$1\" && udisksctl power-off -b \"$2\"", "_", dev, parentDev]);
        Notify.status("Ejecting " + d.label + "…");
        usbRescanDelay.restart();
    }

    Process {
        id: usbScanProc
        command: ["sh", "-c", "lsblk -J -o NAME,LABEL,MOUNTPOINT,SIZE,RM,TRAN,PKNAME 2>/dev/null || echo '{}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(text);
                    const devs = Array.isArray(obj.blockdevices) ? obj.blockdevices : [];
                    const found = [];
                    function walk(list, parentUsb) {
                        for (let i = 0; i < list.length; i++) {
                            const d = list[i];
                            const isUsb = parentUsb || d.tran === "usb" || d.rm === true || d.rm === "1";
                            if (isUsb && d.mountpoint && String(d.mountpoint).indexOf("/boot") !== 0 && d.mountpoint !== "/") {
                                found.push({
                                    dev: "/dev/" + d.name,
                                    parentDev: d.pkname ? ("/dev/" + d.pkname) : ("/dev/" + d.name),
                                    label: d.label || d.name,
                                    mount: d.mountpoint,
                                    size: d.size || ""
                                });
                            }
                            if (Array.isArray(d.children)) walk(d.children, isUsb);
                        }
                    }
                    walk(devs, false);
                    root.usbDrives = found;
                } catch (e) {}
            }
        }
    }

    Timer {
        id: usbRescanDelay
        interval: 1500
        repeat: false
        onTriggered: if (!usbScanProc.running) usbScanProc.running = true
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.visible && !root.escapeCloses
        onActivated: {
            if (root.activeView === "wifi" && wifiLoader.item && wifiLoader.item.hasPrompt) {
                if (typeof wifiLoader.item.cancelPrompt === "function") wifiLoader.item.cancelPrompt();
                if (typeof wifiLoader.item.cancelHiddenForm === "function") wifiLoader.item.cancelHiddenForm();
                if (typeof wifiLoader.item.cancelHotspotForm === "function") wifiLoader.item.cancelHotspotForm();
            } else {
                root.openView("main");
            }
        }
    }

    Shortcut {
        sequence: "Backspace"
        enabled: root.visible && root.activeView !== "main"
                 && !(root.activeView === "wifi" && wifiLoader.item && wifiLoader.item.hasPrompt)
        onActivated: root.openView("main")
    }

    // Quick-jump numeric shortcuts matching the 2x5 QuickTile grid (1-9, 0) + P for Power
    Shortcut { sequence: "1"; enabled: root.visible && root.activeView === "main"; onActivated: root.openView("wifi") }
    Shortcut { sequence: "2"; enabled: root.visible && root.activeView === "main"; onActivated: root.openView("bluetooth") }
    Shortcut { sequence: "3"; enabled: root.visible && root.activeView === "main"; onActivated: root.toggleDndAction() }
    Shortcut { sequence: "4"; enabled: root.visible && root.activeView === "main"; onActivated: NightLight.toggle() }
    Shortcut { sequence: "5"; enabled: root.visible && root.activeView === "main"; onActivated: Caffeine.toggle() }
    Shortcut { sequence: "6"; enabled: root.visible && root.activeView === "main"; onActivated: root.openView("appearance") }
    Shortcut { sequence: "7"; enabled: root.visible && root.activeView === "main"; onActivated: root.openView("battery") }
    Shortcut { sequence: "8"; enabled: root.visible && root.activeView === "main"; onActivated: root.openView("display") }
    Shortcut { sequence: "9"; enabled: root.visible && root.activeView === "main"; onActivated: FocusModes.toggleMode(FocusModes.activeMode.length > 0 ? FocusModes.activeMode : "focus") }
    Shortcut { sequence: "0"; enabled: root.visible && root.activeView === "main"; onActivated: root.openView("general") }
    Shortcut { sequence: "P"; enabled: root.visible && root.activeView === "main"; onActivated: root.openView("power") }

    Component.onCompleted: Brightness.refresh()

    onOpenChanged: {
        if (open) {
            root.keyboardNavActive = false;
            const targetView = String(ShellHealth.pendingSettingsView || "");
            if (targetView.length > 0) {
                ShellHealth.pendingSettingsView = "";
                root.activeView = targetView;
            } else {
                root.activeView = "main";
            }
            root.viewAnim = 1.0;
            viewScroll.contentY = 0;
            Caffeine.refresh();
            Battery.refreshPowerProfile();
            Brightness.refresh();
            Display.refresh();
            WifiState.refreshDetails();
            ShellHealth.refreshMemory();
            headerUptimeFile.reload();
            if (!usbScanProc.running) usbScanProc.running = true;
            Qt.callLater(() => { if (root.open && root.activeView === "main") tileNetwork.forceActiveFocus(); });
        } else {
            root.keyboardNavActive = false;
        }
    }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        slideOffset: 0
        minScale: 0.975
        origin: root.isBottomBar ? Item.BottomRight : Item.TopRight
        surfaceHeight: Math.min(root.maxPopupHeight, Math.max(180, root.activeColHeight + (root.activeView === "battery" ? 32 : 28)))
        animateHeight: root.open && root._animShown && !(root.activeView === "wifi" && wifiLoader.item && wifiLoader.item.qrAnimating)
        clip: true

        // Clear keyboard focus ring when using the mouse; reveal it on Tab / arrow keys.
        TapHandler {
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onPressedChanged: if (pressed) root.keyboardNavActive = false
        }

        Keys.onPressed: (ev) => {
            if (ev.key === Qt.Key_Tab || ev.key === Qt.Key_Backtab
                    || ev.key === Qt.Key_Up || ev.key === Qt.Key_Down
                    || ev.key === Qt.Key_Left || ev.key === Qt.Key_Right) {
                root.keyboardNavActive = true;
            }
        }

        Flickable {
            id: viewScroll
            anchors.fill: parent
            anchors.margins: root.activeView === "battery" ? 16 : 14
            contentWidth: width
            contentHeight: root.activeColHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            // Smooth directional slide + fade container for main <-> submenu transitions.
            Item {
                id: viewStage
                width: viewScroll.width
                height: root.activeColHeight
                x: Math.round((1.0 - root.viewAnim) * 16 * root.viewDir)
                opacity: 0.25 + 0.75 * root.viewAnim

                // ================================================================
                // MAIN CONTROL CENTER VIEW
                // ================================================================
                ColumnLayout {
                    id: mainCol
                    width: viewStage.width
                    visible: root.activeView === "main"
                    spacing: 12

                    // Header: User session & system status pill + Power submenu button
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            id: userPill
                            readonly property bool focusRing: activeFocus && root.keyboardNavActive
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: root.userName + " session status"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 110
                            height: 30
                            radius: Config.cornerRadius
                            color: (userPillMouse.containsMouse || focusRing) ? Theme.surface_variant : "transparent"
                            border.width: focusRing ? 2 : 1
                            border.color: focusRing ? Theme.primary : Theme.outline_variant

                            Keys.onReturnPressed: root.openView("general")
                            Keys.onSpacePressed: root.openView("general")
                            KeyNavigation.down: tileNetwork

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 8
                                spacing: 7

                                Rectangle {
                                    Layout.preferredWidth: 20
                                    Layout.preferredHeight: 20
                                    radius: 10
                                    color: Theme.surface_variant
                                    border.width: 1
                                    border.color: ShellHealth.hasAlert ? Theme.warning : Theme.outline_variant
                                    clip: true

                                    Image {
                                        id: hdrAvatar
                                        anchors.fill: parent
                                        source: root.avatarPath
                                        sourceSize: Qt.size(40, 40)
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        visible: status === Image.Ready
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        visible: hdrAvatar.status !== Image.Ready
                                        text: "󰀄"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        color: Theme.primary
                                    }
                                }

                                Text {
                                    text: root.userName
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                    color: Theme.foreground
                                }

                                Rectangle {
                                    width: 6
                                    height: 6
                                    radius: 3
                                    color: ShellHealth.hasAlert
                                        ? (ShellHealth.alertSeverity === "error" ? Theme.error : Theme.warning)
                                        : Theme.success
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: ShellHealth.hasAlert
                                        ? (ShellHealth.alertCount + (ShellHealth.alertCount === 1 ? " alert" : " alerts"))
                                        : root.uptimeSummary
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                                    color: ShellHealth.hasAlert ? Theme.warning : Theme.on_surface_variant
                                }

                                Text {
                                    text: "󰅂"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.max(10, Math.round(12 * Config.fontScale))
                                    color: Theme.on_surface_variant
                                }
                            }

                            MouseArea {
                                id: userPillMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { root.keyboardNavActive = false; root.openView("general"); }
                            }
                        }

                        // Single Power button -> slides into PowerPanel subview
                        Rectangle {
                            id: powerMenuBtn
                            readonly property bool focusRing: activeFocus && root.keyboardNavActive

                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: "Power options"
                            width: 30
                            height: 30
                            radius: Config.cornerRadius
                            color: (powerBtnMouse.containsMouse || focusRing) ? Theme.alpha(Theme.error, 0.18) : "transparent"
                            border.width: focusRing ? 2 : 1
                            border.color: focusRing ? Theme.primary : Theme.outline_variant

                            Keys.onReturnPressed: root.openView("power")
                            Keys.onSpacePressed: root.openView("power")
                            KeyNavigation.down: tileBt

                            Text {
                                anchors.centerIn: parent
                                text: "󰐥"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.max(11, Math.round(14 * Config.fontScale))
                                color: powerBtnMouse.containsMouse ? Theme.error : Theme.foreground
                            }

                            MouseArea {
                                id: powerBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.keyboardNavActive = false;
                                    root.openView("power");
                                }
                            }
                        }
                    }

                    // Quick Settings Tiles (2x5) with keyboard focus rings shown only during keyboard nav
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 8
                        rowSpacing: 8

                        QuickTile {
                            id: tileNetwork
                            shortcutKey: "1"
                            showFocusRing: root.keyboardNavActive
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
                            onClicked: root.openView("wifi")
                            onDetailClicked: root.openView("wifi")
                            KeyNavigation.up: userPill
                            KeyNavigation.right: tileBt
                            KeyNavigation.down: tileDnd
                        }

                        QuickTile {
                            id: tileBt
                            shortcutKey: "2"
                            showFocusRing: root.keyboardNavActive
                            glyph: BluetoothPower.enabled ? "󰂯" : "󰂲"
                            title: "Bluetooth"
                            subtitle: BluetoothPower.subtitle
                            active: BluetoothPower.enabled
                            hasDetail: true
                            onClicked: root.openView("bluetooth")
                            onDetailClicked: root.openView("bluetooth")
                            KeyNavigation.up: userPill
                            KeyNavigation.left: tileNetwork
                            KeyNavigation.down: tileNightLight
                        }

                        QuickTile {
                            id: tileDnd
                            shortcutKey: "3"
                            showFocusRing: root.keyboardNavActive
                            glyph: root.dndOn ? "󰂛" : "󰂚"
                            title: "Do Not Disturb"
                            subtitle: root.dndOn ? "Silenced" : (root.notifDaemon && root.notifDaemon.history.count > 0 ? (root.notifDaemon.history.count + " saved") : "Off")
                            active: root.dndOn
                            hasDetail: true
                            onClicked: root.toggleDndAction()
                            onDetailClicked: {
                                root.dismiss();
                                if (root.notifDaemon) root.notifDaemon.openCenter();
                            }
                            KeyNavigation.up: tileNetwork
                            KeyNavigation.right: tileNightLight
                            KeyNavigation.down: tileCaffeine
                        }

                        QuickTile {
                            id: tileNightLight
                            shortcutKey: "4"
                            showFocusRing: root.keyboardNavActive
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
                            shortcutKey: "5"
                            showFocusRing: root.keyboardNavActive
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
                            shortcutKey: "6"
                            showFocusRing: root.keyboardNavActive
                            glyph: Theme.isDark ? "󰖔" : "󰖙"
                            title: Theme.isDark ? "Dark Mode" : "Light Mode"
                            subtitle: "Appearance"
                            active: !Theme.isDark
                            hasDetail: true
                            onClicked: Theme.toggleMode()
                            onDetailClicked: root.openView("appearance")
                            KeyNavigation.up: tileNightLight
                            KeyNavigation.left: tileCaffeine
                            KeyNavigation.down: tileDisplay
                        }

                        QuickTile {
                            id: tilePower
                            shortcutKey: "7"
                            showFocusRing: root.keyboardNavActive
                            glyph: Battery.powerProfileGlyph
                            title: "Power Mode"
                            subtitle: Battery.powerProfileLabel
                            active: Battery.powerProfile === "performance"
                            hasDetail: true
                            onClicked: root.openView("battery")
                            onDetailClicked: root.openView("battery")
                            KeyNavigation.up: tileCaffeine
                            KeyNavigation.right: tileDisplay
                            KeyNavigation.down: tileFocus
                        }

                        QuickTile {
                            id: tileDisplay
                            shortcutKey: "8"
                            showFocusRing: root.keyboardNavActive
                            glyph: Display.count >= 2 ? "󰍺" : "󰍹"
                            title: "Displays"
                            subtitle: Display.primarySummary
                            active: Display.count >= 2
                            hasDetail: true
                            onClicked: root.openView("display")
                            onDetailClicked: root.openView("display")
                            KeyNavigation.up: tileTheme
                            KeyNavigation.left: tilePower
                            KeyNavigation.down: tileGeneral
                        }

                        QuickTile {
                            id: tileFocus
                            shortcutKey: "9"
                            showFocusRing: root.keyboardNavActive
                            readonly property bool inMode: FocusModes.activeMode.length > 0
                            glyph: inMode ? FocusModes.getMeta(FocusModes.activeMode).icon : "󰔟"
                            title: inMode ? (FocusModes.getMeta(FocusModes.activeMode).label + " Mode") : "Focus Mode"
                            subtitle: inMode ? "Click to exit" : "DND · Auto-hide"
                            active: inMode
                            onClicked: FocusModes.toggleMode(inMode ? FocusModes.activeMode : "focus")
                            KeyNavigation.up: tilePower
                            KeyNavigation.right: tileGeneral
                            KeyNavigation.down: root.hasMedia ? mediaPlayBtn : outputSlider
                        }

                        QuickTile {
                            id: tileGeneral
                            shortcutKey: "0"
                            showFocusRing: root.keyboardNavActive
                            glyph: ShellHealth.hasAlert ? "󰀦" : "󰒓"
                            title: "General"
                            subtitle: ShellHealth.hasAlert
                                ? (ShellHealth.alertCount + (ShellHealth.alertCount === 1 ? " health alert" : " health alerts"))
                                : "Bar & settings"
                            active: ShellHealth.hasAlert
                            hasDetail: true
                            onClicked: root.openView("general")
                            onDetailClicked: root.openView("general")
                            KeyNavigation.up: tileDisplay
                            KeyNavigation.left: tileFocus
                            KeyNavigation.down: root.hasMedia ? mediaPlayBtn : outputSlider
                        }
                    }

                    // Compact Now Playing card (auto-hides when no media player is active)
                    Rectangle {
                        id: mediaCard
                        visible: root.hasMedia
                        Layout.fillWidth: true
                        implicitHeight: 54
                        radius: Config.cornerRadius
                        color: Theme.surface_variant
                        border.width: 1
                        border.color: Theme.outline_variant

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 7
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 40
                                Layout.preferredHeight: 40
                                radius: Config.cornerRadius
                                color: Theme.surface
                                border.width: 1
                                border.color: Theme.outline_variant
                                clip: true

                                Image {
                                    id: artImg
                                    anchors.fill: parent
                                    source: (root.activePlayer && root.activePlayer.trackArtUrl) ? root.activePlayer.trackArtUrl : ""
                                    sourceSize: Qt.size(40, 40)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false
                                    visible: status === Image.Ready
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: artImg.status !== Image.Ready
                                    text: "󰎈"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 16
                                    color: Theme.primary
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    text: root.activePlayer ? String(root.activePlayer.trackTitle || "") : ""
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                    color: Theme.foreground
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: {
                                        if (!root.activePlayer) return "";
                                        const artist = String(root.activePlayer.trackArtist || "").trim();
                                        const identity = String(root.activePlayer.identity || "").trim();
                                        return artist.length > 0 ? artist : identity;
                                    }
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    color: Theme.on_surface_variant
                                }
                            }

                            Row {
                                spacing: 2

                                IconButton {
                                    id: mediaPrevBtn
                                    implicitWidth: 26; implicitHeight: 26
                                    showFocusRing: root.keyboardNavActive
                                    accessibleName: "Previous track"
                                    glyph: "󰒮"
                                    onClicked: if (root.activePlayer && root.activePlayer.canGoPrevious) root.activePlayer.previous()
                                    KeyNavigation.up: tileFocus
                                    KeyNavigation.right: mediaPlayBtn
                                    KeyNavigation.down: outputSlider
                                }
                                IconButton {
                                    id: mediaPlayBtn
                                    implicitWidth: 28; implicitHeight: 28
                                    showFocusRing: root.keyboardNavActive
                                    accessibleName: (root.activePlayer && root.activePlayer.isPlaying) ? "Pause media" : "Play media"
                                    active: !!(root.activePlayer && root.activePlayer.isPlaying)
                                    glyph: (root.activePlayer && root.activePlayer.isPlaying) ? "󰏤" : "󰐊"
                                    onClicked: if (root.activePlayer && root.activePlayer.canTogglePlaying) root.activePlayer.togglePlaying()
                                    KeyNavigation.up: tileFocus
                                    KeyNavigation.left: mediaPrevBtn
                                    KeyNavigation.right: mediaNextBtn
                                    KeyNavigation.down: outputSlider
                                }
                                IconButton {
                                    id: mediaNextBtn
                                    implicitWidth: 26; implicitHeight: 26
                                    showFocusRing: root.keyboardNavActive
                                    accessibleName: "Next track"
                                    glyph: "󰒭"
                                    onClicked: if (root.activePlayer && root.activePlayer.canGoNext) root.activePlayer.next()
                                    KeyNavigation.up: tileGeneral
                                    KeyNavigation.left: mediaPlayBtn
                                    KeyNavigation.down: audioDetailBtn
                                }
                            }
                        }
                    }

                    Divider {}

                    // Quick Sliders: Output Volume (+ Audio detail), Brightness (+ Display detail)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            QsSlider {
                                id: outputSlider
                                showFocusRing: root.keyboardNavActive
                                accessibleName: "Output volume"
                                glyph: Audio.volumeIcon
                                value: Audio.sinkVolume
                                maxValue: Audio.maxVolume
                                muted: Audio.sinkMuted
                                onGlyphClicked: Audio.toggleNodeMute(Audio.sink)
                                onMoved: (v) => Audio.setNodeVolume(Audio.sink, v)
                                KeyNavigation.up: root.hasMedia ? mediaPlayBtn : tileFocus
                                KeyNavigation.down: brightnessSlider.visible ? brightnessSlider : userPill
                            }

                            Rectangle {
                                id: audioDetailBtn
                                readonly property bool focusRing: activeFocus && root.keyboardNavActive
                                activeFocusOnTab: true
                                Accessible.role: Accessible.Button
                                Accessible.name: "Audio settings"
                                width: 24
                                height: 30
                                radius: Config.cornerRadius
                                color: (audioDetailMouse.containsMouse || focusRing) ? Theme.surface_variant : "transparent"
                                border.width: focusRing ? 2 : 0
                                border.color: Theme.primary

                                Keys.onReturnPressed: root.openView("audio")
                                Keys.onSpacePressed: root.openView("audio")
                                KeyNavigation.left: outputSlider
                                KeyNavigation.up: root.hasMedia ? mediaNextBtn : tileGeneral
                                KeyNavigation.down: brightnessSlider.visible ? dispDetailBtn : userPill

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰅂"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize
                                    color: audioDetailBtn.focusRing ? Theme.primary : Theme.on_surface_variant
                                }
                                MouseArea {
                                    id: audioDetailMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.keyboardNavActive = false; root.openView("audio"); }
                                }
                            }
                        }

                        RowLayout {
                            visible: Brightness.available
                            Layout.fillWidth: true
                            spacing: 4

                            QsSlider {
                                id: brightnessSlider
                                showFocusRing: root.keyboardNavActive
                                accessibleName: "Display brightness"
                                glyph: Brightness.percent <= 30 ? "󰃞" : (Brightness.percent <= 70 ? "󰃟" : "󰃠")
                                value: Brightness.percent / 100.0
                                onGlyphClicked: Brightness.set(Brightness.percent <= 25 ? 80 : 25)
                                onMoved: (v) => Brightness.set(Math.max(1, Math.round(v * 100)))
                                KeyNavigation.up: outputSlider
                                KeyNavigation.down: userPill
                            }

                            Rectangle {
                                id: dispDetailBtn
                                readonly property bool focusRing: activeFocus && root.keyboardNavActive
                                activeFocusOnTab: true
                                Accessible.role: Accessible.Button
                                Accessible.name: "Display settings"
                                width: 24
                                height: 30
                                radius: Config.cornerRadius
                                color: (dispDetailMouse.containsMouse || focusRing) ? Theme.surface_variant : "transparent"
                                border.width: focusRing ? 2 : 0
                                border.color: Theme.primary

                                Keys.onReturnPressed: root.openView("display")
                                Keys.onSpacePressed: root.openView("display")
                                KeyNavigation.left: brightnessSlider
                                KeyNavigation.up: audioDetailBtn
                                KeyNavigation.down: userPill

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰅂"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize
                                    color: dispDetailBtn.focusRing ? Theme.primary : Theme.on_surface_variant
                                }
                                MouseArea {
                                    id: dispDetailMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.keyboardNavActive = false; root.openView("display"); }
                                }
                            }
                        }
                    }

                    // Removable USB Drives strip (shown only when mounted)
                    ColumnLayout {
                        visible: root.usbDrives.length > 0
                        Layout.fillWidth: true
                        spacing: 6

                        Divider {}
                        SectionLabel { title: "REMOVABLE DRIVES" }

                        Repeater {
                            model: root.usbDrives
                            delegate: Rectangle {
                                id: uRow
                                required property var modelData
                                Layout.fillWidth: true
                                height: 36
                                radius: Config.cornerRadius
                                color: Theme.alpha(Theme.surface_variant, 0.65)
                                border.width: 1
                                border.color: Theme.outline_variant

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 6
                                    spacing: 8

                                    Text { text: "󱊟"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: Math.max(11, Math.round(14 * Config.fontScale)) }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        Text { Layout.fillWidth: true; text: uRow.modelData.label; elide: Text.ElideRight; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale)); font.bold: true }
                                        Text { text: uRow.modelData.size; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale)) }
                                    }
                                    Rectangle {
                                        id: usbOpenBtn
                                        readonly property bool focusRing: activeFocus && root.keyboardNavActive
                                        activeFocusOnTab: true
                                        Accessible.role: Accessible.Button
                                        Accessible.name: "Open " + uRow.modelData.label
                                        width: 44; height: 22; radius: Config.cornerRadius
                                        color: (opM.containsMouse || focusRing) ? Theme.surface : "transparent"
                                        border.width: focusRing ? 2 : 1; border.color: focusRing ? Theme.primary : Theme.outline_variant
                                        Keys.onReturnPressed: { root.dismiss(); Quickshell.execDetached(["xdg-open", uRow.modelData.mount]); }
                                        Keys.onSpacePressed: { root.dismiss(); Quickshell.execDetached(["xdg-open", uRow.modelData.mount]); }
                                        KeyNavigation.right: usbEjectBtn
                                        Text { anchors.centerIn: parent; text: "Open"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale)) }
                                        MouseArea { id: opM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.keyboardNavActive = false; root.dismiss(); Quickshell.execDetached(["xdg-open", uRow.modelData.mount]); } }
                                    }
                                    Rectangle {
                                        id: usbEjectBtn
                                        readonly property bool focusRing: activeFocus && root.keyboardNavActive
                                        activeFocusOnTab: true
                                        Accessible.role: Accessible.Button
                                        Accessible.name: "Eject " + uRow.modelData.label
                                        width: 46; height: 22; radius: Config.cornerRadius
                                        color: (ejM.containsMouse || focusRing) ? Theme.error : Theme.alpha(Theme.error, 0.16)
                                        border.width: focusRing ? 2 : 1; border.color: focusRing ? Theme.primary : Theme.alpha(Theme.error, 0.5)
                                        Keys.onReturnPressed: root.ejectDrive(uRow.modelData)
                                        Keys.onSpacePressed: root.ejectDrive(uRow.modelData)
                                        KeyNavigation.left: usbOpenBtn
                                        Text { anchors.centerIn: parent; text: "Eject"; color: (ejM.containsMouse || usbEjectBtn.focusRing) ? Theme.on_error : Theme.error; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale)); font.bold: true }
                                        MouseArea { id: ejM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.keyboardNavActive = false; root.ejectDrive(uRow.modelData); } }
                                    }
                                }
                            }
                        }
                    }
                }

                // ================================================================
                // LAZY-LOADED SHARED SUBMENU PANELS (mounted only while active)
                // ================================================================
                Loader {
                    id: generalLoader
                    width: viewStage.width
                    active: root.open && root.activeView === "general"
                    visible: active
                    sourceComponent: GeneralSettingsPanel {
                        width: generalLoader.width
                        showBack: true
                        onBackClicked: root.openView("main")
                    }
                }

                Loader {
                    id: appearanceLoader
                    width: viewStage.width
                    active: root.open && root.activeView === "appearance"
                    visible: active
                    sourceComponent: AppearancePanel {
                        width: appearanceLoader.width
                        showBack: true
                        active: root.open && root.activeView === "appearance"
                        onBackClicked: root.openView("main")
                        onRequestDismiss: root.dismiss()
                    }
                }

                Loader {
                    id: powerLoader
                    width: viewStage.width
                    active: root.open && root.activeView === "power"
                    visible: active
                    sourceComponent: PowerPanel {
                        width: powerLoader.width
                        showBack: true
                        active: root.open && root.activeView === "power"
                        onBackClicked: root.openView("main")
                        onRequestDismiss: root.dismiss()
                    }
                }

                Loader {
                    id: wifiLoader
                    width: viewStage.width
                    active: root.open && root.activeView === "wifi"
                    visible: active
                    sourceComponent: WifiPanel {
                        width: wifiLoader.width
                        showBack: true
                        active: root.open && root.activeView === "wifi"
                        onBackClicked: root.openView("main")
                    }
                }

                Loader {
                    id: btLoader
                    width: viewStage.width
                    active: root.open && root.activeView === "bluetooth"
                    visible: active
                    sourceComponent: BluetoothPanel {
                        width: btLoader.width
                        showBack: true
                        active: root.open && root.activeView === "bluetooth"
                        onBackClicked: root.openView("main")
                    }
                }

                Loader {
                    id: batteryLoader
                    width: viewStage.width
                    active: root.open && root.activeView === "battery"
                    visible: active
                    sourceComponent: BatteryPanel {
                        width: batteryLoader.width
                        showBack: true
                        active: root.open && root.activeView === "battery"
                        onBackClicked: root.openView("main")
                    }
                }

                Loader {
                    id: audioLoader
                    width: viewStage.width
                    active: root.open && root.activeView === "audio"
                    visible: active
                    sourceComponent: AudioPanel {
                        width: audioLoader.width
                        showBack: true
                        active: root.open && root.activeView === "audio"
                        onBackClicked: root.openView("main")
                        onRequestDismiss: root.dismiss()
                    }
                }

                Loader {
                    id: displayLoader
                    width: viewStage.width
                    active: root.open && root.activeView === "display"
                    visible: active
                    sourceComponent: DisplayPanel {
                        width: displayLoader.width
                        showBack: true
                        active: root.open && root.activeView === "display"
                        onBackClicked: root.openView("main")
                    }
                }
            }
        }
    }
}
