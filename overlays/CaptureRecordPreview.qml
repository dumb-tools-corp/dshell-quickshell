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
    property var previewScreen: null
    property var customRegion: null

    signal monitorSelected(string monName)
    signal pickRegionRequested()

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

    spacing: 10

    Text {
        text: "CAPTURE SOURCE"
        color: Theme.on_surface_variant
        font.family: Theme.fontFamily
        font.pixelSize: Theme.sf(10)
        font.bold: true
        font.letterSpacing: 0.6
    }

    // Live 16:9 Screen Preview
    Rectangle {
        id: previewBox
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: Config.cornerRadius
        color: Theme.background
        border.width: 1
        border.color: Theme.outline_variant
        clip: true

        readonly property real innerW: Math.max(1, previewBox.width - 4)
        readonly property real innerH: Math.max(1, previewBox.height - 4)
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
                    color: Theme.alpha(Theme.error, 0.14)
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

        // Corner Live badge
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 8
            width: liveBadgeRow.implicitWidth + 12
            height: 20
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.surface, 0.88)
            border.width: 1
            border.color: Theme.outline_variant
            Row {
                id: liveBadgeRow
                anchors.centerIn: parent
                spacing: 5
                Rectangle {
                    width: 6
                    height: 6
                    radius: 3
                    color: Theme.success
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: previewCol.previewScreen ? previewCol.previewScreen.name : "Live"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    font.bold: true
                }
            }
        }
    }

    // Monitor + Region Selector Chips
    Flow {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: Quickshell.screens
            delegate: Rectangle {
                id: monBtn
                required property var modelData
                readonly property string monName: String(modelData && modelData.name || "")
                readonly property bool sel: !previewCol.customRegion && previewCol.previewScreen && previewCol.previewScreen.name === monName
                width: monLbl.implicitWidth + 16
                height: 28
                radius: Config.cornerRadius
                activeFocusOnTab: true
                color: sel ? Theme.primary : ((monM.containsMouse || activeFocus) ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
                border.width: activeFocus ? 2 : 1
                border.color: activeFocus ? Theme.foreground : (sel ? Theme.primary : Theme.outline_variant)
                Accessible.role: Accessible.RadioButton
                Accessible.name: "Record display " + monName
                Keys.onReturnPressed: (ev) => { previewCol.monitorSelected(monBtn.monName); ev.accepted = true; }
                Keys.onSpacePressed: (ev) => { previewCol.monitorSelected(monBtn.monName); ev.accepted = true; }
                Text {
                    id: monLbl
                    anchors.centerIn: parent
                    text: "󰍹 " + monBtn.monName
                    color: monBtn.sel ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                    font.bold: monBtn.sel
                }
                MouseArea {
                    id: monM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: previewCol.monitorSelected(monBtn.monName)
                }
            }
        }

        Rectangle {
            readonly property bool sel: !!previewCol.customRegion
            width: regLbl.implicitWidth + 16
            height: 28
            radius: Config.cornerRadius
            activeFocusOnTab: true
            color: sel ? Theme.primary : ((regM.containsMouse || activeFocus) ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.5))
            border.width: activeFocus ? 2 : 1
            border.color: activeFocus ? Theme.foreground : (sel ? Theme.primary : Theme.outline_variant)
            Accessible.role: Accessible.Button
            Accessible.name: "Select custom recording region"
            Keys.onReturnPressed: (ev) => { previewCol.pickRegionRequested(); ev.accepted = true; }
            Keys.onSpacePressed: (ev) => { previewCol.pickRegionRequested(); ev.accepted = true; }
            Text {
                id: regLbl
                anchors.centerIn: parent
                text: previewCol.customRegion ? ("󰩬 Region (" + previewCol.customRegion.w + "×" + previewCol.customRegion.h + ")") : "󰩬 Select Region…"
                color: parent.sel ? Theme.on_primary : Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                font.bold: parent.sel
            }
            MouseArea {
                id: regM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: previewCol.pickRegionRequested()
            }
        }
    }

    // Output Folder Row
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Text {
            text: Theme.icon("󰉋")
            color: Theme.primary
            font.family: Theme.iconFontFor("󰉋")
            font.pixelSize: Theme.sf(12)
        }
        Text {
            Layout.fillWidth: true
            text: "Saves to " + Config.tildePath(Config.recordingSaveDir)
            elide: Text.ElideMiddle
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
        }
        Rectangle {
            width: openDirLbl.implicitWidth + 12
            height: 22
            radius: Config.cornerRadius
            color: openDirM.containsMouse ? Theme.surface_variant : "transparent"
            border.width: 1
            border.color: Theme.outline_variant
            Text {
                id: openDirLbl
                anchors.centerIn: parent
                text: "Open"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
            }
            MouseArea {
                id: openDirM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const p = Config.expandHome(Config.recordingSaveDir);
                    Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\"; if command -v nautilus >/dev/null 2>&1; then exec nautilus \"$1\"; else exec xdg-open \"$1\"; fi", "_", p]);
                }
            }
        }
    }
}
