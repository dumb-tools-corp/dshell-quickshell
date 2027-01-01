import QtQuick
import Quickshell
import ".."
import "../popups"

// Lazy-loaded popup host extracted from Bar.qml.
Item {
    id: host

    required property var parentBarWindow
    required property var cornerHotspot

    component PopupSlot: LazyLoader {
        required property string name
        property bool keepLoadedAfterFirstOpen: false
        property bool _everOpened: false
        readonly property bool _wantActive: host.parentBarWindow.activePopup === name || host.parentBarWindow.isPopupClosing(name)
        on_WantActiveChanged: if (_wantActive) _everOpened = true
        activeAsync: _wantActive || (keepLoadedAfterFirstOpen && _everOpened)
    }

    PopupSlot {
        name: "mpris"
        keepLoadedAfterFirstOpen: true
        MediaPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("mpris") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "mpris"
        }
    }

    PopupSlot {
        name: "wifi"
        WifiPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("net") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "wifi"
        }
    }

    PopupSlot {
        name: "volume"
        VolumePopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("vol") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "volume"
        }
    }

    PopupSlot {
        name: "bluetooth"
        BluetoothPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("bt") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "bluetooth"
        }
    }

    PopupSlot {
        name: "battery"
        BatteryPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("bat") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "battery"
        }
    }

    PopupSlot {
        name: "traymenu"
        TrayMenuPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.trayAnchor
            open: host.parentBarWindow.activePopup === "traymenu"
        }
    }

    PopupSlot {
        name: "activity"
        ActivityMenuPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("activity") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "activity"
        }
    }

    PopupSlot {
        name: "calendar"
        CalendarPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("clock") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "calendar"
        }
    }

    PopupSlot {
        name: "settings"
        SettingsPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.cornerHotspot
            open: host.parentBarWindow.activePopup === "settings"
        }
    }

    PopupSlot {
        name: "appearance"
        AppearancePopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("appearance") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "appearance"
        }
    }

    PopupSlot {
        name: "drives"
        DrivesPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("drives") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "drives"
        }
    }

    PopupSlot {
        name: "updates"
        UpdatesPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("updates") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "updates"
        }
    }

    PopupSlot {
        name: "privacy"
        PrivacyPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("privacy") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "privacy"
        }
    }

    PopupSlot {
        name: "appmenu"
        AppMenuPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.parentBarWindow.moduleItem("appmenu") || host.cornerHotspot
            open: host.parentBarWindow.activePopup === "appmenu"
        }
    }

    PopupSlot {
        name: "power"
        PowerPopup {
            parentBar: host.parentBarWindow
            anchorItem: host.cornerHotspot
            open: host.parentBarWindow.activePopup === "power"
        }
    }
}
