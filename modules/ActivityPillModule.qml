import QtQuick
import Quickshell
import ".."

// Contextual "Now Active" Pill in the Bar.
// Appears dynamically when screen recording, scrolling capture, a Focus/Presentation/Night
// context mode, Pomodoro/QuickTimer, privacy indicators (mic/camera/screen-share),
// or XKB keyboard layout indicator are active.
Row {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.alpha(Theme.foreground, 0.08)
    property bool textHalo: false
    property color haloColor: "transparent"

    spacing: 5
    visible: Config.showActivityPill && (ShellState.hasActivity || !!ShellState.cameraInUse || !!ShellState.screenShareActive)
    height: Theme.barHeight

    // 0. Pre-Record Countdown Bar Pill (replaces screen-center countdown overlay)
    Rectangle {
        visible: ShellState.recordCountdownActive && !ShellState.recording
        anchors.verticalCenter: parent.verticalCenter
        width: recCdRow.implicitWidth + 14
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.warning, recCdM.containsMouse ? 0.34 : 0.22)
        border.width: 1
        border.color: Theme.alpha(Theme.warning, 0.78)

        Row {
            id: recCdRow
            anchors.centerIn: parent
            spacing: 5

            Rectangle {
                width: 6; height: 6; radius: Config.cornerRadius
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.error
                SequentialAnimation on opacity {
                    running: ShellState.recordCountdownActive && !ShellState.recording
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
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                font.bold: true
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

    // 1. Active Screen Recording Pill
    Rectangle {
        visible: ShellState.recording
        anchors.verticalCenter: parent.verticalCenter
        width: recRow.implicitWidth + 14
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.error, recM.containsMouse ? 0.34 : 0.22)
        border.width: 1
        border.color: Theme.alpha(Theme.error, 0.72)

        Row {
            id: recRow
            anchors.centerIn: parent
            spacing: 5

            Rectangle {
                width: 6; height: 6; radius: Config.cornerRadius
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.error
                SequentialAnimation on opacity {
                    running: ShellState.recording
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
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                font.bold: true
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

    // 2. Active Scrolling Screenshot Pill
    Rectangle {
        visible: ShellState.scrollCapturing
        anchors.verticalCenter: parent.verticalCenter
        width: scrRow.implicitWidth + 14
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.primary, scrM.containsMouse ? 0.34 : 0.22)
        border.width: 1
        border.color: Theme.alpha(Theme.primary, 0.72)

        Row {
            id: scrRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰹑"
                color: Theme.primary
                font.family: Theme.fontFamily; font.pixelSize: 11
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Scroll " + ShellState.scrollFrames + "f"
                color: root.fgColor
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                font.bold: true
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

    // 3. Active Context Mode Pill (Focus / Present / Night)
    Rectangle {
        visible: ShellState.activeMode.length > 0
        anchors.verticalCenter: parent.verticalCenter
        width: modeRow.implicitWidth + 14
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.primary, modeM.containsMouse ? 0.32 : 0.18)
        border.width: 1
        border.color: Theme.alpha(Theme.primary, 0.55)

        Row {
            id: modeRow
            anchors.centerIn: parent
            spacing: 4
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: FocusModes.getMeta(ShellState.activeMode).icon
                color: Theme.primary
                font.family: Theme.fontFamily; font.pixelSize: 11
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: FocusModes.getMeta(ShellState.activeMode).label
                color: root.fgColor
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                font.bold: true
                style: Text.Normal
            }
        }

        MouseArea {
            id: modeM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ShellState.exitModeRequested()
        }
    }

    // 4. Active Pomodoro / QuickTimer / Focus Timer Pill
    Rectangle {
        visible: ShellState.timerRunning
        anchors.verticalCenter: parent.verticalCenter
        width: tmrRow.implicitWidth + 12
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.surface_variant, tmrM.containsMouse ? 0.9 : 0.65)
        border.width: 1
        border.color: Theme.alpha(Theme.outline, 0.7)

        Row {
            id: tmrRow
            anchors.centerIn: parent
            spacing: 4
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰔟"
                color: Theme.primary
                font.family: Theme.fontFamily; font.pixelSize: 11
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: ShellState.formatMMSS(ShellState.timerRemainingSecs)
                color: root.fgColor
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                font.bold: true
            }
        }

        MouseArea {
            id: tmrM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (ShellState.timerSource === "focus") {
                    ShellState.clearTimerIfSource("focus");
                } else {
                    ShellState.toggleTimerRequested();
                }
            }
        }
    }

    // 5. Live Microphone Privacy Indicator (PipeWire active input stream)
    Rectangle {
        id: micPill
        visible: ShellState.micInUse
        anchors.verticalCenter: parent.verticalCenter
        width: micRow.implicitWidth + 10
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: Audio.sourceMuted
               ? Theme.alpha(Theme.error, micHover.hovered ? 0.30 : 0.20)
               : Theme.alpha(Theme.warning, micHover.hovered ? 0.28 : 0.18)
        border.width: 1
        border.color: Audio.sourceMuted ? Theme.alpha(Theme.error, 0.72) : Theme.alpha(Theme.warning, 0.65)

        readonly property string tooltipText: {
            const base = ShellState.micStreams.length > 0
                ? ("Microphone in use: " + ShellState.micStreams.join(", "))
                : "Microphone in use";
            return base + (Audio.sourceMuted ? " (Muted · click to unmute)" : " (Click to mute)");
        }
        readonly property bool isHovered: micHover.hovered && (!root.parentBar || root.parentBar.pointerInsideBar)

        onIsHoveredChanged: {
            if (!root.parentBar || !root.parentBar.showTooltip) return;
            if (isHovered && visible && root.parentBar.activePopup === "") {
                root.parentBar.showTooltip(micPill, tooltipText);
            } else {
                root.parentBar.hideTooltip(micPill);
            }
        }
        onTooltipTextChanged: {
            if (isHovered && root.parentBar && root.parentBar.updateTooltip) {
                root.parentBar.updateTooltip(micPill, tooltipText);
            }
        }
        onVisibleChanged: {
            if (!visible && root.parentBar && root.parentBar.hideTooltip) {
                root.parentBar.hideTooltip(micPill);
            }
        }

        Row {
            id: micRow
            anchors.centerIn: parent
            spacing: 4
            Rectangle {
                width: 5; height: 5; radius: Config.cornerRadius
                anchors.verticalCenter: parent.verticalCenter
                color: Audio.sourceMuted ? Theme.error : Theme.warning
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Audio.sourceMuted ? "󰍭" : "󰍬"
                color: Audio.sourceMuted ? Theme.error : Theme.warning
                font.family: Theme.fontFamily
                font.pixelSize: 11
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

    // 6. Live Camera Privacy Indicator (PipeWire Video/Source)
    Rectangle {
        id: camPill
        visible: !!ShellState.cameraInUse
        anchors.verticalCenter: parent.verticalCenter
        width: camRow.implicitWidth + 10
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.error, camHover.hovered ? 0.30 : 0.20)
        border.width: 1
        border.color: Theme.alpha(Theme.error, 0.72)
        Accessible.role: Accessible.Indicator
        Accessible.name: camPill.tooltipText

        readonly property string tooltipText: {
            const apps = Array.isArray(ShellState.cameraApps) ? ShellState.cameraApps : [];
            return apps.length > 0 ? ("Camera in use: " + apps.join(", ")) : "Camera in use";
        }
        readonly property bool isHovered: camHover.hovered && (!root.parentBar || root.parentBar.pointerInsideBar)

        onIsHoveredChanged: {
            if (!root.parentBar || !root.parentBar.showTooltip) return;
            if (isHovered && visible && root.parentBar.activePopup === "") {
                root.parentBar.showTooltip(camPill, tooltipText);
            } else {
                root.parentBar.hideTooltip(camPill);
            }
        }
        onTooltipTextChanged: {
            if (isHovered && root.parentBar && root.parentBar.updateTooltip) {
                root.parentBar.updateTooltip(camPill, tooltipText);
            }
        }
        onVisibleChanged: {
            if (!visible && root.parentBar && root.parentBar.hideTooltip) {
                root.parentBar.hideTooltip(camPill);
            }
        }

        Row {
            id: camRow
            anchors.centerIn: parent
            spacing: 4
            Rectangle {
                width: 5; height: 5; radius: Config.cornerRadius
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.error
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰄀"
                color: Theme.error
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        HoverHandler {
            id: camHover
        }
    }

    // 7. Live Screen-Sharing Privacy Indicator (xdg-desktop-portal / PipeWire screen cast)
    Rectangle {
        id: sharePill
        visible: !!ShellState.screenShareActive
        anchors.verticalCenter: parent.verticalCenter
        width: shareRow.implicitWidth + 10
        height: Math.max(18, Theme.barHeight - 4)
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.warning, shareHover.hovered ? 0.30 : 0.20)
        border.width: 1
        border.color: Theme.alpha(Theme.warning, 0.72)
        Accessible.role: Accessible.Indicator
        Accessible.name: sharePill.tooltipText

        readonly property string tooltipText: {
            const apps = Array.isArray(ShellState.screenShareApps) ? ShellState.screenShareApps : [];
            return apps.length > 0 ? ("Screen sharing: " + apps.join(", ")) : "Screen sharing active";
        }
        readonly property bool isHovered: shareHover.hovered && (!root.parentBar || root.parentBar.pointerInsideBar)

        onIsHoveredChanged: {
            if (!root.parentBar || !root.parentBar.showTooltip) return;
            if (isHovered && visible && root.parentBar.activePopup === "") {
                root.parentBar.showTooltip(sharePill, tooltipText);
            } else {
                root.parentBar.hideTooltip(sharePill);
            }
        }
        onTooltipTextChanged: {
            if (isHovered && root.parentBar && root.parentBar.updateTooltip) {
                root.parentBar.updateTooltip(sharePill, tooltipText);
            }
        }
        onVisibleChanged: {
            if (!visible && root.parentBar && root.parentBar.hideTooltip) {
                root.parentBar.hideTooltip(sharePill);
            }
        }

        Row {
            id: shareRow
            anchors.centerIn: parent
            spacing: 4
            Rectangle {
                width: 5; height: 5; radius: Config.cornerRadius
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.warning
                SequentialAnimation on opacity {
                    running: !!ShellState.screenShareActive
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.25; duration: 600 }
                    NumberAnimation { to: 1.0; duration: 600 }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󱒃"
                color: Theme.warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        HoverHandler {
            id: shareHover
        }
    }

}
