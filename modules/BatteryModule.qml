import QtQuick
import ".."

BarIconModule {
    popupName: "battery"
    glyph: Battery.icon
    glyphColor: Theme.primary
    tooltipText: {
        if (!Battery.hasBattery) return "AC Power · " + Battery.powerProfileLabel;
        const head = "Battery " + Battery.percentage + "% · " + Battery.statusText;
        return head + "\nProfile: " + Battery.powerProfileLabel;
    }
    onClicked: togglePopup()
}
