import QtQuick
import QtQuick.Layouts
import ".."

// Compact Now Playing card for SettingsPopup (auto-hides when no media player is active).
// Includes cover art, metadata, transport controls and an inset seek bar.
BaseCard {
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
    variant: "filled"
    radius: Theme.cardRadius
    padding: Theme.spaceM
    spacing: Theme.spaceMNudge

    // Cover art + metadata + transport controls
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.spaceM

        Rectangle {
            id: artWrap
            Layout.preferredWidth: 48
            Layout.preferredHeight: 48
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.controlRadius
            color: Theme.bg2
            border.width: Theme.strokeThin
            border.color: Theme.stroke2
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
                sourceSize: Qt.size(96, 96)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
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

            BaseIcon {
                anchors.centerIn: parent
                visible: artImg.status !== Image.Ready
                icon: "music"
                size: Theme.sf(18)
                color: Theme.compoundBrandFg
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: mediaCard.activePlayer ? String(mediaCard.activePlayer.trackTitle || "") : ""
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.weight: Font.DemiBold
                color: Theme.fg1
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
                font.pixelSize: Theme.fontSizeCaption1
                color: Theme.fg3
            }
        }

        // Unified, equal-height recessed transport strip (Prev / Play-Pause / Next)
        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: transportRow.implicitWidth + 4
            implicitHeight: 34
            radius: Theme.controlRadius
            color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.05 : 0.04)

            Row {
                id: transportRow
                anchors.centerIn: parent
                spacing: 2

                readonly property bool canPrev: !!(mediaCard.activePlayer && mediaCard.activePlayer.canGoPrevious)
                readonly property bool canToggle: !!(mediaCard.activePlayer && mediaCard.activePlayer.canTogglePlaying)
                readonly property bool canNext: !!(mediaCard.activePlayer && mediaCard.activePlayer.canGoNext)
                readonly property bool playing: !!(mediaCard.activePlayer && mediaCard.activePlayer.isPlaying)

                Rectangle {
                    id: mediaPrevBtn
                    readonly property bool focusHighlighted: activeFocus && mediaCard.keyboardNavActive
                    width: 28
                    height: 30
                    radius: Theme.controlRadius
                    enabled: transportRow.canPrev
                    opacity: enabled ? 1.0 : 0.32
                    activeFocusOnTab: enabled
                    Accessible.role: Accessible.Button
                    Accessible.name: "Previous track"
                    color: prevMa.pressed
                        ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.16 : 0.12)
                        : (prevMa.containsMouse ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.10 : 0.07) : "transparent")
                    border.width: focusHighlighted ? Theme.strokeThick : 0
                    border.color: focusHighlighted ? Theme.strokeFocus : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                    Keys.onReturnPressed: if (enabled) mediaCard.activePlayer.previous()
                    Keys.onSpacePressed: if (enabled) mediaCard.activePlayer.previous()
                    KeyNavigation.up: mediaCard.upTarget
                    KeyNavigation.right: mediaPlayBtn
                    KeyNavigation.down: mediaCard.downLeftTarget

                    BaseIcon {
                        anchors.centerIn: parent
                        icon: "skip-back"
                        size: Theme.sf(14)
                        color: prevMa.containsMouse ? Theme.fg1 : Theme.fg2
                    }

                    MouseArea {
                        id: prevMa
                        anchors.fill: parent
                        enabled: mediaPrevBtn.enabled
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (mediaCard.activePlayer && mediaCard.activePlayer.canGoPrevious) mediaCard.activePlayer.previous()
                    }
                }

                Rectangle {
                    id: mediaPlayBtn
                    readonly property bool focusHighlighted: activeFocus && mediaCard.keyboardNavActive
                    width: 34
                    height: 30
                    radius: Theme.controlRadius
                    enabled: transportRow.canToggle
                    opacity: enabled ? 1.0 : 0.38
                    activeFocusOnTab: enabled
                    Accessible.role: Accessible.Button
                    Accessible.name: transportRow.playing ? "Pause media" : "Play media"
                    color: playMa.pressed
                        ? Theme.brandBgPressed
                        : (playMa.containsMouse ? Theme.brandBgHover : Theme.brandBg)
                    border.width: focusHighlighted ? Theme.strokeThick : 0
                    border.color: focusHighlighted ? Theme.strokeFocus : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                    Keys.onReturnPressed: if (enabled) mediaCard.activePlayer.togglePlaying()
                    Keys.onSpacePressed: if (enabled) mediaCard.activePlayer.togglePlaying()
                    KeyNavigation.up: mediaCard.upTarget
                    KeyNavigation.left: mediaPrevBtn
                    KeyNavigation.right: mediaNextBtn
                    KeyNavigation.down: mediaCard.downLeftTarget

                    BaseIcon {
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: transportRow.playing ? 0 : 1
                        icon: transportRow.playing ? "pause" : "play"
                        size: Theme.sf(15)
                        color: Theme.fgOnBrand
                    }

                    MouseArea {
                        id: playMa
                        anchors.fill: parent
                        enabled: mediaPlayBtn.enabled
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (mediaCard.activePlayer && mediaCard.activePlayer.canTogglePlaying) mediaCard.activePlayer.togglePlaying()
                    }
                }

                Rectangle {
                    id: mediaNextBtn
                    readonly property bool focusHighlighted: activeFocus && mediaCard.keyboardNavActive
                    width: 28
                    height: 30
                    radius: Theme.controlRadius
                    enabled: transportRow.canNext
                    opacity: enabled ? 1.0 : 0.32
                    activeFocusOnTab: enabled
                    Accessible.role: Accessible.Button
                    Accessible.name: "Next track"
                    color: nextMa.pressed
                        ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.16 : 0.12)
                        : (nextMa.containsMouse ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.10 : 0.07) : "transparent")
                    border.width: focusHighlighted ? Theme.strokeThick : 0
                    border.color: focusHighlighted ? Theme.strokeFocus : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                    Keys.onReturnPressed: if (enabled) mediaCard.activePlayer.next()
                    Keys.onSpacePressed: if (enabled) mediaCard.activePlayer.next()
                    KeyNavigation.up: mediaCard.upTarget
                    KeyNavigation.left: mediaPlayBtn
                    KeyNavigation.down: mediaCard.downRightTarget

                    BaseIcon {
                        anchors.centerIn: parent
                        icon: "skip-forward"
                        size: Theme.sf(14)
                        color: nextMa.containsMouse ? Theme.fg1 : Theme.fg2
                    }

                    MouseArea {
                        id: nextMa
                        anchors.fill: parent
                        enabled: mediaNextBtn.enabled
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (mediaCard.activePlayer && mediaCard.activePlayer.canGoNext) mediaCard.activePlayer.next()
                    }
                }
            }
        }
    }

    // Inset seek bar + elapsed / remaining labels
    RowLayout {
        visible: mediaCard.trackLen > 0
        Layout.fillWidth: true
        spacing: Theme.spaceS

        Text {
            Layout.alignment: Qt.AlignVCenter
            text: mediaCard.fmtTime(mediaCard.displayPos)
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.sf(9)
            color: (mediaCard.scrubbing || seekMouse.containsMouse) ? Theme.fg2 : Theme.fg3
        }

        Item {
            id: progressTrack
            Layout.fillWidth: true
            Layout.preferredHeight: 16
            implicitHeight: 16
            readonly property real ratio: mediaCard.trackLen > 0
                ? Math.max(0, Math.min(1, mediaCard.displayPos / mediaCard.trackLen))
                : 0
            readonly property bool canSeek: !!(mediaCard.activePlayer && mediaCard.activePlayer.canSeek)

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 4
                radius: Theme.radiusCircular
                color: Theme.alpha(Theme.fg1, 0.16)

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.round(parent.width * progressTrack.ratio)
                    radius: parent.radius
                    color: Theme.compoundBrandBg
                }
            }

            Rectangle {
                visible: progressTrack.canSeek && (seekMouse.containsMouse || mediaCard.scrubbing)
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * progressTrack.ratio) - width / 2))
                width: 8
                height: 8
                radius: Theme.radiusCircular
                color: Theme.compoundBrandBg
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
            Layout.alignment: Qt.AlignVCenter
            text: "-" + mediaCard.fmtTime(Math.max(0, mediaCard.trackLen - mediaCard.displayPos))
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.sf(9)
            color: Theme.fg3
        }
    }
}
