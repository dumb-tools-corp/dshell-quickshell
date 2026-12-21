import QtQuick
import QtQuick.Layouts
import ".."

// Shared now-playing card shown on both LockScreen stages (curtain and sign-in).
Rectangle {
    id: card

    property bool signInOpen: false
    property bool hasMedia: false
    property var player: null

    visible: !Config.lockScreenPrivacy && card.hasMedia
    anchors.left: parent.left
    anchors.bottom: parent.bottom
    anchors.leftMargin: 28
    anchors.bottomMargin: 24
    width: 320
    height: 64
    radius: Config.cornerRadius
    color: Theme.alpha(Theme.surface, card.signInOpen ? 0.80 : 0.72)
    border.width: 1
    border.color: Theme.popupBorderColor

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 10

        Rectangle {
            Layout.preferredWidth: 44
            Layout.preferredHeight: 44
            radius: Config.cornerRadius
            color: Theme.surface_variant
            clip: true

            Image {
                id: artImg
                anchors.fill: parent
                readonly property string rawArt: (card.visible && card.player && card.player.trackArtUrl) ? String(card.player.trackArtUrl) : ""
                readonly property bool isRemote: /^https?:\/\//i.test(rawArt)
                source: (!isRemote || WifiState.hasInternet) ? rawArt : ""
                sourceSize: Qt.size(44, 44)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: isRemote
                visible: status === Image.Ready
            }
            Text {
                anchors.centerIn: parent
                visible: artImg.status !== Image.Ready
                text: "󰝚"
                font.family: Theme.fontFamily; font.pixelSize: Math.round(18 * Config.fontScale); color: Theme.primary
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                Layout.fillWidth: true
                text: card.player ? (card.player.trackTitle || "") : ""
                elide: Text.ElideRight
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                color: Theme.foreground
            }
            Text {
                Layout.fillWidth: true
                text: card.player ? (card.player.trackArtist || card.player.identity || "") : ""
                elide: Text.ElideRight
                font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                color: Theme.on_surface_variant
            }
        }

        Row {
            id: mediaControlsRow
            spacing: 2
            readonly property bool canPrev: !!(card.player && card.player.canGoPrevious)
            readonly property bool canToggle: !!(card.player && card.player.canTogglePlaying)
            readonly property bool canNext: !!(card.player && card.player.canGoNext)

            Rectangle {
                width: 26; height: 26; radius: Config.cornerRadius
                color: (mediaControlsRow.canPrev && cpM.containsMouse) ? Theme.surface_variant : "transparent"
                opacity: mediaControlsRow.canPrev ? 1.0 : 0.4
                Accessible.role: Accessible.Button
                Accessible.name: "Previous track"
                Text { anchors.centerIn: parent; text: "󰒮"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; color: mediaControlsRow.canPrev ? Theme.foreground : Theme.outline }
                MouseArea { id: cpM; anchors.fill: parent; enabled: mediaControlsRow.canPrev; hoverEnabled: true; cursorShape: mediaControlsRow.canPrev ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (card.player && card.player.canGoPrevious) card.player.previous() }
            }
            Rectangle {
                width: 28; height: 28; radius: Config.cornerRadius
                color: (mediaControlsRow.canToggle && ctM.containsMouse) ? Theme.primary : Theme.alpha(Theme.primary, mediaControlsRow.canToggle ? 0.25 : 0.12)
                opacity: mediaControlsRow.canToggle ? 1.0 : 0.45
                Accessible.role: Accessible.Button
                Accessible.name: (card.player && card.player.isPlaying) ? "Pause media" : "Play media"
                Text {
                    anchors.centerIn: parent
                    text: (card.player && card.player.isPlaying) ? "󰏤" : "󰐊"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize
                    color: (mediaControlsRow.canToggle && ctM.containsMouse) ? Theme.on_primary : (mediaControlsRow.canToggle ? Theme.foreground : Theme.outline)
                }
                MouseArea { id: ctM; anchors.fill: parent; enabled: mediaControlsRow.canToggle; hoverEnabled: true; cursorShape: mediaControlsRow.canToggle ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (card.player && card.player.canTogglePlaying) card.player.togglePlaying() }
            }
            Rectangle {
                width: 26; height: 26; radius: Config.cornerRadius
                color: (mediaControlsRow.canNext && cnM.containsMouse) ? Theme.surface_variant : "transparent"
                opacity: mediaControlsRow.canNext ? 1.0 : 0.4
                Accessible.role: Accessible.Button
                Accessible.name: "Next track"
                Text { anchors.centerIn: parent; text: "󰒭"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; color: mediaControlsRow.canNext ? Theme.foreground : Theme.outline }
                MouseArea { id: cnM; anchors.fill: parent; enabled: mediaControlsRow.canNext; hoverEnabled: true; cursorShape: mediaControlsRow.canNext ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (card.player && card.player.canGoNext) card.player.next() }
            }
        }
    }
}
