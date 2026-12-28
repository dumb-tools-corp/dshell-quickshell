import QtQuick
import ".."

BarIconModule {
    popupName: "battery"
    glyph: Battery.barIcon
    glyphColor: Battery.color
    onClicked: togglePopup()
}
