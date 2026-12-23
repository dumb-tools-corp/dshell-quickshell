import QtQuick
import ".."

// Header bar, divider, and snoozed app chip strip for NotificationCenter.
Column {
    id: hdrRoot

    required property var daemon
    required property int ageTick
    property bool rulesOpen: false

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
                width: countLbl.implicitWidth + 12
                height: 18
                radius: Theme.radiusPill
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
                width: rulesContent.implicitWidth + 12
                height: 26
                radius: Theme.notifRadius
                color: hdrRoot.rulesOpen
                       ? Theme.alpha(Theme.primary, 0.16)
                       : (rulesM.containsMouse ? Theme.alpha(Theme.foreground, 0.08) : "transparent")
                border.width: hdrRoot.rulesOpen ? 1 : 0
                border.color: Theme.alpha(Theme.primary, 0.55)
                Accessible.role: Accessible.Button
                Accessible.name: "Toggle notification rules"

                Row {
                    id: rulesContent
                    anchors.centerIn: parent
                    spacing: 4

                    M3Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "tune"
                        size: Theme.sf(12)
                        color: hdrRoot.rulesOpen ? Theme.primary : Theme.on_surface_variant
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Rules"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: hdrRoot.rulesOpen
                        color: hdrRoot.rulesOpen ? Theme.primary : Theme.on_surface_variant
                    }
                }

                MouseArea {
                    id: rulesM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: hdrRoot.rulesOpen = !hdrRoot.rulesOpen
                }
            }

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

    // Collapsible Smart Auto-DND & Per-App Notification Rules drawer
    Rectangle {
        visible: hdrRoot.rulesOpen
        width: parent.width
        height: rulesCol.implicitHeight + 16
        radius: Theme.notifRadius
        color: Theme.surfaceContainerLow
        border.width: 1
        border.color: Theme.outline_variant

        readonly property var knownApps: {
            const _rev = hdrRoot.daemon ? hdrRoot.daemon.historyRev : 0;
            const seen = {};
            const out = [];
            function addApp(name) {
                const s = String(name || "").trim();
                const k = s.toLowerCase();
                if (!k || k === "quickshell" || k === "system" || seen[k]) return;
                seen[k] = true;
                out.push(s);
            }
            const m = Array.isArray(Config.notificationMutedApps) ? Config.notificationMutedApps : [];
            const p = Array.isArray(Config.notificationPriorityApps) ? Config.notificationPriorityApps : [];
            for (let i = 0; i < m.length; i++) addApp(m[i]);
            for (let i = 0; i < p.length; i++) addApp(p[i]);
            if (hdrRoot.daemon && hdrRoot.daemon.history) {
                for (let i = 0; i < hdrRoot.daemon.history.count; i++) {
                    addApp(hdrRoot.daemon.history.get(i).appName);
                }
            }
            return out.slice(0, 8);
        }

        Column {
            id: rulesCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            spacing: 6

            Text {
                text: "SMART AUTO-DND"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(8)
                font.bold: true
                font.letterSpacing: 0.9
                color: Theme.on_surface_variant
            }

            Flow {
                width: parent.width
                spacing: 5

                RuleToggleChip {
                    label: "Fullscreen"
                    checked: Config.notificationAutoDndFullscreen
                    onClicked: Config.set("notificationAutoDndFullscreen", !Config.notificationAutoDndFullscreen)
                }
                RuleToggleChip {
                    label: "Recording / Share"
                    checked: Config.notificationAutoDndRecording
                    onClicked: Config.set("notificationAutoDndRecording", !Config.notificationAutoDndRecording)
                }
                RuleToggleChip {
                    label: "Sounds"
                    checked: Config.notificationSounds
                    onClicked: Config.set("notificationSounds", !Config.notificationSounds)
                }
            }

            Rectangle {
                visible: parent.parent.knownApps.length > 0
                width: parent.width
                height: 1
                color: Theme.outline_variant
            }

            Text {
                visible: parent.parent.knownApps.length > 0
                text: "APP RULES (MUTE / BYPASS DND)"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(8)
                font.bold: true
                font.letterSpacing: 0.9
                color: Theme.on_surface_variant
            }

            Repeater {
                model: parent.parent.knownApps
                delegate: Item {
                    id: appRuleRow
                    required property string modelData
                    readonly property bool muted: Config.isNotificationAppMuted(modelData)
                    readonly property bool prio: Config.isNotificationAppPriority(modelData)
                    width: rulesCol.width
                    height: 24

                    Text {
                        anchors.left: parent.left
                        anchors.right: appBtns.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: appRuleRow.modelData
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        color: appRuleRow.muted ? Theme.on_surface_variant : Theme.foreground
                    }

                    Row {
                        id: appBtns
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Rectangle {
                            width: 44
                            height: 20
                            color: appRuleRow.prio ? Theme.primaryContainer : "transparent"
                            border.width: 1
                            border.color: appRuleRow.prio ? Theme.primary : Theme.outline_variant
                            Text {
                                anchors.centerIn: parent
                                text: "VIP"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(8)
                                font.bold: appRuleRow.prio
                                color: appRuleRow.prio ? Theme.primary : Theme.on_surface_variant
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Config.toggleNotificationAppPriority(appRuleRow.modelData)
                            }
                        }

                        Rectangle {
                            width: 44
                            height: 20
                            color: appRuleRow.muted ? Theme.alpha(Theme.error, 0.18) : "transparent"
                            border.width: 1
                            border.color: appRuleRow.muted ? Theme.error : Theme.outline_variant
                            Text {
                                anchors.centerIn: parent
                                text: "MUTE"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(8)
                                font.bold: appRuleRow.muted
                                color: appRuleRow.muted ? Theme.error : Theme.on_surface_variant
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Config.toggleNotificationAppMuted(appRuleRow.modelData)
                            }
                        }
                    }
                }
            }
        }
    }

    component RuleToggleChip: Rectangle {
        id: rtc
        property string label: ""
        property bool checked: false
        signal clicked()
        width: rtcLbl.implicitWidth + 14
        height: 22
        color: rtc.checked ? Theme.primaryContainer : "transparent"
        border.width: 1
        border.color: rtc.checked ? Theme.primary : Theme.outline_variant
        Text {
            id: rtcLbl
            anchors.centerIn: parent
            text: (rtc.checked ? "✓ " : "") + rtc.label
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(9)
            font.bold: rtc.checked
            color: rtc.checked ? Theme.primary : Theme.on_surface_variant
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: rtc.clicked()
        }
    }
}
