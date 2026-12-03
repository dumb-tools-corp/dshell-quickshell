import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "../services"

// Floating toast overlay window for active desktop notifications.
// Lazy-loaded only while at least one toast entry is visible.
Scope {
    id: root

    required property var daemon

    LazyLoader {
        active: !!root.daemon && root.daemon.entries.count > 0 && !ShellState.screenLocked

        PanelWindow {
            screen: root.daemon.targetScreen
            readonly property int baseBottomMargin: (Config.barPosition === "bottom" && !Config.autoHideBar)
                ? (Theme.barHeight + Theme.barMargin + Theme.popupGapBottom)
                : root.daemon.bottomMargin
            anchors.bottom: true
            margins.bottom: ShellState.osdVisible ? (baseBottomMargin + 60) : baseBottomMargin
            implicitWidth: Math.max(256, stack.implicitWidth)
            implicitHeight: stack.implicitHeight
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-notifications"
            WlrLayershell.keyboardFocus: root.daemon.hasInlineReplyToast
                ? WlrKeyboardFocus.OnDemand
                : WlrKeyboardFocus.None

            Column {
                id: stack
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.daemon.cardSpacing

                Repeater {
                    model: root.daemon.entries
                    delegate: NotificationCard {
                        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
                        onExpired: root.daemon.expireEid(eid)
                        onDismissed: root.daemon.dismissEid(eid)
                        onActivated: root.daemon.invoke(eid, "default")
                        onActionInvoked: (identifier) => root.daemon.invoke(eid, identifier)
                        onReplySubmitted: (text) => root.daemon.sendReply(eid, text)
                    }
                }
            }
        }
    }
}
