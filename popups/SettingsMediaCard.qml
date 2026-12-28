import QtQuick
import QtQuick.Layouts
import ".."

// Compact Now Playing card for SettingsPopup (auto-hides when no media player is active).
// Includes inset rounded seek/progress bar with elapsed & remaining time.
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

    readonly property real trackLen: (mediaCard.activePlayer && Number(mediaCard.activePlayer.length) > 0)
        ? Number(mediaCard.activePlayer.length) : 0
    readonly property real livePos: (mediaCard.activePlayer && Number(mediaCard.activePlayer.position) >= 0)
        ? Number(mediaCard.activePlayer.position) : 0
    property bool scrubbing: false
    property real displayPos: livePos

    onLivePosChanged: {
        if (!scrubbing) displayPos = livePos;
    }

    Timer {
        interval: 1000
        repeat: true
        running: mediaCard.visible && mediaCard.hasMedia && mediaCard.trackLen > 0
            && !!(mediaCard.activePlayer && mediaCard.activePlayer.isPlaying) && !mediaCard.scrubbing
        onTriggered: {
            if (mediaCard.activePlayer && typeof mediaCard.activePlayer.positionChanged === "function") {
                mediaCard.activePlayer.positionChanged();
            }
            const next = Math.min(mediaCard.trackLen, mediaCard.displayPos + 1);
            mediaCard.displayPos = next;
        }
    }

    function fmtTime(sec) {
        const s = Math.max(0, Math.floor(Number(sec) || 0));
        const m = Math.floor(s / 60);
        const r = s % 60;
        return m + ":" + (r < 10 ? "0" : "") + r;
    }

    visible: mediaCard.hasMedia
    implicitHeight: cardCol.implicitHeight + 16
    radius: Theme.cardRadius
    color: Theme.surfaceContainerHigh
    border.width: 1
    border.color: (mediaCard.activePlayer && mediaCard.activePlayer.isPlaying)
        ? Theme.alpha(Theme.primary, 0.55)
        : Theme.outline_variant
    clip: true

    ColumnLayout {
        id: cardCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                id: artWrap
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: Theme.controlRadius
                color: Theme.surface
                border.width: 1
                border.color: Theme.outline_variant
                clip: true

                Image {
                    id: artImg
                    property int retryCount: 0
                    property string baseUrl: (mediaCard.activePlayer && mediaCard.activePlayer.trackArtUrl) ? String(mediaCard.activePlayer.trackArtUrl) : ""
                    onBaseUrlChanged: { retryCount = 0; artRetryTimer.stop(); }
                    anchors.fill: parent
                    source: baseUrl.length > 0
                        ? (retryCount > 0 ? (baseUrl + (baseUrl.indexOf("?") >= 0 ? "&" : "?") + "_r=" + retryCount) : baseUrl)
                        : ""
                    sourceSize: Qt.size(80, 80)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    visible: status === Image.Ready
                    onStatusChanged: {
                        if (status === Image.Ready) {
                            retryCount = 0;
                            artRetryTimer.stop();
                        } else if (status === Image.Error && /^https?:\/\//i.test(baseUrl) && retryCount < 2) {
                            artRetryTimer.interval = retryCount === 0 ? 5000 : 15000;
                            artRetryTimer.restart();
                        }
                    }
                }

                Timer {
                    id: artRetryTimer
                    repeat: false
                    onTriggered: artImg.retryCount++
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

        // Inset rounded progress bar + elapsed / time-remaining labels
        RowLayout {
            visible: mediaCard.trackLen > 0
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: mediaCard.fmtTime(mediaCard.displayPos)
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.sf(9)
                color: Theme.on_surface_variant
            }

            Item {
                id: progressTrack
                Layout.fillWidth: true
                implicitHeight: 12
                readonly property real ratio: mediaCard.trackLen > 0
                    ? Math.max(0, Math.min(1, mediaCard.displayPos / mediaCard.trackLen))
                    : 0
                readonly property bool canSeek: !!(mediaCard.activePlayer && mediaCard.activePlayer.canSeek)

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 4
                    radius: Theme.trackRadius
                    color: Theme.alpha(Theme.outline_variant, 0.75)

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: Math.round(parent.width * progressTrack.ratio)
                        radius: parent.radius
                        color: Theme.primary
                    }
                }

                Rectangle {
                    visible: progressTrack.canSeek && (seekMouse.containsMouse || mediaCard.scrubbing)
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * progressTrack.ratio) - width / 2))
                    width: 10
                    height: 10
                    radius: 0
                    color: Theme.primary
                }

                MouseArea {
                    id: seekMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    enabled: progressTrack.canSeek && mediaCard.trackLen > 0
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onPressed: (m) => {
                        mediaCard.scrubbing = true;
                        const frac = Math.max(0, Math.min(1, m.x / Math.max(1, width)));
                        mediaCard.displayPos = frac * mediaCard.trackLen;
                    }
                    onPositionChanged: (m) => {
                        if (!mediaCard.scrubbing) return;
                        const frac = Math.max(0, Math.min(1, m.x / Math.max(1, width)));
                        mediaCard.displayPos = frac * mediaCard.trackLen;
                    }
                    onReleased: {
                        if (!mediaCard.scrubbing) return;
                        mediaCard.scrubbing = false;
                        if (mediaCard.activePlayer && mediaCard.activePlayer.canSeek) {
                            mediaCard.activePlayer.position = mediaCard.displayPos;
                        }
                    }
                    onCanceled: mediaCard.scrubbing = false
                }
            }

            Text {
                text: "-" + mediaCard.fmtTime(Math.max(0, mediaCard.trackLen - mediaCard.displayPos))
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.sf(9)
                color: Theme.on_surface_variant
            }
        }
    }
}
