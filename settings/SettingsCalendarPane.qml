import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import "../popups"

// Exhaustive Calendar & Google Calendar settings pane:
// - Live cached sync status + next upcoming event & Google Meet join button
// - Multiple Google Calendar accounts (Secret iCal .ics, Google CalDAV, Local .ics)
//   with color swatches, enable/disable toggle, edit modal, test connection, and remove
// - Sync frequency, lookahead window, default calendar, and cache management
// - Reminders, lead time, all-day reminders, and meeting link detection
// - Display preferences (first day of week, all-day events, week numbers)
// - Cached upcoming events preview + Quick Event creator dialog
ColumnLayout {
    id: root

    property string highlightedItemId: ""

    property bool busy: false
    property string statusMsg: ""
    property bool statusIsError: false

    // Add / Edit Calendar Dialog state
    property bool accountDialogOpen: false
    property string editingAccountId: "" // empty = adding new
    property string acctMode: "ics"      // "ics" | "caldav" | "local"
    property string acctName: ""
    property string acctUrl: ""
    property string acctUsername: ""
    property string acctPassword: ""
    property string acctColor: "#4285f4"
    property string testStatus: ""
    property bool testError: false

    // Quick Event Dialog state
    property bool eventDialogOpen: false
    property string evTitle: ""
    property string evDate: Qt.formatDate(new Date(), "yyyy-MM-dd")
    property string evStart: "09:00"
    property string evEnd: "10:00"
    property bool evAllDay: false
    property string evLocation: ""
    property string evMeetingUrl: ""
    property string evAccountId: ""

    readonly property var colorSwatches: [
        "#4285f4", "#0b8043", "#8e24aa", "#e67c73",
        "#f6bf26", "#f4511e", "#039be5", "#616161"
    ]

    readonly property var allAccounts: Array.isArray(CalendarService.accounts) ? CalendarService.accounts : []
    readonly property var upcomingEvents: {
        const now = Date.now() - 3600000;
        const list = Array.isArray(CalendarService.events) ? CalendarService.events : [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const ev = list[i];
            if (!ev) continue;
            if (!Config.calendarShowAllDayEvents && ev.allDay) continue;
            if (ev.endMs >= now) {
                out.push(ev);
                if (out.length >= 8) break;
            }
        }
        return out;
    }

    readonly property var defaultAccountOptions: {
        const out = [{ id: "", label: "Local Calendar" }];
        for (let i = 0; i < root.allAccounts.length; i++) {
            const a = root.allAccounts[i];
            if (!a || !a.id) continue;
            out.push({ id: String(a.id), label: String(a.name || a.id) });
        }
        return out;
    }

    spacing: 20

    function _setStatus(ok, msg) {
        root.busy = false;
        root.statusIsError = !ok;
        root.statusMsg = String(msg || "");
    }

    function accountColorFor(accountId) {
        const id = String(accountId || "");
        for (let i = 0; i < root.allAccounts.length; i++) {
            const a = root.allAccounts[i];
            if (a && String(a.id || "") === id && String(a.color || "").length > 0) {
                return String(a.color);
            }
        }
        return String(Theme.primary);
    }

    function eventCountFor(accountId) {
        const id = String(accountId || "");
        const list = Array.isArray(CalendarService.events) ? CalendarService.events : [];
        let n = 0;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && String(list[i].accountId || "") === id) n++;
        }
        return n;
    }

    function typeBadge(t) {
        const s = String(t || "").toLowerCase();
        if (s === "caldav") return "CalDAV";
        if (s === "local") return "Local";
        return "Google iCal";
    }

    function formatEventRange(ev) {
        if (!ev) return "";
        const s = new Date(ev.startMs);
        const day = Qt.formatDateTime(s, "ddd, d MMM");
        if (ev.allDay) return day + " · All day";
        return day + " · " + Qt.formatDateTime(s, "HH:mm") + "–" + Qt.formatDateTime(new Date(ev.endMs), "HH:mm");
    }

    function openAddCalendarDialog(mode) {
        root.editingAccountId = "";
        root.acctMode = mode || "ics";
        root.acctName = mode === "caldav" ? "Google Calendar (CalDAV)" : (mode === "local" ? "Personal Local" : "Google Calendar");
        root.acctUrl = mode === "caldav" ? "https://apidata.googleusercontent.com/caldav/v2/" : "";
        root.acctUsername = "";
        root.acctPassword = "";
        root.acctColor = root.colorSwatches[root.allAccounts.length % root.colorSwatches.length];
        root.testStatus = "";
        root.testError = false;
        root.accountDialogOpen = true;
    }

    function openEditCalendarDialog(acct) {
        if (!acct) return;
        root.editingAccountId = String(acct.id || "");
        root.acctMode = String(acct.type || "ics");
        root.acctName = String(acct.name || "Google Calendar");
        root.acctUrl = String(acct.url || "");
        root.acctUsername = String(acct.username || "");
        root.acctPassword = "";
        root.acctColor = String(acct.color || "#4285f4");
        root.testStatus = "";
        root.testError = false;
        root.accountDialogOpen = true;
    }

    function testDraftAccount() {
        const u = root.acctUrl.trim();
        if (root.acctMode !== "local" && u.length === 0) {
            root.testError = true;
            root.testStatus = "Enter a calendar URL first";
            return;
        }
        root.busy = true;
        root.testError = false;
        root.testStatus = "Testing connection…";
        CalendarService.testAccount({
            type: root.acctMode,
            url: u,
            username: root.acctUsername.trim(),
            password: root.acctPassword
        }, function (res) {
            root.busy = false;
            if (res && res.ok) {
                root.testError = false;
                root.testStatus = String(res.message || "Connection verified");
            } else {
                root.testError = true;
                root.testStatus = String((res && (res.error || res.message)) || "Connection failed");
            }
        });
    }

    function saveDraftAccount() {
        const name = root.acctName.trim() || "Google Calendar";
        const url = root.acctUrl.trim();
        if (root.acctMode !== "local" && url.length === 0) {
            root.testError = true;
            root.testStatus = "Enter a calendar URL first";
            return;
        }
        root.busy = true;
        if (root.editingAccountId.length > 0) {
            CalendarService.updateAccount({
                id: root.editingAccountId,
                name: name,
                url: url,
                color: root.acctColor,
                username: root.acctUsername.trim(),
                password: root.acctPassword
            }, function (res) {
                if (res && res.ok) {
                    root.accountDialogOpen = false;
                    root._setStatus(true, "Updated " + name + " — syncing…");
                    CalendarService.syncNow();
                } else {
                    root.busy = false;
                    root.testError = true;
                    root.testStatus = String((res && (res.error || res.message)) || "Could not update calendar");
                }
            });
        } else {
            CalendarService.addAccount({
                name: name,
                type: root.acctMode,
                url: url,
                color: root.acctColor,
                username: root.acctUsername.trim(),
                password: root.acctPassword
            }, function (res) {
                if (res && res.ok) {
                    root.accountDialogOpen = false;
                    root._setStatus(true, "Connected " + name + " — syncing…");
                    CalendarService.syncNow();
                } else {
                    root.busy = false;
                    root.testError = true;
                    root.testStatus = String((res && (res.error || res.message)) || "Could not add calendar");
                }
            });
        }
    }

    function submitQuickEvent() {
        const t = root.evTitle.trim();
        const d = root.evDate.trim();
        if (!t || !d) return;
        root.busy = true;
        CalendarService.createEvent({
            title: t,
            date: d,
            start: root.evStart.trim(),
            end: root.evEnd.trim(),
            allDay: root.evAllDay,
            location: root.evLocation.trim(),
            meetingUrl: root.evMeetingUrl.trim(),
            accountId: root.evAccountId
        }, function (res) {
            if (res && res.ok) {
                root.eventDialogOpen = false;
                root.evTitle = "";
                root.evLocation = "";
                root.evMeetingUrl = "";
                root._setStatus(true, "Event added: " + t);
            } else {
                root._setStatus(false, String((res && (res.error || res.message)) || "Could not create event"));
            }
        });
    }

    component SectionHeader: Text {
        property string labelText: ""
        Layout.leftMargin: 4
        text: labelText
        color: Theme.primary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        font.bold: true
    }

    Component.onCompleted: {
        CalendarService.loadAccounts();
    }

    // =========================================================================
    // 1. LIVE GOOGLE CALENDAR STATUS & NEXT MEETING HERO CARD
    // =========================================================================
    Rectangle {
        objectName: "setting-item:calendar_status"
        Layout.fillWidth: true
        implicitHeight: heroCol.implicitHeight + 28
        radius: Theme.appCardRadius
        color: Theme.surfaceContainer
        border.width: 1
        border.color: Theme.outline_variant
        clip: true

        ColumnLayout {
            id: heroCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 42
                    radius: Theme.appControlRadius
                    color: Theme.alpha(Theme.primary, 0.16)

                    BaseIcon {
                        anchors.centerIn: parent
                        icon: "calendar"
                        size: Theme.sf(19)
                        color: Theme.primary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: root.allAccounts.length > 0
                            ? (root.allAccounts.length + (root.allAccounts.length === 1 ? " Calendar Connected" : " Calendars Connected"))
                            : "Google Calendar"
                        color: Theme.fg1
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeLarge
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: {
                            if (CalendarService.syncing) return "Syncing calendars…";
                            if (CalendarService.lastSyncError.length > 0) return CalendarService.lastSyncError;
                            const count = Array.isArray(CalendarService.events) ? CalendarService.events.length : 0;
                            const synced = CalendarService.lastSyncMs > 0
                                ? ("Synced " + Qt.formatDateTime(new Date(CalendarService.lastSyncMs), "HH:mm"))
                                : "Ready to sync";
                            return synced + " · " + count + " cached events";
                        }
                        color: CalendarService.lastSyncError.length > 0 ? Theme.error : Theme.fg3
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        elide: Text.ElideRight
                    }
                }

                BaseButton {
                    variant: "tonal"
                    size: "xs"
                    icon: "globe"
                    label: "Google Web"
                    onClicked: Quickshell.execDetached(["xdg-open", "https://calendar.google.com"])
                }

                BaseButton {
                    variant: "primary"
                    size: "xs"
                    icon: "refresh-cw"
                    label: CalendarService.syncing ? "Syncing…" : "Sync Now"
                    enabled: !CalendarService.syncing
                    onClicked: CalendarService.syncNow()
                }
            }

            // Next upcoming event banner (if any)
            Rectangle {
                visible: CalendarService.nextEvent !== null
                Layout.fillWidth: true
                implicitHeight: nextRow.implicitHeight + 16
                radius: Theme.controlRadius
                color: Theme.surfaceContainerLow
                border.width: 1
                border.color: Theme.alpha(Theme.outline_variant, 0.7)

                RowLayout {
                    id: nextRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 4
                        Layout.preferredHeight: 28
                        radius: Theme.radiusCircular
                        color: CalendarService.nextEvent ? root.accountColorFor(CalendarService.nextEvent.accountId) : Theme.primary
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: CalendarService.nextEvent ? String(CalendarService.nextEvent.title || "Upcoming Event") : ""
                            color: Theme.fg1
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: CalendarService.nextEvent ? root.formatEventRange(CalendarService.nextEvent) : ""
                            color: Theme.fg3
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            elide: Text.ElideRight
                        }
                    }

                    BaseButton {
                        visible: !!(CalendarService.nextEvent && String(CalendarService.nextEvent.meetingUrl || "").length > 0)
                        variant: "primary"
                        size: "xs"
                        icon: "video"
                        label: "Join"
                        onClicked: CalendarService.joinMeeting(CalendarService.nextEvent.meetingUrl)
                    }
                }
            }

            Text {
                visible: root.statusMsg.length > 0
                Layout.fillWidth: true
                text: root.statusMsg
                color: root.statusIsError ? Theme.error : Theme.success
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                elide: Text.ElideRight
            }
        }

        // Animated progress bar while syncing
        BaseProgressBar {
            visible: CalendarService.syncing
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            indeterminate: true
            trackHeight: 3
        }
    }

    // =========================================================================
    // 2. CONNECTED GOOGLE & CLOUD CALENDARS
    // =========================================================================
    ColumnLayout {
        objectName: "setting-item:calendar_accounts"
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            SectionHeader {
                Layout.fillWidth: true
                labelText: "Google & Cloud Calendars"
            }

            BaseButton {
                variant: "tonal"
                size: "xs"
                icon: "plus"
                label: "Add Calendar"
                onClicked: root.openAddCalendarDialog("ics")
            }
        }

        ColumnLayout {
            visible: root.allAccounts.length > 0
            Layout.fillWidth: true
            spacing: Theme.appListGap

            Repeater {
                model: root.allAccounts

                delegate: BaseListItem {
                    id: acctRow
                    required property var modelData
                    required property int index
                    readonly property int totalCount: root.allAccounts.length
                    readonly property bool acctEnabled: modelData && modelData.enabled !== false
                    readonly property string acctCol: String((modelData && modelData.color) || Theme.primary)
                    readonly property int evCount: root.eventCountFor(modelData && modelData.id)

                    position: acctRow.totalCount <= 1 ? "single"
                        : (acctRow.index === 0 ? "first"
                        : (acctRow.index === acctRow.totalCount - 1 ? "last" : "middle"))
                    showDivider: acctRow.index < acctRow.totalCount - 1
                    opacity: acctRow.acctEnabled ? 1.0 : 0.55
                    headline: String(acctRow.modelData.name || "Google Calendar")
                    supportingText: root.typeBadge(acctRow.modelData.type)
                        + " · " + acctRow.evCount + (acctRow.evCount === 1 ? " event" : " events")
                        + (acctRow.modelData.url ? (" · " + String(acctRow.modelData.url)) : "")

                    Rectangle {
                        Layout.preferredWidth: 10
                        Layout.preferredHeight: 10
                        radius: Theme.radiusCircular
                        color: acctRow.acctCol
                    }

                    BaseSwitch {
                        checked: acctRow.acctEnabled
                        interactive: !root.busy
                        onToggled: {
                            root.busy = true;
                            CalendarService.updateAccount({
                                id: acctRow.modelData.id,
                                enabled: !acctRow.acctEnabled
                            }, function (res) {
                                root.busy = false;
                                if (res && res.ok) CalendarService.syncNow();
                            });
                        }
                    }

                    BaseIconButton {
                        icon: "pencil"
                        variant: "standard"
                        buttonSize: 28
                        iconSize: Theme.sf(13)
                        accessibleName: "Edit " + String(acctRow.modelData.name || "calendar")
                        onClicked: root.openEditCalendarDialog(acctRow.modelData)
                    }

                    BaseIconButton {
                        icon: "trash-2"
                        variant: "standard"
                        danger: true
                        buttonSize: 28
                        iconSize: Theme.sf(13)
                        enabled: !root.busy
                        accessibleName: "Remove " + String(acctRow.modelData.name || "calendar")
                        onClicked: {
                            root.busy = true;
                            CalendarService.removeAccount(acctRow.modelData.id, function (res) {
                                if (res && res.ok) {
                                    root._setStatus(true, "Removed " + String(acctRow.modelData.name || "calendar"));
                                    CalendarService.syncNow();
                                } else {
                                    root._setStatus(false, "Could not remove calendar");
                                }
                            });
                        }
                    }
                }
            }
        }

        // Clean empty state with quick Google Calendar setup actions
        Rectangle {
            visible: root.allAccounts.length === 0
            Layout.fillWidth: true
            implicitHeight: emptyCol.implicitHeight + 28
            radius: Theme.appCardRadius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outline_variant

            ColumnLayout {
                id: emptyCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16
                spacing: 10

                Text {
                    Layout.fillWidth: true
                    text: "No Google Calendars connected yet"
                    color: Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.DemiBold
                }

                Text {
                    Layout.fillWidth: true
                    text: "Connect one or more Google Calendars via Secret iCal (.ics) address for read-only sync, or CalDAV for two-way event creation."
                    color: Theme.fg3
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    wrapMode: Text.WordWrap
                }

                RowLayout {
                    spacing: 8

                    BaseButton {
                        variant: "primary"
                        size: "xs"
                        icon: "link"
                        label: "Connect Google Secret iCal"
                        onClicked: root.openAddCalendarDialog("ics")
                    }

                    BaseButton {
                        variant: "tonal"
                        size: "xs"
                        icon: "cloud"
                        label: "Connect CalDAV"
                        onClicked: root.openAddCalendarDialog("caldav")
                    }
                }
            }
        }
    }

    // =========================================================================
    // 3. SYNC & CACHING
    // =========================================================================
    ColumnLayout {
        objectName: "setting-item:calendar_sync"
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "Sync & Caching" }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            BaseListItem {
                position: "first"
                showDivider: true
                leadingIcon: "refresh-cw"
                headline: "Auto-Sync Frequency"
                supportingText: "How often Google & cloud calendars refresh in the background"

                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 8
                    showCheckIcon: false
                    currentValue: Number(Config.calendarSyncIntervalMinutes)
                    options: [
                        { id: 0,  label: "Manual" },
                        { id: 5,  label: "5m" },
                        { id: 15, label: "15m" },
                        { id: 30, label: "30m" },
                        { id: 60, label: "1h" }
                    ]
                    onSelected: (v) => Config.set("calendarSyncIntervalMinutes", Number(v))
                }
            }

            BaseListItem {
                position: "middle"
                showDivider: true
                leadingIcon: "calendar"
                headline: "Sync Lookahead Window"
                supportingText: "Future days to expand recurring Google Calendar events"

                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 8
                    showCheckIcon: false
                    currentValue: Number(Config.calendarSyncWindowDays) || 60
                    options: [
                        { id: 14,  label: "14d" },
                        { id: 30,  label: "30d" },
                        { id: 60,  label: "60d" },
                        { id: 90,  label: "90d" },
                        { id: 180, label: "180d" }
                    ]
                    onSelected: (v) => {
                        Config.set("calendarSyncWindowDays", Number(v));
                        CalendarService.syncNow();
                    }
                }
            }

            BaseListItem {
                position: "middle"
                showDivider: true
                leadingIcon: "folder"
                headline: "Default Calendar for New Events"
                supportingText: "Destination used when creating quick events from the shell"

                BaseDropdown {
                    Layout.preferredWidth: 186
                    controlHeight: 30
                    options: root.defaultAccountOptions
                    currentValue: String(Config.calendarDefaultAccountId || "")
                    accessibleName: "Default calendar for new events"
                    onSelected: (v) => Config.set("calendarDefaultAccountId", String(v || ""))
                }
            }

            BaseListItem {
                position: "last"
                leadingIcon: "trash-2"
                headline: "Local Event Cache"
                supportingText: "~/.local/state/dshell/calendar-cache.json · Instant startup rendering"

                BaseButton {
                    variant: "outlined"
                    size: "xs"
                    icon: "trash-2"
                    label: "Clear Cache"
                    enabled: !CalendarService.syncing && !root.busy
                    onClicked: {
                        CalendarService.clearCache(function (res) {
                            if (res && res.ok) root._setStatus(true, "Calendar cache cleared");
                        });
                    }
                }
            }
        }
    }

    // =========================================================================
    // 4. REMINDERS & GOOGLE MEET
    // =========================================================================
    ColumnLayout {
        objectName: "setting-item:calendar_reminders"
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "Reminders & Meetings" }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            BaseListItem {
                position: "first"
                showDivider: true
                leadingIcon: "bell"
                headline: "Upcoming Event Reminders"
                supportingText: "Send desktop notifications before scheduled Google Calendar events"
                interactive: true
                onClicked: Config.set("calendarRemindersEnabled", !Config.calendarRemindersEnabled)

                BaseSwitch {
                    checked: Config.calendarRemindersEnabled
                    onToggled: Config.set("calendarRemindersEnabled", !Config.calendarRemindersEnabled)
                }
            }

            BaseListItem {
                visible: Config.calendarRemindersEnabled
                position: "middle"
                showDivider: true
                leadingIcon: "clock"
                headline: "Reminder Lead Time"
                supportingText: "Minutes before event start to trigger notification & meeting alert"

                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 9
                    showCheckIcon: false
                    currentValue: Number(Config.calendarReminderLeadMinutes) || 10
                    options: [
                        { id: 5,  label: "5m" },
                        { id: 10, label: "10m" },
                        { id: 15, label: "15m" },
                        { id: 30, label: "30m" },
                        { id: 60, label: "1h" }
                    ]
                    onSelected: (v) => {
                        Config.set("calendarReminderLeadMinutes", Number(v));
                        CalendarService.evaluateUpcoming();
                    }
                }
            }

            BaseListItem {
                position: "middle"
                showDivider: true
                leadingIcon: "video"
                headline: "Google Meet & Video Link Detection"
                supportingText: "Extract Meet, Zoom, Teams, and Jitsi links for one-click Join buttons"
                interactive: true
                onClicked: {
                    Config.set("calendarMeetingLinksEnabled", !Config.calendarMeetingLinksEnabled);
                    CalendarService.evaluateUpcoming();
                }

                BaseSwitch {
                    checked: Config.calendarMeetingLinksEnabled
                    onToggled: {
                        Config.set("calendarMeetingLinksEnabled", !Config.calendarMeetingLinksEnabled);
                        CalendarService.evaluateUpcoming();
                    }
                }
            }

            BaseListItem {
                position: "last"
                leadingIcon: "calendar"
                headline: "Remind for All-Day Events"
                supportingText: "Include full-day events in proactive desktop reminders"
                interactive: true
                onClicked: Config.set("calendarRemindAllDay", !Config.calendarRemindAllDay)

                BaseSwitch {
                    checked: Config.calendarRemindAllDay
                    onToggled: Config.set("calendarRemindAllDay", !Config.calendarRemindAllDay)
                }
            }
        }
    }

    // =========================================================================
    // 5. DISPLAY PREFERENCES
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "Display & Agenda" }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            BaseListItem {
                position: "first"
                showDivider: true
                leadingIcon: "calendar"
                headline: "First Day of Week"
                supportingText: "Starting column for the calendar popup grid"

                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 10
                    showCheckIcon: false
                    currentValue: Number(Config.calendarFirstDayOfWeek) === 0 ? 0 : 1
                    options: [
                        { id: 1, label: "Monday" },
                        { id: 0, label: "Sunday" }
                    ]
                    onSelected: (v) => Config.set("calendarFirstDayOfWeek", Number(v) === 0 ? 0 : 1)
                }
            }

            BaseListItem {
                position: "middle"
                showDivider: true
                leadingIcon: "sliders-horizontal"
                headline: "Show All-Day Events"
                supportingText: "Display birthdays, holidays, and full-day blocks in the agenda"
                interactive: true
                onClicked: Config.set("calendarShowAllDayEvents", !Config.calendarShowAllDayEvents)

                BaseSwitch {
                    checked: Config.calendarShowAllDayEvents
                    onToggled: Config.set("calendarShowAllDayEvents", !Config.calendarShowAllDayEvents)
                }
            }

            BaseListItem {
                position: "last"
                leadingIcon: "calendar"
                headline: "Show Week Numbers"
                supportingText: "Display ISO week numbers alongside the calendar grid"
                interactive: true
                onClicked: Config.set("calendarShowWeekNumbers", !Config.calendarShowWeekNumbers)

                BaseSwitch {
                    checked: Config.calendarShowWeekNumbers
                    onToggled: Config.set("calendarShowWeekNumbers", !Config.calendarShowWeekNumbers)
                }
            }
        }
    }

    // =========================================================================
    // 6. UPCOMING AGENDA PREVIEW & QUICK EVENT
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            SectionHeader {
                Layout.fillWidth: true
                labelText: "Upcoming Events (" + root.upcomingEvents.length + ")"
            }

            BaseButton {
                variant: "tonal"
                size: "xs"
                icon: "plus"
                label: "Quick Event"
                onClicked: {
                    root.evDate = Qt.formatDate(new Date(), "yyyy-MM-dd");
                    root.evAccountId = String(Config.calendarDefaultAccountId || "");
                    root.eventDialogOpen = true;
                }
            }
        }

        ColumnLayout {
            visible: root.upcomingEvents.length > 0
            Layout.fillWidth: true
            spacing: Theme.appListGap

            Repeater {
                model: root.upcomingEvents

                delegate: BaseListItem {
                    id: evRow
                    required property var modelData
                    required property int index
                    readonly property int totalCount: root.upcomingEvents.length

                    position: evRow.totalCount <= 1 ? "single"
                        : (evRow.index === 0 ? "first"
                        : (evRow.index === evRow.totalCount - 1 ? "last" : "middle"))
                    showDivider: evRow.index < evRow.totalCount - 1
                    headline: String(evRow.modelData.title || "Event")
                    supportingText: root.formatEventRange(evRow.modelData)
                        + (evRow.modelData.accountName ? (" · " + String(evRow.modelData.accountName)) : "")
                        + (evRow.modelData.location ? (" · " + String(evRow.modelData.location)) : "")

                    Rectangle {
                        Layout.preferredWidth: 4
                        Layout.preferredHeight: 24
                        radius: Theme.radiusCircular
                        color: root.accountColorFor(evRow.modelData.accountId)
                    }

                    BaseButton {
                        visible: Config.calendarMeetingLinksEnabled && String(evRow.modelData.meetingUrl || "").length > 0
                        variant: "tonal"
                        size: "xs"
                        icon: "video"
                        label: "Join"
                        onClicked: CalendarService.joinMeeting(evRow.modelData.meetingUrl)
                    }
                }
            }
        }

        Text {
            visible: root.upcomingEvents.length === 0
            Layout.leftMargin: 4
            text: "No upcoming events cached yet. Connect a Google Calendar above and click Sync Now."
            color: Theme.fg3
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.WordWrap
        }
    }

    // =========================================================================
    // DIALOG 1: ADD / EDIT GOOGLE CALENDAR ACCOUNT
    // =========================================================================
    BaseDialog {
        open: root.accountDialogOpen
        icon: "calendar"
        title: root.editingAccountId.length > 0 ? "Edit Calendar" : "Connect Calendar"
        supportingText: root.acctMode === "ics"
            ? "In Google Calendar → Settings → your calendar → Integrate calendar → copy the Secret address in iCal format (.ics)."
            : (root.acctMode === "caldav"
                ? "Connect Google CalDAV, Nextcloud, or iCloud for two-way sync. Passwords are passed via environment variables, never CLI arguments."
                : "Use a local .ics file stored on this machine.")
        confirmLabel: root.editingAccountId.length > 0 ? "Save Changes" : "Save & Sync"
        cancelLabel: "Cancel"
        dialogWidth: 500
        confirmEnabled: !root.busy && (root.acctMode === "local" || root.acctUrl.trim().length > 0)
        onAccepted: root.saveDraftAccount()
        onRejected: root.accountDialogOpen = false

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 12

            BaseConnectedButtonGroup {
                visible: root.editingAccountId.length === 0
                Layout.fillWidth: true
                fillWidth: true
                buttonHeight: 32
                showCheckIcon: false
                currentValue: root.acctMode
                options: [
                    { id: "ics",    label: "Google Secret iCal" },
                    { id: "caldav", label: "CalDAV" },
                    { id: "local",  label: "Local .ics" }
                ]
                onSelected: (v) => {
                    root.acctMode = String(v);
                    if (root.acctMode === "caldav" && root.acctUrl.trim().length === 0) {
                        root.acctUrl = "https://apidata.googleusercontent.com/caldav/v2/";
                    }
                }
            }

            BaseTextField {
                Layout.fillWidth: true
                fieldHeight: 36
                leadingIcon: "pencil"
                placeholder: "Calendar name (e.g. Work, Personal, Holidays)…"
                text: root.acctName
                onEdited: (v) => root.acctName = v
            }

            BaseTextField {
                Layout.fillWidth: true
                fieldHeight: 36
                leadingIcon: "link"
                placeholder: root.acctMode === "local"
                    ? "Path to .ics file (optional — uses default local calendar)"
                    : (root.acctMode === "caldav"
                        ? "https://apidata.googleusercontent.com/caldav/v2/<email>/events"
                        : "https://calendar.google.com/calendar/ical/…/basic.ics")
                text: root.acctUrl
                onEdited: (v) => root.acctUrl = v
            }

            RowLayout {
                visible: root.acctMode === "caldav"
                Layout.fillWidth: true
                spacing: 8

                BaseTextField {
                    Layout.fillWidth: true
                    fieldHeight: 36
                    leadingIcon: "user"
                    placeholder: "Google email / username"
                    text: root.acctUsername
                    onEdited: (v) => root.acctUsername = v
                }

                BaseTextField {
                    Layout.fillWidth: true
                    fieldHeight: 36
                    leadingIcon: "key"
                    passwordMode: true
                    placeholder: root.editingAccountId.length > 0 ? "Leave blank to keep password" : "App password / token"
                    text: root.acctPassword
                    onEdited: (v) => root.acctPassword = v
                }
            }

            // Color swatch selector
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "Color"
                    color: Theme.fg2
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }

                Row {
                    spacing: 6
                    Repeater {
                        model: root.colorSwatches
                        delegate: Rectangle {
                            id: sw
                            required property string modelData
                            readonly property bool sel: root.acctColor.toLowerCase() === sw.modelData.toLowerCase()
                            width: 22
                            height: 22
                            radius: Theme.radiusCircular
                            color: sw.modelData
                            border.width: sw.sel ? 2 : 1
                            border.color: sw.sel ? Theme.fg1 : Theme.alpha(Theme.fg1, 0.25)

                            BaseIcon {
                                visible: sw.sel
                                anchors.centerIn: parent
                                icon: "check"
                                size: Theme.sf(11)
                                color: "#ffffff"
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.acctColor = sw.modelData
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                BaseButton {
                    visible: root.acctMode === "ics"
                    variant: "text"
                    size: "xs"
                    icon: "globe"
                    label: "Google Settings"
                    onClicked: Quickshell.execDetached(["xdg-open", "https://calendar.google.com/calendar/r/settings"])
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                BaseButton {
                    variant: "outlined"
                    size: "xs"
                    icon: "refresh-cw"
                    label: "Test Connection"
                    enabled: !root.busy && (root.acctMode === "local" || root.acctUrl.trim().length > 0)
                    onClicked: root.testDraftAccount()
                }

                Text {
                    Layout.fillWidth: true
                    visible: root.testStatus.length > 0
                    text: root.testStatus
                    color: root.testError ? Theme.error : Theme.success
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    elide: Text.ElideRight
                }
            }
        }
    }

    // =========================================================================
    // DIALOG 2: QUICK EVENT CREATOR
    // =========================================================================
    BaseDialog {
        open: root.eventDialogOpen
        icon: "plus"
        title: "New Calendar Event"
        supportingText: "Creates an event in your selected CalDAV or local calendar."
        confirmLabel: "Create Event"
        cancelLabel: "Cancel"
        dialogWidth: 460
        confirmEnabled: !root.busy && root.evTitle.trim().length > 0 && /^\d{4}-\d{2}-\d{2}$/.test(root.evDate.trim())
        onAccepted: root.submitQuickEvent()
        onRejected: root.eventDialogOpen = false

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 10

            BaseTextField {
                Layout.fillWidth: true
                fieldHeight: 36
                leadingIcon: "pencil"
                placeholder: "Event title…"
                text: root.evTitle
                onEdited: (v) => root.evTitle = v
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                BaseTextField {
                    Layout.fillWidth: true
                    fieldHeight: 34
                    leadingIcon: "calendar"
                    placeholder: "YYYY-MM-DD"
                    text: root.evDate
                    onEdited: (v) => root.evDate = v
                }

                BaseSwitch {
                    checked: root.evAllDay
                    onToggled: root.evAllDay = !root.evAllDay
                }

                Text {
                    text: "All day"
                    color: Theme.fg2
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            RowLayout {
                visible: !root.evAllDay
                Layout.fillWidth: true
                spacing: 8

                BaseTextField {
                    Layout.fillWidth: true
                    fieldHeight: 34
                    leadingIcon: "clock"
                    placeholder: "Start (09:00)"
                    text: root.evStart
                    onEdited: (v) => root.evStart = v
                }

                BaseTextField {
                    Layout.fillWidth: true
                    fieldHeight: 34
                    leadingIcon: "clock"
                    placeholder: "End (10:00)"
                    text: root.evEnd
                    onEdited: (v) => root.evEnd = v
                }
            }

            BaseTextField {
                Layout.fillWidth: true
                fieldHeight: 34
                leadingIcon: "video"
                placeholder: "Google Meet / Zoom URL (optional)…"
                text: root.evMeetingUrl
                onEdited: (v) => root.evMeetingUrl = v
            }

            BaseDropdown {
                fillWidth: true
                controlHeight: 34
                icon: "folder"
                options: root.defaultAccountOptions
                currentValue: root.evAccountId
                accessibleName: "Target calendar for new event"
                onSelected: (v) => root.evAccountId = String(v || "")
            }
        }
    }
}
