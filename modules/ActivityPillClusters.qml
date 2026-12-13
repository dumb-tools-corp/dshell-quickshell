import QtQuick
import Quickshell
import ".."

// Session Mode & Timer cluster + System Status cluster (In-shell updates, Shell Health alerts)
// for ActivityPillModule.
Row {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.alpha(Theme.foreground, 0.08)
    property bool textHalo: false
    property color haloColor: "transparent"
    property int pillH: Math.max(18, Theme.barHeight - 4)
    property bool moduleVisible: true

    spacing: 4
    height: Theme.barHeight
    visible: ShellState.activeMode.length > 0 || ShellState.timerRunning || ShellHealth.updatesInstalling || ShellHealth.hasAlert

    // 2. Session Mode & Timer Cluster (Context Mode + Pomodoro / QuickTimer)
    Rectangle {
        visible: ShellState.activeMode.length > 0 || ShellState.timerRunning
        anchors.verticalCenter: parent.verticalCenter
        width: sessionRow.implicitWidth + 8
        height: root.pillH
        radius: Theme.moduleRadius
        color: Theme.alpha(Theme.primary, 0.12)
        border.width: 1
        border.color: Theme.alpha(Theme.primary, 0.32)

        Row {
            id: sessionRow
            anchors.centerIn: parent
            spacing: 4

            Rectangle {
                visible: ShellState.activeMode.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: modeRow.implicitWidth + 8
                height: root.pillH - 2
                radius: Math.max(0, Theme.moduleRadius - 1)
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

            Rectangle {
                visible: ShellState.activeMode.length > 0 && ShellState.timerRunning
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: Math.max(10, root.pillH - 8)
                color: Theme.alpha(Theme.primary, 0.35)
            }

            Rectangle {
                visible: ShellState.timerRunning
                anchors.verticalCenter: parent.verticalCenter
                width: tmrRow.implicitWidth + 8
                height: root.pillH - 2
                radius: Math.max(0, Theme.moduleRadius - 1)
                color: tmrM.containsMouse ? root.hoverColor : "transparent"

                Row {
                    id: tmrRow
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Theme.icon("󰔟")
                        color: Theme.primary
                        font.family: Theme.iconFontFor("󰔟")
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
        }
    }

    // 3a. In-Shell System Update Progress Pill
    Rectangle {
        id: updatePill
        visible: ShellHealth.updatesInstalling
        anchors.verticalCenter: parent.verticalCenter
        width: updateRow.implicitWidth + 14
        height: root.pillH
        radius: Theme.moduleRadius
        color: updateM.containsMouse ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.primary, 0.12)
        border.width: 1
        border.color: Theme.alpha(Theme.primary, 0.35)

        readonly property bool isHovered: updateM.containsMouse && (!root.parentBar || root.parentBar.pointerInsideBar)
        readonly property string tooltipText: {
            const stage = ShellHealth.updatesStage || "Installing system updates…";
            return ShellHealth.updatesProgressLine.length > 0
                ? (stage + "\n" + ShellHealth.updatesProgressLine)
                : stage;
        }
        onIsHoveredChanged: {
            if (!root.parentBar || !root.parentBar.showTooltip) return;
            if (isHovered && root.parentBar.activePopup === "") root.parentBar.showTooltip(updatePill, tooltipText);
            else root.parentBar.hideTooltip(updatePill);
        }
        onTooltipTextChanged: {
            if (isHovered && root.parentBar && root.parentBar.updateTooltip) root.parentBar.updateTooltip(updatePill, tooltipText);
        }
        onVisibleChanged: {
            if (!visible && root.parentBar && root.parentBar.hideTooltip) root.parentBar.hideTooltip(updatePill);
        }

        Row {
            id: updateRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Theme.icon("󰚰")
                color: Theme.primary
                font.family: Theme.iconFontFor("󰚰")
                font.pixelSize: Theme.fontSizeSmall
                style: root.textHalo ? Text.Outline : Text.Normal
                styleColor: root.haloColor
                SequentialAnimation on opacity {
                    running: root.moduleVisible && !ShellState.screenLocked && ShellHealth.updatesInstalling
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

    // 3b. Proactive Shell Health Alert Pill
    Rectangle {
        id: healthPill
        visible: ShellHealth.hasAlert
        anchors.verticalCenter: parent.verticalCenter
        width: healthRow.implicitWidth + 12
        height: root.pillH
        radius: Theme.moduleRadius
        readonly property color accentCol: ShellHealth.alertSeverity === "error" ? Theme.error : Theme.warning
        color: healthM.containsMouse ? Theme.alpha(accentCol, 0.24) : Theme.alpha(accentCol, 0.14)
        border.width: 1
        border.color: Theme.alpha(accentCol, 0.42)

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
            if (isHovered && root.parentBar.activePopup === "") root.parentBar.showTooltip(healthPill, tooltipText);
            else root.parentBar.hideTooltip(healthPill);
        }
        onTooltipTextChanged: {
            if (isHovered && root.parentBar && root.parentBar.updateTooltip) root.parentBar.updateTooltip(healthPill, tooltipText);
        }
        onVisibleChanged: {
            if (!visible && root.parentBar && root.parentBar.hideTooltip) root.parentBar.hideTooltip(healthPill);
        }

        Row {
            id: healthRow
            anchors.centerIn: parent
            spacing: 4
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Theme.icon("󰀦")
                color: healthPill.accentCol
                font.family: Theme.iconFontFor("󰀦")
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
