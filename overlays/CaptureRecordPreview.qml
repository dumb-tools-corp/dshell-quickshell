import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."

// Left column of CaptureRecordModal: live ScreencopyView screen preview
// (with automatic grim snapshot fallback), monitor & region selector chips,
// and output folder shortcut.
ColumnLayout {
    id: previewCol

    property bool open: false
    property var targetScreen: null
    property var previewScreen: null
    property var customRegion: null
    property color surfaceMaskColor: Theme.surfaceContainer

    readonly property bool isDefaultMonitor: {
        const def = targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        if (!def || !previewScreen) return true;
        return String(def.name || "") === String(previewScreen.name || "");
    }

    readonly property string _runtimeDir: {
        const xdg = String(Quickshell.env("XDG_RUNTIME_DIR") || "").trim();
        if (xdg.length > 0) return xdg;
        const home = String(Quickshell.env("HOME") || "").trim();
        return home.length > 0 ? (home + "/.local/state/quickshell") : "";
    }
    readonly property string _fallbackShotPath: _runtimeDir.length > 0 ? (_runtimeDir + "/qs_rec_preview.png") : ""
    property int _fallbackSeq: 0
    property bool _liveHasContent: !!(previewLoader.item && previewLoader.item.hasContent)

    function _requestFallbackSnap() {
        if (!previewCol.open || !previewCol.previewScreen || !previewCol._fallbackShotPath) return;
        if (previewCol._liveHasContent || fallbackSnapProc.running) return;
        const mon = String(previewCol.previewScreen.name || "");
        fallbackSnapProc.command = [
            "sh", "-c",
            "mkdir -m 700 -p -- \"$3\" && " +
            (mon.length > 0 ? "grim -o \"$2\" -s 0.4 -- \"$1.tmp\"" : "grim -s 0.4 -- \"$1.tmp\"") +
            " && mv -f -- \"$1.tmp\" \"$1\" && echo OK || rm -f -- \"$1.tmp\"",
            "_", previewCol._fallbackShotPath, mon, previewCol._runtimeDir
        ];
        fallbackSnapProc.running = true;
    }

    onOpenChanged: {
        if (open) {
            fallbackRetryTimer.restart();
        } else {
            fallbackRetryTimer.stop();
            previewCol._fallbackSeq = 0;
            if (previewCol._fallbackShotPath.length > 0) {
                Quickshell.execDetached(["rm", "-f", "--", previewCol._fallbackShotPath]);
            }
        }
    }

    onPreviewScreenChanged: {
        if (open && !previewCol._liveHasContent) fallbackRetryTimer.restart();
    }

    Component.onCompleted: {
        if (open) fallbackRetryTimer.restart();
    }

    Component.onDestruction: {
        fallbackRetryTimer.stop();
        if (previewCol._fallbackShotPath.length > 0) {
            Quickshell.execDetached(["rm", "-f", "--", previewCol._fallbackShotPath]);
        }
    }

    Timer {
        id: fallbackRetryTimer
        interval: 350
        repeat: false
        onTriggered: previewCol._requestFallbackSnap()
    }

    Process {
        id: fallbackSnapProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (previewCol.open && String(text || "").indexOf("OK") !== -1) {
                    previewCol._fallbackSeq++;
                }
            }
        }
    }

    spacing: 12

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: "CAPTURE SOURCE"
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.weight: Font.DemiBold
            font.letterSpacing: 0.7
        }

        Item { Layout.fillWidth: true }

        Text {
            text: "Press R for region"
            color: Theme.alpha(Theme.on_surface_variant, 0.75)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(9)
        }
    }

    // Live Aspect-Fitted Screen Preview
    Rectangle {
        id: previewBox
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: Theme.cardRadius
        color: Theme.background
        border.width: 1
        border.color: Theme.alpha(Theme.outline_variant, 0.5)
        clip: true

        readonly property real innerW: Math.max(1, previewBox.width - 6)
        readonly property real innerH: Math.max(1, previewBox.height - 6)
        readonly property real screenW: (previewCol.previewScreen && previewCol.previewScreen.width > 0) ? previewCol.previewScreen.width : 16
        readonly property real screenH: (previewCol.previewScreen && previewCol.previewScreen.height > 0) ? previewCol.previewScreen.height : 9
        readonly property real fitScale: Math.min(innerW / screenW, innerH / screenH)
        readonly property real contentW: Math.max(1, Math.round(screenW * fitScale))
        readonly property real contentH: Math.max(1, Math.round(screenH * fitScale))

        // Aspect-fitted viewport matching the selected monitor's exact geometry
        Item {
            id: previewStage
            anchors.centerIn: parent
            width: previewBox.contentW
            height: previewBox.contentH

            Image {
                id: fallbackImg
                anchors.fill: parent
                visible: !previewCol._liveHasContent && status === Image.Ready
                source: (!previewCol._liveHasContent && previewCol._fallbackSeq > 0 && previewCol._fallbackShotPath.length > 0)
                    ? ("file://" + previewCol._fallbackShotPath + "?s=" + previewCol._fallbackSeq)
                    : ""
                sourceSize: Qt.size(Math.max(1, Math.round(previewBox.contentW)), Math.max(1, Math.round(previewBox.contentH)))
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
                smooth: true
            }

            Loader {
                id: previewLoader
                anchors.fill: parent
                active: previewCol.open && !!previewCol.previewScreen && previewBox.contentW > 16 && previewBox.contentH > 16
                sourceComponent: ScreencopyView {
                    anchors.fill: parent
                    captureSource: previewCol.previewScreen
                    live: previewCol.open
                    paintCursor: true
                    constraintSize: Qt.size(Math.max(1, Math.round(previewBox.contentW)), Math.max(1, Math.round(previewBox.contentH)))
                }
            }

            // Visual region highlight overlay aligned to the exact aspect-fitted monitor preview
            Item {
                visible: !!previewCol.customRegion && !!previewCol.previewScreen && previewCol.customRegion.monName === previewCol.previewScreen.name
                anchors.fill: parent
                readonly property real mw: (previewCol.customRegion && previewCol.customRegion.monW > 0) ? previewCol.customRegion.monW : 1
                readonly property real mh: (previewCol.customRegion && previewCol.customRegion.monH > 0) ? previewCol.customRegion.monH : 1
                readonly property real rx: previewCol.customRegion ? (previewCol.customRegion.x / mw) * width : 0
                readonly property real ry: previewCol.customRegion ? (previewCol.customRegion.y / mh) * height : 0
                readonly property real rw: previewCol.customRegion ? (previewCol.customRegion.w / mw) * width : 0
                readonly property real rh: previewCol.customRegion ? (previewCol.customRegion.h / mh) * height : 0

                Rectangle {
                    x: parent.rx
                    y: parent.ry
                    width: parent.rw
                    height: parent.rh
                    radius: Theme.controlRadius
                    color: Theme.alpha(Theme.error, 0.16)
                    border.width: 2
                    border.color: Theme.error
                }
            }
        }

        // Fallback label when screen preview isn't ready
        Text {
            visible: !previewCol.previewScreen || (!previewCol._liveHasContent && fallbackImg.status !== Image.Ready)
            anchors.centerIn: parent
            text: previewCol.previewScreen ? "Loading display preview…" : "No display preview available"
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }

        // Corner Live badge (M3 pill)
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 10
            width: liveBadgeRow.implicitWidth + 16
            height: 24
            radius: Theme.windowRounding
            color: Theme.alpha(Theme.surfaceContainer, 0.92)
            border.width: 1
            border.color: Theme.alpha(Theme.outline_variant, 0.5)
            Row {
                id: liveBadgeRow
                anchors.centerIn: parent
                spacing: 6
                Rectangle {
                    width: 6
                    height: 6
                    radius: Theme.windowRounding
                    color: Theme.success
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: previewCol.isDefaultMonitor
                        ? "Default Monitor"
                        : (previewCol.previewScreen ? previewCol.previewScreen.name : "Live")
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    font.weight: Font.DemiBold
                }
            }
        }
    }
}
