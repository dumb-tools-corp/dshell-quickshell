import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."
import "../popups"

// Date, Time & Region preferences pane with instant cached hydration and animated live clock bar.
ColumnLayout {
    id: root

    property string highlightedItemId: ""
    property date currentNow: new Date()

    property bool loadingStatus: false
    property bool busyTimedate: false
    property bool _liveStatusLoaded: false
    property bool _liveLocaleLoaded: false
    property bool _liveTimezonesLoaded: false
    property string currentTimezone: ""
    property string currentTimezoneDetail: ""
    property bool ntpEnabled: true
    property bool clockSynced: true
    property bool rtcInLocalTz: false

    property var allTimezones: []
    property bool loadingTimezones: false
    property bool tzPickerOpen: false
    property string tzSearch: ""
    property string selectedTimezone: ""

    property string systemLocale: ""
    property string vcKeymap: ""
    property string x11Layout: ""

    readonly property int firstDayOfWeek: Number(Config.calendarFirstDayOfWeek) === 0 ? 0 : 1
    readonly property string measurementUnits: String(Config.measurementUnits || "metric")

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
    readonly property real secondsProgress: Math.max(0.02, Math.min(1.0, (root.currentNow.getSeconds() + 1) / 60.0))

    spacing: 20

    function hydrateFromCache() {
        const c = SettingsCache.get("datetime", null);
        if (!c || typeof c !== "object") return;
        if (!root._liveStatusLoaded) {
            if (c.currentTimezone) root.currentTimezone = String(c.currentTimezone);
            if (c.currentTimezoneDetail) root.currentTimezoneDetail = String(c.currentTimezoneDetail);
            if (typeof c.ntpEnabled === "boolean") root.ntpEnabled = c.ntpEnabled;
            if (typeof c.clockSynced === "boolean") root.clockSynced = c.clockSynced;
            if (typeof c.rtcInLocalTz === "boolean") root.rtcInLocalTz = c.rtcInLocalTz;
        }
        if (!root._liveLocaleLoaded) {
            if (c.systemLocale) root.systemLocale = String(c.systemLocale);
            if (c.vcKeymap) root.vcKeymap = String(c.vcKeymap);
            if (c.x11Layout) root.x11Layout = String(c.x11Layout);
        }
        if (!root._liveTimezonesLoaded && Array.isArray(c.allTimezones) && c.allTimezones.length > 0) {
            root.allTimezones = c.allTimezones;
        }
        if (root.selectedTimezone.length === 0 && root.currentTimezone.length > 0) {
            root.selectedTimezone = root.currentTimezone;
        }
    }

    function persistCache() {
        SettingsCache.set("datetime", {
            currentTimezone: root.currentTimezone,
            currentTimezoneDetail: root.currentTimezoneDetail,
            ntpEnabled: root.ntpEnabled,
            clockSynced: root.clockSynced,
            rtcInLocalTz: root.rtcInLocalTz,
            systemLocale: root.systemLocale,
            vcKeymap: root.vcKeymap,
            x11Layout: root.x11Layout,
            allTimezones: root.allTimezones
        });
    }

    function refreshAll() {
        if (!timedateStatusProc.running) {
            root.loadingStatus = true;
            timedateStatusTimeout.restart();
            timedateStatusProc.running = true;
        }
        if (!localeStatusProc.running) {
            localeStatusProc.running = true;
        }
        if (root.allTimezones.length === 0 && !tzListProc.running) {
            root.loadingTimezones = true;
            tzListTimeout.restart();
            tzListProc.running = true;
        }
    }

    function parseTimedateStatus(text) {
        root.loadingStatus = false;
        root._liveStatusLoaded = true;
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
        root.persistCache();
    }

    function parseLocaleStatus(text) {
        root._liveLocaleLoaded = true;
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
        root.persistCache();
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

    component SectionHeader: Text {
        property string labelText: ""
        Layout.leftMargin: 4
        text: labelText
        color: Theme.primary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        font.bold: true
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.visible
        onTriggered: root.currentNow = new Date()
    }

    Timer {
        id: timedateStatusTimeout
        interval: 15000
        repeat: false
        onTriggered: {
            if (timedateStatusProc.running) {
                timedateStatusProc.running = false;
                root.loadingStatus = false;
            }
        }
    }

    Timer {
        id: tzListTimeout
        interval: 15000
        repeat: false
        onTriggered: {
            if (tzListProc.running) {
                tzListProc.running = false;
                root.loadingTimezones = false;
            }
        }
    }

    Process {
        id: timedateStatusProc
        command: ["timedatectl", "status"]
        stdout: StdioCollector {
            onStreamFinished: root.parseTimedateStatus(text)
        }
        onExited: {
            timedateStatusTimeout.stop();
            root.loadingStatus = false;
        }
    }

    Process {
        id: tzListProc
        command: ["timedatectl", "list-timezones"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.loadingTimezones = false;
                root._liveTimezonesLoaded = true;
                const lines = String(text || "").split("\n");
                const list = [];
                for (let i = 0; i < lines.length; i++) {
                    const t = lines[i].trim();
                    if (t.length > 0) list.push(t);
                }
                root.allTimezones = list;
                root.persistCache();
            }
        }
        onExited: {
            tzListTimeout.stop();
            root.loadingTimezones = false;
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
                else if (actionKind.indexOf("tz:") === 0) {
                    root.tzPickerOpen = false;
                    Notify.status("Timezone set to " + actionKind.slice(3));
                }
            } else {
                Notify.status("Date & time update cancelled or failed");
            }
            root.currentNow = new Date();
            root.refreshAll();
        }
    }

    Connections {
        target: SettingsCache
        function onLoadedChanged() {
            if (SettingsCache.loaded) root.hydrateFromCache();
        }
    }

    Component.onCompleted: {
        root.currentNow = new Date();
        root.hydrateFromCache();
        root.refreshAll();
    }

    // =========================================================================
    // 1. LIVE CLOCK HERO CARD (cached instantly + animated minute sweep bar)
    // =========================================================================
    Rectangle {
        objectName: "setting-item:datetime_hero"
        Layout.fillWidth: true
        implicitHeight: heroCol.implicitHeight + 30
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
            anchors.leftMargin: 20
            anchors.rightMargin: 18
            anchors.topMargin: 18
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 16

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    Text {
                        text: root.heroTimeText
                        color: Theme.fg1
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.sf(30)
                        font.bold: true
                    }

                    Text {
                        text: root.heroDateText
                        color: Theme.fg3
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }

                ColumnLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6

                    RowLayout {
                        Layout.alignment: Qt.AlignRight
                        spacing: 6

                        Rectangle {
                            Layout.preferredHeight: 22
                            Layout.preferredWidth: tzPillTxt.implicitWidth + 14
                            radius: Theme.appControlRadius
                            color: Theme.alpha(Theme.primary, 0.14)

                            Text {
                                id: tzPillTxt
                                anchors.centerIn: parent
                                text: root.currentTimezoneDetail.length > 0 ? root.currentTimezoneDetail : "Local time"
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.weight: Font.DemiBold
                            }
                        }

                        Rectangle {
                            Layout.preferredHeight: 22
                            Layout.preferredWidth: ntpPillTxt.implicitWidth + 14
                            radius: Theme.appControlRadius
                            color: root.clockSynced ? Theme.alpha(Theme.success, 0.16) : Theme.surfaceContainerHigh

                            Text {
                                id: ntpPillTxt
                                anchors.centerIn: parent
                                text: root.clockSynced ? "NTP Synced" : "Manual"
                                color: root.clockSynced ? Theme.success : Theme.fg3
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.weight: Font.DemiBold
                            }
                        }

                        BaseIconButton {
                            icon: "refresh-cw"
                            variant: "subtle"
                            buttonSize: 28
                            iconSize: Theme.sf(14)
                            enabled: !root.loadingStatus && !root.busyTimedate
                            accessibleName: "Refresh date and time"
                            onClicked: root.refreshAll()
                        }
                    }
                }
            }
        }

        // Animated 60-second sweep bar along bottom edge
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 2
            color: Theme.alpha(Theme.outline_variant, 0.45)

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(4, parent.width * root.secondsProgress)
                color: Theme.primary
                Behavior on width {
                    enabled: !Config.reducedMotion
                    NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
                }
            }
        }
    }

    // =========================================================================
    // 2. TIME & TIMEZONE
    // =========================================================================
    ColumnLayout {
        objectName: "setting-item:datetime_ntp"
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "Time & Timezone" }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            BaseListItem {
                position: "first"
                showDivider: true
                leadingIcon: "refresh-cw"
                headline: "Automatic Date & Time (NTP)"
                supportingText: root.rtcInLocalTz
                    ? "Synced via systemd-timesyncd · Hardware RTC is in local timezone"
                    : "Keep system clock synchronized over the network via systemd-timesyncd"
                interactive: !root.busyTimedate
                onClicked: root.toggleNtp()

                BaseSwitch {
                    checked: root.ntpEnabled
                    interactive: !root.busyTimedate
                    onToggled: root.toggleNtp()
                }
            }

            BaseListItem {
                position: root.tzPickerOpen ? "middle" : "last"
                showDivider: root.tzPickerOpen
                leadingIcon: "globe"
                headline: "Timezone"
                supportingText: root.currentTimezoneDetail.length > 0 ? root.currentTimezoneDetail : "Select your region"
                interactive: true
                onClicked: {
                    root.tzPickerOpen = !root.tzPickerOpen;
                    if (root.tzPickerOpen && root.allTimezones.length === 0 && !tzListProc.running) {
                        root.loadingTimezones = true;
                        tzListProc.running = true;
                    }
                }

                BaseButton {
                    variant: root.tzPickerOpen ? "outlined" : "tonal"
                    size: "xs"
                    icon: root.tzPickerOpen ? "chevron-up" : "chevron-down"
                    label: root.tzPickerOpen ? "Close" : "Change"
                    onClicked: {
                        root.tzPickerOpen = !root.tzPickerOpen;
                        if (root.tzPickerOpen && root.allTimezones.length === 0 && !tzListProc.running) {
                            root.loadingTimezones = true;
                            tzListProc.running = true;
                        }
                    }
                }
            }

            // Expandable inline timezone search & picker
            Rectangle {
                visible: root.tzPickerOpen
                Layout.fillWidth: true
                implicitHeight: tzDrawerCol.implicitHeight + 24
                radius: Theme.windowRounding
                color: Theme.surfaceContainer
                border.width: 1
                border.color: Theme.outline_variant
                clip: true

                ColumnLayout {
                    id: tzDrawerCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        BaseSearchBar {
                            Layout.fillWidth: true
                            barHeight: 32
                            placeholder: "Search timezones (e.g. Africa/Gaborone, UTC, Europe/London)…"
                            onEdited: (v) => root.tzSearch = v
                        }

                        BaseButton {
                            variant: "primary"
                            size: "xs"
                            icon: "check"
                            label: root.busyTimedate ? "Applying…" : "Apply"
                            enabled: !root.busyTimedate
                                && root.selectedTimezone.length > 0
                                && root.selectedTimezone !== root.currentTimezone
                            onClicked: root.applyTimezone(root.selectedTimezone)
                        }
                    }

                    ListView {
                        id: tzList
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(184, Math.max(40, root.filteredTimezones.length * 32))
                        spacing: 2
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.filteredTimezones
                        ScrollBar.vertical: BaseScrollBar {}

                        delegate: Rectangle {
                            id: tzRow
                            required property var modelData
                            readonly property bool isSelected: String(modelData) === root.selectedTimezone
                            readonly property bool isCurrent: String(modelData) === root.currentTimezone

                            width: tzList.width
                            height: 30
                            radius: Theme.controlRadius
                            color: tzRow.isSelected
                                ? Theme.alpha(Theme.primary, 0.16)
                                : (tzM.containsMouse ? Theme.surfaceContainerHigh : "transparent")
                            Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Text {
                                    Layout.fillWidth: true
                                    text: String(tzRow.modelData)
                                    color: tzRow.isSelected ? Theme.primary : Theme.fg1
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: tzRow.isSelected ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: tzRow.isCurrent
                                    text: "Current"
                                    color: Theme.primary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(9)
                                    font.weight: Font.DemiBold
                                }

                                BaseIcon {
                                    visible: tzRow.isSelected
                                    icon: "check"
                                    size: Theme.sf(13)
                                    color: Theme.primary
                                }
                            }

                            MouseArea {
                                id: tzM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectedTimezone = String(tzRow.modelData)
                            }
                        }
                    }

                    Text {
                        visible: !root.loadingTimezones && root.filteredTimezones.length === 0
                        Layout.alignment: Qt.AlignHCenter
                        text: "No matching timezones"
                        color: Theme.fg3
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }
            }
        }
    }

    // =========================================================================
    // 3. FORMATS & REGIONAL PREFERENCES
    // =========================================================================
    ColumnLayout {
        objectName: "setting-item:datetime_formats"
        Layout.fillWidth: true
        spacing: 8

        SectionHeader { labelText: "Clock & Regional Formats" }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            BaseListItem {
                position: "first"
                showDivider: true
                leadingIcon: "clock"
                headline: "Top Bar Clock Format"
                supportingText: "How date and time are displayed in the top bar"

                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 9
                    showCheckIcon: false
                    currentValue: Config.clockFormat
                    options: [
                        { id: "time",    label: "Time" },
                        { id: "weekday", label: "Weekday" },
                        { id: "short",   label: "Short" },
                        { id: "long",    label: "Long" }
                    ]
                    onSelected: (v) => Config.set("clockFormat", String(v))
                }
            }

            BaseListItem {
                position: "middle"
                showDivider: true
                leadingIcon: "calendar"
                headline: "First Day of Week"
                supportingText: "Starting day for calendar grids and schedules"

                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 10
                    showCheckIcon: false
                    currentValue: root.firstDayOfWeek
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
                headline: "Measurement Units"
                supportingText: "Used across weather widgets, temperatures, and readouts"

                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 10
                    showCheckIcon: false
                    currentValue: root.measurementUnits
                    options: [
                        { id: "metric",   label: "Metric (°C, km)" },
                        { id: "imperial", label: "Imperial (°F, mi)" }
                    ]
                    onSelected: (v) => Config.set("measurementUnits", String(v) === "imperial" ? "imperial" : "metric")
                }
            }

            BaseListItem {
                objectName: "setting-item:datetime_locale"
                position: "last"
                leadingIcon: "globe"
                headline: "System Locale"
                supportingText: (root.vcKeymap.length > 0 || root.x11Layout.length > 0)
                    ? ("Console: " + (root.vcKeymap || "—") + " · X11: " + (root.x11Layout || "—"))
                    : "Configured via systemd localectl"

                Text {
                    text: root.systemLocale.length > 0 ? root.systemLocale : "—"
                    color: Theme.fg2
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                }
            }
        }
    }
}
