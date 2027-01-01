import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import ".."

// Dedicated bar popup for the Media (MPRIS) module:
// Cover art, track/artist/album metadata, interactive seek bar, transport controls,
// and multi-player switcher pills.
PopupBase {
    id: root

    popupName: "mpris"
    popupGravity: Edges.Bottom | Edges.Right
    implicitWidth: 332
    implicitHeight: contentCol.implicitHeight + 28

    mask: Region {
        item: surfaceCard
    }

    readonly property var player: Media.activePlayer
    readonly property bool isPlaying: Media.isPlaying
    property real displayPos: Media.position
    property bool scrubbing: false

    function formatTime(secs) {
        const total = Math.max(0, Math.floor(Number(secs) || 0));
        const m = Math.floor(total / 60);
        const s = total % 60;
        return m + ":" + (s < 10 ? "0" : "") + s;
    }

    Connections {
        target: Media
        function onPositionChanged() {
            if (!root.scrubbing) root.displayPos = Media.position;
        }
        function onActivePlayerChanged() {
            root.displayPos = Media.position;
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.open && root.visible && root.isPlaying && !root.scrubbing && Media.length > 0
        onTriggered: {
            if (root.player) {
                root.displayPos = Math.min(Media.length, root.displayPos + 1);
            }
        }
    }

    onOpenChanged: {
        if (open) root.displayPos = Media.position;
        else root.scrubbing = false;
    }

    Shortcut { sequence: "Space"; enabled: root.open && root.visible; onActivated: Media.togglePlaying() }
    Shortcut { sequence: "Left";  enabled: root.open && root.visible; onActivated: Media.previous() }
    Shortcut { sequence: "Right"; enabled: root.open && root.visible; onActivated: Media.next() }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        origin: Item.TopLeft
        contentHeight: contentCol.implicitHeight
        contentPadding: 14
        clip: true

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: Theme.spaceM

            // Full-width player switcher (shown when 2+ players are active)
            BaseConnectedButtonGroup {
                visible: Media.players.length > 1
                Layout.fillWidth: true
                fillWidth: true
                buttonHeight: 28
                horizontalPadding: Theme.spaceS
                showCheckIcon: false
                options: Media.players.map((p, i) => ({
                    value: i,
                    label: String((p && p.identity) || "Player"),
                    icon: (p && (p.isPlaying || p.playbackState === MprisPlaybackState.Playing)) ? "play" : ""
                }))
                currentValue: Media.players.indexOf(Media.activePlayer)
                onSelected: (v) => {
                    const idx = Number(v);
                    if (idx >= 0 && idx < Media.players.length) Media.selectPlayer(Media.players[idx]);
                }
            }

            // Cover Art + Track Info
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spaceM

                Rectangle {
                    id: coverWrap
                    Layout.preferredWidth: 76
                    Layout.preferredHeight: 76
                    radius: Theme.cardRadius
                    color: Theme.bg2
                    border.width: Theme.strokeThin
                    border.color: Theme.stroke2
                    clip: true

                    Image {
                        id: coverImg
                        property int retryCount: 0
                        property string baseUrl: Media.artUrl
                        onBaseUrlChanged: { retryCount = 0; coverRetryTimer.stop(); }
                        anchors.fill: parent
                        source: baseUrl.length > 0
                            ? (retryCount > 0 ? (baseUrl + (baseUrl.indexOf("?") >= 0 ? "&" : "?") + "_r=" + retryCount) : baseUrl)
                            : ""
                        sourceSize: Qt.size(152, 152)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        visible: status === Image.Ready
                        onStatusChanged: {
                            if (status === Image.Ready) {
                                retryCount = 0;
                                coverRetryTimer.stop();
                            } else if (status === Image.Error && /^https?:\/\//i.test(baseUrl) && retryCount < 2) {
                                coverRetryTimer.interval = retryCount === 0 ? 5000 : 15000;
                                coverRetryTimer.restart();
                            }
                        }
                    }

                    Timer {
                        id: coverRetryTimer
                        repeat: false
                        onTriggered: coverImg.retryCount++
                    }

                    BaseIcon {
                        anchors.centerIn: parent
                        visible: coverImg.status !== Image.Ready
                        icon: "music"
                        size: Theme.sf(28)
                        color: Theme.compoundBrandFg
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: Theme.spaceXS

                    Text {
                        Layout.fillWidth: true
                        text: Media.title.length > 0 ? Media.title : "Nothing playing"
                        elide: Text.ElideRight
                        maximumLineCount: 2
                        wrapMode: Text.Wrap
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        font.weight: Font.DemiBold
                        color: Theme.fg1
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: Media.artist.length > 0
                        text: Media.artist
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.fg3
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: Media.album.length > 0
                        text: Media.album
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        color: Theme.fg4
                    }
                }
            }

            // Progress bar + timestamps (shown when track reports a duration)
            ColumnLayout {
                visible: Media.length > 0
                Layout.fillWidth: true
                spacing: Theme.spaceXS

                Item {
                    id: seekTrack
                    Layout.fillWidth: true
                    implicitHeight: 14

                    readonly property real ratio: Media.length > 0
                        ? Math.max(0, Math.min(1, root.displayPos / Media.length))
                        : 0

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 4
                        radius: Theme.radiusCircular
                        color: Theme.bg6

                        Rectangle {
                            width: Math.round(parent.width * seekTrack.ratio)
                            height: parent.height
                            radius: Theme.radiusCircular
                            color: Theme.compoundBrandBg
                        }
                    }

                    Rectangle {
                        visible: Media.canSeek && (seekMa.containsMouse || root.scrubbing)
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * seekTrack.ratio) - width / 2))
                        width: 10
                        height: 10
                        radius: Theme.radiusCircular
                        color: Theme.compoundBrandBg
                    }

                    MouseArea {
                        id: seekMa
                        anchors.fill: parent
                        hoverEnabled: true
                        preventStealing: true
                        enabled: Media.canSeek && Media.length > 0
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onPressed: (m) => {
                            root.scrubbing = true;
                            const frac = Math.max(0, Math.min(1, m.x / Math.max(1, width)));
                            root.displayPos = frac * Media.length;
                        }
                        onPositionChanged: (m) => {
                            if (!root.scrubbing) return;
                            const frac = Math.max(0, Math.min(1, m.x / Math.max(1, width)));
                            root.displayPos = frac * Media.length;
                        }
                        onReleased: {
                            if (!root.scrubbing) return;
                            root.scrubbing = false;
                            Media.seek(root.displayPos);
                        }
                        onCanceled: root.scrubbing = false
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: root.formatTime(root.displayPos)
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.sf(9)
                        color: Theme.fg3
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.formatTime(Media.length)
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.sf(9)
                        color: Theme.fg3
                    }
                }
            }

            // Unified equal-height recessed playback controls strip
            RowLayout {
                Layout.fillWidth: true

                Item { Layout.fillWidth: true }

                Rectangle {
                    implicitWidth: popupTransportRow.implicitWidth + 4
                    implicitHeight: 38
                    radius: Theme.controlRadius
                    color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.05 : 0.04)

                    Row {
                        id: popupTransportRow
                        anchors.centerIn: parent
                        spacing: 2

                        Rectangle {
                            width: 36
                            height: 34
                            radius: Theme.controlRadius
                            enabled: Media.canGoPrevious
                            opacity: enabled ? 1.0 : 0.32
                            Accessible.role: Accessible.Button
                            Accessible.name: "Previous track"
                            color: mpPrevM.pressed
                                ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.16 : 0.12)
                                : (mpPrevM.containsMouse ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.10 : 0.07) : "transparent")
                            Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                            BaseIcon {
                                anchors.centerIn: parent
                                icon: "skip-back"
                                size: Theme.sf(15)
                                color: mpPrevM.containsMouse ? Theme.fg1 : Theme.fg2
                            }
                            MouseArea {
                                id: mpPrevM
                                anchors.fill: parent
                                enabled: parent.enabled
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Media.previous()
                            }
                        }

                        Rectangle {
                            width: 44
                            height: 34
                            radius: Theme.controlRadius
                            enabled: Media.canTogglePlaying
                            opacity: enabled ? 1.0 : 0.38
                            Accessible.role: Accessible.Button
                            Accessible.name: root.isPlaying ? "Pause" : "Play"
                            color: mpPlayM.pressed
                                ? Theme.brandBgPressed
                                : (mpPlayM.containsMouse ? Theme.brandBgHover : Theme.brandBg)
                            Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                            BaseIcon {
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: root.isPlaying ? 0 : 1
                                icon: root.isPlaying ? "pause" : "play"
                                size: Theme.sf(16)
                                color: Theme.fgOnBrand
                            }
                            MouseArea {
                                id: mpPlayM
                                anchors.fill: parent
                                enabled: parent.enabled
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Media.togglePlaying()
                            }
                        }

                        Rectangle {
                            width: 36
                            height: 34
                            radius: Theme.controlRadius
                            enabled: Media.canGoNext
                            opacity: enabled ? 1.0 : 0.32
                            Accessible.role: Accessible.Button
                            Accessible.name: "Next track"
                            color: mpNextM.pressed
                                ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.16 : 0.12)
                                : (mpNextM.containsMouse ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.10 : 0.07) : "transparent")
                            Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                            BaseIcon {
                                anchors.centerIn: parent
                                icon: "skip-forward"
                                size: Theme.sf(15)
                                color: mpNextM.containsMouse ? Theme.fg1 : Theme.fg2
                            }
                            MouseArea {
                                id: mpNextM
                                anchors.fill: parent
                                enabled: parent.enabled
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Media.next()
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }
            }
        }
    }
}
