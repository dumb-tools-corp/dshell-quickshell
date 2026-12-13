import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

PopupBase {
    id: root

    popupName: "calendar"
    popupGravity: Edges.Bottom          // centred under the clock
    // Constant layer-shell height prevents Wayland resize jitter when opening the Add Event form,
    // clamped to the active screen viewport for small/portrait displays.
    readonly property int maxPopupWidth: Math.min(591, screen ? Math.max(320, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 591)
    readonly property int maxPopupHeight: Math.min(460, screen ? Math.max(240, screen.height - Theme.barHeight - 40) : 460)
    implicitWidth: maxPopupWidth
    implicitHeight: maxPopupHeight

    mask: Region {
        item: surfaceCard
    }

    property var today: new Date()
    property int viewYear: today.getFullYear()
    property int viewMonth: today.getMonth()      // 0-11
    property int selectedDay: -1                  // day-of-month in the viewed month, -1 = none
    property var events: []                       // [{title, allDay, start: Date, end: Date}]
    property double fetchFromMs: 0
    property double fetchToMs: 0
    property string statusText: ""

    readonly property var monthNames: [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    ]
    readonly property var dayNames: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    readonly property var dayHeaders: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

    function pad(n) { return (n < 10 ? "0" : "") + n; }
    function isoDate(y, m, d) { return y + "-" + pad(m + 1) + "-" + pad(d); }
    function fmtTime(d) { return pad(d.getHours()) + ":" + pad(d.getMinutes()); }
    function fmtDay(d) { return dayNames[d.getDay()] + " " + d.getDate() + " " + monthNames[d.getMonth()].substring(0, 3); }

    readonly property string dsearchBin: "dsearch"
    property bool _pendingFetch: false
    property var _eventsXhr: null

    Connections {
        target: CalendarService
        function onTokenReadyChanged() {
            if (CalendarService.tokenReady && root._pendingFetch) {
                root._pendingFetch = false;
                root.fetchEvents(root.viewYear, root.viewMonth);
            }
        }
    }

    // ---- events (shared token & HTTP client via CalendarService, CLI fallback)
    function fetchEvents(year, month) {
        if (!CalendarService.tokenReady) {
            root._pendingFetch = true;
            return;
        }
        const from = new Date(year, month - 1, 1);
        const to = new Date(year, month + 3, 1);
        root.fetchFromMs = from.getTime();
        root.fetchToMs = to.getTime();
        const fromIso = isoDate(from.getFullYear(), from.getMonth(), 1);
        const days = Math.round((to.getTime() - from.getTime()) / 86400000);

        if (_eventsXhr) {
            try { _eventsXhr.abort(); } catch (e) {}
            _eventsXhr = null;
        }
        let handle = null;
        handle = CalendarService.requestCalendarJson(fromIso, days, function (body) {
            if (handle && handle !== root._eventsXhr) return;
            root._eventsXhr = null;
            root.parseEvents(body);
        }, function () {
            if (handle && handle !== root._eventsXhr) return;
            root._eventsXhr = null;
            root._fetchEventsCli(fromIso, days);
        });
        root._eventsXhr = handle;
    }

    function _fetchEventsCli(fromIso, days) {
        eventsProc.running = false;
        eventsProc.command = [dsearchBin, "calendar", "list", "--json", "--from", fromIso, "--days", String(days)];
        eventsProc.running = true;
    }

    function ensureRange() {
        const first = new Date(viewYear, viewMonth, 1).getTime();
        const last = new Date(viewYear, viewMonth + 1, 1).getTime();
        if (first < fetchFromMs || last > fetchToMs) fetchEvents(viewYear, viewMonth);
    }

    function parseEvents(txt) {
        const list = [];
        try {
            const parsed = JSON.parse(txt && txt.length ? txt : "[]");
            const arr = Array.isArray(parsed) ? parsed : (Array.isArray(parsed.events) ? parsed.events : []);
            for (const e of arr) {
                list.push({ title: e.title, allDay: e.allDay, start: new Date(e.start), end: new Date(e.end) });
            }
        } catch (err) {
            console.warn("calendar: could not parse events:", err);
        }
        root.events = list;
    }

    function eventsOn(y, m, d) {
        const s = new Date(y, m, d).getTime();
        const e = new Date(y, m, d + 1).getTime();
        return root.events.filter(ev => ev.start.getTime() < e && ev.end.getTime() > s);
    }

    readonly property var upcoming: {
        const now = Date.now();
        const limit = now + 14 * 86400000;
        return root.events.filter(ev => ev.end.getTime() > now && ev.start.getTime() < limit).slice(0, 12);
    }

    readonly property var selectedEvents: selectedDay > 0 ? eventsOn(viewYear, viewMonth, selectedDay) : []
    readonly property var listEvents: selectedDay > 0 ? selectedEvents : upcoming

    // ---- default-calendar integration ---------------------------------------
    function scheduleEvent() {
        const title = rightCol.titleText.trim().length > 0 ? rightCol.titleText.trim() : "New event";
        const tm = rightCol.timeText.trim();
        if (tm.length > 0 && !/^\d{1,2}:\d{2}$/.test(tm)) {
            root.statusText = "Time looks like 14:30 (leave empty for all-day)";
            return;
        }
        Quickshell.execDetached([dsearchBin, "calendar", "add",
                                 isoDate(viewYear, viewMonth, selectedDay), tm.length > 0 ? tm : "allday", title]);
        rightCol.clearTitle();
        root.dismiss();
    }

    function openCalendar(dayOrNone) {
        const cmd = dayOrNone > 0
            ? [dsearchBin, "calendar", "open", isoDate(viewYear, viewMonth, dayOrNone)]
            : [dsearchBin, "calendar", "open"];
        Quickshell.execDetached(cmd);
        root.dismiss();
    }

    Process {
        id: eventsProc
        stdout: StdioCollector {
            onStreamFinished: root.parseEvents(text)
        }
    }

    function refreshCalendar() {
        root.today = new Date();
        root.viewYear = root.today.getFullYear();
        root.viewMonth = root.today.getMonth();
        root.selectedDay = -1;
        root.statusText = "";
        root.fetchEvents(root.viewYear, root.viewMonth);
    }

    Component.onCompleted: if (open) refreshCalendar()
    Component.onDestruction: {
        if (_eventsXhr) {
            try { _eventsXhr.abort(); } catch (e) {}
            _eventsXhr = null;
        }
    }

    onOpenChanged: {
        if (open) {
            refreshCalendar();
        } else if (_eventsXhr) {
            try { _eventsXhr.abort(); } catch (e) {}
            _eventsXhr = null;
        }
    }

    function shiftMonth(delta) {
        let m = viewMonth + delta;
        let y = viewYear;
        while (m < 0) { m += 12; y--; }
        while (m > 11) { m -= 12; y++; }
        viewYear = y;
        viewMonth = m;
        selectedDay = -1;
        ensureRange();
    }


    // ---- UI ----------------------------------------------------------------------
    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        surfaceHeight: Math.min(root.maxPopupHeight, Math.max(240, Math.max(calLayout.implicitHeight, rightCol.implicitHeight) + 28))
        animateHeight: root.open && root._animShown
        clip: true

        RowLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 14

            // ---------------- LEFT: month grid ----------------
            CalendarGrid {
                id: calLayout
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 264
                today: root.today
                viewYear: root.viewYear
                viewMonth: root.viewMonth
                selectedDay: root.selectedDay
                events: root.events
                monthNames: root.monthNames
                dayHeaders: root.dayHeaders
                onTodayClicked: {
                    root.today = new Date();
                    root.viewYear = root.today.getFullYear();
                    root.viewMonth = root.today.getMonth();
                    root.selectedDay = -1;
                    root.ensureRange();
                }
                onShiftMonthRequested: (delta) => root.shiftMonth(delta)
                onDayToggled: (day) => {
                    root.selectedDay = (root.selectedDay === day) ? -1 : day;
                    root.statusText = "";
                }
                onOpenCalendarRequested: (day) => root.openCalendar(day)
            }

            // vertical divider
            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                color: Theme.outline_variant
            }

            // ---------------- RIGHT: agenda ----------------
            CalendarEventsSection {
                id: rightCol
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 270
                viewYear: root.viewYear
                viewMonth: root.viewMonth
                selectedDay: root.selectedDay
                listEvents: root.listEvents
                statusText: root.statusText
                monthNames: root.monthNames
                dayNames: root.dayNames
                onScheduleRequested: root.scheduleEvent()
                onOpenCalendarRequested: (day) => root.openCalendar(day)
            }
        }
    }
}