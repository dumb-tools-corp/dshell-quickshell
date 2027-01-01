import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import ".."
import "./panels"

// Unified top-right Control Center composing shared domain panels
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
    implicitWidth: Math.min(372, screen ? Math.max(280, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 372)
    implicitHeight: maxPopupHeight

    mask: Region {
        item: surfaceCard
    }

    // Active view: "main" | "status" | "general" (Bar Settings) | "launcher" | "appearance" | "power" | "wifi" | "bluetooth" | "battery" | "audio" | "display"
    property string activeView: "main"
    property var usbDrives: []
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
        duration: Theme.durationNormal
        easing.type: Theme.easingDecelerate
    }

    readonly property var notifDaemon: parentBar ? parentBar.notifications : null
    readonly property bool dndOn: notifDaemon ? notifDaemon.dnd : false

    // Active MPRIS player for the compact Now-Playing card (delegated to Media singleton)
    readonly property var activePlayer: Media.activePlayer
    readonly property bool hasMedia: !!activePlayer && String(activePlayer.trackTitle || "").length > 0

    escapeCloses: root.activeView === "main"

    readonly property alias launcherLoader: subViews.launcherLoader

    readonly property int activeColHeight: subViews.activeViewHeight >= 0
        ? subViews.activeViewHeight
        : mainCol.implicitHeight

    function openSettingsApp(cat) {
        root.dismiss();
        Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "open", String(cat || "")]);
    }

    function openView(name) {
        if (name === "general" || name === "appearance" || name === "launcher") {
            root.openSettingsApp(name === "general" ? "bar" : name);
            return;
        }
        if (root.activeView === name) return;
        root.viewDir = (name === "main") ? -1 : 1;
        root.activeView = name;
        viewScroll.contentY = 0;
        viewTransitionAnim.restart();
        if (root.open) {
            if (name === "main") {
                Qt.callLater(() => { if (root.open && root.activeView === "main") quickGrid.focusPrimaryTile(); });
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

    function triggerCaptureAction(mode) {
        const m = String(mode || "smart");
        root.dismiss();
        if (m === "stop") {
            Quickshell.execDetached(["quickshell", "ipc", "call", "capture", "stop"]);
        } else if (m === "record") {
            Quickshell.execDetached(["sh", "-c", "sleep 0.14; quickshell ipc call capture record"]);
        } else {
            Quickshell.execDetached(["sh", "-c", "sleep 0.14; quickshell ipc call capture open smart"]);
        }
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
        command: ["lsblk", "-J", "-o", "NAME,LABEL,MOUNTPOINT,SIZE,RM,TRAN,PKNAME"]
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
                 && !(root.activeView === "launcher" && subViews.launcherLoader.item && subViews.launcherLoader.item.editingText)
                 && !(root.activeView === "general" && subViews.generalLoader.item && subViews.generalLoader.item.editingText)
                 && !(root.activeView === "appearance" && subViews.appearanceLoader.item && subViews.appearanceLoader.item.editingText)
        onActivated: {
            if (root.activeView === "wifi" && subViews.wifiLoader.item && subViews.wifiLoader.item.hasPrompt) {
                if (typeof subViews.wifiLoader.item.cancelPrompt === "function") subViews.wifiLoader.item.cancelPrompt();
                if (typeof subViews.wifiLoader.item.cancelHiddenForm === "function") subViews.wifiLoader.item.cancelHiddenForm();
                if (typeof subViews.wifiLoader.item.cancelHotspotForm === "function") subViews.wifiLoader.item.cancelHotspotForm();
            } else if (root.activeView === "launcher" && subViews.launcherLoader.item && subViews.launcherLoader.item.page !== "") {
                subViews.launcherLoader.item.goBack();
            } else if (root.activeView === "general" && subViews.generalLoader.item && subViews.generalLoader.item.page !== "") {
                subViews.generalLoader.item.goBack();
            } else if (root.activeView === "appearance" && subViews.appearanceLoader.item && subViews.appearanceLoader.item.page !== "") {
                subViews.appearanceLoader.item.goBack();
            } else if (root.activeView === "audio" && subViews.audioLoader.item && subViews.audioLoader.item.page !== "") {
                subViews.audioLoader.item.goBack();
            } else {
                root.openView("main");
            }
        }
    }

    Shortcut {
        sequence: "Backspace"
        enabled: root.visible && root.activeView !== "main"
                 && !(root.activeView === "wifi" && subViews.wifiLoader.item && subViews.wifiLoader.item.hasPrompt)
                 && !(root.activeView === "launcher" && subViews.launcherLoader.item && subViews.launcherLoader.item.editingText)
                 && !(root.activeView === "general" && subViews.generalLoader.item && subViews.generalLoader.item.editingText)
                 && !(root.activeView === "appearance" && subViews.appearanceLoader.item && subViews.appearanceLoader.item.editingText)
        onActivated: {
            if (root.activeView === "launcher" && subViews.launcherLoader.item && subViews.launcherLoader.item.page !== "") {
                subViews.launcherLoader.item.goBack();
            } else if (root.activeView === "general" && subViews.generalLoader.item && subViews.generalLoader.item.page !== "") {
                subViews.generalLoader.item.goBack();
            } else if (root.activeView === "appearance" && subViews.appearanceLoader.item && subViews.appearanceLoader.item.page !== "") {
                subViews.appearanceLoader.item.goBack();
            } else if (root.activeView === "audio" && subViews.audioLoader.item && subViews.audioLoader.item.page !== "") {
                subViews.audioLoader.item.goBack();
            } else {
                root.openView("main");
            }
        }
    }

    // Quick-jump numeric shortcuts matching the QuickTile grid (1-8) + P for Power
    Shortcut { sequence: "1"; enabled: root.visible && root.activeView === "main"; onActivated: root.openView("wifi") }
    Shortcut { sequence: "2"; enabled: root.visible && root.activeView === "main"; onActivated: root.openView("bluetooth") }
    Shortcut { sequence: "3"; enabled: root.visible && root.activeView === "main"; onActivated: root.toggleDndAction() }
    Shortcut { sequence: "4"; enabled: root.visible && root.activeView === "main"; onActivated: NightLight.toggle() }
    Shortcut { sequence: "5"; enabled: root.visible && root.activeView === "main"; onActivated: Caffeine.toggle() }
    Shortcut { sequence: "6"; enabled: root.visible && root.activeView === "main"; onActivated: Theme.toggleMode() }
    Shortcut { sequence: "7"; enabled: root.visible && root.activeView === "main"; onActivated: root.openView("battery") }
    Shortcut { sequence: "8"; enabled: root.visible && root.activeView === "main"; onActivated: root.triggerCaptureAction(ShellState.recording ? "stop" : "smart") }
    Shortcut { sequence: "P"; enabled: root.visible && root.activeView === "main"; onActivated: root.openView("power") }

    function applyOpenState() {
        root.keyboardNavActive = false;
        const targetView = String(ShellHealth.pendingSettingsView || "");
        if (targetView.length > 0) {
            ShellHealth.pendingSettingsView = "";
            root.activeView = targetView;
        } else {
            ShellHealth.pendingSettingsPage = "";
            root.activeView = "main";
        }
        root.viewAnim = 1.0;
        viewScroll.contentY = 0;
        Caffeine.refresh();
        Battery.refreshPowerProfile();
        Brightness.refresh();
        ShellHealth.refreshMemory();
        if (!usbScanProc.running) usbScanProc.running = true;
        Qt.callLater(() => { if (root.open && root.activeView === "main") quickGrid.focusPrimaryTile(); });
    }

    Component.onCompleted: {
        if (root.open) root.applyOpenState();
        else Brightness.refresh();
    }

    onOpenChanged: {
        if (open) {
            root.applyOpenState();
        } else {
            root.keyboardNavActive = false;
        }
    }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        slideOffset: 0
        minScale: 0.975
        origin: Item.TopRight
        contentHeight: root.activeColHeight
        contentPadding: root.activeView === "battery" ? 16 : 14
        maxSurfaceHeight: root.maxPopupHeight
        animateHeight: root.open && root._animShown && !(root.activeView === "wifi" && subViews.wifiLoader.item && subViews.wifiLoader.item.qrAnimating)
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
                    spacing: Theme.spaceM

                    // Header: User session & system status pill + Power submenu button
                    SettingsMainHeader {
                        id: mainHeader
                        Layout.fillWidth: true
                        userName: root.userName
                        avatarPath: root.avatarPath
                        keyboardNavActive: root.keyboardNavActive
                        downLeftTarget: quickGrid.tileNetworkItem
                        downRightTarget: quickGrid.tileBtItem
                        onOpenViewRequested: (name) => root.openView(name)
                        onClearKeyboardNavRequested: root.keyboardNavActive = false
                    }

                    // Quick Settings Tiles (2x4) with keyboard focus rings shown only during keyboard nav
                    SettingsQuickGrid {
                        id: quickGrid
                        Layout.fillWidth: true
                        keyboardNavActive: root.keyboardNavActive
                        dndOn: root.dndOn
                        notifDaemon: root.notifDaemon
                        upTarget: mainHeader.userPillItem
                        downTarget: root.hasMedia ? mediaCard.playBtnItem : slidersSection.outputSliderItem
                        onOpenViewRequested: (name) => root.openView(name)
                        onToggleDndRequested: root.toggleDndAction()
                        onCaptureRequested: (mode) => root.triggerCaptureAction(mode)
                    }

                    // Compact Now Playing card (auto-hides when no media player is active)
                    SettingsMediaCard {
                        id: mediaCard
                        Layout.fillWidth: true
                        activePlayer: root.activePlayer
                        hasMedia: root.hasMedia
                        keyboardNavActive: root.keyboardNavActive
                        upTarget: quickGrid.tilePowerItem
                        downLeftTarget: slidersSection.outputSliderItem
                        downRightTarget: slidersSection.audioDetailBtnItem
                    }

                    Divider {}

                    // Quick Sliders + Removable USB Drives strip
                    SettingsSlidersSection {
                        id: slidersSection
                        Layout.fillWidth: true
                        keyboardNavActive: root.keyboardNavActive
                        usbDrives: root.usbDrives
                        upSliderTarget: root.hasMedia ? mediaCard.playBtnItem : quickGrid.tilePowerItem
                        upAudioDetailTarget: root.hasMedia ? mediaCard.nextBtnItem : quickGrid.tileCaptureItem
                        downTarget: mainHeader.userPillItem
                        onOpenViewRequested: (name) => root.openView(name)
                        onClearKeyboardNavRequested: root.keyboardNavActive = false
                        onDismissRequested: root.dismiss()
                        onEjectDriveRequested: (drive) => root.ejectDrive(drive)
                    }
                }

                // ================================================================
                // LAZY-LOADED SHARED SUBMENU PANELS (mounted only while active)
                // ================================================================
                SettingsSubViews {
                    id: subViews
                    width: viewStage.width
                    height: root.activeColHeight
                    popupOpen: root.open
                    popupVisible: root.visible
                    activeView: root.activeView
                    notifDaemon: root.notifDaemon
                    onBackToMainRequested: root.openView("main")
                    onDismissRequested: root.dismiss()
                    onResetScrollRequested: viewScroll.contentY = 0
                }
            }
        }
    }
}
