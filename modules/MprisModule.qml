import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import ".."
import "../services"

Rectangle {
    id: root

    property var parentBar: null
    property string popupName: "mpris"
    property color fgColor: Theme.foreground
    property color mutedColor: Theme.color7
    property color hoverColor: Theme.subtleBgHover
    property bool textHalo: false
    property color haloColor: "transparent"
    property bool useScrim: false
    property color scrimColor: "transparent"
    property color scrimBorder: "transparent"

    // Show when actively playing, or while the media popup is open so pausing doesn't yank the anchor
    readonly property bool popupOpen: !!parentBar && parentBar.activePopup === popupName
    readonly property var activePlayer: ((Media.isPlaying || popupOpen) && Media.title.length > 0) ? Media.activePlayer : null

    readonly property bool hasMedia: activePlayer !== null
    readonly property bool barHoverTarget: true
    readonly property bool isHovered: parentBar ? (parentBar.hoveredItem === root) : mouseArea.containsMouse
    property double _lastWheelMs: 0
    visible: hasMedia || popupOpen
    height: Theme.barHeight
    width: visible ? (contentRow.implicitWidth + 14) : 0
    color: isHovered ? root.hoverColor : "transparent"
    radius: Theme.moduleRadius
    Accessible.role: Accessible.Button
    Accessible.name: Media.title.length > 0 ? ("Now playing: " + Media.title) : "Media player"

    Rectangle {
        visible: root.useScrim && !root.isHovered
        anchors.centerIn: parent
        width: parent.width - 2
        height: Math.max(18, Theme.barHeight - 4)
        radius: Theme.moduleRadius
        color: root.scrimColor
        border.width: 1
        border.color: root.scrimBorder
        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 0

        // Title text (truncated to 27 chars like waybar)
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: {
                if (!root.activePlayer) return "";
                let title = root.activePlayer.trackTitle || "";
                let artist = root.activePlayer.trackArtist || "";
                let str = artist ? (title + " - " + artist) : title;
                if (str.length > 27) {
                    return str.substring(0, 24) + "...";
                }
                return str;
            }
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fontSize
            font.bold: true
            color: root.fgColor
            style: root.textHalo ? Text.Outline : Text.Normal
            styleColor: root.haloColor
            Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                if (root.activePlayer) Media.togglePlaying();
                return;
            }
            if (root.parentBar) {
                root.parentBar.activePopup = (root.parentBar.activePopup === root.popupName) ? "" : root.popupName;
            } else if (root.activePlayer) {
                Media.togglePlaying();
            }
        }

        onWheel: (wheel) => {
            if (!root.activePlayer) return;
            const dy = wheel.angleDelta.y;
            if (dy === 0) return;
            const now = Date.now();
            if (now - root._lastWheelMs < 160) return;
            root._lastWheelMs = now;
            if (dy < 0) {
                Media.next();
            } else {
                Media.previous();
            }
        }
    }
}
