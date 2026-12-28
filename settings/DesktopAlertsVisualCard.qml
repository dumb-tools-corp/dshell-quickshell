import QtQuick
import QtQuick.Layouts
import "../popups"
import ".."

// Visual Desktop Canvas, OSD, and Notification Alerts control grid.
// Replaces the separate tiny Desktop & OSD and Notifications pages with three
// cohesive visual schematic cards and quick filter chips.
ColumnLayout {
    id: root

    property bool showAdvanced: false
    property string highlightedItemId: ""

    property int _rulesRev: 0
    property var _localAppRules: ({})
    property bool _localSummaryEnabled: false
    property var _localSummaryTimes: ["09:00", "18:00"]

    function _hasConfigKey(key) {
        const keys = Config.persistedKeys;
        return Array.isArray(keys) && keys.indexOf(key) >= 0;
    }

    function _readConfigKey(key, fallback) {
        const v = Config[key];
        return (v !== undefined && v !== null) ? v : fallback;
    }

    function _writeConfigKey(key, value) {
        if (root._hasConfigKey(key) && typeof Config.set === "function") {
            Config.set(key, value);
            return true;
        }
        return false;
    }

    function _syncRuntimeFallback(patch) {
        const saved = RuntimeState.get("notifications", null);
        const next = (saved && typeof saved === "object") ? Object.assign({}, saved) : ({});
        for (const k in patch) {
            if (Object.prototype.hasOwnProperty.call(patch, k)) next[k] = patch[k];
        }
        RuntimeState.set("notifications", next, false);
    }

    readonly property bool summaryEnabled: {
        const _r = root._rulesRev;
        const cfgVal = root._readConfigKey("notificationSummaryEnabled", undefined);
        if (cfgVal !== undefined) return !!cfgVal;
        return root._localSummaryEnabled;
    }

    readonly property var summaryTimes: {
        const _r = root._rulesRev;
        const cfgVal = root._readConfigKey("notificationSummaryTimes", null);
        if (Array.isArray(cfgVal) && cfgVal.length > 0) return cfgVal;
        return Array.isArray(root._localSummaryTimes) && root._localSummaryTimes.length > 0
            ? root._localSummaryTimes
            : ["09:00", "18:00"];
    }

    function toggleSummaryEnabled() {
        const next = !root.summaryEnabled;
        root._localSummaryEnabled = next;
        root._writeConfigKey("notificationSummaryEnabled", next);
        root._syncRuntimeFallback({ summaryEnabled: next });
        root._rulesRev += 1;
    }

    function toggleSummaryTime(timeStr) {
        const cur = root.summaryTimes.slice();
        const idx = cur.indexOf(timeStr);
        if (idx >= 0) {
            if (cur.length <= 1) return;
            cur.splice(idx, 1);
        } else {
            cur.push(timeStr);
        }
        cur.sort();
        root._localSummaryTimes = cur;
        root._writeConfigKey("notificationSummaryTimes", cur);
        root._syncRuntimeFallback({ summaryTimes: cur });
        root._rulesRev += 1;
    }

    function appRuleFor(appName) {
        const _r = root._rulesRev;
        const name = String(appName || "").trim();
        const key = name.toLowerCase();
        const rule = { banners: true, sound: true, lockscreen: true, priority: false, summary: false };
        if (!key) return rule;
        if (typeof Config.isNotificationAppMuted === "function" && Config.isNotificationAppMuted(name)) {
            rule.banners = false;
        }
        if (typeof Config.isNotificationAppPriority === "function" && Config.isNotificationAppPriority(name)) {
            rule.priority = true;
        }
        const cfgRules = root._readConfigKey("notificationAppRules", null);
        const srcs = [];
        if (cfgRules && typeof cfgRules === "object") {
            if (cfgRules[key] && typeof cfgRules[key] === "object") srcs.push(cfgRules[key]);
            if (cfgRules[name] && typeof cfgRules[name] === "object") srcs.push(cfgRules[name]);
        }
        if (root._localAppRules && root._localAppRules[key]) srcs.push(root._localAppRules[key]);
        const fields = ["banners", "sound", "lockscreen", "priority", "summary"];
        for (let s = 0; s < srcs.length; s++) {
            for (let i = 0; i < fields.length; i++) {
                const f = fields[i];
                if (srcs[s][f] !== undefined && srcs[s][f] !== null) rule[f] = !!srcs[s][f];
            }
        }
        return rule;
    }

    function toggleAppRuleField(appName, field) {
        const name = String(appName || "").trim();
        const key = name.toLowerCase();
        if (!key) return;
        const cur = root.appRuleFor(name);
        cur[field] = !cur[field];

        const nextLocal = Object.assign({}, root._localAppRules || ({}));
        nextLocal[key] = cur;
        root._localAppRules = nextLocal;

        const cfgRules = root._readConfigKey("notificationAppRules", null);
        const nextStored = Object.assign({}, (cfgRules && typeof cfgRules === "object") ? cfgRules : ({}));
        nextStored[key] = cur;
        root._writeConfigKey("notificationAppRules", nextStored);
        root._syncRuntimeFallback({ appRules: nextLocal });

        if (field === "banners" && typeof Config.toggleNotificationAppMuted === "function") {
            if (Config.isNotificationAppMuted(name) !== !cur.banners) Config.toggleNotificationAppMuted(name);
        }
        if (field === "priority" && typeof Config.toggleNotificationAppPriority === "function") {
            if (Config.isNotificationAppPriority(name) !== cur.priority) Config.toggleNotificationAppPriority(name);
        }
        root._rulesRev += 1;
    }

    readonly property var seenNotificationApps: {
        const _r = root._rulesRev;
        const _loaded = RuntimeState.isLoaded;
        const seen = {};
        const out = [];
        function add(name) {
            const s = String(name || "").trim();
            const k = s.toLowerCase();
            if (!k || k === "system" || k === "quickshell" || seen[k]) return;
            seen[k] = true;
            out.push(s);
        }
        const cfgRules = root._readConfigKey("notificationAppRules", null);
        if (cfgRules && typeof cfgRules === "object") {
            for (const k in cfgRules) {
                if (Object.prototype.hasOwnProperty.call(cfgRules, k)) add(k);
            }
        }
        for (const lk in root._localAppRules) {
            if (Object.prototype.hasOwnProperty.call(root._localAppRules, lk)) add(lk);
        }
        const muted = Array.isArray(Config.notificationMutedApps) ? Config.notificationMutedApps : [];
        const prio = Array.isArray(Config.notificationPriorityApps) ? Config.notificationPriorityApps : [];
        for (let i = 0; i < muted.length; i++) add(muted[i]);
        for (let i = 0; i < prio.length; i++) add(prio[i]);
        const saved = RuntimeState.get("notifications", null);
        if (saved && typeof saved === "object" && Array.isArray(saved.history)) {
            for (let i = 0; i < saved.history.length; i++) {
                if (saved.history[i] && saved.history[i].appName) add(saved.history[i].appName);
            }
        }
        out.sort((a, b) => a.toLowerCase().localeCompare(b.toLowerCase()));
        return out;
    }

    Component.onCompleted: {
        const saved = RuntimeState.get("notifications", null);
        if (saved && typeof saved === "object") {
            if (saved.appRules && typeof saved.appRules === "object") {
                root._localAppRules = Object.assign({}, saved.appRules);
            }
            if (saved.summaryEnabled !== undefined) {
                root._localSummaryEnabled = !!saved.summaryEnabled;
            }
            if (Array.isArray(saved.summaryTimes) && saved.summaryTimes.length > 0) {
                root._localSummaryTimes = saved.summaryTimes.slice();
            }
            root._rulesRev += 1;
        }
    }

    Layout.fillWidth: true
    spacing: 14

    // =========================================================================
    // 1. DESKTOP CANVAS VISUAL CARD
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "Desktop Canvas"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        Rectangle {
            objectName: "setting-item:desktop_widgets"
            Layout.fillWidth: true
            implicitHeight: canvasRow.implicitHeight + 28
            radius: Theme.appCardRadius
            color: Theme.surfaceContainer
            border.width: root.highlightedItemId === "desktop_widgets" ? 2 : 1
            border.color: root.highlightedItemId === "desktop_widgets" ? Theme.primary : Theme.outline_variant

            RowLayout {
                id: canvasRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 14
                spacing: 16

                // Mini desktop canvas preview
                Rectangle {
                    Layout.preferredWidth: 112
                    Layout.preferredHeight: 74
                    radius: Theme.appControlRadius
                    color: Theme.background
                    border.width: 1
                    border.color: Config.desktopWidgetsEnabled ? Theme.primary : Theme.outline_variant
                    clip: true

                    // Optional grid snap dots
                    Grid {
                        visible: Config.desktopWidgetsEnabled && Config.desktopGridSnap
                        anchors.fill: parent
                        anchors.margins: 8
                        columns: 6
                        rowSpacing: 10
                        columnSpacing: 14
                        Repeater {
                            model: 24
                            Rectangle { width: 2; height: 2; color: Theme.alpha(Theme.outline, 0.45) }
                        }
                    }

                    // Mini widget card
                    Rectangle {
                        visible: Config.desktopWidgetsEnabled
                        x: 8; y: 8; width: 48; height: 32
                        color: Theme.alpha(Theme.primary, 0.22)
                        border.width: 1
                        border.color: Theme.primary
                    }

                    // Mini folder + label
                    Column {
                        visible: Config.desktopWidgetsEnabled
                        x: 72; y: 12; spacing: 3
                        Rectangle { width: 22; height: 18; color: Theme.secondary }
                        Rectangle {
                            width: 24; height: 4
                            color: Config.folderSmartContrast ? Theme.foreground : Theme.on_surface_variant
                        }
                    }

                    Text {
                        visible: !Config.desktopWidgetsEnabled
                        anchors.centerIn: parent
                        text: "HIDDEN"
                        color: Theme.outline
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: "Desktop Widgets & Icons"
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                                font.weight: Font.Medium
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "Show pinned widgets, folders, and ~/Desktop shortcuts on the wallpaper"
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                wrapMode: Text.WordWrap
                            }
                        }

                        ToggleSwitch {
                            checked: Config.desktopWidgetsEnabled
                            onToggled: HyprSettings.setConfig("desktopWidgetsEnabled", !Config.desktopWidgetsEnabled, "Desktop Widgets")
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        enabled: Config.desktopWidgetsEnabled
                        opacity: enabled ? 1.0 : 0.45

                        M3Chip {
                            objectName: "setting-item:desktop_grid"
                            variant: "filter"
                            icon: "grid_view"
                            label: "Snap to Grid"
                            selected: Config.desktopGridSnap
                            onClicked: HyprSettings.setConfig("desktopGridSnap", !Config.desktopGridSnap, "Desktop Grid Snap")
                        }

                        M3Chip {
                            objectName: "setting-item:folder_contrast"
                            variant: "filter"
                            icon: "contrast"
                            label: "Smart Label Contrast"
                            selected: Config.folderSmartContrast
                            onClicked: HyprSettings.setConfig("folderSmartContrast", !Config.folderSmartContrast, "Folder Smart Contrast")
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 2. OSD & NOTIFICATIONS SIDE-BY-SIDE VISUAL CARDS
    // =========================================================================
    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 12
        rowSpacing: 12

        // ---- OSD CARD ----
        Rectangle {
            objectName: "setting-item:native_osd"
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: osdCol.implicitHeight + 28
            radius: Theme.appCardRadius
            color: Theme.surfaceContainer
            border.width: (root.highlightedItemId === "native_osd" || root.highlightedItemId === "osd_fs") ? 2 : 1
            border.color: (root.highlightedItemId === "native_osd" || root.highlightedItemId === "osd_fs") ? Theme.primary : Theme.outline_variant

            ColumnLayout {
                id: osdCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    M3Icon { icon: "volume_up"; size: Theme.sf(16); color: Theme.primary }
                    Text {
                        Layout.fillWidth: true
                        text: "On-Screen Display"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        font.weight: Font.Medium
                    }
                    ToggleSwitch {
                        checked: Config.nativeOsdEnabled
                        onToggled: HyprSettings.setConfig("nativeOsdEnabled", !Config.nativeOsdEnabled, "Native Shell OSD")
                    }
                }

                // Miniature OSD pill preview
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    color: Theme.background
                    border.width: 1
                    border.color: Config.nativeOsdEnabled ? Theme.outline_variant : Theme.alpha(Theme.outline_variant, 0.4)
                    opacity: Config.nativeOsdEnabled ? 1.0 : 0.45

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8
                        M3Icon { icon: "volume_up"; size: Theme.sf(14); color: Theme.primary }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 4
                            color: Theme.surfaceContainerHighest
                            Rectangle {
                                width: parent.width * 0.68
                                height: parent.height
                                color: Theme.primary
                            }
                        }
                        Text {
                            text: "68%"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    enabled: Config.nativeOsdEnabled
                    opacity: enabled ? 1.0 : 0.45

                    M3Chip {
                        objectName: "setting-item:osd_fs"
                        variant: "filter"
                        icon: "fullscreen"
                        label: "Hide in Fullscreen"
                        selected: Config.osdSuppressFullscreen
                        onClicked: HyprSettings.setConfig("osdSuppressFullscreen", !Config.osdSuppressFullscreen, "Suppress OSD in Fullscreen")
                    }
                }
            }
        }

        // ---- NOTIFICATIONS & AUTO-DND CARD ----
        Rectangle {
            objectName: "setting-item:notif_sounds"
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: notifCol.implicitHeight + 28
            radius: Theme.appCardRadius
            color: Theme.surfaceContainer
            border.width: (root.highlightedItemId === "notif_sounds" || root.highlightedItemId === "notif_dnd_fs" || root.highlightedItemId === "notif_dnd_rec") ? 2 : 1
            border.color: (root.highlightedItemId === "notif_sounds" || root.highlightedItemId === "notif_dnd_fs" || root.highlightedItemId === "notif_dnd_rec") ? Theme.primary : Theme.outline_variant

            ColumnLayout {
                id: notifCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    M3Icon { icon: "notifications_none"; size: Theme.sf(16); color: Theme.primary }
                    Text {
                        Layout.fillWidth: true
                        text: "Alerts & Auto-DND"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        font.weight: Font.Medium
                    }
                    ToggleSwitch {
                        checked: Config.notificationSounds
                        onToggled: HyprSettings.setConfig("notificationSounds", !Config.notificationSounds, "Notification Sounds")
                    }
                }

                // Miniature toast preview
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    color: Theme.background
                    border.width: 1
                    border.color: Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8
                        Rectangle { width: 3; Layout.preferredHeight: 18; color: Theme.primary }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: Config.notificationSounds ? "Alert chime on" : "Silent toasts"
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.bold: true
                            }
                            Text {
                                text: (Config.notificationAutoDndFullscreen || Config.notificationAutoDndRecording)
                                    ? "Auto-silences when busy"
                                    : "Always delivers toasts"
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                            }
                        }
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    M3Chip {
                        objectName: "setting-item:notif_dnd_fs"
                        variant: "filter"
                        icon: "fullscreen"
                        label: "Mute Fullscreen"
                        selected: Config.notificationAutoDndFullscreen
                        onClicked: HyprSettings.setConfig("notificationAutoDndFullscreen", !Config.notificationAutoDndFullscreen, "Auto-DND in Fullscreen")
                    }

                    M3Chip {
                        objectName: "setting-item:notif_dnd_rec"
                        variant: "filter"
                        icon: "videocam"
                        label: "Mute Recording"
                        selected: Config.notificationAutoDndRecording
                        onClicked: HyprSettings.setConfig("notificationAutoDndRecording", !Config.notificationAutoDndRecording, "Auto-DND While Recording")
                    }
                }
            }
        }
    }

    // =========================================================================
    // 3. SCHEDULED NOTIFICATION SUMMARY
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "Scheduled Summary"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        Rectangle {
            objectName: "setting-item:notif_summary"
            Layout.fillWidth: true
            implicitHeight: summaryCardCol.implicitHeight + 28
            radius: Theme.appCardRadius
            color: Theme.surfaceContainer
            border.width: root.highlightedItemId === "notif_summary" ? 2 : 1
            border.color: root.highlightedItemId === "notif_summary" ? Theme.primary : Theme.outline_variant

            ColumnLayout {
                id: summaryCardCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    M3Icon { icon: "schedule"; size: Theme.sf(16); color: Theme.primary }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: "Deliver Non-Urgent Notifications in Batches"
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            font.weight: Font.Medium
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "Apps marked for Summary are held quietly and delivered as a single digest at your chosen times"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            wrapMode: Text.WordWrap
                        }
                    }

                    ToggleSwitch {
                        checked: root.summaryEnabled
                        onToggled: root.toggleSummaryEnabled()
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    enabled: root.summaryEnabled
                    opacity: enabled ? 1.0 : 0.45

                    Repeater {
                        model: ["09:00", "12:00", "18:00", "21:00"]
                        delegate: M3Chip {
                            required property string modelData
                            variant: "filter"
                            icon: "schedule"
                            label: modelData
                            selected: root.summaryTimes.indexOf(modelData) >= 0
                            onClicked: root.toggleSummaryTime(modelData)
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 4. PER-APP NOTIFICATION CHANNELS TABLE
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "Per-App Notification Channels"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        Rectangle {
            objectName: "setting-item:notif_channels"
            Layout.fillWidth: true
            implicitHeight: channelsCol.implicitHeight + 24
            radius: Theme.appCardRadius
            color: Theme.surfaceContainer
            border.width: root.highlightedItemId === "notif_channels" ? 2 : 1
            border.color: root.highlightedItemId === "notif_channels" ? Theme.primary : Theme.outline_variant

            ColumnLayout {
                id: channelsCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 6

                // Empty state when no apps have notified yet
                RowLayout {
                    visible: root.seenNotificationApps.length === 0
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    Layout.bottomMargin: 6
                    spacing: 8

                    M3Icon { icon: "notifications_none"; size: Theme.sf(16); color: Theme.outline }
                    Text {
                        Layout.fillWidth: true
                        text: "No apps recorded yet. Apps will appear here automatically once they send notifications."
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.WordWrap
                    }
                }

                // Table header
                RowLayout {
                    visible: root.seenNotificationApps.length > 0
                    Layout.fillWidth: true
                    Layout.leftMargin: 6
                    Layout.rightMargin: 6
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: "APP"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                        color: Theme.on_surface_variant
                    }

                    Repeater {
                        model: ["Banners", "Sound", "Lock", "Priority", "Summary"]
                        delegate: Text {
                            required property string modelData
                            Layout.preferredWidth: 58
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                            font.bold: true
                            color: Theme.on_surface_variant
                        }
                    }
                }

                Rectangle {
                    visible: root.seenNotificationApps.length > 0
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.outline_variant
                }

                // App rows
                Repeater {
                    model: root.seenNotificationApps
                    delegate: Rectangle {
                        id: chRow
                        required property string modelData
                        required property int index
                        readonly property var rule: root.appRuleFor(modelData)

                        Layout.fillWidth: true
                        implicitHeight: 34
                        radius: Theme.controlRadius
                        color: index % 2 === 1 ? Theme.alpha(Theme.foreground, 0.025) : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: chRow.modelData
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                                color: chRow.rule.banners ? Theme.foreground : Theme.on_surface_variant
                            }

                            Repeater {
                                model: [
                                    { key: "banners",    label: "Banners" },
                                    { key: "sound",      label: "Sound" },
                                    { key: "lockscreen", label: "Lockscreen" },
                                    { key: "priority",   label: "Priority" },
                                    { key: "summary",    label: "Summary" }
                                ]
                                delegate: Item {
                                    id: cellBox
                                    required property var modelData
                                    readonly property bool active: !!chRow.rule[modelData.key]
                                    Layout.preferredWidth: 58
                                    Layout.preferredHeight: 24

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 34
                                        height: 20
                                        radius: Theme.controlRadius
                                        color: cellBox.active
                                               ? Theme.primaryContainer
                                               : (cellM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow)
                                        border.width: 1
                                        border.color: cellBox.active ? Theme.primary : Theme.outline_variant

                                        M3Icon {
                                            anchors.centerIn: parent
                                            visible: cellBox.active
                                            icon: "check"
                                            size: Theme.sf(12)
                                            color: Theme.primary
                                        }

                                        MouseArea {
                                            id: cellM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            Accessible.role: Accessible.CheckBox
                                            Accessible.checked: cellBox.active
                                            Accessible.name: cellBox.modelData.label + " for " + chRow.modelData
                                            onClicked: root.toggleAppRuleField(chRow.modelData, cellBox.modelData.key)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- Advanced: Widget Stack Auto-Rotate ----
    M3ListItem {
        visible: root.showAdvanced || root.highlightedItemId === "stack_rotate"
        objectName: "setting-item:stack_rotate"
        position: "single"
        headline: "Widget Stack Auto-Rotate"
        supportingText: Config.stackAutoRotateSeconds > 0
            ? ("Automatically cycle stacked widgets every " + Config.stackAutoRotateSeconds + "s")
            : "Manual cycling only (scroll or click dot)"

        M3ConnectedButtonGroup {
            buttonHeight: 28
            horizontalPadding: 10
            showCheckIcon: false
            currentValue: String(Config.stackAutoRotateSeconds || 0)
            options: [
                { id: "0",  label: "Off" },
                { id: "15", label: "15s" },
                { id: "30", label: "30s" },
                { id: "60", label: "60s" }
            ]
            onSelected: (v) => HyprSettings.setConfig("stackAutoRotateSeconds", Number(v), "Widget Stack Auto-Rotate")
        }
    }
}
