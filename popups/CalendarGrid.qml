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

    // 0 = Sunday-first, 1 = Monday-first (Wave 2 may add the Config key;
    // read it defensively so an absent key keeps the Monday-first default).
    readonly property int firstDayOfWeek: (Config.calendarFirstDayOfWeek !== undefined ? Config.calendarFirstDayOfWeek : 1)

    // dayHeaders arrives Monday-first (Mo..Su); rotate it for the configured start.
    readonly property var orderedDayHeaders: {
        const headers = calRoot.dayHeaders || [];
        if (headers.length !== 7) return headers;
        const startIdx = (((calRoot.firstDayOfWeek + 6) % 7) + 7) % 7; // Mon-first index of configured first weekday
        const out = [];
        for (let i = 0; i < 7; i++) out.push(headers[(startIdx + i) % 7]);
        return out;
    }

    spacing: Theme.spaceMNudge

    function hasEventsOn(y, m, d) {
        const list = calRoot.events;
        if (!list || list.length === 0) return false;
        const s = new Date(y, m, d).getTime();
        const e = new Date(y, m, d + 1).getTime();
        for (let i = 0; i < list.length; i++) {
            const ev = list[i];
            const evStart = ev.start && ev.start.getTime ? ev.start.getTime() : Number(ev.startMs || 0);
            const evEnd = ev.end && ev.end.getTime ? ev.end.getTime() : Number(ev.endMs || 0);
            if (evStart < e && evEnd > s) return true;
        }
        return false;
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.spaceSNudge

        Text {
            text: calRoot.monthNames[calRoot.viewMonth] + " " + calRoot.viewYear
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fontSizeLarge
            font.bold: true
            color: Theme.fg1
        }

        Item { Layout.fillWidth: true }

        BaseButton {
            variant: "outlined"
            size: "xs"
            label: "Today"
            accessibleName: "Jump to today"
            onClicked: calRoot.todayClicked()
        }

        BaseIconButton {
            implicitWidth: 26
            implicitHeight: 26
            variant: "outlined"
            iconSize: Math.max(12, Theme.sf(14))
            icon: "chevron-left"
            accessibleName: "Previous month"
            onClicked: calRoot.shiftMonthRequested(-1)
        }

        BaseIconButton {
            implicitWidth: 26
            implicitHeight: 26
            variant: "outlined"
            iconSize: Math.max(12, Theme.sf(14))
            icon: "chevron-right"
            accessibleName: "Next month"
            onClicked: calRoot.shiftMonthRequested(1)
        }
    }

    // Weekday headers
    Grid {
        columns: 7
        columnSpacing: Theme.spaceXXS
        rowSpacing: Theme.spaceXXS
        Layout.alignment: Qt.AlignHCenter

        Repeater {
            model: calRoot.orderedDayHeaders

            delegate: Item {
                required property string modelData
                width: 36
                height: 18

                Text {
                    anchors.centerIn: parent
                    text: parent.modelData
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.sf(10)
                    font.bold: true
                    color: Theme.fg3
                }
            }
        }
    }

    // Day grid: 6 rows x 7 columns
    Grid {
        id: daysGrid
        columns: 7
        columnSpacing: Theme.spaceXXS
        rowSpacing: Theme.spaceXXS
        Layout.alignment: Qt.AlignHCenter

        readonly property int firstDayOfWeek: {
            const d = new Date(calRoot.viewYear, calRoot.viewMonth, 1).getDay();
            const start = calRoot.firstDayOfWeek;   // 0 = Sunday, 1 = Monday
            return (d - start + 7) % 7;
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
                readonly property bool isHovered: dayMouse.containsMouse && isCurrentMonth

                width: 36
                height: 32
                radius: Theme.controlRadius
                color: isToday ? Theme.brandBg
                     : (isSelected ? Theme.brandBg2
                     : (isHovered ? Theme.subtleBgHover : Theme.subtleBg))
                border.color: isSelected ? (isToday ? Theme.fgOnBrand : Theme.compoundBrandStroke) : "transparent"
                border.width: isSelected ? Theme.strokeThin : 0
                Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
                Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }

                Text {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: cell.hasEvents ? -2 : 0
                    text: cell.displayDay
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: cell.isToday || cell.isSelected
                    color: cell.isToday ? Theme.fgOnBrand
                         : cell.isSelected ? Theme.compoundBrandFg
                         : (cell.isCurrentMonth ? Theme.fg1 : Theme.fg4)
                }

                // Event dot
                Rectangle {
                    visible: cell.hasEvents
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    width: 4
                    height: 4
                    radius: Theme.radiusCircular
                    color: cell.isToday ? Theme.fgOnBrand
                         : (cell.isSelected ? Theme.compoundBrandFg : Theme.compoundBrandStroke)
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
