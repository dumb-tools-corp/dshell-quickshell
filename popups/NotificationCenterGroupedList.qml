import QtQuick
import Quickshell
import ".."

// Grouped-by-app collapsible history view for NotificationCenter.
Flickable {
    id: groupedFlick

    required property var daemon
    required property int selectedHid
    required property int ageTick
    required property int maxListHeight

    visible: !!daemon && daemon.history.count > 0 && daemon.groupByApp
    height: Math.min(maxListHeight, groupedCol.implicitHeight)
    implicitHeight: height
    contentWidth: width
    contentHeight: groupedCol.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    NumberAnimation {
        id: groupedScrollAnim
        target: groupedFlick
        property: "contentY"
        duration: 140
        easing.type: Easing.OutCubic
    }

    function scrollGroupedToItem(cardItem) {
        if (!cardItem || !groupedFlick.visible) return;
        const pt = cardItem.mapToItem(groupedCol, 0, 0);
        const top = pt.y;
        const bottom = top + cardItem.height;
        const pad = 6;
        const maxY = Math.max(0, groupedFlick.contentHeight - groupedFlick.height);
        let targetY = groupedFlick.contentY;
        if (top - pad < groupedFlick.contentY) {
            targetY = Math.max(0, top - pad);
        } else if (bottom + pad > groupedFlick.contentY + groupedFlick.height) {
            targetY = Math.min(maxY, bottom + pad - groupedFlick.height);
        } else {
            return;
        }
        groupedScrollAnim.stop();
        groupedScrollAnim.to = targetY;
        groupedScrollAnim.start();
    }

    ScriptModel {
        id: groupedModel
        values: (groupedFlick.daemon && groupedFlick.daemon.centerOpen && groupedFlick.daemon.groupByApp)
            ? groupedFlick.daemon.buildGroupedHistory()
            : []
        objectProp: "appName"
    }

    Column {
        id: groupedCol
        width: parent.width
        spacing: 6

        Repeater {
            model: groupedModel
            delegate: Column {
                id: grpSec
                required property var modelData
                readonly property bool multi: modelData.items.length > 1
                readonly property bool collapsed: multi && !!(groupedFlick.daemon && groupedFlick.daemon.collapsedApps[modelData.appName])
                width: groupedCol.width
                spacing: 4

                // Collapsible App Group Header (shown when an app has 2+ notifications)
                Rectangle {
                    visible: grpSec.multi
                    width: parent.width
                    height: 28
                    radius: Theme.notifRadius
                    color: grpHdrM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.45)
                    border.width: 1
                    border.color: grpSec.modelData.maxUrgency === 2 ? Theme.alpha(Theme.error, 0.55) : Theme.outline_variant

                    MouseArea {
                        id: grpHdrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: if (groupedFlick.daemon) groupedFlick.daemon.toggleAppCollapsed(grpSec.modelData.appName)
                    }

                    Row {
                        anchors.left: parent.left; anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Text {
                            text: grpSec.collapsed ? "▸" : "▾"
                            color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                        }
                        Image {
                            id: grpHdrIcon
                            visible: grpSec.modelData.icon.length > 0 && status === Image.Ready
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14; height: 14
                            source: grpSec.modelData.icon
                            sourceSize: Qt.size(28, 28)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                        }
                        Text {
                            visible: grpSec.modelData.glyph.length > 0 && !grpHdrIcon.visible
                            text: grpSec.modelData.glyph
                            color: grpSec.modelData.maxUrgency === 2 ? Theme.error : Theme.primary
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                        }
                        Text {
                            text: grpSec.modelData.appName
                            color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: cntG.implicitWidth + 8; height: 16; radius: Theme.notifRadius
                            color: Theme.alpha(Theme.primary, 0.18)
                            Text { id: cntG; anchors.centerIn: parent; text: String(grpSec.modelData.items.length); color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true }
                        }
                        Text {
                            visible: grpSec.collapsed && grpSec.modelData.items.length > 0
                            width: Math.max(40, grpSec.width - 210)
                            elide: Text.ElideRight
                            text: "· " + grpSec.modelData.items[0].summary
                            color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                        }
                    }

                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: grpSec.modelData.appName !== "System" && grpSec.modelData.appName !== "Quickshell"
                            readonly property bool appSnoozed: !!groupedFlick.daemon && (groupedFlick.daemon.snoozeRev >= 0) && groupedFlick.daemon.isAppSnoozed(grpSec.modelData.appName)
                            text: Theme.icon("󰒲")
                            font.family: Theme.iconFontFor("󰒲"); font.pixelSize: Theme.fontSizeSmall
                            color: appSnoozed ? Theme.primary : (gSnzM.containsMouse ? Theme.primary : Theme.outline)
                            MouseArea {
                                id: gSnzM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: if (groupedFlick.daemon) groupedFlick.daemon.cycleAppSnooze(grpSec.modelData.appName)
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: grpSec.modelData.appName !== "System" && grpSec.modelData.appName !== "Quickshell"
                            readonly property bool appMuted: Config.isNotificationAppMuted(grpSec.modelData.appName)
                            text: Theme.icon(appMuted ? "󰂛" : "󰂚")
                            font.family: Theme.iconFontFor(appMuted ? "󰂛" : "󰂚"); font.pixelSize: Theme.fontSizeSmall
                            color: appMuted ? Theme.warning : (gMuteM.containsMouse ? Theme.primary : Theme.outline)
                            MouseArea {
                                id: gMuteM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: Config.toggleMutedNotificationApp(grpSec.modelData.appName)
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Theme.icon("󰅖")
                            font.family: Theme.iconFontFor("󰅖"); font.pixelSize: Theme.fontSizeSmall
                            color: gClrM.containsMouse ? Theme.error : Theme.outline
                            MouseArea {
                                id: gClrM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: if (groupedFlick.daemon) groupedFlick.daemon.removeAppHistory(grpSec.modelData.appName)
                            }
                        }
                    }
                }

                // Notifications inside this app group
                Repeater {
                    model: grpSec.collapsed ? [] : grpSec.modelData.items
                    delegate: Rectangle {
                        id: gCard
                        required property var modelData
                        readonly property bool isSelected: groupedFlick.selectedHid === modelData.hid
                        onIsSelectedChanged: if (isSelected) Qt.callLater(() => groupedFlick.scrollGroupedToItem(gCard))
                        width: grpSec.width
                        implicitHeight: gBodyCol.implicitHeight + 14
                        height: implicitHeight
                        radius: Theme.notifRadius
                        color: (isSelected || gCardM.containsMouse) ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.62)
                        border.width: isSelected ? 2 : 1
                        border.color: isSelected ? Theme.primary : (gCard.modelData.urgency === 2 ? Theme.alpha(Theme.error, 0.65) : Theme.outline_variant)

                        MouseArea {
                            id: gCardM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!groupedFlick.daemon) return;
                                groupedFlick.daemon.focusAppWindow(gCard.modelData.desktopEntry, gCard.modelData.appName);
                                groupedFlick.daemon.closeCenter();
                            }
                        }

                        Column {
                            id: gBodyCol
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                            anchors.leftMargin: 10; anchors.rightMargin: (!grpSec.multi) ? 62 : 28; anchors.topMargin: 7
                            spacing: 2

                            Row {
                                spacing: 6
                                Image {
                                    id: gCardIcon
                                    visible: !grpSec.multi && gCard.modelData.icon.length > 0 && status === Image.Ready
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14; height: 14
                                    source: gCard.modelData.icon
                                    sourceSize: Qt.size(28, 28)
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                }
                                Text {
                                    visible: !grpSec.multi && gCard.modelData.glyph.length > 0 && !gCardIcon.visible
                                    text: gCard.modelData.glyph
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                    color: gCard.modelData.urgency === 2 ? Theme.error : Theme.primary
                                }
                                Text {
                                    visible: !grpSec.multi
                                    text: gCard.modelData.appName
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                                    color: Theme.on_surface_variant
                                }
                                Text {
                                    text: (grpSec.multi ? "" : "· ") + (groupedFlick.ageTick >= 0 && groupedFlick.daemon ? groupedFlick.daemon.formatAge(gCard.modelData.ts) : "")
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9)
                                    color: Theme.outline
                                }
                            }

                            Text {
                                width: parent.width
                                visible: gCard.modelData.summary.length > 0
                                text: gCard.modelData.summary
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                color: Theme.foreground
                            }

                            Text {
                                width: parent.width
                                visible: gCard.modelData.body.length > 0
                                text: groupedFlick.daemon ? groupedFlick.daemon.stripMarkup(gCard.modelData.body) : gCard.modelData.body
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                                color: Theme.alpha(Theme.foreground, 0.8)
                            }
                        }

                        Row {
                            anchors.top: parent.top; anchors.right: parent.right
                            anchors.topMargin: 5; anchors.rightMargin: 8
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !grpSec.multi && gCard.modelData.appName.length > 0
                                         && gCard.modelData.appName !== "System" && gCard.modelData.appName !== "Quickshell"
                                readonly property bool appSnoozed: !!groupedFlick.daemon && (groupedFlick.daemon.snoozeRev >= 0) && groupedFlick.daemon.isAppSnoozed(gCard.modelData.appName)
                                text: Theme.icon("󰒲")
                                font.family: Theme.iconFontFor("󰒲"); font.pixelSize: Theme.fontSizeSmall
                                color: appSnoozed ? Theme.primary : (gSingleSnzM.containsMouse ? Theme.primary : Theme.outline)
                                MouseArea {
                                    id: gSingleSnzM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: if (groupedFlick.daemon) groupedFlick.daemon.cycleAppSnooze(gCard.modelData.appName)
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !grpSec.multi && gCard.modelData.appName.length > 0
                                         && gCard.modelData.appName !== "System" && gCard.modelData.appName !== "Quickshell"
                                readonly property bool appMuted: Config.isNotificationAppMuted(gCard.modelData.appName)
                                text: Theme.icon(appMuted ? "󰂛" : "󰂚")
                                font.family: Theme.iconFontFor(appMuted ? "󰂛" : "󰂚"); font.pixelSize: Theme.fontSizeSmall
                                color: appMuted ? Theme.warning : (gSingleMuteM.containsMouse ? Theme.primary : Theme.outline)
                                MouseArea {
                                    id: gSingleMuteM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: Config.toggleMutedNotificationApp(gCard.modelData.appName)
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Theme.icon("󰅖")
                                font.family: Theme.iconFontFor("󰅖"); font.pixelSize: Theme.fontSizeSmall
                                color: gRmM.containsMouse ? Theme.error : Theme.outline
                                MouseArea {
                                    id: gRmM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: if (groupedFlick.daemon) groupedFlick.daemon.removeHistory(gCard.modelData.hid)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
