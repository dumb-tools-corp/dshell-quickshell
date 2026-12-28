import QtQuick
import Quickshell
import ".."

BarIconModule {
    popupName: "volume"
    glyph: Audio.barVolumeIcon
    glyphColor: Audio.sinkMuted ? mutedColor : fgColor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

    onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton) {
            Audio.toggleNodeMute(Audio.sink);
        } else if (mouse.button === Qt.MiddleButton) {
            Audio.cycleOutputDevice();
        } else {
            togglePopup();
        }
    }

    onWheelScrolled: (wheel) => {
        if (wheel.angleDelta.y === 0) return;
        Audio.stepSinkVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05);
    }
}
