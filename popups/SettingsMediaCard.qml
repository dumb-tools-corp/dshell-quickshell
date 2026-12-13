import QtQuick
import QtQuick.Layouts
import ".."

// Compact Now Playing card for SettingsPopup (auto-hides when no media player is active).
Rectangle {
    id: mediaCard

    required property var activePlayer
    required property bool hasMedia
    required property bool keyboardNavActive
    property Item upTarget: null
    property Item downLeftTarget: null
    property Item downRightTarget: null

    readonly property alias playBtnItem: mediaPlayBtn
    readonly property alias nextBtnItem: mediaNextBtn

    visible: mediaCard.hasMedia
    implicitHeight: 54
    radius: Theme.cardRadius
    color: Theme.isExpressive ? Theme.surfaceContainerHigh : Theme.surface_variant
    border.width: Theme.isExpressive ? 0 : 1
    border.color: Theme.outline_variant

    RowLayout {
        anchors.fill: parent
        anchors.margins: 7
        spacing: 10

        Rectangle {
            Layout.preferredWidth: 40
            Layout.preferredHeight: 40
            radius: Config.cornerRadius
            color: Theme.surface
            border.width: 1
            border.color: Theme.outline_variant
            clip: true

            Image {
                id: artImg
                anchors.fill: parent
                source: (mediaCard.activePlayer && mediaCard.activePlayer.trackArtUrl) ? mediaCard.activePlayer.trackArtUrl : ""
                sourceSize: Qt.size(40, 40)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                visible: status === Image.Ready
            }

            Text {
                anchors.centerIn: parent
                visible: artImg.status !== Image.Ready
                text: Theme.icon("󰎈")
                font.family: Theme.iconFontFor("󰎈")
                font.pixelSize: Theme.sf(16)
                color: Theme.primary
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: mediaCard.activePlayer ? String(mediaCard.activePlayer.trackTitle || "") : ""
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: Theme.foreground
            }

            Text {
                Layout.fillWidth: true
                text: {
                    if (!mediaCard.activePlayer) return "";
                    const artist = String(mediaCard.activePlayer.trackArtist || "").trim();
                    const identity = String(mediaCard.activePlayer.identity || "").trim();
                    return artist.length > 0 ? artist : identity;
                }
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                color: Theme.on_surface_variant
            }
        }

        Row {
            spacing: 2

            IconButton {
                id: mediaPrevBtn
                implicitWidth: 26; implicitHeight: 26
                showFocusRing: mediaCard.keyboardNavActive
                accessibleName: "Previous track"
                glyph: "󰒮"
                onClicked: if (mediaCard.activePlayer && mediaCard.activePlayer.canGoPrevious) mediaCard.activePlayer.previous()
                KeyNavigation.up: mediaCard.upTarget
                KeyNavigation.right: mediaPlayBtn
                KeyNavigation.down: mediaCard.downLeftTarget
            }
            IconButton {
                id: mediaPlayBtn
                implicitWidth: 28; implicitHeight: 28
                showFocusRing: mediaCard.keyboardNavActive
                accessibleName: (mediaCard.activePlayer && mediaCard.activePlayer.isPlaying) ? "Pause media" : "Play media"
                active: !!(mediaCard.activePlayer && mediaCard.activePlayer.isPlaying)
                glyph: (mediaCard.activePlayer && mediaCard.activePlayer.isPlaying) ? "󰏤" : "󰐊"
                onClicked: if (mediaCard.activePlayer && mediaCard.activePlayer.canTogglePlaying) mediaCard.activePlayer.togglePlaying()
                KeyNavigation.up: mediaCard.upTarget
                KeyNavigation.left: mediaPrevBtn
                KeyNavigation.right: mediaNextBtn
                KeyNavigation.down: mediaCard.downLeftTarget
            }
            IconButton {
                id: mediaNextBtn
                implicitWidth: 26; implicitHeight: 26
                showFocusRing: mediaCard.keyboardNavActive
                accessibleName: "Next track"
                glyph: "󰒭"
                onClicked: if (mediaCard.activePlayer && mediaCard.activePlayer.canGoNext) mediaCard.activePlayer.next()
                KeyNavigation.up: mediaCard.upTarget
                KeyNavigation.left: mediaPlayBtn
                KeyNavigation.down: mediaCard.downRightTarget
            }
        }
    }
}
