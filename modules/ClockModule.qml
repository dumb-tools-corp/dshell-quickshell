import QtQuick
import Quickshell
import ".."

Rectangle {
    id: root

    property var parentBar: null
    property string popupName: "calendar"
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.subtleBgHover
    property bool textHalo: false
    property color haloColor: "transparent"
    property bool useScrim: false
    property color scrimColor: "transparent"
    property color scrimBorder: "transparent"

    readonly property bool barHoverTarget: true
    readonly property bool isHovered: parentBar ? (parentBar.hoveredItem === root) : mouseArea.containsMouse
    readonly property bool isActive: !!parentBar && parentBar.activePopup === popupName
    readonly property var clockFormats: ["time", "weekday", "short", "long"]

    height: Theme.barHeight
    width: clockRow.implicitWidth + 22
    color: (isHovered || isActive) ? root.hoverColor : "transparent"
    radius: Theme.moduleRadius
    Accessible.role: Accessible.Button
    Accessible.name: "Clock and calendar"

    SystemClock {
        id: sysClock
        precision: SystemClock.Minutes
    }

    readonly property var dayNames: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    readonly property var shortDayNames: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    readonly property var monthNames: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    readonly property var shortMonthNames: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    function ordinal(day) {
        const mod100 = day % 100;
        if (mod100 >= 11 && mod100 <= 13) return day + "th";
        switch (day % 10) {
        case 1: return day + "st";
        case 2: return day + "nd";
        case 3: return day + "rd";
        default: return day + "th";
        }
    }

    readonly property string timeText: {
        const now = sysClock.date;
        const h = String(now.getHours()).padStart(2, "0");
        const m = String(now.getMinutes()).padStart(2, "0");
        const time = h + ":" + m;
        const weekday = root.dayNames[now.getDay()];

        if (Config.clockFormat === "long")
            return weekday + ", " + root.ordinal(now.getDate()) + " " + root.monthNames[now.getMonth()] + ", " + time;
        if (Config.clockFormat === "short")
            return root.shortDayNames[now.getDay()] + ", " + now.getDate() + " " + root.shortMonthNames[now.getMonth()] + " · " + time;
        if (Config.clockFormat === "time")
            return time;
        return weekday + " " + time;
    }

    Rectangle {
        visible: root.useScrim && !root.isHovered && !root.isActive
        anchors.centerIn: parent
        width: parent.width - 4
        height: Math.max(18, Theme.barHeight - 4)
        radius: Theme.moduleRadius
        color: root.scrimColor
        border.width: 1
        border.color: root.scrimBorder
        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onClicked: (mouse) => {
            if (!parentBar) return;
            if (mouse.button === Qt.RightButton) {
                const idx = root.clockFormats.indexOf(Config.clockFormat);
                const nextFmt = root.clockFormats[(idx >= 0 ? idx + 1 : 0) % root.clockFormats.length];
                Config.set("clockFormat", nextFmt);
            } else {
                parentBar.activePopup = (parentBar.activePopup === root.popupName ? "" : root.popupName);
            }
        }
    }

    Row {
        id: clockRow
        anchors.centerIn: parent
        spacing: 7

        Text {
            id: clockText
            anchors.verticalCenter: parent.verticalCenter
            text: root.timeText
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fontSize
            font.bold: true
            color: root.isActive ? Theme.primary : root.fgColor
            style: Text.Normal
            Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
        }

        // 1-click meeting join when a meeting is live or starts within 10 minutes.
        // Sibling MouseArea sits above the popup toggle MouseArea, so a click
        // here joins without opening the calendar popup. Depends on
        // sysClock.date so the label refreshes every minute.
        Rectangle {
            visible: CalendarService.activeOrSoonMeeting !== null && !!CalendarService.activeOrSoonMeeting
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: joinLbl.implicitWidth + 16
            implicitHeight: 18
            radius: Theme.windowRounding
            color: joinMouse.containsMouse ? Theme.alpha(Theme.primary, 0.85) : Theme.primary
            Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
            Accessible.role: Accessible.Button
            Accessible.name: CalendarService.activeOrSoonMeeting
                             ? ("Join meeting: " + String(CalendarService.activeOrSoonMeeting.title || "Meeting"))
                             : "Join meeting"

            Text {
                id: joinLbl
                anchors.centerIn: parent
                text: {
                    const ev = CalendarService.activeOrSoonMeeting;
                    if (!ev) return "Join";
                    const now = sysClock.date.getTime();
                    const startMs = Number(ev.startMs || 0);
                    if (!startMs || startMs <= now) return "Join now";
                    const mins = Math.max(1, Math.round((startMs - now) / 60000));
                    return "Join · " + mins + "m";
                }
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
                color: Theme.on_primary
            }

            MouseArea {
                id: joinMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    const ev = CalendarService.activeOrSoonMeeting;
                    if (ev && ev.meetingUrl) CalendarService.joinMeeting(String(ev.meetingUrl));
                    mouse.accepted = true;
                }
            }
        }
    }
}
