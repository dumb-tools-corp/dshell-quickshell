import QtQuick
import QtQuick.Layouts
import ".."

// Month header, weekday headers, and 6x7 day grid for CalendarPopup.
ColumnLayout {
    id: calRoot

    required property var today
    required property int viewYear
    required property int viewMonth
    required property int selectedDay
    required property var events
    required property var monthNames
    required property var dayHeaders

    signal todayClicked()
    signal shiftMonthRequested(int delta)
    signal dayToggled(int day)
    signal openCalendarRequested(int day)

    spacing: 10

    function hasEventsOn(y, m, d) {
        const list = calRoot.events;
        if (!list || list.length === 0) return false;
        const s = new Date(y, m, d).getTime();
        const e = new Date(y, m, d + 1).getTime();
        for (let i = 0; i < list.length; i++) {
            const ev = list[i];
            if (ev.start.getTime() < e && ev.end.getTime() > s) return true;
        }
        return false;
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: calRoot.monthNames[calRoot.viewMonth] + " " + calRoot.viewYear
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeLarge
            font.bold: true
            color: Theme.foreground
        }

        Item { Layout.fillWidth: true }

        Rectangle {
            implicitWidth: 48
            implicitHeight: 24
            radius: Config.cornerRadius
            color: todayMouse.containsMouse ? Theme.surface_variant : "transparent"
            border.color: Theme.outline_variant
            border.width: 1

            Text {
                anchors.centerIn: parent
                text: "Today"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                color: Theme.primary
            }

            MouseArea {
                id: todayMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: calRoot.todayClicked()
            }
        }

        IconButton {
            implicitWidth: 24
            implicitHeight: 24
            glyph: "󰅁"
            onClicked: calRoot.shiftMonthRequested(-1)
        }

        IconButton {
            implicitWidth: 24
            implicitHeight: 24
            glyph: "󰅂"
            onClicked: calRoot.shiftMonthRequested(1)
        }
    }

    // Weekday headers
    Grid {
        columns: 7
        columnSpacing: 2
        rowSpacing: 2
        Layout.alignment: Qt.AlignHCenter

        Repeater {
            model: calRoot.dayHeaders

            delegate: Item {
                required property string modelData
                width: 36
                height: 18

                Text {
                    anchors.centerIn: parent
                    text: parent.modelData
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.bold: true
                    color: Theme.on_surface_variant
                }
            }
        }
    }

    // Day grid: 6 rows x 7 columns
    Grid {
        id: daysGrid
        columns: 7
        columnSpacing: 2
        rowSpacing: 2
        Layout.alignment: Qt.AlignHCenter

        readonly property int firstDayOfWeek: {
            const d = new Date(calRoot.viewYear, calRoot.viewMonth, 1).getDay();
            return d === 0 ? 6 : d - 1;      // 0 = Monday
        }
        readonly property int daysInMonth: new Date(calRoot.viewYear, calRoot.viewMonth + 1, 0).getDate()
        readonly property int daysInPrevMonth: new Date(calRoot.viewYear, calRoot.viewMonth, 0).getDate()

        Repeater {
            model: 42

            delegate: Rectangle {
                id: cell
                required property int index

                readonly property int dayOffset: index - daysGrid.firstDayOfWeek + 1
                readonly property bool isCurrentMonth: dayOffset >= 1 && dayOffset <= daysGrid.daysInMonth
                readonly property int displayDay: {
                    if (isCurrentMonth) return dayOffset;
                    if (dayOffset < 1) return daysGrid.daysInPrevMonth + dayOffset;
                    return dayOffset - daysGrid.daysInMonth;
                }
                readonly property bool isToday: isCurrentMonth
                    && displayDay === calRoot.today.getDate()
                    && calRoot.viewMonth === calRoot.today.getMonth()
                    && calRoot.viewYear === calRoot.today.getFullYear()
                readonly property bool isSelected: isCurrentMonth && displayDay === calRoot.selectedDay
                readonly property bool hasEvents: isCurrentMonth && calRoot.events.length > 0
                    && calRoot.hasEventsOn(calRoot.viewYear, calRoot.viewMonth, displayDay)

                width: 36
                height: 32
                radius: Config.cornerRadius
                color: isToday ? Theme.primary
                     : (isSelected ? Theme.alpha(Theme.primary, 0.3)
                     : (dayMouse.containsMouse && isCurrentMonth ? Theme.surface_variant : "transparent"))
                border.color: (isSelected && isToday) ? Theme.on_primary : "transparent"
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: cell.hasEvents ? -2 : 0
                    text: cell.displayDay
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: cell.isToday || cell.isSelected
                    color: cell.isToday ? Theme.on_primary
                         : (cell.isCurrentMonth ? Theme.foreground : Theme.alpha(Theme.foreground, 0.3))
                }

                // Event dot
                Rectangle {
                    visible: cell.hasEvents
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    width: 4
                    height: 4
                    radius: Config.cornerRadius
                    color: cell.isToday ? Theme.on_primary : Theme.secondary
                }

                MouseArea {
                    id: dayMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: cell.isCurrentMonth ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (!cell.isCurrentMonth) return;
                        calRoot.dayToggled(cell.displayDay);
                    }
                    onDoubleClicked: {
                        if (cell.isCurrentMonth) calRoot.openCalendarRequested(cell.displayDay);
                    }
                }
            }
        }
    }
}
