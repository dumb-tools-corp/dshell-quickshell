import QtQuick
import QtQuick.Layouts
import ".."

// Notification history list view for NotificationCenter.
ListView {
    id: historyList

    required property var daemon
    required property int selectedIndex
    required property int ageTick
    required property int maxListHeight

    visible: !!daemon && daemon.history.count > 0
    height: Math.min(maxListHeight, contentHeight)
    implicitHeight: height
    clip: true
    spacing: 7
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
        readonly property string resolvedIcon: icon.length > 0
            ? icon
            : (historyList.daemon ? historyList.daemon.iconForApp(appName, historyList.daemon.historyRev, desktopEntry) : "")
        readonly property bool showActions: isSelected || hCardM.containsMouse
        readonly property bool appActionable: appName.length > 0 && appName !== "System" && appName !== "Quickshell"
        readonly property color accent: urgency === 2 ? Theme.error : Theme.primary

        width: ListView.view.width
        implicitHeight: hBodyCol.implicitHeight + 18
        height: implicitHeight
        radius: Theme.notifRadius
        color: isSelected
               ? Theme.alpha(Theme.primary, Theme.isDark ? 0.14 : 0.10)
               : (hCardM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.48))
        border.width: isSelected ? 2 : 1
        border.color: isSelected
                      ? Theme.primary
                      : (urgency === 2 ? Theme.alpha(Theme.error, 0.65) : Theme.outline_variant)
        clip: true

        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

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

        ColumnLayout {
            id: hBodyCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 11
            anchors.rightMargin: 62
            anchors.topMargin: 9
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                spacing: 7

                // Application icon directly next to the application name.
                Rectangle {
                    Layout.preferredWidth: 20
                    Layout.preferredHeight: 20
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.isBrutalist ? 0 : 5
                    color: Theme.alpha(hCard.accent, 0.14)

                    Image {
                        id: hCardIcon
                        anchors.centerIn: parent
                        width: 15
                        height: 15
                        visible: hCard.resolvedIcon.length > 0 && status === Image.Ready
                        source: hCard.resolvedIcon
                        sourceSize: Qt.size(32, 32)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !hCardIcon.visible && hCard.glyph.length > 0
                        text: Theme.icon(hCard.glyph)
                        font.family: Theme.iconFontFor(hCard.glyph)
                        font.pixelSize: Theme.iconPx(hCard.glyph, 14)
                        color: hCard.accent
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !hCardIcon.visible && hCard.glyph.length === 0
                        text: hCard.appName.length > 0 ? hCard.appName.charAt(0).toUpperCase() : "?"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                        color: hCard.accent
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: hCard.appName.length > 0 ? hCard.appName : "System"
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.bold: true
                    color: hCard.accent
                }

                Text {
                    id: hAge
                    Layout.alignment: Qt.AlignVCenter
                    text: (historyList.ageTick >= 0 && historyList.daemon ? historyList.daemon.formatAge(hCard.ts) : "")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    color: Theme.outline
                }
            }

            Text {
                Layout.fillWidth: true
                visible: hCard.summary.length > 0
                text: hCard.summary
                textFormat: Text.PlainText
                elide: Text.ElideRight
                maximumLineCount: 1
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: Theme.foreground
            }

            Text {
                Layout.fillWidth: true
                visible: hCard.body.length > 0
                text: historyList.daemon ? historyList.daemon.stripMarkup(hCard.body) : hCard.body
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                color: Theme.alpha(Theme.foreground, 0.78)
            }
        }

        Row {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 6
            anchors.rightMargin: 7
            spacing: 3
            opacity: hCard.showActions ? 1.0 : 0.55
            Behavior on opacity { NumberAnimation { duration: 100 } }

            Rectangle {
                id: snzBtn
                visible: hCard.appActionable
                width: 24
                height: 24
                radius: Theme.isBrutalist ? 0 : 4
                color: snzAppM.containsMouse ? Theme.alpha(Theme.primary, 0.16) : "transparent"
                readonly property bool appSnoozed: !!historyList.daemon && (historyList.daemon.snoozeRev >= 0) && historyList.daemon.isAppSnoozed(hCard.appName)
                Accessible.role: Accessible.Button
                Accessible.name: appSnoozed ? "Unsnooze " + hCard.appName : "Snooze " + hCard.appName

                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("󰒲")
                    font.family: Theme.iconFontFor("󰒲")
                    font.pixelSize: Theme.iconPx("󰒲", Theme.fontSizeSmall)
                    color: snzBtn.appSnoozed ? Theme.primary : (snzAppM.containsMouse ? Theme.primary : Theme.outline)
                }
                MouseArea {
                    id: snzAppM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (historyList.daemon) historyList.daemon.cycleAppSnooze(hCard.appName)
                }
            }

            Rectangle {
                width: 24
                height: 24
                radius: Theme.isBrutalist ? 0 : 4
                color: rmHM.containsMouse ? Theme.alpha(Theme.error, 0.16) : "transparent"
                Accessible.role: Accessible.Button
                Accessible.name: "Dismiss notification"

                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("󰅖")
                    font.family: Theme.iconFontFor("󰅖")
                    font.pixelSize: Theme.iconPx("󰅖", Theme.fontSizeSmall)
                    color: rmHM.containsMouse ? Theme.error : Theme.outline
                }
                MouseArea {
                    id: rmHM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (historyList.daemon) historyList.daemon.removeHistory(hCard.hid)
                }
            }
        }
    }
}
