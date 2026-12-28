import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "../services"

// Floating toast overlay window for active desktop notifications.
// Positioned top-right directly below the bar, stacked by sender (appName).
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

    LazyLoader {
        active: !!root.daemon && root.daemon.entries.count > 0 && !ShellState.screenLocked

        PanelWindow {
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
            implicitWidth: Math.max(280, stack.implicitWidth)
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
                anchors.top: parent.bottomMode ? undefined : parent.top
                anchors.bottom: parent.bottomMode ? parent.bottom : undefined
                anchors.right: parent.right
                spacing: root.daemon.cardSpacing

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
                            color: Theme.surfaceContainer
                            border.width: 1
                            border.color: Theme.outline_variant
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
                            color: Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: Theme.outline_variant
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
                        }

                        // Sender stack count badge ("+2 more" / "Collapse")
                        Rectangle {
                            visible: toastWrap.isLead && toastWrap.sCount > 1
                            anchors.right: cardItem.right
                            anchors.rightMargin: 8
                            anchors.top: cardItem.top
                            anchors.topMargin: 7
                            z: 5
                            width: stackBadgeLbl.implicitWidth + 12
                            height: 18
                            radius: Theme.controlRadius
                            color: stackBadgeM.containsMouse ? Theme.primary : Theme.primaryContainer
                            border.width: 1
                            border.color: Theme.primary

                            Text {
                                id: stackBadgeLbl
                                anchors.centerIn: parent
                                text: toastWrap.isExpanded ? "Collapse" : ("+" + (toastWrap.sCount - 1) + " more")
                                color: stackBadgeM.containsMouse ? Theme.on_primary : Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                font.bold: true
                            }

                            MouseArea {
                                id: stackBadgeM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.expandedSender = (root.expandedSender === toastWrap.sKey) ? "" : toastWrap.sKey;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
