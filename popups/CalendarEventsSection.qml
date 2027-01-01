import QtQuick
import QtQuick.Layouts
import ".."

// Agenda list, quick-add event form, and Open Calendar footer for CalendarPopup.
ColumnLayout {
    id: eventsRoot

    required property int viewYear
    required property int viewMonth
    required property int selectedDay
    required property var listEvents
    required property string statusText
    required property var monthNames
    required property var dayNames

    property alias titleText: titleField.text
    property alias timeText: timeField.text
    property alias locationText: locationField.text
    // "" = Local calendar, otherwise a CalendarService.accounts id.
    property string targetAccountId: ""

    readonly property var accountOptions: {
        const opts = [{ value: "", label: "Local calendar" }];
        const accts = CalendarService.accounts || [];
        for (let i = 0; i < accts.length; i++) {
            const a = accts[i];
            opts.push({ value: String(a.id || ""), label: String(a.name || a.type || "Calendar") });
        }
        return opts;
    }

    signal scheduleRequested()
    signal openCalendarRequested(int day)

    function clearTitle() {
        titleField.text = "";
        locationField.text = "";
    }

    function pad(n) { return (n < 10 ? "0" : "") + n; }
    function fmtTime(d) { return pad(d.getHours()) + ":" + pad(d.getMinutes()); }
    function fmtDay(d) { return dayNames[d.getDay()] + " " + d.getDate() + " " + monthNames[d.getMonth()].substring(0, 3); }

    spacing: Theme.spaceS

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.spaceSNudge

        Text {
            text: eventsRoot.selectedDay > 0
                  ? eventsRoot.fmtDay(new Date(eventsRoot.viewYear, eventsRoot.viewMonth, eventsRoot.selectedDay)).toUpperCase()
                  : "UPCOMING"
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            color: Theme.fg3
        }

        BaseBadge {
            visible: eventsRoot.listEvents.length > 0
            text: String(eventsRoot.listEvents.length)
            appearance: "tint"
            tone: "brand"
            compact: true
        }

        Item { Layout.fillWidth: true }
        Text {
            visible: eventsRoot.selectedDay < 0
            text: "next 14 days"
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.sf(10)
            color: Theme.fg4
        }
    }

    // Scrollable event list; the popup keeps the calendar's height
    Flickable {
        id: evFlick
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 110
        clip: true
        contentWidth: width
        contentHeight: evCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: evCol
            width: evFlick.width
            spacing: Theme.spaceXS

            Repeater {
                model: eventsRoot.listEvents

                delegate: BaseCard {
                    id: evRow
                    required property var modelData
                    readonly property string eventGlyph: modelData.allDay ? "calendar-days" : "clock"
                    readonly property string meetingUrl: String(modelData.meetingUrl || "")
                    readonly property string eventLocation: String(modelData.location || "")
                    Layout.fillWidth: true
                    padding: Theme.spaceXS
                    spacing: 0
                    variant: "outlined"
                    radius: Theme.controlRadius
                    color: Theme.bg2
                    border.color: Theme.stroke2

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: Theme.spaceXS
                        Layout.rightMargin: Theme.spaceSNudge
                        spacing: Theme.spaceS

                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            Layout.alignment: Qt.AlignVCenter
                            radius: Theme.controlRadius
                            color: Theme.alpha(Theme.compoundBrandBg, 0.14)
                            border.width: Theme.strokeThin
                            border.color: Theme.alpha(Theme.compoundBrandStroke, 0.26)

                            BaseIcon {
                                anchors.centerIn: parent
                                icon: evRow.eventGlyph
                                size: Theme.fontSizeSmall
                                color: Theme.compoundBrandFg
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: Theme.spaceXXS

                            Text {
                                Layout.fillWidth: true
                                text: evRow.modelData.title
                                elide: Text.ElideRight
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                                color: Theme.fg1
                            }
                            Text {
                                Layout.fillWidth: true
                                text: {
                                    const e = evRow.modelData;
                                    const startD = e.start && e.start.getTime ? e.start : new Date(Number(e.startMs || 0));
                                    const endD = e.end && e.end.getTime ? e.end : new Date(Number(e.endMs || 0));
                                    const when = e.allDay ? "All day" : eventsRoot.fmtTime(startD) + " - " + eventsRoot.fmtTime(endD);
                                    let line = eventsRoot.selectedDay > 0 ? when : eventsRoot.fmtDay(startD) + "  ·  " + when;
                                    if (evRow.eventLocation.length > 0 && evRow.eventLocation !== evRow.meetingUrl)
                                        line += "  ·  " + evRow.eventLocation;
                                    else if (evRow.meetingUrl.length > 0)
                                        line += "  ·  Online meeting";
                                    return line;
                                }
                                elide: Text.ElideRight
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.sf(10)
                                color: Theme.fg3
                            }
                        }

                        // 1-click meeting join pill
                        BaseButton {
                            visible: evRow.meetingUrl.length > 0
                            Layout.alignment: Qt.AlignVCenter
                            variant: "primary"
                            size: "xs"
                            icon: "video"
                            label: "Join"
                            accessibleName: "Join meeting"
                            onClicked: CalendarService.joinMeeting(evRow.meetingUrl)
                        }
                    }
                }
            }

            // Empty state
            EmptyState {
                Layout.fillWidth: true
                Layout.preferredHeight: 110
                height: 110
                visible: eventsRoot.listEvents.length === 0
                glyph: eventsRoot.selectedDay > 0 ? "calendar-days" : "calendar"
                title: eventsRoot.selectedDay > 0 ? "Nothing scheduled on this day" : "No upcoming events"
                subtitle: eventsRoot.selectedDay > 0
                    ? "Use the quick-add form below to create an event."
                    : "Select a date on the calendar to see its agenda."
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: eventsRoot.selectedDay > 0
        spacing: Theme.spaceSNudge

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spaceSNudge

            BaseTextField {
                id: titleField
                Layout.fillWidth: true
                fieldHeight: 32
                placeholder: "New event title"
                onAccepted: eventsRoot.scheduleRequested()
            }

            BaseTextField {
                id: timeField
                Layout.preferredWidth: 62
                fieldHeight: 32
                text: "09:00"
                error: eventsRoot.statusText.length > 0
                onAccepted: eventsRoot.scheduleRequested()
                Component.onCompleted: timeField.inputItem.maximumLength = 5
            }

            BaseIconButton {
                implicitWidth: 32
                implicitHeight: 32
                variant: "outlined"
                iconSize: Math.max(12, Theme.sf(14))
                icon: "plus"
                checkable: true
                checked: true
                accessibleName: "Add event"
                onClicked: eventsRoot.scheduleRequested()
            }
        }

        // Location / meeting URL + target calendar account
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spaceSNudge

            BaseTextField {
                id: locationField
                Layout.fillWidth: true
                fieldHeight: 32
                placeholder: "Location or meeting URL (optional)"
                leadingIcon: "map-pin"
                onAccepted: eventsRoot.scheduleRequested()
            }

            BaseDropdown {
                id: accountDropdown
                visible: eventsRoot.accountOptions.length > 1
                Layout.preferredWidth: 124
                controlHeight: 32
                fillWidth: false
                options: eventsRoot.accountOptions
                currentValue: eventsRoot.targetAccountId
                placeholder: "Local calendar"
                accessibleName: "Target calendar"
                onSelected: (value) => { eventsRoot.targetAccountId = String(value || ""); }
            }
        }

        Text {
            Layout.fillWidth: true
            text: eventsRoot.statusText.length > 0 ? eventsRoot.statusText
                  : "Creates the event in the calendar above (meeting links are detected automatically). Double-click a date to open it in your default calendar."
            wrapMode: Text.WordWrap
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.sf(9)
            color: eventsRoot.statusText.length > 0 ? Theme.error : Theme.fg4
        }
    }

    FooterButton {
        Layout.fillWidth: true
        glyph: "calendar"
        label: "Open Calendar"
        onClicked: eventsRoot.openCalendarRequested(eventsRoot.selectedDay)
    }
}
