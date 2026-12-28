import QtQuick
import ".."

// Optional Bar quick toggle module for TinyASR voice dictation.
BarIconModule {
    glyph: Dictation.active ? "󰍬" : "󰍬"
    glyphColor: Dictation.state === "error"
        ? Theme.error
        : (Dictation.active ? Theme.primary : mutedColor)
    onClicked: {
        if (parentBar) parentBar.activePopup = "";
        Dictation.toggle();
    }
}
