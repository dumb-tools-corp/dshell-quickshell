import QtQuick
import ".."

// Optional Bar Appearance status pill: left-click opens AppearancePopup, right-click toggles Dark/Light mode.
BarIconModule {
    id: root

    popupName: "appearance"
    glyph: "palette"
    glyphColor: isActive ? Theme.primary : fgColor
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton) {
            Theme.toggleMode();
        } else {
            togglePopup();
        }
    }
}
