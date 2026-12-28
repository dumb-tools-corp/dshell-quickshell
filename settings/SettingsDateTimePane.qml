import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."
import "../popups"

// Date, Time & Region preferences pane (#19):
// Live clock & date hero card (1s timer active only while visible), Automatic
// Time (NTP) toggle, searchable Timezone picker (timedatectl), Clock Format
// selector, Calendar First Day of Week, Measurement Units, and System Locale.
ColumnLayout {
    id: root

    property string highlightedItemId: ""

    // Live clock state
    property date currentNow: new Date()

    // timedatectl state
    property bool loadingStatus: false
    property bool busyTimedate: false
    property string currentTimezone: ""
    property string currentTimezoneDetail: ""
    property bool ntpEnabled: false
    property bool clockSynced: false
    property bool rtcInLocalTz: false

    // Timezone list & picker state
    property var allTimezones: []
    property bool loadingTimezones: false
    property string tzSearch: ""
    property string selectedTimezone: ""

    // localectl state
    property string systemLocale: ""
    property string vcKeymap: ""
    property string x11Layout: ""

    // Defensive local fallbacks for upcoming Config keys
    property int localFirstDayOfWeek: 1 // 1 = Monday, 0 = Sunday
    property string localMeasurementUnits: "metric" // "metric" | "imperial"

    // Google Calendar sync state
    property bool calBusy: false
    property string calStatus: ""
    property bool calStatusError: false

    readonly property var connectedGoogleCalendars: (CalendarService.accounts || []).filter(function (a) {
        return a && String(a.type || "") !== "local";
    })

    readonly property int firstDayOfWeek: typeof Config["calendarFirstDayOfWeek"] !== "undefined"
        ? Number(Config["calendarFirstDayOfWeek"]) : root.localFirstDayOfWeek
    readonly property string measurementUnits: typeof Config["measurementUnits"] !== "undefined"
        ? String(Config["measurementUnits"]) : root.localMeasurementUnits

    readonly property var filteredTimezones: {
        const q = root.tzSearch.trim().toLowerCase();
        const out = [];
        for (let i = 0; i < root.allTimezones.length; i++) {
            const tz = root.allTimezones[i];
            if (q.length === 0 || tz.toLowerCase().indexOf(q) >= 0) {
                out.push(tz);
                if (out.length >= 40) break;
            }
        }
        return out;
    }

    readonly property string heroTimeText: Qt.formatDateTime(root.currentNow, "HH:mm:ss")
    readonly property string heroDateText: Qt.formatDateTime(root.currentNow, "dddd, d MMMM yyyy")

    spacing: 16

    function refreshAll() {
        if (!timedateStatusProc.running) {
            root.loadingStatus = true;
            timedateStatusProc.running = true;
        }
        if (!localeStatusProc.running) {
            localeStatusProc.running = true;
        }
        if (root.allTimezones.length === 0 && !tzListProc.running) {
            root.loadingTimezones = true;
            tzListProc.running = true;
        }
    }

    function parseTimedateStatus(text) {
        root.loadingStatus = false;
        const lines = String(text || "").split("\n");
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            const idx = line.indexOf(":");
            if (idx < 0) continue;
            const key = line.slice(0, idx).trim().toLowerCase();
            const val = line.slice(idx + 1).trim();
            if (key === "time zone") {
                root.currentTimezoneDetail = val;
                const sp = val.indexOf(" ");
                const tz = sp > 0 ? val.slice(0, sp).trim() : val;
                root.currentTimezone = tz;
                if (root.selectedTimezone.length === 0) root.selectedTimezone = tz;
            } else if (key === "ntp service") {
                root.ntpEnabled = (val.toLowerCase() === "active");
            } else if (key === "system clock synchronized") {
                root.clockSynced = (val.toLowerCase() === "yes");
            } else if (key === "rtc in local tz") {
                root.rtcInLocalTz = (val.toLowerCase() === "yes");
            }
        }
    }

    function parseLocaleStatus(text) {
        const lines = String(text || "").split("\n");
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            const idx = line.indexOf(":");
            if (idx < 0) continue;
            const key = line.slice(0, idx).trim().toLowerCase();
            const val = line.slice(idx + 1).trim();
            if (key === "system locale") root.systemLocale = val;
            else if (key === "vc keymap") root.vcKeymap = val;
            else if (key === "x11 layout") root.x11Layout = val;
        }
    }

    function toggleNtp() {
        if (timedateActionProc.running) return;
        const next = !root.ntpEnabled;
        root.busyTimedate = true;
        timedateActionProc.actionKind = "ntp";
        timedateActionProc.command = ["pkexec", "timedatectl", "set-ntp", next ? "true" : "false"];
        timedateActionProc.running = true;
    }

    function applyTimezone(tz) {
        const target = String(tz || "").trim();
        if (target.length === 0 || timedateActionProc.running) return;
        root.busyTimedate = true;
        timedateActionProc.actionKind = "tz:" + target;
        timedateActionProc.command = ["pkexec", "timedatectl", "set-timezone", target];
        timedateActionProc.running = true;
    }

    function setFirstDayOfWeek(dayNum) {
        const val = Number(dayNum) === 0 ? 0 : 1;
        if (typeof Config["calendarFirstDayOfWeek"] !== "undefined") {
            Config.set("calendarFirstDayOfWeek", val);
        } else {
            root.localFirstDayOfWeek = val;
            Notify.status("Calendar first day updated (persists once Config key is wired)");
        }
    }

    function setMeasurementUnits(unit) {
        const val = String(unit || "metric") === "imperial" ? "imperial" : "metric";
        if (typeof Config["measurementUnits"] !== "undefined") {
            Config.set("measurementUnits", val);
        } else {
            root.localMeasurementUnits = val;
            Notify.status("Measurement units updated (persists once Config key is wired)");
        }
    }

    function fmtCalSyncTime(ms) {
        return Qt.formatDateTime(new Date(ms), "HH:mm");
    }

    function _setCalStatus(ok, message) {
        root.calBusy = false;
        root.calStatusError = !ok;
        root.calStatus = String(message || "");
    }

    function testGoogleCalendar() {
        const url = googleCalUrlField.text.trim();
        if (url.length === 0) {
            root._setCalStatus(false, "Enter a Google Calendar Secret iCal URL first");
            return;
        }
        root.calBusy = true;
        root.calStatus = "Testing connection…";
        root.calStatusError = false;
        CalendarService.testAccount({
            name: googleCalNameField.text.trim() || "Google Calendar",
            type: "ics",
            url: url,
            username: "",
            password: ""
        }, function (res) {
            if (res && res.ok) {
                root._setCalStatus(true, String(res.message || "Connected"));
            } else {
                root._setCalStatus(false, String((res && (res.message || res.error)) || "Connection failed"));
            }
        });
    }

    function saveGoogleCalendar() {
        const url = googleCalUrlField.text.trim();
        if (url.length === 0) {
            root._setCalStatus(false, "Enter a Google Calendar Secret iCal URL first");
            return;
        }
        root.calBusy = true;
        root.calStatus = "Saving…";
        root.calStatusError = false;
        CalendarService.addAccount({
            name: googleCalNameField.text.trim() || "Google Calendar",
            type: "ics",
            url: url,
            username: "",
            password: ""
        }, function (res) {
            if (res && res.ok) {
                root._setCalStatus(true, "Saved — syncing Google Calendar…");
                googleCalUrlField.text = "";
                CalendarService.syncNow();
            } else {
                root._setCalStatus(false, String((res && (res.error || res.message)) || "Could not save calendar"));
            }
        });
    }

    function removeGoogleCalendar(id, name) {
        root.calBusy = true;
        CalendarService.removeAccount(id, function (res) {
            if (res && res.ok) {
                root._setCalStatus(true, "Removed " + String(name || "calendar"));
            } else {
                root._setCalStatus(false, String((res && (res.error || res.message)) || "Could not remove calendar"));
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
        font.letterSpacing: 0.6
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.visible
        onTriggered: root.currentNow = new Date()
    }

    Process {
        id: timedateStatusProc
        command: ["timedatectl", "status"]
        stdout: StdioCollector {
            onStreamFinished: root.parseTimedateStatus(text)
        }
    }

    Process {
        id: tzListProc
        command: ["timedatectl", "list-timezones"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.loadingTimezones = false;
                const lines = String(text || "").split("\n");
                const list = [];
                for (let i = 0; i < lines.length; i++) {
                    const t = lines[i].trim();
                    if (t.length > 0) list.push(t);
                }
                root.allTimezones = list;
            }
        }
    }

    Process {
        id: localeStatusProc
        command: ["localectl", "status"]
        stdout: StdioCollector {
            onStreamFinished: root.parseLocaleStatus(text)
        }
    }

    Process {
        id: timedateActionProc
        property string actionKind: ""
        command: ["timedatectl", "status"]
        onExited: (exitCode) => {
            root.busyTimedate = false;
            if (exitCode === 0) {
                if (actionKind === "ntp") Notify.status("Automatic time sync updated");
                else if (actionKind.indexOf("tz:") === 0) Notify.status("Timezone set to " + actionKind.slice(3));
            } else {
                Notify.status("Date & time update cancelled or failed");
            }
            root.currentNow = new Date();
            root.refreshAll();
        }
    }

    Component.onCompleted: {
        root.currentNow = new Date();
        root.refreshAll();
        CalendarService.loadAccounts();
    }

    onVisibleChanged: {
        if (root.visible) CalendarService.loadAccounts();
    }

    // =========================================================================
    // LIVE CLOCK & DATE HERO CARD
    // =========================================================================
    M3Card {
        objectName: "setting-item:datetime_hero"
        variant: "elevated"
        padding: 20
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: root.heroTimeText
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(32)
                    font.bold: true
                }

                Text {
                    text: root.heroDateText
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }

                RowLayout {
                    spacing: 8
                    Layout.topMargin: 4

                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: tzHeroLbl.implicitWidth + 14
                        radius: 0
                        color: Theme.primaryContainer
                        border.width: 1
                        border.color: Theme.primary

                        Text {
                            id: tzHeroLbl
                            anchors.centerIn: parent
                            text: root.currentTimezoneDetail.length > 0 ? root.currentTimezoneDetail : "Detecting timezone…"
                            color: Theme.on_primary_container
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: syncHeroLbl.implicitWidth + 14
                        radius: 0
                        color: root.clockSynced ? Theme.alpha(Theme.success, 0.20) : Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: root.clockSynced ? Theme.success : Theme.outline_variant

                        Text {
                            id: syncHeroLbl
                            anchors.centerIn: parent
                            text: root.clockSynced ? "NTP Synced" : "Manual Clock"
                            color: root.clockSynced ? Theme.success : Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                    }
                }
            }

            M3IconButton {
                icon: "refresh"
                variant: "outlined"
                buttonSize: 32
                iconSize: Theme.sf(15)
                enabled: !root.loadingStatus && !root.busyTimedate
                accessibleName: "Refresh date and time status"
                onClicked: root.refreshAll()
            }
        }
    }

    // =========================================================================
    // AUTOMATIC TIME & TIMEZONE
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "TIME & TIMEZONE" }

        M3Card {
            objectName: "setting-item:datetime_ntp"
            variant: "outlined"
            padding: 16
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                M3Icon {
                    icon: "sync"
                    size: Theme.sf(16)
                    color: root.ntpEnabled ? Theme.primary : Theme.on_surface_variant
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "Automatic Date & Time (NTP)"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Keep the system clock synchronized over the network via systemd-timesyncd (requires administrator approval)."
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        wrapMode: Text.WordWrap
                    }
                }

                ToggleSwitch {
                    checked: root.ntpEnabled
                    interactive: !root.busyTimedate
                    onToggled: root.toggleNtp()
                }
            }

            RowLayout {
                visible: root.rtcInLocalTz
                Layout.fillWidth: true
                spacing: 8

                M3Icon {
                    icon: "warning"
                    size: Theme.sf(14)
                    color: Theme.warning
                }

                Text {
                    Layout.fillWidth: true
                    text: "Hardware RTC is currently configured in local timezone rather than UTC."
                    color: Theme.warning
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    wrapMode: Text.WordWrap
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.outline_variant
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                M3Icon {
                    icon: "public"
                    size: Theme.sf(16)
                    color: Theme.primary
                }

                Text {
                    Layout.fillWidth: true
                    text: "Timezone"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }

                M3Button {
                    variant: "filled"
                    size: "xs"
                    icon: "check"
                    label: root.busyTimedate ? "Applying…" : "Apply"
                    enabled: !root.busyTimedate
                        && root.selectedTimezone.length > 0
                        && root.selectedTimezone !== root.currentTimezone
                    onClicked: root.applyTimezone(root.selectedTimezone)
                }
            }

            M3TextField {
                placeholder: "Search timezones (e.g. Africa/Gaborone, UTC, Europe/London)…"
                leadingIcon: "search"
                text: root.tzSearch
                onEdited: (v) => root.tzSearch = v

                M3IconButton {
                    visible: root.tzSearch.length > 0
                    icon: "close"
                    buttonSize: 24
                    iconSize: Theme.sf(13)
                    accessibleName: "Clear timezone filter"
                    onClicked: root.tzSearch = ""
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 176
                radius: 0
                color: Theme.surfaceContainerLowest
                border.width: 1
                border.color: Theme.outline_variant
                clip: true

                ListView {
                    id: tzList
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 2
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.filteredTimezones
                    ScrollBar.vertical: M3ScrollBar {}

                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isSelected: String(modelData) === root.selectedTimezone
                        readonly property bool isCurrent: String(modelData) === root.currentTimezone

                        width: tzList.width
                        height: 30
                        radius: 0
                        color: isSelected
                            ? Theme.primaryContainer
                            : (tzRowMouse.containsMouse ? Theme.surfaceContainerHigh : "transparent")
                        border.width: isSelected ? 1 : 0
                        border.color: Theme.primary

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: String(modelData)
                                color: isSelected ? Theme.on_primary_container : Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: isSelected ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: isCurrent
                                text: "CURRENT"
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                font.bold: true
                            }

                            M3Icon {
                                visible: isSelected
                                icon: "check"
                                size: Theme.sf(13)
                                color: Theme.primary
                            }
                        }

                        MouseArea {
                            id: tzRowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectedTimezone = String(modelData)
                        }
                    }
                }

                Text {
                    visible: !root.loadingTimezones && root.filteredTimezones.length === 0
                    anchors.centerIn: parent
                    text: "No matching timezones."
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }
    }

    // =========================================================================
    // CLOCK FORMAT, CALENDAR & REGIONAL FORMATS
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "CLOCK, CALENDAR & UNITS" }

        M3Card {
            objectName: "setting-item:datetime_formats"
            variant: "outlined"
            padding: 16
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "Top Bar Clock Format"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                }

                M3ConnectedButtonGroup {
                    Layout.fillWidth: true
                    fillWidth: true
                    options: [
                        { value: "time", label: "Time Only" },
                        { value: "weekday", label: "Weekday" },
                        { value: "short", label: "Short Date" },
                        { value: "long", label: "Long Date" }
                    ]
                    currentValue: Config.clockFormat
                    onSelected: (v) => Config.set("clockFormat", String(v))
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.outline_variant
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "Calendar First Day of Week"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Chooses whether calendar grids begin on Monday or Sunday."
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        wrapMode: Text.WordWrap
                    }
                }

                M3ConnectedButtonGroup {
                    options: [
                        { value: 1, label: "Monday" },
                        { value: 0, label: "Sunday" }
                    ]
                    currentValue: root.firstDayOfWeek
                    onSelected: (v) => root.setFirstDayOfWeek(v)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.outline_variant
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "Measurement Units"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Preferred unit system for weather, temperatures, and shell readouts."
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        wrapMode: Text.WordWrap
                    }
                }

                M3ConnectedButtonGroup {
                    options: [
                        { value: "metric", label: "Metric (°C, km)" },
                        { value: "imperial", label: "Imperial (°F, mi)" }
                    ]
                    currentValue: root.measurementUnits
                    onSelected: (v) => root.setMeasurementUnits(v)
                }
            }
        }
    }

    // =========================================================================
    // GOOGLE CALENDAR
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "GOOGLE CALENDAR" }

        M3Card {
            objectName: "setting-item:datetime_calendar"
            variant: "outlined"
            padding: 16
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                M3Icon {
                    icon: "calendar_month"
                    size: Theme.sf(16)
                    color: Theme.primary
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "Google Calendar"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                    }

                    Text {
                        Layout.fillWidth: true
                        text: CalendarService.syncing ? "Syncing…"
                              : (CalendarService.lastSyncError.length > 0 ? CalendarService.lastSyncError
                                 : (CalendarService.lastSyncMs > 0 ? "Synced " + root.fmtCalSyncTime(CalendarService.lastSyncMs)
                                                                   : "Connect via Google Calendar Secret iCal URL"))
                        color: CalendarService.lastSyncError.length > 0 ? Theme.error : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        elide: Text.ElideRight
                    }
                }

                M3Button {
                    variant: "tonal"
                    size: "xs"
                    icon: "sync"
                    label: CalendarService.syncing ? "Syncing…" : "Sync Now"
                    enabled: !CalendarService.syncing
                    onClicked: CalendarService.syncNow()
                }
            }

            Text {
                Layout.fillWidth: true
                text: "In Google Calendar, open Settings → your calendar → Integrate calendar → Secret address in iCal format."
                wrapMode: Text.WordWrap
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                color: Theme.on_surface_variant
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                M3TextField {
                    id: googleCalNameField
                    Layout.preferredWidth: 190
                    fieldHeight: 32
                    text: "Google Calendar"
                    placeholder: "Calendar name"
                    leadingIcon: "badge"
                }

                M3TextField {
                    id: googleCalUrlField
                    Layout.fillWidth: true
                    fieldHeight: 32
                    placeholder: "Google Calendar Secret iCal URL (.ics)"
                    leadingIcon: "link"
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                M3Button {
                    variant: "outlined"
                    size: "xs"
                    icon: "sync"
                    label: "Test Connection"
                    enabled: !root.calBusy
                    onClicked: root.testGoogleCalendar()
                }

                M3Button {
                    variant: "filled"
                    size: "xs"
                    icon: "save"
                    label: "Save & Sync"
                    enabled: !root.calBusy
                    onClicked: root.saveGoogleCalendar()
                }

                Text {
                    Layout.fillWidth: true
                    visible: root.calStatus.length > 0
                    text: root.calStatus
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    color: root.calStatusError ? Theme.error : Theme.primary
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.outline_variant
            }

            Text {
                Layout.fillWidth: true
                visible: root.connectedGoogleCalendars.length === 0
                text: "No Google Calendar connected yet."
                wrapMode: Text.WordWrap
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                color: Theme.outline
            }

            Repeater {
                model: root.connectedGoogleCalendars
                delegate: Rectangle {
                    id: calAcctRow
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 44
                    radius: 0
                    color: Theme.surfaceContainerLowest
                    border.width: 1
                    border.color: Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8

                        M3Icon {
                            icon: "cloud"
                            size: Theme.sf(16)
                            color: Theme.primary
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: String(calAcctRow.modelData.name || "Google Calendar")
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                                color: Theme.foreground
                            }

                            Text {
                                Layout.fillWidth: true
                                text: String(calAcctRow.modelData.url || "")
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                color: Theme.on_surface_variant
                            }
                        }

                        M3IconButton {
                            icon: "delete"
                            variant: "standard"
                            buttonSize: 28
                            iconSize: Theme.sf(14)
                            enabled: !root.calBusy
                            accessibleName: "Remove " + String(calAcctRow.modelData.name || "calendar")
                            onClicked: root.removeGoogleCalendar(calAcctRow.modelData.id, calAcctRow.modelData.name)
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // SYSTEM LOCALE (localectl)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "SYSTEM LOCALE" }

        M3Card {
            objectName: "setting-item:datetime_locale"
            variant: "outlined"
            padding: 16
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                M3Icon {
                    icon: "language"
                    size: Theme.sf(16)
                    color: Theme.primary
                }

                Text {
                    Layout.fillWidth: true
                    text: "System Locale"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }

                Text {
                    text: root.systemLocale.length > 0 ? root.systemLocale : "Unknown"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Console Keymap / X11 Layout"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                }

                Text {
                    text: (root.vcKeymap.length > 0 ? root.vcKeymap : "—")
                        + " / " + (root.x11Layout.length > 0 ? root.x11Layout : "—")
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                }
            }
        }
    }
}
