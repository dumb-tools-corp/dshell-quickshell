import QtQuick
import ".."

BarIconModule {
    popupName: "battery"
    glyph: Battery.icon
    glyphColor: Battery.color
    onClicked: togglePopup()
}
