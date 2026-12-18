import QtQuick
import ".."

// Header bar, divider, and snoozed app chip strip for NotificationCenter.
Column {
    id: hdrRoot

    required property var daemon
    required property int ageTick

    spacing: 9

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
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Notifications"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeLarge
                font.bold: true
                color: Theme.foreground
            }

            Rectangle {
                visible: !!hdrRoot.daemon && hdrRoot.daemon.history.count > 0
                anchors.verticalCenter: parent.verticalCenter
                width: countLbl.implicitWidth + 10
                height: 18
                radius: Theme.isBrutalist ? 0 : 9
                color: Theme.alpha(Theme.foreground, 0.08)

                Text {
                    id: countLbl
                    anchors.centerIn: parent
                    text: String(hdrRoot.daemon ? hdrRoot.daemon.history.count : 0)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    font.bold: true
                    color: Theme.on_surface_variant
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Rectangle {
                width: dndContent.implicitWidth + 14
                height: 26
                radius: Theme.notifRadius
                color: (hdrRoot.daemon && hdrRoot.daemon.dnd)
                       ? Theme.alpha(Theme.warning, 0.14)
                       : (dndM.containsMouse ? Theme.alpha(Theme.foreground, 0.08) : "transparent")
                border.width: (hdrRoot.daemon && hdrRoot.daemon.dnd) ? 1 : 0
                border.color: Theme.alpha(Theme.warning, 0.55)
                Accessible.role: Accessible.Button
                Accessible.name: (hdrRoot.daemon && hdrRoot.daemon.dnd) ? "Disable Do Not Disturb" : "Enable Do Not Disturb"

                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                Row {
                    id: dndContent
                    anchors.centerIn: parent
                    spacing: 5

                    M3Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: (hdrRoot.daemon && hdrRoot.daemon.dnd) ? "notifications_off" : "notifications_none"
                        size: Theme.sf(12)
                        color: (hdrRoot.daemon && hdrRoot.daemon.dnd) ? Theme.warning : Theme.on_surface_variant
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: (hdrRoot.daemon && hdrRoot.daemon.dnd) ? "DND On" : "DND Off"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: !!(hdrRoot.daemon && hdrRoot.daemon.dnd)
                        color: (hdrRoot.daemon && hdrRoot.daemon.dnd) ? Theme.warning : Theme.on_surface_variant
                    }
                }

                MouseArea {
                    id: dndM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (hdrRoot.daemon) hdrRoot.daemon.dnd = !hdrRoot.daemon.dnd
                }
            }

            Rectangle {
                visible: !!hdrRoot.daemon && hdrRoot.daemon.history.count > 0
                width: clearContent.implicitWidth + 14
                height: 26
                radius: Theme.notifRadius
                color: clrM.containsMouse ? Theme.alpha(Theme.error, 0.14) : "transparent"
                border.width: 0
                Accessible.role: Accessible.Button
                Accessible.name: "Clear notification history"

                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                Row {
                    id: clearContent
                    anchors.centerIn: parent
                    spacing: 5

                    M3Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "delete"
                        size: Theme.sf(12)
                        color: clrM.containsMouse ? Theme.error : Theme.on_surface_variant
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Clear"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        color: clrM.containsMouse ? Theme.error : Theme.on_surface_variant
                    }
                }

                MouseArea {
                    id: clrM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (hdrRoot.daemon) hdrRoot.daemon.clearHistory()
                }
            }
        }
    }

    Rectangle { width: parent.width; height: 1; color: Theme.outline_variant }

    // Snoozed Apps strip (shown when any app is snoozed, 1-click unsnooze)
    Flow {
        visible: hdrRoot.snoozedAppsList.length > 0
        width: parent.width
        spacing: 5

        Text {
            height: 22
            verticalAlignment: Text.AlignVCenter
            text: "Snoozed:"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(9)
            font.bold: true
            color: Theme.primary
        }

        Repeater {
            model: hdrRoot.snoozedAppsList
            delegate: Rectangle {
                id: sChip
                required property var modelData
                width: sLbl.implicitWidth + 14
                height: 22
                radius: Theme.notifRadius
                color: sChipM.containsMouse ? Theme.alpha(Theme.primary, 0.26) : Theme.alpha(Theme.primary, 0.12)
                border.width: 1
                border.color: Theme.alpha(Theme.primary, 0.5)

                Text {
                    id: sLbl
                    anchors.centerIn: parent
                    textFormat: Text.StyledText
                    text: Theme.iconLabel("󰒲", sChip.modelData.appName + " (" + sChip.modelData.label + ") ×")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    font.bold: true
                    color: Theme.primary
                }

                MouseArea {
                    id: sChipM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (hdrRoot.daemon) hdrRoot.daemon.unsnoozeApp(sChip.modelData.appName)
                }
            }
        }
    }
}
