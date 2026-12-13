import QtQuick
import ".."

// Header bar, divider, and muted/snoozed app chip strips for NotificationCenter.
Column {
    id: hdrRoot

    required property var daemon
    required property int ageTick

    spacing: 10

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
        height: 28

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            M3Icon {
                anchors.verticalCenter: parent.verticalCenter
                icon: (hdrRoot.daemon && hdrRoot.daemon.dnd) ? "notifications_off" : "notifications"
                size: Theme.sf(16)
                color: (hdrRoot.daemon && hdrRoot.daemon.dnd) ? Theme.warning : Theme.primary
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Notifications"
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; font.bold: true
                color: Theme.foreground
            }
            Text {
                visible: !!hdrRoot.daemon && hdrRoot.daemon.history.count > 0
                anchors.verticalCenter: parent.verticalCenter
                text: "(" + (hdrRoot.daemon ? hdrRoot.daemon.history.count : 0) + ")"
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                color: Theme.on_surface_variant
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Rectangle {
                visible: !!hdrRoot.daemon && hdrRoot.daemon.history.count > 1
                width: grpLbl.implicitWidth + 12
                height: 24; radius: Theme.notifRadius
                color: (hdrRoot.daemon && hdrRoot.daemon.groupByApp) ? Theme.alpha(Theme.primary, 0.18) : Theme.surface_variant
                border.width: 1; border.color: (hdrRoot.daemon && hdrRoot.daemon.groupByApp) ? Theme.primary : Theme.outline_variant
                Text {
                    id: grpLbl; anchors.centerIn: parent
                    text: (hdrRoot.daemon && hdrRoot.daemon.groupByApp) ? "Grouped" : "Flat"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: !!(hdrRoot.daemon && hdrRoot.daemon.groupByApp)
                    color: (hdrRoot.daemon && hdrRoot.daemon.groupByApp) ? Theme.primary : Theme.on_surface_variant
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: if (hdrRoot.daemon) hdrRoot.daemon.groupByApp = !hdrRoot.daemon.groupByApp
                }
            }

            Rectangle {
                width: dndLbl.implicitWidth + 14
                height: 24; radius: Theme.notifRadius
                color: (hdrRoot.daemon && hdrRoot.daemon.dnd) ? Theme.alpha(Theme.warning, 0.2) : Theme.surface_variant
                border.width: 1; border.color: (hdrRoot.daemon && hdrRoot.daemon.dnd) ? Theme.warning : Theme.outline_variant
                Text {
                    id: dndLbl; anchors.centerIn: parent
                    text: (hdrRoot.daemon && hdrRoot.daemon.dnd) ? "DND On" : "DND Off"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: !!(hdrRoot.daemon && hdrRoot.daemon.dnd)
                    color: (hdrRoot.daemon && hdrRoot.daemon.dnd) ? Theme.warning : Theme.on_surface_variant
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: if (hdrRoot.daemon) hdrRoot.daemon.dnd = !hdrRoot.daemon.dnd
                }
            }

            Rectangle {
                visible: !!hdrRoot.daemon && hdrRoot.daemon.history.count > 0
                width: clrLbl.implicitWidth + 14
                height: 24; radius: Theme.notifRadius
                color: clrM.containsMouse ? Theme.alpha(Theme.error, 0.2) : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text {
                    id: clrLbl; anchors.centerIn: parent
                    text: "Clear"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                    color: clrM.containsMouse ? Theme.error : Theme.on_surface_variant
                }
                MouseArea {
                    id: clrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: if (hdrRoot.daemon) hdrRoot.daemon.clearHistory()
                }
            }
        }
    }

    Rectangle { width: parent.width; height: 1; color: Theme.outline_variant }

    // Muted Apps strip (shown when any app is muted, 1-click unmute)
    Flow {
        visible: Array.isArray(Config.mutedNotificationApps) && Config.mutedNotificationApps.length > 0
        width: parent.width
        spacing: 5

        Text {
            height: 22
            verticalAlignment: Text.AlignVCenter
            text: "Muted:"
            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
            color: Theme.warning
        }

        Repeater {
            model: Array.isArray(Config.mutedNotificationApps) ? Config.mutedNotificationApps : []
            delegate: Rectangle {
                id: mChip
                required property string modelData
                width: mLbl.implicitWidth + 14; height: 22; radius: Theme.notifRadius
                color: mChipM.containsMouse ? Theme.alpha(Theme.warning, 0.28) : Theme.alpha(Theme.warning, 0.14)
                border.width: 1; border.color: Theme.alpha(Theme.warning, 0.55)
                Text {
                    id: mLbl; anchors.centerIn: parent
                    text: "󰂛 " + mChip.modelData + " ×"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                    color: Theme.warning
                }
                MouseArea {
                    id: mChipM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: Config.toggleMutedNotificationApp(mChip.modelData)
                }
            }
        }
    }

    // Snoozed Apps strip (shown when any app is snoozed, 1-click unsnooze)
    Flow {
        visible: hdrRoot.snoozedAppsList.length > 0
        width: parent.width
        spacing: 5

        Text {
            height: 22
            verticalAlignment: Text.AlignVCenter
            text: "Snoozed:"
            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
            color: Theme.primary
        }

        Repeater {
            model: hdrRoot.snoozedAppsList
            delegate: Rectangle {
                id: sChip
                required property var modelData
                width: sLbl.implicitWidth + 14; height: 22; radius: Theme.notifRadius
                color: sChipM.containsMouse ? Theme.alpha(Theme.primary, 0.28) : Theme.alpha(Theme.primary, 0.14)
                border.width: 1; border.color: Theme.alpha(Theme.primary, 0.55)
                Text {
                    id: sLbl; anchors.centerIn: parent
                    text: "󰒲 " + sChip.modelData.appName + " (" + sChip.modelData.label + ") ×"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                    color: Theme.primary
                }
                MouseArea {
                    id: sChipM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: if (hdrRoot.daemon) hdrRoot.daemon.unsnoozeApp(sChip.modelData.appName)
                }
            }
        }
    }
}
