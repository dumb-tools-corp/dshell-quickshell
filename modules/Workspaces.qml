import QtQuick
import Quickshell
import Quickshell.Hyprland
import ".."
import "../services"

// Roman numeral workspace switcher (I..X) — frameless by default (no per-item background color).
Row {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color mutedColor: Theme.color15
    property color hoverColor: Theme.alpha(Theme.foreground, 0.08)
    property bool textHalo: false
    property color haloColor: "transparent"
    property bool useScrim: false
    property color scrimColor: "transparent"
    property color scrimBorder: "transparent"

    spacing: 1

    readonly property var romanNumerals: ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
    readonly property var persistentWorkspaces: [1, 2, 3, 4, 5]

    readonly property var barScreen: root.parentBar ? root.parentBar.screen : null
    readonly property var hyprMonitor: {
        if (!barScreen) return null;
        if (Hyprland.monitorFor) {
            const m = Hyprland.monitorFor(barScreen);
            if (m) return m;
        }
        if (Hyprland.monitors && Hyprland.monitors.values) {
            const vals = Hyprland.monitors.values;
            for (let i = 0; i < vals.length; i++) {
                if (vals[i] && vals[i].name === barScreen.name) return vals[i];
            }
        }
        return null;
    }
    readonly property int monitorActiveWsId: (hyprMonitor && hyprMonitor.activeWorkspace) ? hyprMonitor.activeWorkspace.id : -1
    readonly property bool isFocusedMonitor: !barScreen || !Hyprland.focusedMonitor || Hyprland.focusedMonitor.name === barScreen.name

    readonly property int specialCount: ShellState.specialWindowCount
    readonly property string specialName: ShellState.specialWorkspaceName
    property double _lastWheelMs: 0

    function handleWheel(wheel) {
        const now = Date.now();
        if (now - root._lastWheelMs < 110) return;
        const dy = wheel.angleDelta.y;
        if (dy === 0) return;
        root._lastWheelMs = now;
        root.previewWsId = -1;
        if (root.parentBar) root.parentBar.activePopup = "";
        Hyprland.dispatch(dy > 0 ? "hl.dsp.focus({ workspace = 'e-1' })" : "hl.dsp.focus({ workspace = 'e+1' })");
    }

    // ---- Live workspace hover preview state ----
    property int previewWsId: -1
    property var previewAnchor: null
    property bool previewPopupHovered: false
    property var previewClients: []
    property string _previewClientsSig: ""
    readonly property var allClients: ShellState.hyprClients
    function updatePreviewClients(wsId) {
        const next = filterPreviewClients(wsId);
        let sig = "";
        for (let i = 0; i < next.length; i++) {
            const c = next[i];
            sig += (c ? (c.address + "|" + c.title + "\n") : "");
        }
        if (sig === root._previewClientsSig && next.length === root.previewClients.length) return;
        root._previewClientsSig = sig;
        root.previewClients = next;
    }
    onAllClientsChanged: {
        if (root.previewWsId > 0) root.updatePreviewClients(root.previewWsId);
    }
    readonly property bool previewOpen: root.previewWsId > 0 && root.previewClients.length > 0 && root.parentBar !== null && root.parentBar.activePopup === ""
    property bool previewWindowLoaded: false

    Timer {
        id: previewTeardownTimer
        interval: 80; repeat: false
        onTriggered: if (!root.previewOpen) root.previewWindowLoaded = false
    }
    onPreviewOpenChanged: {
        if (root.previewOpen) { previewTeardownTimer.stop(); root.previewWindowLoaded = true; }
        else if (root.previewWindowLoaded) previewTeardownTimer.restart();
    }

    function normAddr(a) { return String(a || "").trim().replace(/^0x/i, "").toLowerCase(); }
    function findWaylandToplevel(addr) {
        const key = normAddr(addr);
        if (!key || !Hyprland.toplevels || !Hyprland.toplevels.values) return null;
        const vals = Hyprland.toplevels.values;
        for (let i = 0; i < vals.length; i++) {
            const tl = vals[i];
            if (tl && normAddr(tl.address) === key) return tl.wayland;
        }
        return null;
    }

    function filterPreviewClients(wsId) {
        if (wsId <= 0) return [];
        const out = [];
        for (let i = 0; i < root.allClients.length; i++) {
            if (root.allClients[i].wsId === wsId) out.push(root.allClients[i]);
        }
        return out;
    }

    property int previewPendingWs: -1
    property var previewPendingAnchor: null

    function requestPreview(wsId, anchor) {
        if (root.parentBar && root.parentBar.activePopup !== "") return;
        hideDelay.stop();
        previewPendingWs = wsId;
        previewPendingAnchor = anchor;
        if (root.previewWsId > 0) showPreviewNow(wsId, anchor);
        else showDelay.restart();
    }
    function showPreviewNow(wsId, anchor) {
        Hyprland.refreshToplevels();
        root.previewAnchor = anchor;
        root.previewWsId = wsId;
        root.updatePreviewClients(wsId);
    }
    function scheduleHidePreview() { showDelay.stop(); hideDelay.restart(); }
    function cancelHidePreview() { hideDelay.stop(); }

    Timer {
        id: showDelay
        interval: 230; repeat: false
        onTriggered: if (root.previewPendingWs > 0 && root.previewPendingAnchor) root.showPreviewNow(root.previewPendingWs, root.previewPendingAnchor)
    }
    Timer {
        id: hideDelay
        interval: 160; repeat: false
        onTriggered: if (!root.previewPopupHovered) { root.previewWsId = -1; root._previewClientsSig = ""; root.previewClients = []; }
    }

    Repeater {
        model: 10
        delegate: Rectangle {
            id: wsBtn
            required property int index
            readonly property int wsId: index + 1
            readonly property string roman: root.romanNumerals[index]
            readonly property var wsObj: {
                if (!Hyprland.workspaces || !Hyprland.workspaces.values) return null;
                for (let i = 0; i < Hyprland.workspaces.values.length; i++) {
                    const w = Hyprland.workspaces.values[i];
                    if (w && w.id === wsId) return w;
                }
                return null;
            }
            readonly property bool isFocused: Hyprland.focusedWorkspace ? (Hyprland.focusedWorkspace.id === wsId) : false
            readonly property bool isMonitorActive: root.monitorActiveWsId === wsId
            readonly property bool isUrgent: !!(wsObj && wsObj.urgent)
            readonly property bool isOccupied: wsObj !== null
            readonly property bool isPersistent: root.persistentWorkspaces.indexOf(wsId) !== -1
            readonly property bool barHoverTarget: true
            readonly property bool isHovered: root.parentBar ? (root.parentBar.hoveredItem === wsBtn) : wsMouse.containsMouse

            onIsHoveredChanged: {
                if (isHovered && wsBtn.isOccupied) root.requestPreview(wsBtn.wsId, wsBtn);
                else if (!isHovered && (root.previewPendingWs === wsBtn.wsId || root.previewWsId === wsBtn.wsId)) root.scheduleHidePreview();
            }

            visible: isPersistent || isOccupied || isFocused || isMonitorActive || isUrgent
            width: wsText.implicitWidth + 21
            height: Theme.barHeight
            color: isUrgent
                ? Theme.alpha(Theme.error, isHovered ? 0.34 : 0.22)
                : (isHovered ? root.hoverColor : "transparent")
            radius: Theme.moduleRadius
            Accessible.role: Accessible.Button
            Accessible.name: "Workspace " + wsBtn.wsId + (wsBtn.isFocused ? " (active)" : "")

            Rectangle {
                visible: wsBtn.isUrgent || (wsBtn.isMonitorActive && !wsBtn.isFocused)
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 1
                width: Math.max(10, wsText.implicitWidth + 4)
                height: 2
                radius: Theme.radiusSm
                color: wsBtn.isUrgent ? Theme.error : Theme.alpha(root.fgColor, 0.55)
            }

            Text {
                id: wsText
                anchors.centerIn: parent
                text: wsBtn.roman
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.bold: true
                color: wsBtn.isUrgent
                    ? Theme.error
                    : ((wsBtn.isFocused || wsBtn.isMonitorActive) ? root.fgColor : root.mutedColor)
                opacity: (wsBtn.isFocused || wsBtn.isUrgent) ? 1.0 : (wsBtn.isMonitorActive ? 0.90 : (wsBtn.isOccupied ? 0.85 : 0.42))
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Behavior on color { ColorAnimation { duration: 200 } }
            }

            MouseArea {
                id: wsMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: (mouse) => {
                    root.previewWsId = -1;
                    if (root.parentBar) root.parentBar.activePopup = "";
                    if (mouse.button === Qt.RightButton) {
                        if (!wsBtn.isFocused) Hyprland.dispatch("hl.dsp.window.move({ workspace = " + wsBtn.wsId + " })");
                        return;
                    }
                    Hyprland.dispatch("hl.dsp.focus({ workspace = " + wsBtn.wsId + " })");
                }
                onWheel: (wheel) => root.handleWheel(wheel)
            }
        }
    }

    // Special / Scratchpad Workspace Badge
    Rectangle {
        id: specialPill
        visible: root.specialCount > 0
        readonly property bool barHoverTarget: true
        readonly property bool isHovered: root.parentBar ? (root.parentBar.hoveredItem === specialPill) : spMouse.containsMouse
        width: visible ? (spRow.implicitWidth + 14) : 0
        height: Theme.barHeight
        radius: Theme.moduleRadius
        color: isHovered ? root.hoverColor : "transparent"

        Row {
            id: spRow
            anchors.centerIn: parent
            spacing: 4
            Text { anchors.verticalCenter: parent.verticalCenter; text: "󰖲"; color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1 }
            Text { anchors.verticalCenter: parent.verticalCenter; text: String(root.specialCount); color: root.fgColor; font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1); font.bold: true }
        }

        MouseArea {
            id: spMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.parentBar) root.parentBar.activePopup = "";
                const nm = String(root.specialName || "").replace(/[^a-zA-Z0-9_-]/g, "");
                if (nm.length > 0) Quickshell.execDetached(["hyprctl", "dispatch", "togglespecialworkspace", nm]);
                else Quickshell.execDetached(["hyprctl", "dispatch", "togglespecialworkspace"]);
            }
        }
    }

    WorkspacesPreview { wsRoot: root }
}
