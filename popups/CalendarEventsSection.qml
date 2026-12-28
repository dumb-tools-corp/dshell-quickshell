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

    spacing: 8

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: eventsRoot.selectedDay > 0
                  ? eventsRoot.fmtDay(new Date(eventsRoot.viewYear, eventsRoot.viewMonth, eventsRoot.selectedDay)).toUpperCase()
                  : "UPCOMING"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            color: Theme.on_surface_variant
        }

        Rectangle {
            visible: eventsRoot.listEvents.length > 0
            implicitWidth: Math.max(18, countLbl.implicitWidth + 8)
            implicitHeight: 16
            radius: Theme.radiusPill
            color: Theme.alpha(Theme.primary, 0.16)

            Text {
                id: countLbl
                anchors.centerIn: parent
                text: String(eventsRoot.listEvents.length)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(8)
                font.bold: true
                color: Theme.primary
            }
        }

        Item { Layout.fillWidth: true }
        Text {
            visible: eventsRoot.selectedDay < 0
            text: "next 14 days"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            color: Theme.outline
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
            spacing: 5

            Repeater {
                model: eventsRoot.listEvents

                delegate: Rectangle {
                    id: evRow
                    required property var modelData
                    readonly property string eventGlyph: modelData.allDay ? "event" : "schedule"
                    readonly property string meetingUrl: String(modelData.meetingUrl || "")
                    readonly property string eventLocation: String(modelData.location || "")
                    Layout.fillWidth: true
                    implicitHeight: (evRow.eventLocation.length > 0 || evRow.meetingUrl.length > 0) ? 50 : 42
                    radius: Theme.controlRadius
                    color: Theme.surface_variant
                    border.width: 1
                    border.color: Theme.alpha(Theme.outline_variant, 0.9)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 10
                        anchors.topMargin: 4
                        anchors.bottomMargin: 4
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            Layout.alignment: Qt.AlignVCenter
                            radius: Theme.radiusSm
                            color: Theme.alpha(Theme.primary, 0.14)
                            border.width: 1
                            border.color: Theme.alpha(Theme.primary, 0.26)

                            Text {
                                anchors.centerIn: parent
                                text: Theme.icon(evRow.eventGlyph)
                                font.family: Theme.iconFontFor(evRow.eventGlyph)
                                font.pixelSize: Theme.iconPx(evRow.eventGlyph, Theme.fontSizeSmall)
                                color: Theme.primary
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: evRow.modelData.title
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                                color: Theme.foreground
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
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                color: Theme.on_surface_variant
                            }
                        }

                        // 1-click meeting join pill
                        Rectangle {
                            visible: evRow.meetingUrl.length > 0
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: joinLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: Theme.radiusPill
                            color: joinMouse.containsMouse ? Theme.alpha(Theme.primary, 0.85) : Theme.primary
                            border.width: 0
                            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                            Accessible.role: Accessible.Button
                            Accessible.name: "Join meeting"

                            Row {
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Theme.icon("videocam")
                                    font.family: Theme.iconFontFor("videocam")
                                    font.pixelSize: Theme.iconPx("videocam", Theme.fontSizeSmall)
                                    color: Theme.on_primary
                                }
                                Text {
                                    id: joinLbl
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Join"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    font.bold: true
                                    color: Theme.on_primary
                                }
                            }

                            MouseArea {
                                id: joinMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: CalendarService.joinMeeting(evRow.meetingUrl)
                            }
                        }
                    }
                }
            }

            // Empty state
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 110
                visible: eventsRoot.listEvents.length === 0

                Column {
                    anchors.centerIn: parent
                    width: Math.min(240, parent.width)
                    spacing: 5

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Theme.icon(eventsRoot.selectedDay > 0 ? "event" : "calendar_month")
                        font.family: Theme.iconFontFor(eventsRoot.selectedDay > 0 ? "event" : "calendar_month")
                        font.pixelSize: Theme.iconPx(eventsRoot.selectedDay > 0 ? "event" : "calendar_month", 24)
                        color: Theme.alpha(Theme.on_surface_variant, 0.55)
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: eventsRoot.selectedDay > 0 ? "Nothing scheduled on this day" : "No upcoming events"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: Theme.on_surface_variant
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: eventsRoot.selectedDay > 0
                            ? "Use the quick-add form below to create an event."
                            : "Select a date on the calendar to see its agenda."
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        color: Theme.outline
                    }
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: eventsRoot.selectedDay > 0
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 32
                radius: Theme.controlRadius
                color: Theme.surface
                border.color: titleField.activeFocus ? Theme.primary : Theme.outline_variant
                border.width: 1
                Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                TextInput {
                    id: titleField
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 9
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(12)
                    color: Theme.foreground
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "New event title"
                    onAccepted: eventsRoot.scheduleRequested()
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 9
                    visible: titleField.text.length === 0
                    text: "New event title"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(12)
                    color: Theme.outline
                }
            }

            Rectangle {
                implicitWidth: 62
                implicitHeight: 32
                radius: Theme.controlRadius
                color: Theme.surface
                border.color: eventsRoot.statusText.length > 0 ? Theme.error
                    : (timeField.activeFocus ? Theme.primary : Theme.outline_variant)
                border.width: 1
                Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                TextInput {
                    id: timeField
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    verticalAlignment: TextInput.AlignVCenter
                    horizontalAlignment: TextInput.AlignHCenter
                    text: "09:00"
                    maximumLength: 5
                    selectByMouse: true
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(12)
                    color: Theme.foreground
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Event time"
                    onAccepted: eventsRoot.scheduleRequested()
                }
            }

            IconButton {
                implicitWidth: 32
                implicitHeight: 32
                glyph: "add"
                active: true
                accessibleName: "Add event"
                onClicked: eventsRoot.scheduleRequested()
            }
        }

        // Location / meeting URL + target calendar account
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            M3TextField {
                id: locationField
                Layout.fillWidth: true
                fieldHeight: 32
                placeholder: "Location or meeting URL (optional)"
                leadingIcon: "location_on"
                onAccepted: eventsRoot.scheduleRequested()
            }

            M3Dropdown {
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
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(9)
            color: eventsRoot.statusText.length > 0 ? Theme.error : Theme.outline
        }
    }

    FooterButton {
        Layout.fillWidth: true
        glyph: "calendar_month"
        label: "Open Calendar"
        onClicked: eventsRoot.openCalendarRequested(eventsRoot.selectedDay)
    }
}
