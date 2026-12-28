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
            spacing: 12

            // Single-player header (framed Brutalist icon + live status pill)
            RowLayout {
                visible: Media.players.length <= 1
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: Theme.controlRadius
                    color: Theme.alpha(Theme.primary, 0.14)
                    border.width: 1
                    border.color: Theme.alpha(Theme.primary, 0.38)

                    Text {
                        anchors.centerIn: parent
                        text: Theme.icon("󰝚")
                        font.family: Theme.iconFontFor("󰝚")
                        font.pixelSize: Theme.iconPx("󰝚", Theme.sf(13))
                        color: Theme.primary
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: Media.identity.length > 0 ? Media.identity : "Media Player"
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.foreground
                }

                Rectangle {
                    visible: !!root.player
                    Layout.preferredWidth: playStateLbl.implicitWidth + 10
                    Layout.preferredHeight: 18
                    radius: Theme.controlRadius
                    color: root.isPlaying ? Theme.alpha(Theme.primary, 0.16) : Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: root.isPlaying ? Theme.alpha(Theme.primary, 0.5) : Theme.outline_variant

                    Text {
                        id: playStateLbl
                        anchors.centerIn: parent
                        text: root.isPlaying ? "PLAYING" : "PAUSED"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(8)
                        font.bold: true
                        font.letterSpacing: 0.6
                        color: root.isPlaying ? Theme.primary : Theme.on_surface_variant
                    }
                }
            }

            // Full-width player switcher (shown when 2+ players are active)
            Rectangle {
                visible: Media.players.length > 1
                Layout.fillWidth: true
                implicitHeight: 34
                radius: 0
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outline_variant

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 3

                    Repeater {
                        model: Media.players
                        delegate: Rectangle {
                            id: pTab
                            required property var modelData
                            readonly property bool sel: modelData === Media.activePlayer
                            readonly property bool tabPlaying: !!(modelData && (modelData.isPlaying || modelData.playbackState === MprisPlaybackState.Playing))
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 0
                            color: sel ? Theme.primary : (pTabM.containsMouse ? Theme.surfaceContainerHighest : "transparent")
                            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                            Row {
                                anchors.centerIn: parent
                                spacing: 5

                                Rectangle {
                                    visible: pTab.tabPlaying
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 6
                                    height: 6
                                    radius: 0
                                    color: pTab.sel ? Theme.on_primary : Theme.primary
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: String(pTab.modelData && pTab.modelData.identity || "Player")
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    font.bold: pTab.sel
                                    color: pTab.sel ? Theme.on_primary : (pTabM.containsMouse ? Theme.foreground : Theme.on_surface_variant)
                                }
                            }

                            MouseArea {
                                id: pTabM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Media.selectPlayer(pTab.modelData)
                            }
                        }
                    }
                }
            }

            // Cover Art + Track Info
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    id: coverWrap
                    Layout.preferredWidth: 76
                    Layout.preferredHeight: 76
                    radius: 0
                    color: Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: Theme.outline_variant
                    clip: true

                    Image {
                        id: coverImg
                        anchors.fill: parent
                        source: Media.artUrl
                        sourceSize: Qt.size(152, 152)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        visible: status === Image.Ready
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: coverImg.status !== Image.Ready
                        text: Theme.icon("󰎈")
                        font.family: Theme.iconFontFor("󰎈")
                        font.pixelSize: Theme.iconPx("󰎈", Theme.sf(28))
                        color: Theme.primary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 4

                    Text {
                        Layout.fillWidth: true
                        text: Media.title.length > 0 ? Media.title : "Nothing playing"
                        elide: Text.ElideRight
                        maximumLineCount: 2
                        wrapMode: Text.Wrap
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        font.bold: true
                        color: Theme.foreground
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: Media.artist.length > 0
                        text: Media.artist
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.on_surface_variant
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: Media.album.length > 0
                        text: Media.album
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        color: Theme.outline
                    }
                }
            }

            // Progress bar + timestamps (shown when track reports a duration)
            ColumnLayout {
                visible: Media.length > 0
                Layout.fillWidth: true
                spacing: 4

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
                        radius: 0
                        color: Theme.surfaceContainerHigh

                        Rectangle {
                            width: Math.round(parent.width * seekTrack.ratio)
                            height: parent.height
                            radius: 0
                            color: Theme.primary
                        }
                    }

                    Rectangle {
                        visible: Media.canSeek && (seekMa.containsMouse || root.scrubbing)
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * seekTrack.ratio) - width / 2))
                        width: 10
                        height: 10
                        radius: 0
                        color: Theme.primary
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
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        color: Theme.on_surface_variant
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.formatTime(Media.length)
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        color: Theme.on_surface_variant
                    }
                }
            }

            // Playback controls row
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Item { Layout.fillWidth: true }

                IconButton {
                    implicitWidth: 34
                    implicitHeight: 34
                    glyph: "󰒮"
                    accessibleName: "Previous track"
                    enabled: Media.canGoPrevious
                    opacity: enabled ? 1.0 : 0.35
                    onClicked: Media.previous()
                }

                Rectangle {
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 36
                    radius: Theme.controlRadius
                    color: playM.containsMouse ? Qt.lighter(Theme.primary, 1.08) : Theme.primary
                    opacity: Media.canTogglePlaying ? 1.0 : 0.45
                    Accessible.role: Accessible.Button
                    Accessible.name: root.isPlaying ? "Pause" : "Play"

                    Text {
                        anchors.centerIn: parent
                        readonly property string glyphName: root.isPlaying ? "󰏤" : "󰐊"
                        text: Theme.icon(glyphName)
                        font.family: Theme.iconFontFor(glyphName)
                        font.pixelSize: Theme.iconPx(glyphName, Theme.sf(16))
                        color: Theme.on_primary
                    }

                    MouseArea {
                        id: playM
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: Media.canTogglePlaying
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Media.togglePlaying()
                    }
                }

                IconButton {
                    implicitWidth: 34
                    implicitHeight: 34
                    glyph: "󰒭"
                    accessibleName: "Next track"
                    enabled: Media.canGoNext
                    opacity: enabled ? 1.0 : 0.35
                    onClicked: Media.next()
                }

                Item { Layout.fillWidth: true }
            }
        }
    }
}
