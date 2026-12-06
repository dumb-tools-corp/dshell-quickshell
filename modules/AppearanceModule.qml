import QtQuick
import ".."

// Optional Bar Appearance status pill: left-click opens AppearancePopup, right-click toggles Dark/Light mode.
BarIconModule {
    id: root

    popupName: "appearance"
    glyph: "󰏘"
    glyphColor: isActive ? Theme.primary : fgColor
    tooltipText: (Theme.isDark ? "Dark mode" : "Light mode") + " · Click for Appearance · Right-click to toggle theme"
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton) {
            Theme.toggleMode();
        } else {
            togglePopup();
        }
    }
}
