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
    property bool nestedScroll: true
    signal itemActivated()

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
    height: nestedScroll ? Math.min(maxListHeight, contentHeight) : contentHeight
    implicitHeight: height
    interactive: nestedScroll
    clip: true
    spacing: Theme.spaceS
    model: groupsModel
    boundsBehavior: Flickable.StopAtBounds

    delegate: BaseCard {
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
        variant: "filled"
        padding: Theme.spaceSNudge
        spacing: Theme.spaceSNudge
        radius: Theme.cardRadius
        color: Theme.bg1
        border.color: Theme.stroke2

        ColumnLayout {
            id: groupCol
            Layout.fillWidth: true
            spacing: Theme.spaceSNudge

            // ---- Collapsible App Group Header ----
            Rectangle {
                id: groupHeader
                Layout.fillWidth: true
                implicitHeight: 30
                radius: Theme.controlRadius
                color: hdrMouse.containsMouse ? Theme.subtleBgHover : Theme.subtleBg

                MouseArea {
                    id: hdrMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (historyList.daemon) historyList.daemon.toggleGroup(groupCard.groupAppName)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.spaceSNudge
                    anchors.rightMargin: Theme.spaceXS
                    spacing: Theme.spaceSNudge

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
                        BaseIcon {
                            anchors.centerIn: parent
                            visible: !grpIconImg.visible && groupCard.firstGlyph.length > 0
                            icon: groupCard.firstGlyph
                            size: 14
                            color: Theme.compoundBrandFg
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: !grpIconImg.visible && groupCard.firstGlyph.length === 0
                            text: groupCard.groupAppName.length > 0 ? groupCard.groupAppName.charAt(0).toUpperCase() : "?"
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                            color: Theme.compoundBrandFg
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: groupCard.groupAppName
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                        color: groupCard.groupRule.banners ? Theme.fg1 : Theme.fg3
                    }

                    // Count badge
                    BaseBadge {
                        Layout.alignment: Qt.AlignVCenter
                        text: String(groupCard.groupCount)
                        appearance: "tint"
                        tone: "brand"
                        compact: true
                    }

                    // Quick Mute toggle
                    BaseIconButton {
                        visible: groupCard.appActionable
                        buttonSize: 22
                        iconSize: Theme.sf(12)
                        variant: "transparent"
                        icon: groupCard.groupRule.banners ? "bell" : "bell-off"
                        danger: !groupCard.groupRule.banners
                        checkable: !groupCard.groupRule.banners
                        checked: !groupCard.groupRule.banners
                        accessibleName: (!groupCard.groupRule.banners ? "Unmute " : "Mute ") + groupCard.groupAppName
                        onClicked: {
                            if (historyList.daemon) {
                                historyList.daemon.setAppRule(groupCard.groupAppName, { banners: !groupCard.groupRule.banners });
                            }
                        }
                    }

                    // Quick Summary toggle
                    BaseIconButton {
                        visible: groupCard.appActionable
                        buttonSize: 22
                        iconSize: Theme.sf(12)
                        variant: "transparent"
                        icon: "clock"
                        checkable: groupCard.groupRule.summary
                        checked: groupCard.groupRule.summary
                        accessibleName: (groupCard.groupRule.summary ? "Disable summary for " : "Deliver in summary for ") + groupCard.groupAppName
                        onClicked: {
                            if (historyList.daemon) {
                                historyList.daemon.setAppRule(groupCard.groupAppName, { summary: !groupCard.groupRule.summary });
                            }
                        }
                    }

                    // Clear App Group button
                    BaseIconButton {
                        buttonSize: 22
                        iconSize: Theme.sf(12)
                        variant: "transparent"
                        danger: true
                        icon: "x"
                        accessibleName: "Clear all notifications from " + groupCard.groupAppName
                        onClicked: if (historyList.daemon) historyList.daemon.clearAppGroup(groupCard.groupAppName)
                    }

                    // Expand/collapse indicator
                    BaseIcon {
                        Layout.alignment: Qt.AlignVCenter
                        icon: groupCard.groupExpanded ? "chevron-up" : "chevron-down"
                        size: Theme.sf(14)
                        color: Theme.fg3
                    }
                }
            }

            // ---- Collapsed single-line preview ----
            RowLayout {
                visible: !groupCard.groupExpanded && !!groupCard.firstItem
                Layout.fillWidth: true
                Layout.leftMargin: Theme.spaceS
                Layout.rightMargin: Theme.spaceS
                Layout.bottomMargin: Theme.spaceXXS
                spacing: Theme.spaceSNudge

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
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.sf(9)
                    color: Theme.fg3
                }

                Text {
                    text: (historyList.ageTick >= 0 && historyList.daemon && groupCard.firstItem)
                          ? historyList.daemon.formatAge(groupCard.firstItem.ts)
                          : ""
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.sf(8)
                    color: Theme.fg4
                }
            }

            // ---- Expanded notification items ----
            ColumnLayout {
                visible: groupCard.groupExpanded
                Layout.fillWidth: true
                spacing: Theme.spaceXS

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
                        readonly property bool showActions: isSelected || hCardM.containsMouse || snzBtn.hovered
                        readonly property bool appActionable: appName.length > 0 && appName !== "System" && appName !== "Quickshell"

                        Layout.fillWidth: true
                        implicitHeight: hBodyCol.implicitHeight + Theme.spaceM
                        radius: Theme.controlRadius
                        color: isSelected
                               ? Theme.subtleBgSelected
                               : (showActions ? Theme.subtleBgHover : Theme.bg2)
                        border.width: Theme.strokeThin
                        border.color: isSelected
                                      ? Theme.compoundBrandStroke
                                      : (urgency === 2 ? Theme.alpha(Theme.error, 0.55) : Theme.stroke2)
                        clip: true

                        Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }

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
                                historyList.itemActivated();
                            }
                        }

                        ColumnLayout {
                            id: hBodyCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: Theme.spaceMNudge
                            anchors.rightMargin: Theme.spaceMNudge
                            anchors.topMargin: Theme.spaceS
                            spacing: Theme.spaceXXS

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSNudge

                                Text {
                                    Layout.fillWidth: true
                                    visible: hCard.summary.length > 0
                                    text: hCard.summary
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                    color: hCard.urgency === 2 ? Theme.error : Theme.fg1
                                }

                                BaseBadge {
                                    visible: hCard.deferred && !hCard.showActions
                                    text: "Summary"
                                    appearance: "tint"
                                    tone: "brand"
                                    compact: true
                                }

                                Text {
                                    Layout.alignment: Qt.AlignVCenter
                                    visible: !hCard.showActions
                                    text: (historyList.ageTick >= 0 && historyList.daemon ? historyList.daemon.formatAge(hCard.ts) : "")
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: Theme.sf(8)
                                    color: Theme.fg4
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
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.sf(10)
                                color: Theme.fg2
                            }
                        }

                        Row {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.topMargin: Theme.spaceXS
                            anchors.rightMargin: Theme.spaceSNudge
                            spacing: Theme.spaceXXS
                            opacity: hCard.showActions ? 1.0 : 0.0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }

                            BaseIconButton {
                                id: snzBtn
                                visible: hCard.appActionable
                                buttonSize: 22
                                iconSize: Theme.sf(12)
                                variant: "transparent"
                                icon: "alarm-clock-off"
                                readonly property bool appSnoozed: !!historyList.daemon && (historyList.daemon.snoozeRev >= 0) && historyList.daemon.isAppSnoozed(hCard.appName)
                                checkable: appSnoozed
                                checked: appSnoozed
                                accessibleName: appSnoozed ? "Unsnooze " + hCard.appName : "Snooze " + hCard.appName
                                onClicked: if (historyList.daemon) historyList.daemon.cycleAppSnooze(hCard.appName)
                            }
                        }
                    }
                }
            }
        }
    }
}
