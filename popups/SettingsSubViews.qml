import QtQuick
import ".."
import "./panels"

// Lazy-loaded shared submenu panels for SettingsPopup (mounted only while active).
Item {
    id: subRoot

    required property bool popupOpen
    required property bool popupVisible
    required property string activeView
    property var notifDaemon: null

    readonly property alias statusLoader: statusLoader
    readonly property alias generalLoader: generalLoader
    readonly property alias launcherLoader: launcherLoader
    readonly property alias appearanceLoader: appearanceLoader
    readonly property alias powerLoader: powerLoader
    readonly property alias wifiLoader: wifiLoader
    readonly property alias btLoader: btLoader
    readonly property alias batteryLoader: batteryLoader
    readonly property alias audioLoader: audioLoader
    readonly property alias displayLoader: displayLoader
    readonly property alias notificationsLoader: notificationsLoader

    readonly property int activeViewHeight: {
        if (activeView === "status" && statusLoader.item) return statusLoader.item.implicitHeight;
        if (activeView === "general" && generalLoader.item) return generalLoader.item.implicitHeight;
        if (activeView === "launcher" && launcherLoader.item) return launcherLoader.item.implicitHeight;
        if (activeView === "appearance" && appearanceLoader.item) return appearanceLoader.item.implicitHeight;
        if (activeView === "power" && powerLoader.item) return powerLoader.item.implicitHeight;
        if (activeView === "wifi" && wifiLoader.item) return wifiLoader.item.implicitHeight;
        if (activeView === "bluetooth" && btLoader.item) return btLoader.item.implicitHeight;
        if (activeView === "battery" && batteryLoader.item) return batteryLoader.item.implicitHeight;
        if (activeView === "audio" && audioLoader.item) return audioLoader.item.implicitHeight;
        if (activeView === "display" && displayLoader.item) return displayLoader.item.implicitHeight;
        if (activeView === "notifications" && notificationsLoader.item) return notificationsLoader.item.implicitHeight;
        return -1;
    }

    signal backToMainRequested()
    signal dismissRequested()
    signal resetScrollRequested()

    function consumePendingPage(item) {
        if (!item) return;
        const p = String(ShellHealth.pendingSettingsPage || "");
        if (p.length > 0) {
            ShellHealth.pendingSettingsPage = "";
            item.page = p;
        }
    }

    function applyPendingPageForActiveView() {
        if (subRoot.activeView === "general" && generalLoader.item) consumePendingPage(generalLoader.item);
        else if (subRoot.activeView === "launcher" && launcherLoader.item) consumePendingPage(launcherLoader.item);
        else if (subRoot.activeView === "appearance" && appearanceLoader.item) consumePendingPage(appearanceLoader.item);
    }

    onActiveViewChanged: Qt.callLater(subRoot.applyPendingPageForActiveView)

    Loader {
        id: statusLoader
        width: subRoot.width
        active: subRoot.popupVisible && subRoot.activeView === "status"
        visible: active
        sourceComponent: SystemStatusPanel {
            width: statusLoader.width
            showBack: true
            active: subRoot.popupOpen && subRoot.activeView === "status"
            onBackClicked: subRoot.backToMainRequested()
            onRequestDismiss: subRoot.dismissRequested()
        }
    }

    Loader {
        id: generalLoader
        width: subRoot.width
        active: subRoot.popupVisible && subRoot.activeView === "general"
        visible: active
        onLoaded: subRoot.consumePendingPage(item)
        sourceComponent: GeneralSettingsPanel {
            width: generalLoader.width
            showBack: true
            active: subRoot.popupOpen && subRoot.activeView === "general"
            onPageChanged: subRoot.resetScrollRequested()
            onBackClicked: subRoot.backToMainRequested()
        }
    }

    Loader {
        id: launcherLoader
        width: subRoot.width
        active: subRoot.popupVisible && subRoot.activeView === "launcher"
        visible: active
        onLoaded: subRoot.consumePendingPage(item)
        sourceComponent: LauncherSettingsPanel {
            width: launcherLoader.width
            showBack: true
            active: subRoot.popupOpen && subRoot.activeView === "launcher"
            onPageChanged: subRoot.resetScrollRequested()
            onBackClicked: subRoot.backToMainRequested()
        }
    }

    Loader {
        id: appearanceLoader
        width: subRoot.width
        active: subRoot.popupVisible && subRoot.activeView === "appearance"
        visible: active
        onLoaded: subRoot.consumePendingPage(item)
        sourceComponent: AppearancePanel {
            width: appearanceLoader.width
            showBack: true
            active: subRoot.popupOpen && subRoot.activeView === "appearance"
            onPageChanged: subRoot.resetScrollRequested()
            onBackClicked: subRoot.backToMainRequested()
            onRequestDismiss: subRoot.dismissRequested()
        }
    }

    Loader {
        id: powerLoader
        width: subRoot.width
        active: subRoot.popupVisible && subRoot.activeView === "power"
        visible: active
        sourceComponent: PowerPanel {
            width: powerLoader.width
            showBack: true
            active: subRoot.popupOpen && subRoot.activeView === "power"
            onBackClicked: subRoot.backToMainRequested()
            onRequestDismiss: subRoot.dismissRequested()
        }
    }

    Loader {
        id: wifiLoader
        width: subRoot.width
        active: subRoot.popupVisible && subRoot.activeView === "wifi"
        visible: active
        sourceComponent: WifiPanel {
            width: wifiLoader.width
            showBack: true
            active: subRoot.popupOpen && subRoot.activeView === "wifi"
            onBackClicked: subRoot.backToMainRequested()
        }
    }

    Loader {
        id: btLoader
        width: subRoot.width
        active: subRoot.popupVisible && subRoot.activeView === "bluetooth"
        visible: active
        sourceComponent: BluetoothPanel {
            width: btLoader.width
            showBack: true
            active: subRoot.popupOpen && subRoot.activeView === "bluetooth"
            onBackClicked: subRoot.backToMainRequested()
        }
    }

    Loader {
        id: batteryLoader
        width: subRoot.width
        active: subRoot.popupVisible && subRoot.activeView === "battery"
        visible: active
        sourceComponent: BatteryPanel {
            width: batteryLoader.width
            showBack: true
            active: subRoot.popupOpen && subRoot.activeView === "battery"
            onBackClicked: subRoot.backToMainRequested()
        }
    }

    Loader {
        id: audioLoader
        width: subRoot.width
        active: subRoot.popupVisible && subRoot.activeView === "audio"
        visible: active
        sourceComponent: AudioPanel {
            width: audioLoader.width
            showBack: true
            active: subRoot.popupOpen && subRoot.activeView === "audio"
            onBackClicked: subRoot.backToMainRequested()
            onRequestDismiss: subRoot.dismissRequested()
        }
    }

    Loader {
        id: displayLoader
        width: subRoot.width
        active: subRoot.popupVisible && subRoot.activeView === "display"
        visible: active
        sourceComponent: DisplayPanel {
            width: displayLoader.width
            showBack: true
            active: subRoot.popupOpen && subRoot.activeView === "display"
            onBackClicked: subRoot.backToMainRequested()
        }
    }

    Loader {
        id: notificationsLoader
        width: subRoot.width
        active: subRoot.popupVisible && subRoot.activeView === "notifications"
        visible: active
        sourceComponent: NotificationsPanel {
            width: notificationsLoader.width
            daemon: subRoot.notifDaemon
            showBack: true
            active: subRoot.popupOpen && subRoot.activeView === "notifications"
            onBackClicked: subRoot.backToMainRequested()
            onRequestDismiss: subRoot.dismissRequested()
        }
    }
}
