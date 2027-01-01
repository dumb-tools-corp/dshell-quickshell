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
        cornerRadius: 0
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
    readonly property int radiusPill: root.radiusControl

    // Header badge & multi-player cycle button consumed by ExternalWidgetHost.qml
    readonly property string headerBadgeText: hasPlayer ? (isPlaying ? "●" : "○") : ""
    readonly property color headerBadgeColor: isPlaying ? th.success : th.outline
    readonly property string headerActionText: playerCount > 1 ? ("Switch player (" + playerCount + ")") : ""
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

    function artFallbackIcon() {
        const id = root.playerIdentity.toLowerCase();
        if (id.indexOf("firefox") !== -1 || id.indexOf("chromium") !== -1 || id.indexOf("brave") !== -1) return "globe";
        return "music";
    }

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

        RowLayout {
            spacing: 4
            Text {
                text: root.widgetApi ? root.widgetApi.icon("lock") : ""
                color: root.th.warning
                font.family: root.widgetApi ? root.widgetApi.iconFontFor("lock") : root.th.fontFamily
                font.pixelSize: root.th.fontSizeSmall
            }
            Text {
                text: "Media permission disabled"
                color: root.th.warning
                font.family: root.th.fontFamily
                font.pixelSize: root.th.fontSizeSmall
                font.bold: true
            }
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
                    cache: true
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
                    text: root.widgetApi ? root.widgetApi.icon(root.artFallbackIcon()) : ""
                    color: root.th.primary
                    font.family: root.widgetApi ? root.widgetApi.iconFontFor(root.artFallbackIcon()) : root.th.fontFamily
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

                // Compact unified equal-height recessed transport strip
                Rectangle {
                    visible: !root.showExpandedDetails
                    implicitWidth: compactTransportRow.implicitWidth + 4
                    implicitHeight: 32
                    radius: root.radiusControl
                    color: Qt.rgba(root.th.foreground.r, root.th.foreground.g, root.th.foreground.b, 0.06)

                    Row {
                        id: compactTransportRow
                        anchors.centerIn: parent
                        spacing: 2

                        Rectangle {
                            width: 28; height: 28; radius: root.radiusControl
                            opacity: root.canGoPrevious ? 1.0 : 0.34
                            color: cPrevMouse.pressed
                                ? Qt.rgba(root.th.foreground.r, root.th.foreground.g, root.th.foreground.b, 0.16)
                                : (cPrevMouse.containsMouse ? Qt.rgba(root.th.foreground.r, root.th.foreground.g, root.th.foreground.b, 0.10) : "transparent")
                            Behavior on color { ColorAnimation { duration: 75 } }
                            Text {
                                anchors.centerIn: parent
                                text: root.widgetApi ? root.widgetApi.icon("skip-back") : "<<"
                                font.family: root.widgetApi ? root.widgetApi.iconFontFor("skip-back") : root.th.fontFamily
                                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(14) : 14)
                                color: cPrevMouse.containsMouse ? root.th.foreground : root.th.on_surface_variant
                            }
                            MouseArea {
                                id: cPrevMouse; anchors.fill: parent; enabled: root.canGoPrevious; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.m) root.m.previous()
                            }
                        }

                        Rectangle {
                            width: 34; height: 28; radius: root.radiusControl
                            color: cPlayMouse.pressed
                                ? Qt.darker(root.th.primary, 1.15)
                                : (cPlayMouse.containsMouse ? Qt.lighter(root.th.primary, 1.08) : root.th.primary)
                            Behavior on color { ColorAnimation { duration: 75 } }
                            Text {
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: root.isPlaying ? 0 : 1
                                text: root.widgetApi ? root.widgetApi.icon(root.isPlaying ? "pause" : "play") : (root.isPlaying ? "||" : ">")
                                font.family: root.widgetApi ? root.widgetApi.iconFontFor(root.isPlaying ? "pause" : "play") : root.th.fontFamily
                                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(14) : 14)
                                color: root.th.on_primary
                            }
                            MouseArea {
                                id: cPlayMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.m) root.m.togglePlaying()
                            }
                        }

                        Rectangle {
                            width: 28; height: 28; radius: root.radiusControl
                            opacity: root.canGoNext ? 1.0 : 0.34
                            color: cNextMouse.pressed
                                ? Qt.rgba(root.th.foreground.r, root.th.foreground.g, root.th.foreground.b, 0.16)
                                : (cNextMouse.containsMouse ? Qt.rgba(root.th.foreground.r, root.th.foreground.g, root.th.foreground.b, 0.10) : "transparent")
                            Behavior on color { ColorAnimation { duration: 75 } }
                            Text {
                                anchors.centerIn: parent
                                text: root.widgetApi ? root.widgetApi.icon("skip-forward") : ">>"
                                font.family: root.widgetApi ? root.widgetApi.iconFontFor("skip-forward") : root.th.fontFamily
                                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(14) : 14)
                                color: cNextMouse.containsMouse ? root.th.foreground : root.th.on_surface_variant
                            }
                            MouseArea {
                                id: cNextMouse; anchors.fill: parent; enabled: root.canGoNext; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.m) root.m.next()
                            }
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

            // Expanded unified equal-height recessed transport strip
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: expandedTransportRow.implicitWidth + 6
                implicitHeight: 40
                radius: root.radiusControl
                color: Qt.rgba(root.th.foreground.r, root.th.foreground.g, root.th.foreground.b, 0.06)

                Row {
                    id: expandedTransportRow
                    anchors.centerIn: parent
                    spacing: 2

                    Rectangle {
                        width: 38; height: 34; radius: root.radiusControl
                        opacity: root.canGoPrevious ? 1.0 : 0.34
                        color: ePrevMouse.pressed
                            ? Qt.rgba(root.th.foreground.r, root.th.foreground.g, root.th.foreground.b, 0.16)
                            : (ePrevMouse.containsMouse ? Qt.rgba(root.th.foreground.r, root.th.foreground.g, root.th.foreground.b, 0.10) : "transparent")
                        Behavior on color { ColorAnimation { duration: 75 } }
                        Text {
                            anchors.centerIn: parent
                            text: root.widgetApi ? root.widgetApi.icon("skip-back") : "<<"
                            font.family: root.widgetApi ? root.widgetApi.iconFontFor("skip-back") : root.th.fontFamily
                            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(16) : 16)
                            color: ePrevMouse.containsMouse ? root.th.foreground : root.th.on_surface_variant
                        }
                        MouseArea {
                            id: ePrevMouse; anchors.fill: parent; enabled: root.canGoPrevious; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.m) root.m.previous()
                        }
                    }

                    Rectangle {
                        width: 46; height: 34; radius: root.radiusControl
                        color: ePlayMouse.pressed
                            ? Qt.darker(root.th.primary, 1.15)
                            : (ePlayMouse.containsMouse ? Qt.lighter(root.th.primary, 1.08) : root.th.primary)
                        Behavior on color { ColorAnimation { duration: 75 } }
                        Text {
                            anchors.centerIn: parent
                            anchors.horizontalCenterOffset: root.isPlaying ? 0 : 1
                            text: root.widgetApi ? root.widgetApi.icon(root.isPlaying ? "pause" : "play") : (root.isPlaying ? "||" : ">")
                            font.family: root.widgetApi ? root.widgetApi.iconFontFor(root.isPlaying ? "pause" : "play") : root.th.fontFamily
                            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(17) : 17)
                            color: root.th.on_primary
                        }
                        MouseArea {
                            id: ePlayMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.m) root.m.togglePlaying()
                        }
                    }

                    Rectangle {
                        width: 38; height: 34; radius: root.radiusControl
                        opacity: root.canGoNext ? 1.0 : 0.34
                        color: eNextMouse.pressed
                            ? Qt.rgba(root.th.foreground.r, root.th.foreground.g, root.th.foreground.b, 0.16)
                            : (eNextMouse.containsMouse ? Qt.rgba(root.th.foreground.r, root.th.foreground.g, root.th.foreground.b, 0.10) : "transparent")
                        Behavior on color { ColorAnimation { duration: 75 } }
                        Text {
                            anchors.centerIn: parent
                            text: root.widgetApi ? root.widgetApi.icon("skip-forward") : ">>"
                            font.family: root.widgetApi ? root.widgetApi.iconFontFor("skip-forward") : root.th.fontFamily
                            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(16) : 16)
                            color: eNextMouse.containsMouse ? root.th.foreground : root.th.on_surface_variant
                        }
                        MouseArea {
                            id: eNextMouse; anchors.fill: parent; enabled: root.canGoNext; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.m) root.m.next()
                        }
                    }
                }
            }
        }
    }
}
