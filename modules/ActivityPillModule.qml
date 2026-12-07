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

    spacing: 2
    visible: Config.showActivityPill && (ShellState.hasActivity || !!ShellState.cameraInUse || !!ShellState.screenShareActive || ShellHealth.updatesInstalling || ShellHealth.hasAlert)
    height: Theme.barHeight

    // 0. Pre-Record Countdown Bar Pill (replaces screen-center countdown overlay)
    Rectangle {
        visible: ShellState.recordCountdownActive && !ShellState.recording
        anchors.verticalCenter: parent.verticalCenter
        width: recCdRow.implicitWidth + 12
        height: Theme.barHeight
        radius: Theme.moduleRadius
        color: recCdM.containsMouse ? root.hoverColor : "transparent"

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

    // 1. Active Screen Recording Pill
    Rectangle {
        visible: ShellState.recording
        anchors.verticalCenter: parent.verticalCenter
        width: recRow.implicitWidth + 12
        height: Theme.barHeight
        radius: Theme.moduleRadius
        color: recM.containsMouse ? root.hoverColor : "transparent"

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

    // 2. Active Scrolling Screenshot Pill
    Rectangle {
        visible: ShellState.scrollCapturing
        anchors.verticalCenter: parent.verticalCenter
        width: scrRow.implicitWidth + 12
        height: Theme.barHeight
        radius: Theme.moduleRadius
        color: scrM.containsMouse ? root.hoverColor : "transparent"

        Row {
            id: scrRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰹑"
                color: Theme.primary
                font.family: Theme.fontFamily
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

    // 3. Active Context Mode Pill (Focus / Present / Night)
    Rectangle {
        visible: ShellState.activeMode.length > 0
        anchors.verticalCenter: parent.verticalCenter
        width: modeRow.implicitWidth + 12
        height: Theme.barHeight
        radius: Theme.moduleRadius
        color: modeM.containsMouse ? root.hoverColor : "transparent"

        Row {
            id: modeRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: FocusModes.getMeta(ShellState.activeMode).icon
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: FocusModes.getMeta(ShellState.activeMode).label
                color: root.fgColor
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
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
        height: Theme.barHeight
        radius: Theme.moduleRadius
        color: tmrM.containsMouse ? root.hoverColor : "transparent"

        Row {
            id: tmrRow
            anchors.centerIn: parent
            spacing: 4
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰔟"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: ShellState.formatMMSS(ShellState.timerRemainingSecs)
                color: root.fgColor
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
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
        height: Theme.barHeight
        radius: Theme.moduleRadius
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
                width: 5; height: 5; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                color: Audio.sourceMuted ? Theme.error : Theme.warning
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Audio.sourceMuted ? "󰍭" : "󰍬"
                color: Audio.sourceMuted ? Theme.error : Theme.warning
                font.family: Theme.fontFamily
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

    // 6. Live Camera Privacy Indicator (PipeWire Video/Source)
    Rectangle {
        id: camPill
        visible: !!ShellState.cameraInUse
        anchors.verticalCenter: parent.verticalCenter
        width: camRow.implicitWidth + 10
        height: Theme.barHeight
        radius: Theme.moduleRadius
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
                width: 5; height: 5; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.error
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰄀"
                color: Theme.error
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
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
        height: Theme.barHeight
        radius: Theme.moduleRadius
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
                text: "󱒃"
                color: Theme.warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
            }
        }

        HoverHandler {
            id: shareHover
        }
    }

    // 8. In-Shell System Update Progress Indicator
    Rectangle {
        id: updatePill
        visible: ShellHealth.updatesInstalling
        anchors.verticalCenter: parent.verticalCenter
        width: updateRow.implicitWidth + 12
        height: Theme.barHeight
        radius: Theme.moduleRadius
        color: updateM.containsMouse ? root.hoverColor : "transparent"

        readonly property bool isHovered: updateM.containsMouse && (!root.parentBar || root.parentBar.pointerInsideBar)
        readonly property string tooltipText: {
            const stage = ShellHealth.updatesStage || "Installing system updates…";
            return ShellHealth.updatesProgressLine.length > 0
                ? (stage + "\n" + ShellHealth.updatesProgressLine)
                : stage;
        }
        onIsHoveredChanged: {
            if (!root.parentBar || !root.parentBar.showTooltip) return;
            if (isHovered && root.parentBar.activePopup === "") {
                root.parentBar.showTooltip(updatePill, tooltipText);
            } else {
                root.parentBar.hideTooltip(updatePill);
            }
        }
        onTooltipTextChanged: {
            if (isHovered && root.parentBar && root.parentBar.updateTooltip) {
                root.parentBar.updateTooltip(updatePill, tooltipText);
            }
        }
        onVisibleChanged: {
            if (!visible && root.parentBar && root.parentBar.hideTooltip) {
                root.parentBar.hideTooltip(updatePill);
            }
        }

        Row {
            id: updateRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰚰"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
                SequentialAnimation on opacity {
                    running: root.visible && !ShellState.screenLocked && ShellHealth.updatesInstalling
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: 600 }
                    NumberAnimation { to: 1.0; duration: 600 }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Updating…"
                color: root.fgColor
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
            }
        }

        MouseArea {
            id: updateM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.parentBar && root.parentBar.hideTooltip) root.parentBar.hideTooltip(updatePill);
                ShellHealth.pendingSettingsView = "status";
                if (root.parentBar) {
                    if (root.parentBar.activePopup === "settings") {
                        root.parentBar.activePopup = "";
                        Qt.callLater(() => { if (root.parentBar) root.parentBar.activePopup = "settings"; });
                    } else {
                        root.parentBar.activePopup = "settings";
                    }
                }
            }
        }
    }

    // 9. Proactive Shell Health Alert Pill (appears only when a warning/error issue is active)
    Rectangle {
        id: healthPill
        visible: ShellHealth.hasAlert
        anchors.verticalCenter: parent.verticalCenter
        width: healthRow.implicitWidth + 10
        height: Theme.barHeight
        radius: Theme.moduleRadius
        readonly property color accentCol: ShellHealth.alertSeverity === "error" ? Theme.error : Theme.warning
        color: healthM.containsMouse ? root.hoverColor : "transparent"

        readonly property bool isHovered: healthM.containsMouse && (!root.parentBar || root.parentBar.pointerInsideBar)
        readonly property string tooltipText: {
            const list = Array.isArray(ShellHealth.issues) ? ShellHealth.issues : [];
            for (let i = 0; i < list.length; i++) {
                const it = list[i];
                if (it && (it.severity === "error" || it.severity === "warning")) {
                    const extra = ShellHealth.alertCount > 1 ? (" (+" + (ShellHealth.alertCount - 1) + " more)") : "";
                    return "Health: " + String(it.message || "Issue detected") + extra + " · Click to inspect";
                }
            }
            return "Shell Health alert · Click to inspect";
        }
        onIsHoveredChanged: {
            if (!root.parentBar || !root.parentBar.showTooltip) return;
            if (isHovered && root.parentBar.activePopup === "") {
                root.parentBar.showTooltip(healthPill, tooltipText);
            } else {
                root.parentBar.hideTooltip(healthPill);
            }
        }
        onTooltipTextChanged: {
            if (isHovered && root.parentBar && root.parentBar.updateTooltip) {
                root.parentBar.updateTooltip(healthPill, tooltipText);
            }
        }
        onVisibleChanged: {
            if (!visible && root.parentBar && root.parentBar.hideTooltip) {
                root.parentBar.hideTooltip(healthPill);
            }
        }

        Row {
            id: healthRow
            anchors.centerIn: parent
            spacing: 4
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰀦"
                color: healthPill.accentCol
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: String(ShellHealth.alertCount)
                color: healthPill.accentCol
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
            }
        }

        MouseArea {
            id: healthM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.parentBar && root.parentBar.hideTooltip) root.parentBar.hideTooltip(healthPill);
                ShellHealth.pendingSettingsView = "status";
                if (root.parentBar) {
                    if (root.parentBar.activePopup === "settings") {
                        root.parentBar.activePopup = "";
                        Qt.callLater(() => { if (root.parentBar) root.parentBar.activePopup = "settings"; });
                    } else {
                        root.parentBar.activePopup = "settings";
                    }
                }
            }
        }
    }

}
