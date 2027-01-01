import QtQuick
import Quickshell
import Quickshell.Wayland
import "../services/ShellStateHelper.js" as StateHelper
import ".."

// Screen-corner shortcut hotspots across all connected monitors.
// Only corners assigned a non-"none" action receive an input mask (6x6 px),
// so unassigned corners never intercept clicks or hover events.
Scope {
    id: root

    required property var shellRoot
    required property var bars
    required property var docks

    property var _peekedAddresses: []
    property int _peekedWorkspaceId: -1

    readonly property bool anyCornerActive: {
        const tl = String(Config.cornerTopLeft || "none");
        const tr = String(Config.cornerTopRight || "none");
        const bl = String(Config.cornerBottomLeft || "none");
        const br = String(Config.cornerBottomRight || "none");
        return (tl !== "none" && tl !== "")
            || (tr !== "none" && tr !== "")
            || (bl !== "none" && bl !== "")
            || (br !== "none" && br !== "");
    }

    function _barForScreen(screenObj) {
        const list = root.bars ? root.bars.instances : [];
        const sName = screenObj ? String(screenObj.name || "") : "";
        for (let i = 0; i < list.length; i++) {
            const b = list[i];
            if (b && b.screen && String(b.screen.name || "") === sName) return b;
        }
        return list.length > 0 ? list[0] : null;
    }

    function _togglePeekDesktop() {
        const storedWs = Number(RuntimeState.get("peekDesktopWsId", -1)) || -1;
        const effectiveSavedWs = root._peekedWorkspaceId > 0 ? root._peekedWorkspaceId : storedWs;
        const plan = StateHelper.planDesktopPeekToggle(
            ShellState.hyprClients,
            ShellState.dockClients,
            root._peekedAddresses,
            effectiveSavedWs,
            ShellState.activeWorkspaceId,
            ShellState.activeWindowAddress
        );
        if (!plan || plan.mode === "noop") return;
        if (plan.mode === "restore" || plan.mode === "clear") {
            root._peekedAddresses = [];
            root._peekedWorkspaceId = -1;
            RuntimeState.set("peekDesktopWsId", null, false);
            if (plan.commands.length > 0) {
                Quickshell.execDetached(["hyprctl", "--batch", plan.commands.join(" ; ")]);
            }
            return;
        }
        if (plan.mode === "peek" && plan.commands.length > 0) {
            root._peekedAddresses = plan.addresses;
            root._peekedWorkspaceId = plan.targetWs;
            RuntimeState.set("peekDesktopWsId", plan.targetWs, false);
            Quickshell.execDetached(["hyprctl", "--batch", plan.commands.join(" ; ")]);
        }
    }

    function executeAction(actionId, screenObj, isRightClick) {
        if (ShellState.screenLocked) return;
        const act = String(actionId || "none").trim().toLowerCase();
        if (!act || act === "none") return;

        if (act === "control_center") {
            const b = root._barForScreen(screenObj);
            if (!b) return;
            if (isRightClick) {
                ShellHealth.pendingSettingsView = "general";
                if (b.activePopup === "settings") b.activePopup = "";
                Qt.callLater(() => { b.activePopup = "settings"; });
            } else {
                ShellHealth.pendingSettingsView = "";
                b.activePopup = (b.activePopup === "settings" ? "" : "settings");
            }
            return;
        }
        if (act === "launcher") {
            if (root.shellRoot) root.shellRoot.callLauncher("toggle", [""]);
            return;
        }
        if (act === "clipboard") {
            if (root.shellRoot) root.shellRoot.callLauncher("toggle", ["clipboard"]);
            return;
        }
        if (act === "overview") {
            if (root.shellRoot) root.shellRoot.callOverview("toggle", "");
            return;
        }
        if (act === "notifications") {
            if (ShellState.notificationDaemon && typeof ShellState.notificationDaemon.toggleCenter === "function") {
                ShellState.notificationDaemon.toggleCenter();
            } else {
                Quickshell.execDetached(["quickshell", "ipc", "call", "notifications", "toggleCenter"]);
            }
            return;
        }
        if (act === "peek_desktop") {
            root._togglePeekDesktop();
            return;
        }
        if (act === "screenshot") {
            if (root.shellRoot) root.shellRoot.callCapture("start", ["smart", true]);
            return;
        }
        if (act === "settings") {
            if (root.shellRoot) root.shellRoot.callSettings("toggle", "", "");
            return;
        }
        if (act === "dock") {
            if (root.shellRoot) root.shellRoot.peekDock();
            return;
        }
        if (act === "lock") {
            if (root.shellRoot) root.shellRoot.callLockScreen(false);
            return;
        }
    }

    Variants {
        model: root.anyCornerActive ? Quickshell.screens : []

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            readonly property string actTL: String(Config.cornerTopLeft || "none")
            readonly property string actTR: String(Config.cornerTopRight || "none")
            readonly property string actBL: String(Config.cornerBottomLeft || "none")
            readonly property string actBR: String(Config.cornerBottomRight || "none")
            readonly property bool hasTL: actTL !== "none" && actTL !== ""
            readonly property bool hasTR: actTR !== "none" && actTR !== ""
            readonly property bool hasBL: actBL !== "none" && actBL !== ""
            readonly property bool hasBR: actBR !== "none" && actBR !== ""
            readonly property bool hoverTrigger: String(Config.cornerTriggerMode || "click") === "hover"
            readonly property int dwellMs: Math.max(80, Math.min(1000, Math.round(Number(Config.cornerHoverDwellMs) || 220)))
            readonly property int hitSize: 6

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "quickshell-corner-hotspots"

            mask: Region {
                regions: [
                    Region { item: win.hasTL ? tlZone : null },
                    Region { item: win.hasTR ? trZone : null },
                    Region { item: win.hasBL ? blZone : null },
                    Region { item: win.hasBR ? brZone : null }
                ]
            }

            component CornerZone: Item {
                id: cz
                property string actionId: "none"
                property bool enabledCorner: false
                property bool _hoverArmed: false

                width: enabledCorner ? win.hitSize : 0
                height: enabledCorner ? win.hitSize : 0
                visible: enabledCorner

                Timer {
                    id: dwellTimer
                    interval: win.dwellMs
                    repeat: false
                    onTriggered: {
                        if (cz._hoverArmed && win.hoverTrigger && cz.enabledCorner) {
                            cz._hoverArmed = false;
                            root.executeAction(cz.actionId, win.screen, false);
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: win.hoverTrigger
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onEntered: {
                        if (win.hoverTrigger && cz.enabledCorner) {
                            cz._hoverArmed = true;
                            dwellTimer.restart();
                        }
                    }
                    onExited: {
                        cz._hoverArmed = false;
                        dwellTimer.stop();
                    }
                    onClicked: (mouse) => {
                        cz._hoverArmed = false;
                        dwellTimer.stop();
                        root.executeAction(cz.actionId, win.screen, mouse.button === Qt.RightButton);
                    }
                }
            }

            CornerZone {
                id: tlZone
                anchors.top: parent.top
                anchors.left: parent.left
                actionId: win.actTL
                enabledCorner: win.hasTL
            }

            CornerZone {
                id: trZone
                anchors.top: parent.top
                anchors.right: parent.right
                actionId: win.actTR
                enabledCorner: win.hasTR
            }

            CornerZone {
                id: blZone
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                actionId: win.actBL
                enabledCorner: win.hasBL
            }

            CornerZone {
                id: brZone
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                actionId: win.actBR
                enabledCorner: win.hasBR
            }
        }
    }
}
