import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."
import "../ActivityStateHelper.js" as ActivityHelper

// Tray-style expandable action menu for the Bar Activity status icon.
// Lists active states (recording, privacy, focus mode, timers, updates, health alerts)
// with inline expandable action groups and full keyboard navigation.
PopupBase {
    id: root

    popupName: "activity"
    popupGravity: Edges.Bottom
    readonly property int maxPopupHeight: Math.min(460, screen ? Math.max(180, screen.height - Theme.barHeight - 40) : 460)
    implicitWidth: Math.min(264, screen ? Math.max(210, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 264)
    implicitHeight: maxPopupHeight

    mask: Region {
        item: surfaceCard
    }

    property string expandedId: ""
    property string selectedKey: ""
    property var printJobs: []

    Process {
        id: printProc
        command: ["sh", "-c", "command -v lpstat >/dev/null 2>&1 && lpstat -o 2>/dev/null || true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split(/\r?\n/).filter(l => l.trim().length > 0);
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const parts = lines[i].trim().split(/\s+/);
                    if (parts.length > 0) out.push({ id: parts[0], label: lines[i].trim() });
                }
                root.printJobs = out;
            }
        }
    }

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
        modeGlyph: modeMeta ? modeMeta.icon : "hourglass",
        timerRunning: ShellState.timerRunning,
        timerLabel: ShellState.timerLabel,
        timerSource: ShellState.timerSource,
        timerRemaining: ShellState.formatMMSS(ShellState.timerRemainingSecs)
    })

    function toneColor(tone) {
        if (tone === "error") return Theme.error;
        if (tone === "warning") return Theme.warning;
        if (tone === "primary") return Theme.compoundBrandFg;
        return Theme.fg1;
    }

    function syncExpanded() {
        if (entries.length === 1) {
            root.expandedId = entries[0].id;
            return;
        }
        if (root.expandedId.length > 0) {
            for (let i = 0; i < entries.length; i++) {
                if (entries[i].id === root.expandedId) return;
            }
            root.expandedId = "";
        }
    }

    function toggleExpand(id) {
        root.expandedId = (root.expandedId === id) ? "" : id;
    }

    function openSystemStatus() {
        if (!parentBar) { root.dismiss(); return; }
        ShellHealth.pendingSettingsView = "status";
        parentBar.activePopup = "settings";
    }

    function runAction(actionId) {
        const id = String(actionId || "");
        if (id === "cancel_countdown") {
            if (ShellState.recordCountdownActive) ShellState.cancelRecordCountdownRequested();
            root.dismiss();
        } else if (id === "stop_recording") {
            if (ShellState.recording) ShellState.stopRecordingRequested();
            root.dismiss();
        } else if (id === "pause_recording") {
            if (ShellState.recording && !ShellState.recordingPaused) ShellState.pauseRecordingRequested();
            root.dismiss();
        } else if (id === "resume_recording") {
            if (ShellState.recording && ShellState.recordingPaused) ShellState.resumeRecordingRequested();
            root.dismiss();
        } else if (id === "add_record_mark") {
            if (ShellState.recording) ShellState.addRecordMarkRequested();
            root.dismiss();
        } else if (id === "finish_scroll") {
            ShellState.finishScrollRequested();
            root.dismiss();
        } else if (id === "cancel_scroll") {
            ShellState.cancelScrollRequested();
            root.dismiss();
        } else if (id === "toggle_mic") {
            Audio.toggleNodeMute(Audio.source);
            root.dismiss();
        } else if (id === "open_audio") {
            if (parentBar) parentBar.activePopup = "volume";
            else root.dismiss();
        } else if (id === "open_status") {
            root.openSystemStatus();
        } else if (id === "exit_mode") {
            ShellState.exitModeRequested();
            root.dismiss();
        } else if (id.indexOf("mode:") === 0) {
            FocusModes.setMode(id.slice(5));
            root.dismiss();
        } else if (id === "stop_timer") {
            ShellState.clearTimerIfSource("focus");
            root.dismiss();
        } else if (id === "toggle_timer") {
            ShellState.toggleTimerRequested();
            root.dismiss();
        }
    }

    function navTargets() {
        const out = [];
        for (let i = 0; i < entries.length; i++) {
            const it = entries[i];
            out.push({ key: "state:" + it.id, kind: "state", id: it.id });
            if (root.expandedId === it.id && Array.isArray(it.actions)) {
                for (let j = 0; j < it.actions.length; j++) {
                    out.push({ key: "act:" + it.id + ":" + j, kind: "action", actionId: it.actions[j].id, parentId: it.id });
                }
            }
        }
        return out;
    }

    function moveSelection(delta) {
        const targets = navTargets();
        if (targets.length === 0) { root.selectedKey = ""; return; }
        let idx = -1;
        for (let i = 0; i < targets.length; i++) {
            if (targets[i].key === root.selectedKey) { idx = i; break; }
        }
        const next = idx < 0
            ? (delta >= 0 ? 0 : targets.length - 1)
            : (idx + delta + targets.length) % targets.length;
        root.selectedKey = targets[next].key;
    }

    function activateSelected(expandOnly) {
        const targets = navTargets();
        for (let i = 0; i < targets.length; i++) {
            const t = targets[i];
            if (t.key !== root.selectedKey) continue;
            if (t.kind === "state") {
                if (expandOnly) root.expandedId = t.id;
                else root.toggleExpand(t.id);
            } else if (t.kind === "action" && !expandOnly) {
                root.runAction(t.actionId);
            }
            return;
        }
    }

    function collapseSelected() {
        if (root.selectedKey.indexOf("act:") === 0) {
            const parts = root.selectedKey.split(":");
            if (parts.length >= 2) {
                root.expandedId = "";
                root.selectedKey = "state:" + parts[1];
                return;
            }
        }
        root.expandedId = "";
    }

    onEntriesChanged: {
        syncExpanded();
        if (root.open && entries.length === 0) root.dismiss();
    }

    onOpenChanged: {
        if (open) {
            selectedKey = "";
            syncExpanded();
            if (!printProc.running) printProc.running = true;
            Qt.callLater(() => { if (root.open) menuKeyScope.forceActiveFocus(); });
        } else {
            selectedKey = "";
            expandedId = "";
        }
    }

    Component.onCompleted: {
        if (open) {
            syncExpanded();
            Qt.callLater(() => { if (root.open) menuKeyScope.forceActiveFocus(); });
        }
    }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        contentHeight: list.implicitHeight
        contentPadding: 8
        maxSurfaceHeight: root.maxPopupHeight
        animateHeight: root.open && root._animShown
        clip: true

        FocusScope {
            id: menuKeyScope
            anchors.fill: parent
            focus: true

            Keys.onUpPressed: (ev) => { ev.accepted = true; root.moveSelection(-1); }
            Keys.onDownPressed: (ev) => { ev.accepted = true; root.moveSelection(1); }
            Keys.onReturnPressed: (ev) => { ev.accepted = true; root.activateSelected(false); }
            Keys.onEnterPressed: (ev) => { ev.accepted = true; root.activateSelected(false); }
            Keys.onSpacePressed: (ev) => { ev.accepted = true; root.activateSelected(false); }
            Keys.onRightPressed: (ev) => { ev.accepted = true; root.activateSelected(true); }
            Keys.onLeftPressed: (ev) => { ev.accepted = true; root.collapseSelected(); }

            Flickable {
                id: flick
                anchors.fill: parent
                anchors.margins: 8
                clip: true
                contentWidth: width
                contentHeight: list.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height

                ColumnLayout {
                    id: list
                    width: flick.width
                    spacing: Theme.spaceXXS

                    Text {
                        visible: root.entries.length === 0
                        Layout.fillWidth: true
                        Layout.margins: Theme.spaceS
                        horizontalAlignment: Text.AlignHCenter
                        text: "No active items"
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.fg3
                    }

                    ScriptModel {
                        id: entriesModel
                        values: root.entries
                        objectProp: "id"
                    }

                    Repeater {
                        model: entriesModel
                        delegate: ColumnLayout {
                            id: group
                            required property var modelData
                            required property int index
                            readonly property var item: modelData
                            readonly property bool isExpanded: root.expandedId === item.id
                            readonly property bool headerSelected: root.selectedKey === ("state:" + item.id)
                            readonly property color accentCol: root.toneColor(item.tone)

                            Layout.fillWidth: true
                            spacing: Theme.spaceXXS

                            BaseDivider {
                                visible: group.index > 0
                                subtle: true
                                Layout.leftMargin: Theme.spaceXS
                                Layout.rightMargin: Theme.spaceXS
                            }

                            // State header row (click to expand / collapse actions)
                            BaseListItem {
                                Layout.fillWidth: true
                                implicitHeight: 36
                                padX: Theme.spaceS
                                padY: Theme.spaceXS
                                radius: Theme.controlRadius
                                interactive: true
                                selected: group.headerSelected || group.isExpanded
                                leadingIcon: group.item.icon
                                leadingIconColor: group.accentCol
                                headline: group.item.title
                                supportingText: String(group.item.detail || "")
                                Accessible.role: Accessible.MenuItem
                                Accessible.name: group.item.title + (group.item.detail ? (", " + group.item.detail) : "")
                                onHoveredChanged: if (hovered) root.selectedKey = "state:" + group.item.id
                                onClicked: root.toggleExpand(group.item.id)

                                BaseIcon {
                                    visible: Array.isArray(group.item.actions) && group.item.actions.length > 0
                                    icon: group.isExpanded ? "chevron-up" : "chevron-down"
                                    size: Theme.sf(15)
                                    color: Theme.fg3
                                }
                            }

                            // Expandable actions drawer
                            ColumnLayout {
                                visible: group.isExpanded && Array.isArray(group.item.actions) && group.item.actions.length > 0
                                Layout.fillWidth: true
                                Layout.topMargin: Theme.spaceXXS
                                Layout.bottomMargin: Theme.spaceXXS
                                spacing: Theme.spaceXXS

                                Repeater {
                                    model: Array.isArray(group.item.actions) ? group.item.actions : []
                                    delegate: BaseMenuItem {
                                        id: actRow
                                        required property var modelData
                                        required property int index
                                        readonly property bool isKeySel: root.selectedKey === ("act:" + group.item.id + ":" + index)
                                        readonly property color actTone: root.toneColor(modelData.tone)
                                        readonly property bool isError: modelData.tone === "error"

                                        implicitHeight: 30
                                        icon: actRow.modelData.icon
                                        label: actRow.modelData.label
                                        selected: actRow.isKeySel
                                        danger: actRow.isError
                                        onHoveredChanged: if (hovered) root.selectedKey = "act:" + group.item.id + ":" + actRow.index
                                        onClicked: root.runAction(actRow.modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }

                // Active CUPS print queue jobs (shown only when jobs exist)
                BaseCard {
                    visible: root.printJobs.length > 0
                    Layout.fillWidth: true
                    padding: 6
                    spacing: Theme.spaceXS
                    variant: "filled"
                    color: Theme.bg2
                    border.color: Theme.stroke2

                    ColumnLayout {
                        id: printCol
                        Layout.fillWidth: true
                        spacing: Theme.spaceXS

                        Text {
                            text: "PRINT QUEUE (" + root.printJobs.length + ")"
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.sf(8)
                            font.bold: true
                            font.letterSpacing: 0.8
                            color: Theme.fg3
                        }

                        Repeater {
                            model: root.printJobs
                            delegate: RowLayout {
                                id: pjRow
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: Theme.spaceSNudge

                                Text {
                                    Layout.fillWidth: true
                                    text: pjRow.modelData.id
                                    elide: Text.ElideRight
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: Theme.sf(10)
                                    color: Theme.fg1
                                }

                                BaseButton {
                                    variant: "subtle"
                                    size: "xs"
                                    label: "Cancel"
                                    accessibleName: "Cancel print job " + pjRow.modelData.id
                                    onClicked: {
                                        Quickshell.execDetached(["cancel", pjRow.modelData.id]);
                                        Notify.status("Cancelled print job " + pjRow.modelData.id);
                                        if (!printProc.running) printProc.running = true;
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
