import QtQuick
import ".."

// Optional Bar Control Center pill: left-click opens Control Center, right-click opens Bar Settings,
// middle-click opens the full Settings Center.
BarIconModule {
    id: root

    popupName: "settings"
    glyph: "󰒓"
    glyphColor: isActive ? Theme.primary : fgColor
    tooltipText: "Control Center · Click to open\nRight-click: Bar Settings · Middle-click: Settings Center"
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

    onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton) {
            ShellHealth.pendingSettingsView = "general";
            if (parentBar && parentBar.activePopup === "settings") parentBar.activePopup = "";
            Qt.callLater(() => { if (parentBar) parentBar.activePopup = "settings"; });
        } else if (mouse.button === Qt.MiddleButton) {
            if (parentBar && parentBar.activePopup !== "") parentBar.activePopup = "";
            Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "toggle"]);
        } else {
            ShellHealth.pendingSettingsView = "";
            togglePopup();
        }
    }
}
