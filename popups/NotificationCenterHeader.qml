import QtQuick
import ".."

// Header bar, divider, and snoozed app chip strip for NotificationCenter.
Column {
    id: hdrRoot

    required property var daemon
    required property int ageTick

    spacing: Theme.spaceMNudge

    readonly property var snoozedAppsList: {
        const _t = hdrRoot.ageTick;
        const _rev = hdrRoot.daemon ? hdrRoot.daemon.snoozeRev : 0;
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

    // Header
    Item {
        width: parent.width
        height: 32

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spaceS

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Notifications"
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.fontSizeLarge
                font.bold: true
                color: Theme.fg1
            }

            BaseBadge {
                visible: !!hdrRoot.daemon && hdrRoot.daemon.history.count > 0
                anchors.verticalCenter: parent.verticalCenter
                text: String(hdrRoot.daemon ? hdrRoot.daemon.history.count : 0)
                appearance: "tint"
                tone: "brand"
                compact: true
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spaceSNudge

            BaseButton {
                visible: !!hdrRoot.daemon && hdrRoot.daemon.history.count > 0
                variant: "subtle"
                size: "xs"
                icon: "trash-2"
                label: "Clear"
                accessibleName: "Clear notification history"
                onClicked: if (hdrRoot.daemon) hdrRoot.daemon.clearHistory()
            }
        }
    }

    BaseDivider {}

    // Snoozed Apps strip (shown when any app is snoozed, 1-click unsnooze)
    Flow {
        visible: hdrRoot.snoozedAppsList.length > 0
        width: parent.width
        spacing: Theme.spaceXS

        Text {
            height: 22
            verticalAlignment: Text.AlignVCenter
            text: "Snoozed:"
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.sf(9)
            font.bold: true
            color: Theme.compoundBrandFg
        }

        Repeater {
            model: hdrRoot.snoozedAppsList
            delegate: BaseChip {
                id: sChip
                required property var modelData
                variant: "filter"
                icon: "alarm-clock-off"
                label: sChip.modelData.appName + " (" + sChip.modelData.label + ") ×"
                chipHeight: 22
                onClicked: if (hdrRoot.daemon) hdrRoot.daemon.unsnoozeApp(sChip.modelData.appName)
            }
        }
    }
}
