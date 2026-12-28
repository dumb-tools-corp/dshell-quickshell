import QtQuick
import QtQuick.Layouts
import ".."

// Collapsible grouped notification stacks for NotificationCenter.
ListView {
    id: historyList

    required property var daemon
    property int selectedIndex: -1
    property int selectedHid: -1
    required property int ageTick
    required property int maxListHeight

    readonly property var groupsModel: (daemon && Array.isArray(daemon.groupedHistory)) ? daemon.groupedHistory : []

    function scrollToHid(hid) {
        if (hid < 0) return;
        const groups = historyList.groupsModel;
        for (let g = 0; g < groups.length; g++) {
            const items = groups[g] && Array.isArray(groups[g].items) ? groups[g].items : [];
            for (let i = 0; i < items.length; i++) {
                if (items[i] && items[i].hid === hid) {
                    historyList.positionViewAtIndex(g, ListView.Contain);
                    return;
                }
            }
        }
    }

    visible: !!daemon && daemon.history.count > 0
    height: Math.min(maxListHeight, contentHeight)
    implicitHeight: height
    clip: true
    spacing: 8
    model: groupsModel
    boundsBehavior: Flickable.StopAtBounds

    delegate: Rectangle {
        id: groupCard
        required property var modelData
        required property int index

        readonly property string groupAppName: String(modelData && modelData.appName || "System")
        readonly property int groupCount: Number(modelData && modelData.count) || 0
        readonly property bool groupExpanded: !!(modelData && modelData.expanded)
        readonly property var groupRule: (modelData && modelData.rule)
            ? modelData.rule
            : ({ banners: true, sound: true, lockscreen: true, priority: false, summary: false })
        readonly property var groupItems: (modelData && Array.isArray(modelData.items)) ? modelData.items : []
        readonly property var firstItem: groupItems.length > 0 ? groupItems[0] : null
        readonly property bool appActionable: groupAppName.length > 0 && groupAppName !== "System" && groupAppName !== "Quickshell"
        readonly property string resolvedGroupIcon: {
            const ic = firstItem && firstItem.icon ? String(firstItem.icon) : "";
            if (ic.length > 0) return ic;
            if (!historyList.daemon) return "";
            return historyList.daemon.iconForApp(groupAppName, historyList.daemon.historyRev, firstItem ? String(firstItem.desktopEntry || "") : "");
        }
        readonly property string firstGlyph: firstItem && firstItem.glyph ? String(firstItem.glyph) : ""

        width: ListView.view.width
        implicitHeight: groupCol.implicitHeight + 12
        height: implicitHeight
        radius: Theme.notifRadius
        color: Theme.alpha(Theme.foreground, 0.025)
        border.width: 1
        border.color: Theme.alpha(Theme.foreground, 0.08)
        clip: true

        ColumnLayout {
            id: groupCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 6
            spacing: 6

            // ---- Collapsible App Group Header ----
            Rectangle {
                id: groupHeader
                Layout.fillWidth: true
                implicitHeight: 30
                radius: Theme.controlRadius
                color: hdrMouse.containsMouse ? Theme.alpha(Theme.foreground, 0.05) : "transparent"

                MouseArea {
                    id: hdrMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (historyList.daemon) historyList.daemon.toggleGroup(groupCard.groupAppName)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 4
                    spacing: 6

                    // App icon
                    Item {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        Layout.alignment: Qt.AlignVCenter

                        Image {
                            id: grpIconImg
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            visible: groupCard.resolvedGroupIcon.length > 0 && status === Image.Ready
                            source: groupCard.resolvedGroupIcon
                            sourceSize: Qt.size(32, 32)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: !grpIconImg.visible && groupCard.firstGlyph.length > 0
                            text: Theme.icon(groupCard.firstGlyph)
                            font.family: Theme.iconFontFor(groupCard.firstGlyph)
                            font.pixelSize: Theme.iconPx(groupCard.firstGlyph, 14)
                            color: Theme.primary
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: !grpIconImg.visible && groupCard.firstGlyph.length === 0
                            text: groupCard.groupAppName.length > 0 ? groupCard.groupAppName.charAt(0).toUpperCase() : "?"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                            color: Theme.primary
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: groupCard.groupAppName
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                        color: groupCard.groupRule.banners ? Theme.foreground : Theme.on_surface_variant
                    }

                    // Count badge
                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: Math.max(18, grpCountText.implicitWidth + 8)
                        implicitHeight: 16
                        radius: Theme.controlRadius
                        color: Theme.alpha(Theme.primary, 0.16)
                        border.width: 1
                        border.color: Theme.alpha(Theme.primary, 0.35)

                        Text {
                            id: grpCountText
                            anchors.centerIn: parent
                            text: String(groupCard.groupCount)
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(8)
                            font.bold: true
                            color: Theme.primary
                        }
                    }

                    // Quick Mute toggle
                    Rectangle {
                        visible: groupCard.appActionable
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        radius: Theme.controlRadius
                        color: !groupCard.groupRule.banners
                               ? Theme.alpha(Theme.error, 0.16)
                               : (muteGrpM.containsMouse ? Theme.alpha(Theme.foreground, 0.08) : "transparent")
                        Accessible.role: Accessible.Button
                        Accessible.name: (!groupCard.groupRule.banners ? "Unmute " : "Mute ") + groupCard.groupAppName

                        M3Icon {
                            anchors.centerIn: parent
                            icon: groupCard.groupRule.banners ? "notifications_none" : "notifications_off"
                            size: Theme.sf(12)
                            color: !groupCard.groupRule.banners ? Theme.error : (muteGrpM.containsMouse ? Theme.foreground : Theme.outline)
                        }

                        MouseArea {
                            id: muteGrpM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (historyList.daemon) {
                                    historyList.daemon.setAppRule(groupCard.groupAppName, { banners: !groupCard.groupRule.banners });
                                }
                            }
                        }
                    }

                    // Quick Summary toggle
                    Rectangle {
                        visible: groupCard.appActionable
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        radius: Theme.controlRadius
                        color: groupCard.groupRule.summary
                               ? Theme.alpha(Theme.primary, 0.18)
                               : (sumGrpM.containsMouse ? Theme.alpha(Theme.foreground, 0.08) : "transparent")
                        Accessible.role: Accessible.Button
                        Accessible.name: (groupCard.groupRule.summary ? "Disable summary for " : "Deliver in summary for ") + groupCard.groupAppName

                        M3Icon {
                            anchors.centerIn: parent
                            icon: "schedule"
                            size: Theme.sf(12)
                            color: groupCard.groupRule.summary ? Theme.primary : (sumGrpM.containsMouse ? Theme.foreground : Theme.outline)
                        }

                        MouseArea {
                            id: sumGrpM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (historyList.daemon) {
                                    historyList.daemon.setAppRule(groupCard.groupAppName, { summary: !groupCard.groupRule.summary });
                                }
                            }
                        }
                    }

                    // Clear App Group button
                    Rectangle {
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        radius: Theme.controlRadius
                        color: clrGrpM.containsMouse ? Theme.alpha(Theme.error, 0.16) : "transparent"
                        Accessible.role: Accessible.Button
                        Accessible.name: "Clear all notifications from " + groupCard.groupAppName

                        M3Icon {
                            anchors.centerIn: parent
                            icon: "close"
                            size: Theme.sf(12)
                            color: clrGrpM.containsMouse ? Theme.error : Theme.outline
                        }

                        MouseArea {
                            id: clrGrpM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (historyList.daemon) historyList.daemon.clearAppGroup(groupCard.groupAppName)
                        }
                    }

                    // Expand/collapse indicator
                    M3Icon {
                        Layout.alignment: Qt.AlignVCenter
                        icon: groupCard.groupExpanded ? "expand_less" : "expand_more"
                        size: Theme.sf(14)
                        color: Theme.on_surface_variant
                    }
                }
            }

            // ---- Collapsed single-line preview ----
            RowLayout {
                visible: !groupCard.groupExpanded && !!groupCard.firstItem
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                Layout.bottomMargin: 2
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: {
                        if (!groupCard.firstItem) return "";
                        const s = String(groupCard.firstItem.summary || "").trim();
                        if (s.length > 0) return s;
                        const b = String(groupCard.firstItem.body || "");
                        return historyList.daemon ? historyList.daemon.stripMarkup(b) : b;
                    }
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    color: Theme.on_surface_variant
                }

                Text {
                    text: (historyList.ageTick >= 0 && historyList.daemon && groupCard.firstItem)
                          ? historyList.daemon.formatAge(groupCard.firstItem.ts)
                          : ""
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(8)
                    color: Theme.outline
                }
            }

            // ---- Expanded notification items ----
            ColumnLayout {
                visible: groupCard.groupExpanded
                Layout.fillWidth: true
                spacing: 5

                Repeater {
                    model: groupCard.groupExpanded ? groupCard.groupItems : []
                    delegate: Rectangle {
                        id: hCard
                        required property var modelData
                        readonly property int hid: Number(modelData && modelData.hid) || 0
                        readonly property string appName: String(modelData && modelData.appName || "System")
                        readonly property string desktopEntry: String(modelData && modelData.desktopEntry || "")
                        readonly property string summary: String(modelData && modelData.summary || "")
                        readonly property string body: String(modelData && modelData.body || "")
                        readonly property int urgency: Number(modelData && modelData.urgency) || 1
                        readonly property bool deferred: !!(modelData && modelData.deferred)
                        readonly property double ts: Number(modelData && modelData.ts) || 0
                        readonly property bool isSelected: historyList.selectedHid >= 0 && historyList.selectedHid === hid
                        readonly property bool showActions: isSelected || hCardM.containsMouse || snzAppM.containsMouse
                        readonly property bool appActionable: appName.length > 0 && appName !== "System" && appName !== "Quickshell"

                        Layout.fillWidth: true
                        implicitHeight: hBodyCol.implicitHeight + 16
                        radius: Theme.controlRadius
                        color: isSelected
                               ? Theme.alpha(Theme.primary, Theme.isDark ? 0.14 : 0.10)
                               : (showActions ? Theme.alpha(Theme.foreground, 0.06) : Theme.alpha(Theme.foreground, 0.02))
                        border.width: 1
                        border.color: isSelected
                                      ? Theme.alpha(Theme.primary, 0.55)
                                      : (urgency === 2 ? Theme.alpha(Theme.error, 0.55) : Theme.alpha(Theme.foreground, 0.06))
                        clip: true

                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                        MouseArea {
                            id: hCardM
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                if (!historyList.daemon) return;
                                if (mouse.button === Qt.RightButton) {
                                    historyList.daemon.removeHistory(hCard.hid);
                                    return;
                                }
                                historyList.daemon.focusAppWindow(hCard.desktopEntry, hCard.appName);
                                historyList.daemon.closeCenter();
                            }
                        }

                        ColumnLayout {
                            id: hBodyCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            anchors.topMargin: 8
                            spacing: 3

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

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
                                    color: hCard.urgency === 2 ? Theme.error : Theme.foreground
                                }

                                Rectangle {
                                    visible: hCard.deferred && !hCard.showActions
                                    implicitWidth: defLbl.implicitWidth + 8
                                    implicitHeight: 14
                                    radius: Theme.controlRadius
                                    color: Theme.alpha(Theme.primary, 0.14)

                                    Text {
                                        id: defLbl
                                        anchors.centerIn: parent
                                        text: "Summary"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(8)
                                        color: Theme.primary
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignVCenter
                                    visible: !hCard.showActions
                                    text: (historyList.ageTick >= 0 && historyList.daemon ? historyList.daemon.formatAge(hCard.ts) : "")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(8)
                                    color: Theme.outline
                                }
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
                            anchors.topMargin: 5
                            anchors.rightMargin: 6
                            spacing: 3
                            opacity: hCard.showActions ? 1.0 : 0.0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: 100 } }

                            Rectangle {
                                id: snzBtn
                                visible: hCard.appActionable
                                width: 22
                                height: 22
                                radius: Theme.radiusPill
                                color: snzAppM.containsMouse ? Theme.alpha(Theme.primary, 0.16) : "transparent"
                                readonly property bool appSnoozed: !!historyList.daemon && (historyList.daemon.snoozeRev >= 0) && historyList.daemon.isAppSnoozed(hCard.appName)
                                Accessible.role: Accessible.Button
                                Accessible.name: appSnoozed ? "Unsnooze " + hCard.appName : "Snooze " + hCard.appName

                                M3Icon {
                                    anchors.centerIn: parent
                                    icon: "snooze"
                                    size: Theme.sf(12)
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
                        }
                    }
                }
            }
        }
    }
}
