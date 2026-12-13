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

    signal scheduleRequested()
    signal openCalendarRequested(int day)

    function clearTitle() {
        titleField.text = "";
    }

    function pad(n) { return (n < 10 ? "0" : "") + n; }
    function fmtTime(d) { return pad(d.getHours()) + ":" + pad(d.getMinutes()); }
    function fmtDay(d) { return dayNames[d.getDay()] + " " + d.getDate() + " " + monthNames[d.getMonth()].substring(0, 3); }

    spacing: 8

    RowLayout {
        Layout.fillWidth: true

        Text {
            text: eventsRoot.selectedDay > 0
                  ? eventsRoot.fmtDay(new Date(eventsRoot.viewYear, eventsRoot.viewMonth, eventsRoot.selectedDay)).toUpperCase()
                  : "UPCOMING"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            color: Theme.on_surface_variant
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
            spacing: 4

            Repeater {
                model: eventsRoot.listEvents

                delegate: Rectangle {
                    id: evRow
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: Config.cornerRadius
                    color: Theme.surface_variant

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.margins: 6
                        width: 3
                        radius: Config.cornerRadius
                        color: Theme.secondary
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 10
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
                                const when = e.allDay ? "All day" : eventsRoot.fmtTime(e.start) + " - " + eventsRoot.fmtTime(e.end);
                                return eventsRoot.selectedDay > 0 ? when : eventsRoot.fmtDay(e.start) + "  ·  " + when;
                            }
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            color: Theme.on_surface_variant
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                visible: eventsRoot.listEvents.length === 0
                horizontalAlignment: Text.AlignHCenter
                text: eventsRoot.selectedDay > 0 ? "Nothing scheduled on this day" : "No upcoming events"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.on_surface_variant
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
                implicitHeight: 30
                radius: Config.cornerRadius
                color: Theme.surface
                border.color: titleField.activeFocus ? Theme.primary : Theme.outline_variant
                border.width: 1

                TextInput {
                    id: titleField
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(12)
                    color: Theme.foreground
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    onAccepted: eventsRoot.scheduleRequested()
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    visible: titleField.text.length === 0
                    text: "New event title"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(12)
                    color: Theme.outline
                }
            }

            Rectangle {
                implicitWidth: 60
                implicitHeight: 30
                radius: Config.cornerRadius
                color: Theme.surface
                border.color: timeField.activeFocus ? Theme.primary : Theme.outline_variant
                border.width: 1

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
                    onAccepted: eventsRoot.scheduleRequested()
                }
            }

            IconButton {
                implicitWidth: 30
                implicitHeight: 30
                glyph: "󰐕"
                active: true
                onClicked: eventsRoot.scheduleRequested()
            }
        }

        Text {
            Layout.fillWidth: true
            text: eventsRoot.statusText.length > 0 ? eventsRoot.statusText
                  : "Opens your default calendar with the event filled in. Double-click a date to open it there."
            wrapMode: Text.WordWrap
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(9)
            color: eventsRoot.statusText.length > 0 ? Theme.error : Theme.outline
        }
    }

    FooterButton {
        Layout.fillWidth: true
        glyph: "󰃭"
        label: "Open Calendar"
        onClicked: eventsRoot.openCalendarRequested(eventsRoot.selectedDay)
    }
}
