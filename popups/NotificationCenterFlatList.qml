import QtQuick
import ".."

// Flat notification history list view for NotificationCenter (when Grouped toggle is off).
ListView {
    id: historyList

    required property var daemon
    required property int selectedIndex
    required property int ageTick
    required property int maxListHeight

    visible: !!daemon && daemon.history.count > 0 && !daemon.groupByApp
    height: Math.min(maxListHeight, contentHeight)
    implicitHeight: height
    clip: true
    spacing: 6
    model: daemon ? daemon.history : null
    boundsBehavior: Flickable.StopAtBounds

    delegate: Rectangle {
        id: hCard
        required property int index
        required property int hid
        required property string appName
        required property string desktopEntry
        required property string summary
        required property string body
        required property string icon
        required property string glyph
        required property int urgency
        required property double ts
        readonly property bool isSelected: historyList.selectedIndex === index

        width: ListView.view.width
        implicitHeight: hBodyCol.implicitHeight + 16
        height: implicitHeight
        radius: Theme.notifRadius
        color: (isSelected || hCardM.containsMouse) ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.62)
        border.width: isSelected ? 2 : 1
        border.color: isSelected ? Theme.primary : (hCard.urgency === 2 ? Theme.alpha(Theme.error, 0.65) : Theme.outline_variant)

        MouseArea {
            id: hCardM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (!historyList.daemon) return;
                historyList.daemon.focusAppWindow(hCard.desktopEntry, hCard.appName);
                historyList.daemon.closeCenter();
            }
        }

        Column {
            id: hBodyCol
            anchors.left: parent.left; anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 10; anchors.rightMargin: 62; anchors.topMargin: 8
            spacing: 3

            Row {
                spacing: 6
                Image {
                    id: hCardIcon
                    visible: hCard.icon.length > 0 && status === Image.Ready
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14; height: 14
                    source: hCard.icon
                    sourceSize: Qt.size(28, 28)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }
                Text {
                    visible: hCard.glyph.length > 0 && !hCardIcon.visible
                    text: hCard.glyph
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                    color: hCard.urgency === 2 ? Theme.error : Theme.primary
                }
                Text {
                    text: hCard.appName
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                    color: Theme.on_surface_variant
                }
                Text {
                    text: "· " + (historyList.ageTick >= 0 && historyList.daemon ? historyList.daemon.formatAge(hCard.ts) : "")
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9)
                    color: Theme.outline
                }
            }

            Text {
                width: parent.width
                visible: hCard.summary.length > 0
                text: hCard.summary
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                color: Theme.foreground
            }

            Text {
                width: parent.width
                visible: hCard.body.length > 0
                text: historyList.daemon ? historyList.daemon.stripMarkup(hCard.body) : hCard.body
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
            anchors.topMargin: 6; anchors.rightMargin: 8
            spacing: 8

            Text {
                visible: hCard.appName.length > 0 && hCard.appName !== "System" && hCard.appName !== "Quickshell"
                readonly property bool appSnoozed: !!historyList.daemon && (historyList.daemon.snoozeRev >= 0) && historyList.daemon.isAppSnoozed(hCard.appName)
                text: Theme.icon("󰒲")
                font.family: Theme.iconFontFor("󰒲"); font.pixelSize: Theme.fontSizeSmall
                color: appSnoozed ? Theme.primary : (snzAppM.containsMouse ? Theme.primary : Theme.outline)
                MouseArea {
                    id: snzAppM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: if (historyList.daemon) historyList.daemon.cycleAppSnooze(hCard.appName)
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: hCard.appName.length > 0 && hCard.appName !== "System" && hCard.appName !== "Quickshell"
                readonly property bool appMuted: Config.isNotificationAppMuted(hCard.appName)
                text: Theme.icon(appMuted ? "󰂛" : "󰂚")
                font.family: Theme.iconFontFor(appMuted ? "󰂛" : "󰂚"); font.pixelSize: Theme.fontSizeSmall
                color: appMuted ? Theme.warning : (muteAppM.containsMouse ? Theme.primary : Theme.outline)
                MouseArea {
                    id: muteAppM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: Config.toggleMutedNotificationApp(hCard.appName)
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Theme.icon("󰅖")
                font.family: Theme.iconFontFor("󰅖"); font.pixelSize: Theme.fontSizeSmall
                color: rmHM.containsMouse ? Theme.error : Theme.outline
                MouseArea {
                    id: rmHM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: if (historyList.daemon) historyList.daemon.removeHistory(hCard.hid)
                }
            }
        }
    }
}
