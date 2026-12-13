import QtQuick
import Quickshell
import ".."

// Contextual "Now Active" Pill cluster in the Bar.
// Ordered left-to-right by priority & role:
//   1. Live Capture & Privacy cluster (Recording countdown/active, Scroll capture, Camera, Mic, Screen share)
//   2. Session Mode & Timer cluster (Focus/Present/Night mode, Pomodoro/QuickTimer)
//   3. System Status cluster (Shell Health alerts, In-shell updates)
Row {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.alpha(Theme.foreground, 0.08)
    property bool textHalo: false
    property color haloColor: "transparent"

    readonly property bool privacyActive: ShellState.micInUse || !!ShellState.cameraInUse || !!ShellState.screenShareActive
    readonly property int pillH: Math.max(18, Theme.barHeight - 4)

    spacing: 4
    visible: Config.showActivityPill && (ShellState.hasActivity || !!ShellState.cameraInUse || !!ShellState.screenShareActive || ShellHealth.updatesInstalling || ShellHealth.hasAlert)
    height: Theme.barHeight

    // 1a. Pre-Record Countdown Pill
    Rectangle {
        visible: ShellState.recordCountdownActive && !ShellState.recording
        anchors.verticalCenter: parent.verticalCenter
        width: recCdRow.implicitWidth + 14
        height: root.pillH
        radius: Theme.moduleRadius
        color: recCdM.containsMouse ? Theme.alpha(Theme.warning, 0.24) : Theme.alpha(Theme.warning, 0.14)
        border.width: 1
        border.color: Theme.alpha(Theme.warning, 0.45)

        Row {
            id: recCdRow
            anchors.centerIn: parent
            spacing: 5

            Rectangle {
                width: 6; height: 6; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.error
                SequentialAnimation on opacity {
                    running: root.visible && !ShellState.screenLocked && ShellState.recordCountdownActive && !ShellState.recording
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.2; duration: 350 }
                    NumberAnimation { to: 1.0; duration: 350 }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "REC in " + ShellState.recordCountdownRemaining + "s"
                color: Theme.warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
            }
        }

        MouseArea {
            id: recCdM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (ShellState.recordCountdownActive) ShellState.cancelRecordCountdownRequested()
        }
    }

    // 1b. Active Screen Recording Pill
    Rectangle {
        visible: ShellState.recording
        anchors.verticalCenter: parent.verticalCenter
        width: recRow.implicitWidth + 14
        height: root.pillH
        radius: Theme.moduleRadius
        color: recM.containsMouse ? Theme.alpha(Theme.error, 0.26) : Theme.alpha(Theme.error, 0.15)
        border.width: 1
        border.color: Theme.alpha(Theme.error, 0.5)

        Row {
            id: recRow
            anchors.centerIn: parent
            spacing: 5

            Rectangle {
                width: 6; height: 6; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.error
                SequentialAnimation on opacity {
                    running: root.visible && !ShellState.screenLocked && ShellState.recording
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.2; duration: 550 }
                    NumberAnimation { to: 1.0; duration: 550 }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "REC " + ShellState.formatMMSS(ShellState.recordingSeconds)
                color: Theme.error
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
            }
        }

        MouseArea {
            id: recM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (ShellState.recording) ShellState.stopRecordingRequested()
        }
    }

    // 1c. Active Scrolling Screenshot Pill
    Rectangle {
        visible: ShellState.scrollCapturing
        anchors.verticalCenter: parent.verticalCenter
        width: scrRow.implicitWidth + 14
        height: root.pillH
        radius: Theme.moduleRadius
        color: scrM.containsMouse ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.primary, 0.12)
        border.width: 1
        border.color: Theme.alpha(Theme.primary, 0.35)

        Row {
            id: scrRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Theme.icon("󰹑")
                color: Theme.primary
                font.family: Theme.iconFontFor("󰹑")
                font.pixelSize: Theme.fontSizeSmall
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Scroll " + ShellState.scrollFrames + "f"
                color: root.fgColor
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
            }
        }

        MouseArea {
            id: scrM
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: (m) => {
                if (m.button === Qt.RightButton) ShellState.cancelScrollRequested();
                else ShellState.finishScrollRequested();
            }
        }
    }

    // 1d. Unified Live Privacy Capsule (Camera · Microphone · Screen Share)
    Rectangle {
        id: privacyCapsule
        visible: root.privacyActive
        anchors.verticalCenter: parent.verticalCenter
        width: privacyRow.implicitWidth + 8
        height: root.pillH
        radius: Theme.moduleRadius
        color: Theme.alpha(!!ShellState.cameraInUse ? Theme.error : Theme.warning, 0.12)
        border.width: 1
        border.color: Theme.alpha(!!ShellState.cameraInUse ? Theme.error : Theme.warning, 0.38)

        Row {
            id: privacyRow
            anchors.centerIn: parent
            spacing: 2

            // Camera Privacy Indicator
            Rectangle {
                id: camPill
                visible: !!ShellState.cameraInUse
                anchors.verticalCenter: parent.verticalCenter
                width: camRow.implicitWidth + 8
                height: root.pillH - 2
                radius: Math.max(0, Theme.moduleRadius - 1)
                color: camHover.hovered ? root.hoverColor : "transparent"
                Accessible.role: Accessible.Indicator
                Accessible.name: camPill.tooltipText

                readonly property string tooltipText: {
                    const apps = Array.isArray(ShellState.cameraApps) ? ShellState.cameraApps : [];
                    return apps.length > 0 ? ("Camera in use: " + apps.join(", ")) : "Camera in use";
                }
                readonly property bool isHovered: camHover.hovered && (!root.parentBar || root.parentBar.pointerInsideBar)

                onIsHoveredChanged: {
                    if (!root.parentBar || !root.parentBar.showTooltip) return;
                    if (isHovered && visible && root.parentBar.activePopup === "") root.parentBar.showTooltip(camPill, tooltipText);
                    else root.parentBar.hideTooltip(camPill);
                }
                onTooltipTextChanged: {
                    if (isHovered && root.parentBar && root.parentBar.updateTooltip) root.parentBar.updateTooltip(camPill, tooltipText);
                }
                onVisibleChanged: {
                    if (!visible && root.parentBar && root.parentBar.hideTooltip) root.parentBar.hideTooltip(camPill);
                }

                Row {
                    id: camRow
                    anchors.centerIn: parent
                    spacing: 4
                    Rectangle {
                        width: 5; height: 5; radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.error
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Theme.icon("󰄀")
                        color: Theme.error
                        font.family: Theme.iconFontFor("󰄀")
                        font.pixelSize: Theme.fontSizeSmall
                        style: root.textHalo ? Text.Outline : Text.Normal
                        styleColor: root.haloColor
                    }
                }

                HoverHandler { id: camHover }
            }

            // Microphone Privacy Indicator (click to mute/unmute)
            Rectangle {
                id: micPill
                visible: ShellState.micInUse
                anchors.verticalCenter: parent.verticalCenter
                width: micRow.implicitWidth + 8
                height: root.pillH - 2
                radius: Math.max(0, Theme.moduleRadius - 1)
                color: micHover.hovered ? root.hoverColor : "transparent"

                readonly property string tooltipText: {
                    const base = ShellState.micStreams.length > 0
                        ? ("Microphone in use: " + ShellState.micStreams.join(", "))
                        : "Microphone in use";
                    return base + (Audio.sourceMuted ? " (Muted · click to unmute)" : " (Click to mute)");
                }
                readonly property bool isHovered: micHover.hovered && (!root.parentBar || root.parentBar.pointerInsideBar)

                onIsHoveredChanged: {
                    if (!root.parentBar || !root.parentBar.showTooltip) return;
                    if (isHovered && visible && root.parentBar.activePopup === "") root.parentBar.showTooltip(micPill, tooltipText);
                    else root.parentBar.hideTooltip(micPill);
                }
                onTooltipTextChanged: {
                    if (isHovered && root.parentBar && root.parentBar.updateTooltip) root.parentBar.updateTooltip(micPill, tooltipText);
                }
                onVisibleChanged: {
                    if (!visible && root.parentBar && root.parentBar.hideTooltip) root.parentBar.hideTooltip(micPill);
                }

                Row {
                    id: micRow
                    anchors.centerIn: parent
                    spacing: 4
                    Rectangle {
                        width: 5; height: 5; radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        color: Audio.sourceMuted ? Theme.error : Theme.warning
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Theme.icon(Audio.sourceMuted ? "󰍭" : "󰍬")
                        color: Audio.sourceMuted ? Theme.error : Theme.warning
                        font.family: Theme.iconFontFor(Audio.sourceMuted ? "󰍭" : "󰍬")
                        font.pixelSize: Theme.fontSizeSmall
                        style: root.textHalo ? Text.Outline : Text.Normal
                        styleColor: root.haloColor
                    }
                }

                HoverHandler {
                    id: micHover
                    cursorShape: Qt.PointingHandCursor
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: false
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Audio.toggleNodeMute(Audio.source)
                }
            }

            // Screen-Sharing Privacy Indicator
            Rectangle {
                id: sharePill
                visible: !!ShellState.screenShareActive
                anchors.verticalCenter: parent.verticalCenter
                width: shareRow.implicitWidth + 8
                height: root.pillH - 2
                radius: Math.max(0, Theme.moduleRadius - 1)
                color: shareHover.hovered ? root.hoverColor : "transparent"
                Accessible.role: Accessible.Indicator
                Accessible.name: sharePill.tooltipText

                readonly property string tooltipText: {
                    const apps = Array.isArray(ShellState.screenShareApps) ? ShellState.screenShareApps : [];
                    return apps.length > 0 ? ("Screen sharing: " + apps.join(", ")) : "Screen sharing active";
                }
                readonly property bool isHovered: shareHover.hovered && (!root.parentBar || root.parentBar.pointerInsideBar)

                onIsHoveredChanged: {
                    if (!root.parentBar || !root.parentBar.showTooltip) return;
                    if (isHovered && visible && root.parentBar.activePopup === "") root.parentBar.showTooltip(sharePill, tooltipText);
                    else root.parentBar.hideTooltip(sharePill);
                }
                onTooltipTextChanged: {
                    if (isHovered && root.parentBar && root.parentBar.updateTooltip) root.parentBar.updateTooltip(sharePill, tooltipText);
                }
                onVisibleChanged: {
                    if (!visible && root.parentBar && root.parentBar.hideTooltip) root.parentBar.hideTooltip(sharePill);
                }

                Row {
                    id: shareRow
                    anchors.centerIn: parent
                    spacing: 4
                    Rectangle {
                        width: 5; height: 5; radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.warning
                        SequentialAnimation on opacity {
                            running: root.visible && !ShellState.screenLocked && !!ShellState.screenShareActive
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.25; duration: 600 }
                            NumberAnimation { to: 1.0; duration: 600 }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Theme.icon("󱒃")
                        color: Theme.warning
                        font.family: Theme.iconFontFor("󱒃")
                        font.pixelSize: Theme.fontSizeSmall
                        style: root.textHalo ? Text.Outline : Text.Normal
                        styleColor: root.haloColor
                    }
                }

                HoverHandler { id: shareHover }
            }
        }
    }

    // 2 & 3. Session Mode, Timer & System Status clusters
    ActivityPillClusters {
        anchors.verticalCenter: parent.verticalCenter
        parentBar: root.parentBar
        fgColor: root.fgColor
        hoverColor: root.hoverColor
        textHalo: root.textHalo
        haloColor: root.haloColor
        pillH: root.pillH
        moduleVisible: root.visible
    }
}
