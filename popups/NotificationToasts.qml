import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "../services"

// Floating toast overlay window for active desktop notifications.
// Uses a fixed-size transparent layer window with a tight input Region mask around the stack
// so incoming, dismissed, or expanded toasts never trigger Wayland buffer reallocations.
Scope {
    id: root

    required property var daemon
    property string expandedSender: ""

    function senderKey(appName, eid) {
        const s = String(appName || "").trim().toLowerCase();
        return s.length > 0 ? s : ("#eid-" + eid);
    }

    function countForSender(key) {
        if (!root.daemon) return 1;
        let c = 0;
        const m = root.daemon.entries;
        for (let i = 0; i < m.count; i++) {
            const it = m.get(i);
            if (senderKey(it.appName, it.eid) === key) c++;
        }
        return c;
    }

    function isFirstForSender(idx, key) {
        if (!root.daemon) return true;
        const m = root.daemon.entries;
        for (let i = 0; i < idx; i++) {
            const it = m.get(i);
            if (senderKey(it.appName, it.eid) === key) return false;
        }
        return true;
    }

    Connections {
        target: root.daemon
        function onEntriesRevChanged() {
            if (root.expandedSender.length > 0 && root.countForSender(root.expandedSender) <= 1) {
                root.expandedSender = "";
            }
        }
    }

    LazyLoader {
        active: !!root.daemon && root.daemon.entries.count > 0 && !ShellState.screenLocked

        PanelWindow {
            id: toastWin
            readonly property bool bottomMode: ShellState.notificationsAtBottom
            screen: root.daemon.targetScreen
            anchors {
                top: !bottomMode
                bottom: bottomMode
                right: true
            }
            margins.top: ShellState.notificationTopMargin
            margins.bottom: ShellState.notificationBottomMargin
            margins.right: ShellState.notificationRightMargin
            // Fixed layer-surface dimensions avoid Wayland buffer reallocation flicker;
            // Region mask keeps the rest of the overlay 100% click-through.
            implicitWidth: 356
            implicitHeight: screen
                ? Math.max(240, screen.height - ShellState.notificationTopMargin - ShellState.notificationBottomMargin - 16)
                : 760
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            mask: Region {
                item: stack
            }

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-notifications"
            WlrLayershell.keyboardFocus: root.daemon.hasInlineReplyToast
                ? WlrKeyboardFocus.OnDemand
                : WlrKeyboardFocus.None

            Column {
                id: stack
                anchors.top: toastWin.bottomMode ? undefined : parent.top
                anchors.bottom: toastWin.bottomMode ? parent.bottom : undefined
                anchors.right: parent.right
                spacing: root.daemon.cardSpacing

                move: Transition {
                    NumberAnimation {
                        properties: "y"
                        duration: Theme.durationFast
                        easing.type: Theme.easingDecelerate
                    }
                }

                Repeater {
                    model: root.daemon.entries
                    delegate: Item {
                        id: toastWrap
                        required property int index
                        required property int eid
                        required property int rev
                        required property string key
                        required property string appName
                        required property string summary
                        required property string body
                        required property string icon
                        required property string glyph
                        required property int urgency
                        required property real value
                        required property int timeout
                        required property string actions
                        required property bool hasInlineReply
                        required property string inlineReplyPlaceholder

                        readonly property string sKey: root.senderKey(toastWrap.appName, toastWrap.eid)
                        readonly property int sCount: {
                            const _r = root.daemon.entriesRev;
                            return root.countForSender(sKey);
                        }
                        readonly property bool isLead: {
                            const _r = root.daemon.entriesRev;
                            return root.isFirstForSender(toastWrap.index, sKey);
                        }
                        readonly property bool isExpanded: root.expandedSender === sKey
                        readonly property bool shown: isLead || isExpanded
                        readonly property int deckExtra: (isLead && sCount > 1 && !isExpanded) ? (sCount >= 3 ? 11 : 6) : 0

                        visible: shown
                        width: shown ? cardItem.implicitWidth : 0
                        height: shown ? (cardItem.implicitHeight + deckExtra) : 0

                        // Third-layer deck edge when 3+ notifications from the same sender are stacked
                        Rectangle {
                            visible: toastWrap.isLead && toastWrap.sCount >= 3 && !toastWrap.isExpanded
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            anchors.bottom: parent.bottom
                            height: 10
                            radius: Theme.notifRadius
                            color: Theme.bg1
                            border.width: 0
                        }

                        // Second-layer deck edge peeking beneath grouped sender toasts
                        Rectangle {
                            visible: toastWrap.isLead && toastWrap.sCount > 1 && !toastWrap.isExpanded
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 7
                            anchors.rightMargin: 7
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: toastWrap.sCount >= 3 ? 5 : 0
                            height: 10
                            radius: Theme.notifRadius
                            color: Theme.cardBg
                            border.width: 0
                        }

                        NotificationCard {
                            id: cardItem
                            anchors.top: parent.top
                            anchors.right: parent.right
                            eid: toastWrap.eid
                            rev: toastWrap.rev
                            key: toastWrap.key
                            appName: toastWrap.appName
                            summary: toastWrap.summary
                            body: toastWrap.body
                            icon: toastWrap.icon
                            glyph: toastWrap.glyph
                            urgency: toastWrap.urgency
                            value: toastWrap.value
                            timeout: toastWrap.timeout
                            actions: toastWrap.actions
                            hasInlineReply: toastWrap.hasInlineReply
                            inlineReplyPlaceholder: toastWrap.inlineReplyPlaceholder
                            stackCount: toastWrap.isLead ? toastWrap.sCount : 1
                            stackExpanded: toastWrap.isExpanded

                            onExpired: root.daemon.expireEid(toastWrap.eid)
                            onDismissed: root.daemon.dismissEid(toastWrap.eid)
                            onActivated: {
                                if (toastWrap.isLead && toastWrap.sCount > 1 && !toastWrap.isExpanded) {
                                    root.expandedSender = toastWrap.sKey;
                                } else {
                                    root.daemon.invoke(toastWrap.eid, "default");
                                }
                            }
                            onActionInvoked: (identifier) => root.daemon.invoke(toastWrap.eid, identifier)
                            onReplySubmitted: (text) => root.daemon.sendReply(toastWrap.eid, text)
                            onToggleStackRequested: {
                                root.expandedSender = (root.expandedSender === toastWrap.sKey) ? "" : toastWrap.sKey;
                            }
                            onSnoozeAppRequested: (name) => {
                                root.daemon.cycleAppSnooze(name);
                                root.daemon.dismissEid(toastWrap.eid);
                            }
                        }
                    }
                }
            }
        }
    }
}
