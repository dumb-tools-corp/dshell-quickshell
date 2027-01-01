import QtQuick
import QtQuick.Layouts
import ".."

// Shared now-playing card shown on both LockScreen stages (curtain and sign-in).
Rectangle {
    id: card

    property bool signInOpen: false
    property bool hasMedia: false
    property var player: null

    readonly property real trackLength: Media.length > 0 ? Media.length : 0
    readonly property real trackPosition: {
        if (trackLength <= 0) return 0;
        return Math.max(0, Math.min(trackLength, Media.position));
    }

    visible: !Config.lockScreenPrivacy && card.hasMedia
    anchors.left: parent.left
    anchors.bottom: parent.bottom
    anchors.leftMargin: 28
    anchors.bottomMargin: 24
    width: 320
    height: 64
    radius: Theme.cardRadius
    color: Theme.alpha(Theme.surface, card.signInOpen ? 0.84 : 0.74)
    border.width: Theme.popupBorderWidth
    border.color: Theme.popupBorderColor

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        anchors.topMargin: 2
        anchors.bottomMargin: 2
        spacing: 10

        Rectangle {
            id: lockArtWrap
            Layout.preferredWidth: 44
            Layout.preferredHeight: 44
            radius: Theme.shapeMedium
            color: Theme.surface_variant
            clip: true

            Image {
                id: artImg
                anchors.fill: parent
                readonly property string rawArt: (card.visible && card.player && card.player.trackArtUrl) ? String(card.player.trackArtUrl) : ""
                source: {
                    if (!card.visible) return "";
                    if (card.player === Media.activePlayer) return Media.artUrl;
                    return (rawArt.length > 0 && !/^https?:\/\//i.test(rawArt)) ? rawArt : "";
                }
                sourceSize: Qt.size(88, 88)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                visible: status === Image.Ready
            }

            Text {
                anchors.centerIn: parent
                visible: artImg.status !== Image.Ready
                text: Theme.icon("music")
                font.family: Theme.iconFontFor("music")
                font.pixelSize: Theme.iconPx("music", Math.round(18 * Config.fontScale))
                color: Theme.primary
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
                width: 26; height: 26; radius: Theme.shapeFull
                color: (mediaControlsRow.canPrev && cpM.containsMouse) ? Theme.surface_variant : "transparent"
                opacity: mediaControlsRow.canPrev ? 1.0 : 0.4
                Accessible.role: Accessible.Button
                Accessible.name: "Previous track"
                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("skip-back")
                    font.family: Theme.iconFontFor("skip-back")
                    font.pixelSize: Theme.iconPx("skip-back", Theme.fontSize)
                    color: mediaControlsRow.canPrev ? Theme.foreground : Theme.outline
                }
                MouseArea { id: cpM; anchors.fill: parent; enabled: mediaControlsRow.canPrev; hoverEnabled: true; cursorShape: mediaControlsRow.canPrev ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (card.player && card.player.canGoPrevious) card.player.previous() }
            }
            Rectangle {
                width: 28; height: 28; radius: Theme.shapeFull
                color: (mediaControlsRow.canToggle && ctM.containsMouse) ? Theme.primary : Theme.alpha(Theme.primary, mediaControlsRow.canToggle ? 0.25 : 0.12)
                opacity: mediaControlsRow.canToggle ? 1.0 : 0.45
                Accessible.role: Accessible.Button
                Accessible.name: (card.player && card.player.isPlaying) ? "Pause media" : "Play media"
                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                Text {
                    anchors.centerIn: parent
                    readonly property string glyph: (card.player && card.player.isPlaying) ? "pause" : "play"
                    text: Theme.icon(glyph)
                    font.family: Theme.iconFontFor(glyph)
                    font.pixelSize: Theme.iconPx(glyph, Theme.fontSize)
                    color: (mediaControlsRow.canToggle && ctM.containsMouse) ? Theme.on_primary : (mediaControlsRow.canToggle ? Theme.foreground : Theme.outline)
                }
                MouseArea { id: ctM; anchors.fill: parent; enabled: mediaControlsRow.canToggle; hoverEnabled: true; cursorShape: mediaControlsRow.canToggle ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (card.player && card.player.canTogglePlaying) card.player.togglePlaying() }
            }
            Rectangle {
                width: 26; height: 26; radius: Theme.shapeFull
                color: (mediaControlsRow.canNext && cnM.containsMouse) ? Theme.surface_variant : "transparent"
                opacity: mediaControlsRow.canNext ? 1.0 : 0.4
                Accessible.role: Accessible.Button
                Accessible.name: "Next track"
                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("skip-forward")
                    font.family: Theme.iconFontFor("skip-forward")
                    font.pixelSize: Theme.iconPx("skip-forward", Theme.fontSize)
                    color: mediaControlsRow.canNext ? Theme.foreground : Theme.outline
                }
                MouseArea { id: cnM; anchors.fill: parent; enabled: mediaControlsRow.canNext; hoverEnabled: true; cursorShape: mediaControlsRow.canNext ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (card.player && card.player.canGoNext) card.player.next() }
            }
        }
    }

    // Playback progress hairline
    Rectangle {
        visible: card.hasMedia && card.trackLength > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 3
        height: 2
        radius: Theme.shapeFull
        color: Theme.alpha(Theme.foreground, 0.12)

        Rectangle {
            width: card.trackLength > 0
                ? Math.max(0, Math.min(parent.width, parent.width * (card.trackPosition / card.trackLength)))
                : 0
            height: parent.height
            radius: Theme.shapeFull
            color: Theme.primary
            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
        }
    }
}
