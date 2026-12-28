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
    property var events: []                       // merged dsearch + cloud [{title, allDay, start: Date, end: Date, meetingUrl, location, ...}]
    property var dsearchPopupEvents: []           // wide-range dsearch fetch (pre-merge)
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
        function onCloudEventsChanged() {
            root._syncMerged();
        }
    }

    // Merge the wide-range dsearch fetch with CalendarService.cloudEvents
    // (cloud wins identical title+start slots so meeting links survive).
    function _syncMerged() {
        const byKey = ({});
        const out = [];
        const addEvent = function (ev) {
            if (!ev || !ev.start || isNaN(ev.start.getTime())) return;
            const key = String(ev.title || "").trim().toLowerCase() + "|" + ev.start.getTime();
            if (byKey[key]) return;
            byKey[key] = true;
            out.push(ev);
        };
        const cloud = CalendarService.cloudEvents || [];
        for (let i = 0; i < cloud.length; i++) {
            const ev = cloud[i];
            addEvent({
                id: String(ev.id || ""),
                title: String(ev.title || "Event"),
                allDay: !!ev.allDay,
                start: new Date(Number(ev.startMs || 0)),
                end: new Date(Number(ev.endMs || Number(ev.startMs || 0) + 3600000)),
                startMs: Number(ev.startMs || 0),
                endMs: Number(ev.endMs || 0),
                description: String(ev.description || ""),
                location: String(ev.location || ""),
                url: String(ev.url || ""),
                meetingUrl: String(ev.meetingUrl || ""),
                accountId: String(ev.accountId || ""),
                accountName: String(ev.accountName || ""),
                source: String(ev.source || "cloud")
            });
        }
        const local = root.dsearchPopupEvents || [];
        for (let j = 0; j < local.length; j++) addEvent(local[j]);
        out.sort((a, b) => a.start.getTime() - b.start.getTime());
        root.events = out;
    }

    // ---- events (shared token & HTTP client via CalendarService)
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
            CalendarService.abortRequest(_eventsXhr);
            _eventsXhr = null;
        }
        if (CalendarService.apiToken.length === 0) {
            root.dsearchPopupEvents = [];
            root._syncMerged();
            return;
        }
        let handle = null;
        handle = CalendarService.requestCalendarJson(fromIso, days, function (body) {
            if (handle && handle !== root._eventsXhr) return;
            root._eventsXhr = null;
            root.parseEvents(body);
        }, function () {
            if (handle && handle !== root._eventsXhr) return;
            root._eventsXhr = null;
            root.dsearchPopupEvents = [];
            root._syncMerged();
        });
        root._eventsXhr = handle;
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
                const startD = new Date(e.start);
                if (isNaN(startD.getTime())) continue;
                const endD = e.end ? new Date(e.end) : new Date(startD.getTime() + 3600000);
                list.push({
                    id: String(e.id || ""),
                    title: String(e.title || e.summary || "Event"),
                    allDay: !!e.allDay || !!e.all_day,
                    start: startD,
                    end: isNaN(endD.getTime()) ? startD : endD,
                    startMs: startD.getTime(),
                    endMs: endD.getTime(),
                    description: String(e.description || ""),
                    location: String(e.location || ""),
                    url: String(e.url || ""),
                    meetingUrl: String(e.meetingUrl || e.meeting_url || ""),
                    accountId: String(e.accountId || ""),
                    accountName: String(e.accountName || ""),
                    source: "dsearch"
                });
            }
        } catch (err) {
            console.warn("calendar: could not parse events:", err);
        }
        root.dsearchPopupEvents = list;
        root._syncMerged();
    }

    function eventsOn(y, m, d) {
        const s = new Date(y, m, d).getTime();
        const e = new Date(y, m, d + 1).getTime();
        return root.events.filter(ev => {
            const evStart = ev.start && ev.start.getTime ? ev.start.getTime() : Number(ev.startMs || 0);
            const evEnd = ev.end && ev.end.getTime ? ev.end.getTime() : Number(ev.endMs || 0);
            return evStart < e && evEnd > s;
        });
    }

    readonly property var upcoming: {
        const now = Date.now();
        const limit = now + 14 * 86400000;
        return root.events.filter(ev => ev.end.getTime() > now && ev.start.getTime() < limit).slice(0, 12);
    }

    readonly property var selectedEvents: selectedDay > 0 ? eventsOn(viewYear, viewMonth, selectedDay) : []
    readonly property var listEvents: selectedDay > 0 ? selectedEvents : upcoming

    // ---- event creation (calendar-sync.py via CalendarService) ---------------
    // On error the popup stays open with the form intact; on success the
    // agenda refreshes in place (service cache + script cache both update).
    function scheduleEvent() {
        if (root.selectedDay <= 0) {
            root.statusText = "Select a date first";
            return;
        }
        const title = rightCol.titleText.trim().length > 0 ? rightCol.titleText.trim() : "New event";
        const tm = rightCol.timeText.trim();
        if (tm.length > 0 && !/^\d{1,2}:\d{2}$/.test(tm)) {
            root.statusText = "Time looks like 14:30 (leave empty for all-day)";
            return;
        }
        root.statusText = "";
        CalendarService.createEvent({
            title: title,
            date: isoDate(viewYear, viewMonth, selectedDay),
            start: tm,
            end: "",
            allDay: tm.length === 0,
            location: rightCol.locationText.trim(),
            description: "",
            accountId: rightCol.targetAccountId || "",
            meetingUrl: ""
        }, function (res) {
            if (res && res.ok) {
                rightCol.clearTitle();
                root._syncMerged();
                root.refreshCalendar();
            } else {
                root.statusText = String((res && (res.error || res.message)) || "Could not create event");
            }
        });
    }

    function openCalendar(dayOrNone) {
        const cmd = dayOrNone > 0
            ? [dsearchBin, "calendar", "open", isoDate(viewYear, viewMonth, dayOrNone)]
            : [dsearchBin, "calendar", "open"];
        Quickshell.execDetached(cmd);
        root.dismiss();
    }

    function refreshCalendar() {
        fetchEvents(viewYear, viewMonth);
    }

    Component.onCompleted: if (open) refreshCalendar()
    Component.onDestruction: {
        if (_eventsXhr) {
            CalendarService.abortRequest(_eventsXhr);
            _eventsXhr = null;
        }
    }

    onOpenChanged: {
        if (open) {
            refreshCalendar();
        } else if (_eventsXhr) {
            CalendarService.abortRequest(_eventsXhr);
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
        contentHeight: (meetingBanner.visible ? meetingBanner.implicitHeight + 8 : 0)
            + Math.max(calLayout.implicitHeight, rightCol.implicitHeight)
        contentPadding: 14
        maxSurfaceHeight: root.maxPopupHeight
        animateHeight: root.open && root._animShown
        clip: true

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 8

            // ---- live / imminent meeting banner ----
            Rectangle {
                id: meetingBanner
                Layout.fillWidth: true
                visible: CalendarService.activeOrSoonMeeting !== null && !!CalendarService.activeOrSoonMeeting
                implicitHeight: 40
                radius: Theme.controlRadius
                color: Theme.alpha(Theme.primaryContainer, 0.9)
                border.width: 1
                border.color: Theme.alpha(Theme.primary, 0.45)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8

                    Text {
                        text: Theme.icon("videocam")
                        font.family: Theme.iconFontFor("videocam")
                        font.pixelSize: Theme.iconPx("videocam", Theme.fontSizeLarge)
                        color: Theme.primary
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        Text {
                            Layout.fillWidth: true
                            text: CalendarService.activeOrSoonMeeting ? String(CalendarService.activeOrSoonMeeting.title || "Meeting") : ""
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                            color: Theme.on_primary_container
                        }
                        Text {
                            Layout.fillWidth: true
                            text: {
                                const ev = CalendarService.activeOrSoonMeeting;
                                if (!ev) return "";
                                const now = Date.now();
                                const startMs = Number(ev.startMs || 0);
                                if (startMs <= now) return "Live now · ends " + root.fmtTime(new Date(Number(ev.endMs || now)));
                                return "Starts " + CalendarService.formatRelative(startMs - now) + " · " + root.fmtTime(new Date(startMs));
                            }
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            color: Theme.on_primary_container
                        }
                    }
                    M3Button {
                        variant: "filled"
                        size: "sm"
                        icon: "videocam"
                        label: "Join"
                        accessibleName: "Join meeting"
                        onClicked: {
                            const ev = CalendarService.activeOrSoonMeeting;
                            if (ev && ev.meetingUrl) CalendarService.joinMeeting(String(ev.meetingUrl));
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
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
                    Layout.topMargin: 2
                    Layout.bottomMargin: 2
                    color: Theme.alpha(Theme.outline_variant, 0.85)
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
}