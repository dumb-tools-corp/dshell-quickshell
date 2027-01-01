import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Reusable Notifications panel embedded inside SettingsPopup (Control Center)
// with back navigation, DND toggle, snoozed apps strip, scheduled summary, and grouped history.
ColumnLayout {
    id: root

    required property var daemon
    property bool showBack: true
    property bool active: false
    property int ageTick: 0
    signal backClicked()
    signal requestDismiss()

    spacing: Theme.spaceM

    Timer {
        interval: 60000
        running: root.active
        repeat: true
        onTriggered: root.ageTick++
    }

    readonly property var snoozedAppsList: {
        const _t = root.ageTick;
        const _rev = root.daemon ? root.daemon.snoozeRev : 0;
        const map = Config.notificationSnoozedUntil;
        if (!map || typeof map !== "object") return [];
        const now = Date.now();
        const out = [];
        for (const app in map) {
            const until = Number(map[app]) || 0;
            if (until > now) {
                const mins = Math.max(1, Math.ceil((until - now) / 60000));
                out.push({ appName: app, label: mins >= 60 ? (Math.ceil(mins / 60) + "h") : (mins + "m") });
            }
        }
        return out;
    }

    PanelHeader {
        showBack: root.showBack
        glyph: (root.daemon && root.daemon.dnd) ? "bell-off" : "bell"
        title: "Notifications"
        subtitle: {
            if (!root.daemon) return "";
            if (root.daemon.dnd) return "Do Not Disturb";
            const cnt = root.daemon.history.count;
            return cnt > 0 ? (cnt === 1 ? "1 saved" : (cnt + " saved")) : "";
        }
        onBackClicked: root.backClicked()

        BaseIconButton {
            visible: !!root.daemon && root.daemon.history.count > 0
            variant: "standard"
            danger: true
            buttonSize: 28
            iconSize: Theme.sf(14)
            icon: "trash-2"
            accessibleName: "Clear notification history"
            onClicked: if (root.daemon) root.daemon.clearHistory()
        }

        BaseIconButton {
            visible: !!root.daemon
            variant: (root.daemon && root.daemon.dnd) ? "filled" : "standard"
            buttonSize: 28
            iconSize: Theme.sf(14)
            checkable: true
            checked: !!(root.daemon && root.daemon.dnd)
            icon: (root.daemon && root.daemon.dnd) ? "bell-off" : "bell"
            accessibleName: (root.daemon && root.daemon.dnd) ? "Disable Do Not Disturb" : "Enable Do Not Disturb"
            onClicked: {
                if (!root.daemon) return;
                root.daemon.dnd = !root.daemon.dnd;
                root.daemon.announce("Do Not Disturb", root.daemon.dnd ? "On" : "Off");
            }
        }
    }

    BaseDivider {}

    // Snoozed Apps strip (1-click unsnooze)
    Flow {
        visible: root.snoozedAppsList.length > 0
        Layout.fillWidth: true
        spacing: Theme.spaceXS

        Text {
            height: 22
            verticalAlignment: Text.AlignVCenter
            text: "Snoozed:"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.weight: Font.DemiBold
            color: Theme.compoundBrandFg
        }

        Repeater {
            model: root.snoozedAppsList
            delegate: BaseChip {
                id: sChip
                required property var modelData
                variant: "filter"
                icon: "alarm-clock-off"
                label: sChip.modelData.appName + " (" + sChip.modelData.label + ") ×"
                chipHeight: 22
                onClicked: if (root.daemon) root.daemon.unsnoozeApp(sChip.modelData.appName)
            }
        }
    }

    // Scheduled Summary card
    BaseCard {
        id: summaryCard
        visible: !!root.daemon && root.daemon.summaryCount > 0
        Layout.fillWidth: true
        padding: 10
        spacing: Theme.spaceSNudge
        variant: "filled"
        radius: Theme.cardRadius
        color: Theme.brandBg2
        border.color: Theme.alpha(Theme.compoundBrandStroke, 0.45)

        readonly property string queuedAppsPreview: {
            const _rev = root.daemon ? root.daemon.summaryRev : 0;
            const q = (root.daemon && Array.isArray(root.daemon.summaryQueue)) ? root.daemon.summaryQueue : [];
            const seen = {};
            const names = [];
            for (let i = 0; i < q.length; i++) {
                const app = String((q[i] && q[i].appName) || "System");
                const k = app.toLowerCase();
                if (!seen[k]) {
                    seen[k] = true;
                    names.push(app);
                }
            }
            if (names.length === 0) return "";
            const shown = names.slice(0, 3).join(", ");
            return names.length > 3 ? (shown + " +" + (names.length - 3)) : shown;
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spaceSNudge

            BaseIcon {
                Layout.alignment: Qt.AlignVCenter
                icon: "clock"
                size: Theme.sf(14)
                color: Theme.compoundBrandFg
            }

            Text {
                Layout.alignment: Qt.AlignVCenter
                text: "Scheduled Summary"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.DemiBold
                color: Theme.fg1
            }

            BaseBadge {
                Layout.alignment: Qt.AlignVCenter
                text: String(root.daemon ? root.daemon.summaryCount : 0)
                appearance: "filled"
                tone: "brand"
                compact: true
            }

            Item { Layout.fillWidth: true }

            BaseButton {
                variant: "subtle"
                size: "xs"
                label: "Deliver Now"
                accessibleName: "Deliver scheduled summary now"
                onClicked: if (root.daemon) root.daemon.deliverSummaryNow()
            }
        }

        Text {
            Layout.fillWidth: true
            text: {
                const _rev = root.daemon ? root.daemon.summaryRev : 0;
                const times = (root.daemon && typeof root.daemon.summaryTimes === "function")
                    ? root.daemon.summaryTimes()
                    : ["09:00", "18:00"];
                const sched = times.length > 0 ? ("At " + times.join(" · ")) : "Manual delivery";
                return summaryCard.queuedAppsPreview.length > 0
                    ? (summaryCard.queuedAppsPreview + " · " + sched)
                    : sched;
            }
            elide: Text.ElideRight
            maximumLineCount: 1
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            color: Theme.fg3
        }
    }

    // Empty state
    BaseEmptyState {
        visible: !root.daemon || (root.daemon.history.count === 0 && root.daemon.summaryCount === 0)
        icon: (root.daemon && root.daemon.dnd) ? "bell-off" : "bell"
        title: "All caught up"
        subtitle: (root.daemon && root.daemon.dnd) ? "Do Not Disturb is silencing incoming alerts" : "No new notifications"
    }

    // Grouped history stacks list
    NotificationCenterFlatList {
        Layout.fillWidth: true
        daemon: root.daemon
        ageTick: root.ageTick
        nestedScroll: false
        maxListHeight: 10000
        onItemActivated: root.requestDismiss()
    }
}
