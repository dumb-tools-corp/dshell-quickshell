import QtQuick
import ".."

// Optional Bar Control Center pill: left-click opens Control Center, right-click opens Bar & Shell,
// middle-click opens Appearance settings inside Control Center.
BarIconModule {
    id: root

    popupName: "settings"
    glyph: "settings"
    glyphColor: isActive ? Theme.primary : fgColor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

    onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton) {
            ShellHealth.pendingSettingsView = "general";
            if (parentBar && parentBar.activePopup === "settings") parentBar.activePopup = "";
            Qt.callLater(() => { if (parentBar) parentBar.activePopup = "settings"; });
        } else if (mouse.button === Qt.MiddleButton) {
            ShellHealth.pendingSettingsView = "appearance";
            if (parentBar && parentBar.activePopup === "settings") parentBar.activePopup = "";
            Qt.callLater(() => { if (parentBar) parentBar.activePopup = "settings"; });
        } else {
            ShellHealth.pendingSettingsView = "";
            togglePopup();
        }
    }
}
