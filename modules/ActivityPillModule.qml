import QtQuick
import ".."
import "../ActivityStateHelper.js" as ActivityHelper

// Compact tray-style Activity state icon in the Bar.
// Shows a single Nerd Font glyph representing the highest-priority active state
// (recording, privacy, focus mode, timer, updates, health alert) with a subtle dot badge
// when multiple states are active, and opens the expandable ActivityMenuPopup on click.
Rectangle {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.subtleBgHover

    readonly property var modeMeta: ShellState.activeMode.length > 0 ? FocusModes.getMeta(ShellState.activeMode) : null
    readonly property var entries: ActivityHelper.collect({
        recordCountdownActive: ShellState.recordCountdownActive,
        recordCountdownRemaining: ShellState.recordCountdownRemaining,
        recording: ShellState.recording,
        recordingTime: ShellState.formatMMSS(ShellState.recordingSeconds),
        recordingPaused: ShellState.recordingPaused,
        recordingMarks: ShellState.recordingMarks,
        scrollCapturing: ShellState.scrollCapturing,
        scrollFrames: ShellState.scrollFrames,
        cameraInUse: !!ShellState.cameraInUse,
        cameraApps: ShellState.cameraApps,
        screenShareActive: !!ShellState.screenShareActive,
        screenShareApps: ShellState.screenShareApps,
        micInUse: ShellState.micInUse,
        micApps: ShellState.micApps,
        micMuted: Audio.sourceMuted,
        updatesInstalling: ShellHealth.updatesInstalling,
        updatesStage: ShellHealth.updatesStage,
        hasAlert: ShellHealth.hasAlert,
        alertSeverity: ShellHealth.alertSeverity,
        alertCount: ShellHealth.alertCount,
        alertIssues: ShellHealth.issues,
        activeMode: ShellState.activeMode,
        modeLabel: modeMeta ? modeMeta.label : "",
        modeGlyph: modeMeta ? modeMeta.icon : "timer",
        timerRunning: ShellState.timerRunning,
        timerLabel: ShellState.timerLabel,
        timerSource: ShellState.timerSource,
        timerRemaining: ShellState.formatMMSS(ShellState.timerRemainingSecs)
    })

    readonly property var primaryEntry: entries.length > 0 ? entries[0] : null
    readonly property bool barHoverTarget: true
    readonly property bool isActive: !!parentBar && parentBar.activePopup === "activity"
    readonly property bool isHovered: parentBar ? (parentBar.hoveredItem === root) : actMouse.containsMouse

    readonly property color stateColor: {
        if (!primaryEntry) return root.fgColor;
        if (primaryEntry.tone === "error") return Theme.error;
        if (primaryEntry.tone === "warning") return Theme.warning;
        if (primaryEntry.tone === "primary") return Theme.primary;
        return root.fgColor;
    }

    function runQuickAction() {
        if (!primaryEntry) return;
        const a = String(primaryEntry.quickAction || "");
        if (a === "cancel_countdown" && ShellState.recordCountdownActive) ShellState.cancelRecordCountdownRequested();
        else if (a === "stop_recording" && ShellState.recording) ShellState.stopRecordingRequested();
        else if (a === "finish_scroll") ShellState.finishScrollRequested();
        else if (a === "toggle_mic") Audio.toggleNodeMute(Audio.source);
        else if (a === "exit_mode") ShellState.exitModeRequested();
        else if (a === "stop_timer") ShellState.clearTimerIfSource("focus");
        else if (a === "toggle_timer") ShellState.toggleTimerRequested();
        else if (a === "open_status" && root.parentBar) {
            ShellHealth.pendingSettingsView = "status";
            root.parentBar.activePopup = "settings";
        }
    }

    visible: Config.showActivityPill && entries.length > 0
    width: visible ? Theme.moduleWidth : 0
    height: Theme.barHeight
    radius: Theme.moduleRadius
    color: (isHovered || isActive) ? root.hoverColor : "transparent"
    Accessible.role: Accessible.Button
    Accessible.name: primaryEntry ? (primaryEntry.title + (entries.length > 1 ? (" (+" + (entries.length - 1) + " more)") : "")) : "Activity status"

    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }

    Rectangle {
        visible: root.isActive && !Config.barTransparent
        anchors.fill: parent
        radius: Theme.moduleRadius
        color: Theme.alpha(root.stateColor, 0.14)
    }

    Text {
        id: stateGlyph
        readonly property string rawGlyph: root.primaryEntry ? String(root.primaryEntry.barGlyph || "") : ""
        anchors.centerIn: parent
        text: Theme.barIcon(rawGlyph)
        font.family: Theme.barIconFont
        font.pixelSize: Theme.fontSize
        font.bold: true
        color: root.stateColor
        style: Text.Normal

        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }

        SequentialAnimation on opacity {
            // Avoid 60 FPS bar repaints on the CPU software backend
            running: root.visible && !ShellState.screenLocked && GraphicsInfo.api !== GraphicsInfo.Software && !!(root.primaryEntry && root.primaryEntry.pulse)
            loops: Animation.Infinite
            alwaysRunToEnd: false
            NumberAnimation { to: 0.35; duration: Theme.durationSlow; easing.type: Theme.easingEasyEase }
            NumberAnimation { to: 1.0; duration: Theme.durationSlow; easing.type: Theme.easingEasyEase }
            onRunningChanged: if (!running) stateGlyph.opacity = 1.0
        }
    }

    // Subtle top-right dot indicating multiple concurrent active states
    Rectangle {
        visible: root.entries.length > 1
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 3
        anchors.rightMargin: 4
        width: 5
        height: 5
        radius: Theme.windowRounding
        color: root.stateColor
        border.width: 1
        border.color: Theme.surface
    }

    MouseArea {
        id: actMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: (mouse) => {
            if (mouse.button === Qt.MiddleButton) {
                root.runQuickAction();
            } else if (root.parentBar) {
                root.parentBar.activePopup = (root.parentBar.activePopup === "activity" ? "" : "activity");
            }
        }
    }
}
