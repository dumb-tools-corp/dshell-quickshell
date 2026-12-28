import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes

// Migrated Media Player desktop widget using capability-gated `widgetApi.media`.
// Zero direct Mpris / Quickshell imports.
Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var th: (widgetApi && widgetApi.theme) ? widgetApi.theme : ({
        foreground: "#eaeaea",
        surface: "#18181b",
        surface_variant: "#27272a",
        on_surface_variant: "#a1a1aa",
        primary: "#60a5fa",
        on_primary: "#09090b",
        warning: "#f59e0b",
        on_warning: "#09090b",
        success: "#22c55e",
        outline: "#71717a",
        outline_variant: "#3f3f46",
        fontFamily: "monospace",
        fontSize: 12,
        fontSizeSmall: 11,
        cornerRadius: 4
    })

    readonly property var m: widgetApi ? widgetApi.media : null
    readonly property bool hasPerm: m ? !!m.permitted : false
    readonly property bool hasPlayer: m ? !!m.hasPlayer : false
    readonly property int playerCount: m ? Number(m.playerCount || 0) : 0
    readonly property bool isPlaying: m ? !!m.isPlaying : false
    readonly property string trackTitle: m ? String(m.title || "") : ""
    readonly property string trackArtist: m ? String(m.artist || "") : ""
    readonly property string trackAlbum: m ? String(m.album || "") : ""
    readonly property string trackArtUrl: m ? String(m.artUrl || "") : ""
    readonly property string playerIdentity: m ? String(m.identity || "") : ""
    readonly property real displayPosition: m ? Number(m.position || 0) : 0
    readonly property real trackLength: m ? Number(m.length || 0) : 0
    readonly property bool lengthSupported: m ? !!m.lengthSupported : false
    readonly property bool canGoPrevious: m ? !!m.canGoPrevious : false
    readonly property bool canGoNext: m ? !!m.canGoNext : false

    readonly property bool isCompact: widgetApi ? !!widgetApi.isCompact : false
    readonly property bool showExpandedDetails: widgetApi ? (!!widgetApi.expanded || !!widgetApi.isTall) : false
    readonly property real bodyHeight: widgetApi ? Number(widgetApi.contentHeight || 110) : 110
    readonly property int artSize: showExpandedDetails
        ? Math.max(64, Math.min(104, Math.round(bodyHeight * 0.42)))
        : Math.max(46, Math.min(68, bodyHeight - 24))
    readonly property int radiusCard: th.cardRadius !== undefined
        ? Number(th.cardRadius)
        : Number(th.cornerRadius || 0)
    readonly property int radiusControl: th.controlRadius !== undefined
        ? Number(th.controlRadius)
        : root.radiusCard
    readonly property int radiusPill: root.radiusControl > 0 ? 999 : 0

    // Header badge & multi-player cycle button consumed by ExternalWidgetHost.qml
    readonly property string headerBadgeText: hasPlayer ? (isPlaying ? "●" : "○") : ""
    readonly property color headerBadgeColor: isPlaying ? th.success : th.outline
    readonly property string headerActionText: playerCount > 1 ? ("󰓡 " + playerCount) : ""
    function onHeaderAction() {
        if (m) m.cyclePlayer();
    }

    function syncHydration() {
        if (!widgetApi) return;
        widgetApi.setAsync(true);
        widgetApi.setHasData(hasPlayer && trackTitle.length > 0);
    }

    onWidgetApiChanged: syncHydration()
    onHasPlayerChanged: syncHydration()
    onTrackTitleChanged: syncHydration()

    function formatTime(secs) {
        const s = Math.max(0, Math.floor(Number(secs) || 0));
        const mm = Math.floor(s / 60);
        const rr = s % 60;
        return mm + ":" + String(rr).padStart(2, "0");
    }

    // Permission denied state
    ColumnLayout {
        visible: !root.hasPerm
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text {
            textFormat: Text.StyledText
            text: root.widgetApi ? root.widgetApi.iconLabel("lock", "Media permission disabled") : "Media permission disabled"
            color: root.th.warning
            font.family: root.th.fontFamily
            font.pixelSize: root.th.fontSizeSmall
            font.bold: true
        }
        Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: "Grant 'Media Playback Info' to display now-playing track info and controls."
            color: root.th.on_surface_variant
            font.family: root.th.fontFamily
            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
        }
        Item { Layout.fillHeight: true }
        Rectangle {
            implicitWidth: mPermLbl.implicitWidth + 16
            implicitHeight: 24
            radius: root.radiusControl
            color: root.th.warning
            Text {
                id: mPermLbl
                anchors.centerIn: parent
                text: "Manage Permissions"
                color: root.th.on_warning
                font.family: root.th.fontFamily
                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                font.bold: true
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.widgetApi) root.widgetApi.openPermissions()
            }
        }
    }

    ColumnLayout {
        visible: root.hasPerm
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        // Idle state
        Item {
            visible: !root.hasPlayer
            Layout.fillWidth: true
            Layout.fillHeight: true

            Column {
                anchors.centerIn: parent
                spacing: 4
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.widgetApi ? root.widgetApi.icon("music") : ""
                    color: root.th.outline
                    font.family: root.widgetApi ? root.widgetApi.iconFontFor("music") : root.th.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(26) : 26)
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No media playing"
                    color: root.th.on_surface_variant
                    font.family: root.th.fontFamily
                    font.pixelSize: root.th.fontSizeSmall
                }
            }
        }

        // Active player content
        RowLayout {
            visible: root.hasPlayer
            Layout.fillWidth: true
            Layout.fillHeight: !root.showExpandedDetails
            spacing: 12

            Rectangle {
                id: widgetArtWrap
                readonly property real artRadius: root.radiusCard
                Layout.preferredWidth: root.artSize
                Layout.preferredHeight: root.artSize
                radius: artRadius
                color: root.th.surface_variant
                border.width: artRadius > 0 ? 0 : 1
                border.color: root.th.outline_variant
                clip: true

                Image {
                    id: artImg
                    property int retryCount: 0
                    property string baseUrl: root.trackArtUrl
                    onBaseUrlChanged: { retryCount = 0; artRetryTimer.stop(); }
                    anchors.fill: parent
                    source: baseUrl.length > 0
                        ? (retryCount > 0 ? (baseUrl + (baseUrl.indexOf("?") >= 0 ? "&" : "?") + "_r=" + retryCount) : baseUrl)
                        : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    sourceSize.width: 240
                    sourceSize.height: 240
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

                Shape {
                    id: artMaskShape
                    readonly property real r: Math.max(0, Math.min(widgetArtWrap.artRadius, Math.min(width, height) * 0.5))
                    visible: r > 0.5 && artImg.status === Image.Ready && width > 1 && height > 1
                    anchors.fill: parent
                    antialiasing: true
                    ShapePath {
                        strokeWidth: 0
                        strokeColor: "transparent"
                        fillColor: root.th.surface
                        fillRule: ShapePath.OddEvenFill
                        startX: -0.5; startY: -0.5
                        PathLine { x: widgetArtWrap.width + 0.5; y: -0.5 }
                        PathLine { x: widgetArtWrap.width + 0.5; y: widgetArtWrap.height + 0.5 }
                        PathLine { x: -0.5; y: widgetArtWrap.height + 0.5 }
                        PathLine { x: -0.5; y: -0.5 }
                        PathMove { x: artMaskShape.r; y: 0 }
                        PathLine { x: widgetArtWrap.width - artMaskShape.r; y: 0 }
                        PathArc { x: widgetArtWrap.width; y: artMaskShape.r; radiusX: artMaskShape.r; radiusY: artMaskShape.r; direction: PathArc.Clockwise }
                        PathLine { x: widgetArtWrap.width; y: widgetArtWrap.height - artMaskShape.r }
                        PathArc { x: widgetArtWrap.width - artMaskShape.r; y: widgetArtWrap.height; radiusX: artMaskShape.r; radiusY: artMaskShape.r; direction: PathArc.Clockwise }
                        PathLine { x: artMaskShape.r; y: widgetArtWrap.height }
                        PathArc { x: 0; y: widgetArtWrap.height - artMaskShape.r; radiusX: artMaskShape.r; radiusY: artMaskShape.r; direction: PathArc.Clockwise }
                        PathLine { x: 0; y: artMaskShape.r }
                        PathArc { x: artMaskShape.r; y: 0; radiusX: artMaskShape.r; radiusY: artMaskShape.r; direction: PathArc.Clockwise }
                    }
                }

                Timer {
                    id: artRetryTimer
                    repeat: false
                    onTriggered: artImg.retryCount++
                }

                Text {
                    anchors.centerIn: parent
                    text: {
                        const id = root.playerIdentity.toLowerCase();
                        if (id.indexOf("spotify") !== -1) return "";
                        if (id.indexOf("firefox") !== -1 || id.indexOf("chromium") !== -1 || id.indexOf("brave") !== -1) return "󰖟";
                        return "󰝚";
                    }
                    color: root.th.primary
                    font.family: root.th.fontFamily
                    font.pixelSize: Math.max(20, Math.round(root.artSize * 0.44))
                    visible: artImg.status !== Image.Ready
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 3

                Text {
                    visible: root.showExpandedDetails && root.hasPlayer
                    Layout.fillWidth: true
                    text: (root.playerIdentity || "Player").toUpperCase()
                    elide: Text.ElideRight
                    color: root.th.primary
                    font.family: root.th.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                    font.bold: true
                    font.letterSpacing: 0.6
                }

                Text {
                    Layout.fillWidth: true
                    text: root.trackTitle || "Unknown Track"
                    elide: Text.ElideRight
                    maximumLineCount: root.showExpandedDetails ? 2 : 1
                    wrapMode: root.showExpandedDetails ? Text.Wrap : Text.NoWrap
                    color: root.th.foreground
                    font.family: root.th.fontFamily
                    font.pixelSize: root.isCompact ? root.th.fontSizeSmall : root.th.fontSize
                    font.bold: true
                }

                Text {
                    Layout.fillWidth: true
                    text: root.trackArtist || "Unknown Artist"
                    elide: Text.ElideRight
                    color: root.th.on_surface_variant
                    font.family: root.th.fontFamily
                    font.pixelSize: root.th.fontSizeSmall
                }

                Text {
                    visible: root.showExpandedDetails && root.trackAlbum.length > 0
                    Layout.fillWidth: true
                    text: root.trackAlbum
                    elide: Text.ElideRight
                    color: root.th.outline
                    font.family: root.th.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    visible: !root.showExpandedDetails
                    spacing: 10

                    Rectangle {
                        width: 24; height: 24; radius: root.radiusControl
                        color: cPrevMouse.containsMouse ? root.th.surface_variant : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: root.widgetApi ? root.widgetApi.icon("skip-back") : "<<"
                            font.family: root.widgetApi ? root.widgetApi.iconFontFor("skip-back") : root.th.fontFamily; font.pixelSize: (root.widgetApi ? root.widgetApi.sf(14) : 14)
                            color: root.canGoPrevious ? root.th.foreground : root.th.outline
                        }
                        MouseArea {
                            id: cPrevMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.m) root.m.previous()
                        }
                    }

                    Rectangle {
                        width: 28; height: 28; radius: root.radiusPill
                        color: cPlayMouse.containsMouse ? root.th.primary : root.th.surface_variant
                        border.width: 1; border.color: root.th.outline
                        Text {
                            anchors.centerIn: parent
                            text: root.widgetApi ? root.widgetApi.icon(root.isPlaying ? "pause" : "play") : (root.isPlaying ? "||" : ">")
                            font.family: root.widgetApi ? root.widgetApi.iconFontFor(root.isPlaying ? "pause" : "play") : root.th.fontFamily; font.pixelSize: (root.widgetApi ? root.widgetApi.sf(14) : 14)
                            color: cPlayMouse.containsMouse ? root.th.on_primary : root.th.foreground
                        }
                        MouseArea {
                            id: cPlayMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.m) root.m.togglePlaying()
                        }
                    }

                    Rectangle {
                        width: 24; height: 24; radius: root.radiusControl
                        color: cNextMouse.containsMouse ? root.th.surface_variant : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: root.widgetApi ? root.widgetApi.icon("skip-forward") : ">>"
                            font.family: root.widgetApi ? root.widgetApi.iconFontFor("skip-forward") : root.th.fontFamily; font.pixelSize: (root.widgetApi ? root.widgetApi.sf(14) : 14)
                            color: root.canGoNext ? root.th.foreground : root.th.outline
                        }
                        MouseArea {
                            id: cNextMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.m) root.m.next()
                        }
                    }
                }
            }
        }

        // Expanded progress bar + large transport controls
        ColumnLayout {
            visible: root.hasPlayer && root.showExpandedDetails
            Layout.fillWidth: true
            spacing: 6

            ColumnLayout {
                visible: root.hasPlayer && root.lengthSupported && root.trackLength > 0
                Layout.fillWidth: true
                spacing: 3

                Rectangle {
                    Layout.fillWidth: true
                    height: 5
                    radius: root.radiusPill
                    color: root.th.surface_variant

                    Rectangle {
                        width: root.trackLength > 0
                            ? Math.max(0, Math.min(parent.width, parent.width * (root.displayPosition / root.trackLength)))
                            : 0
                        height: parent.height
                        radius: root.radiusPill
                        color: root.th.primary
                        Behavior on width { NumberAnimation { duration: 150 } }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: root.formatTime(root.displayPosition)
                        color: root.th.outline
                        font.family: root.th.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.formatTime(root.trackLength)
                        color: root.th.outline
                        font.family: root.th.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    }
                }
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 22

                Rectangle {
                    width: 34; height: 34; radius: root.radiusControl
                    color: ePrevMouse.containsMouse ? root.th.surface_variant : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: root.widgetApi ? root.widgetApi.icon("skip-back") : "<<"
                        font.family: root.widgetApi ? root.widgetApi.iconFontFor("skip-back") : root.th.fontFamily; font.pixelSize: (root.widgetApi ? root.widgetApi.sf(19) : 19)
                        color: root.canGoPrevious ? root.th.foreground : root.th.outline
                    }
                    MouseArea {
                        id: ePrevMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.m) root.m.previous()
                    }
                }

                Rectangle {
                    width: 42; height: 42; radius: root.radiusPill
                    color: ePlayMouse.containsMouse ? root.th.primary : root.th.surface_variant
                    border.width: 1; border.color: root.th.primary
                    Text {
                        anchors.centerIn: parent
                        text: root.widgetApi ? root.widgetApi.icon(root.isPlaying ? "pause" : "play") : (root.isPlaying ? "||" : ">")
                        font.family: root.widgetApi ? root.widgetApi.iconFontFor(root.isPlaying ? "pause" : "play") : root.th.fontFamily; font.pixelSize: (root.widgetApi ? root.widgetApi.sf(20) : 20)
                        color: ePlayMouse.containsMouse ? root.th.on_primary : root.th.foreground
                    }
                    MouseArea {
                        id: ePlayMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.m) root.m.togglePlaying()
                    }
                }

                Rectangle {
                    width: 34; height: 34; radius: root.radiusControl
                    color: eNextMouse.containsMouse ? root.th.surface_variant : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: root.widgetApi ? root.widgetApi.icon("skip-forward") : ">>"
                        font.family: root.widgetApi ? root.widgetApi.iconFontFor("skip-forward") : root.th.fontFamily; font.pixelSize: (root.widgetApi ? root.widgetApi.sf(19) : 19)
                        color: root.canGoNext ? root.th.foreground : root.th.outline
                    }
                    MouseArea {
                        id: eNextMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.m) root.m.next()
                    }
                }
            }
        }
    }
}
