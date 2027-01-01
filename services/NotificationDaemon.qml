import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import ".."
import "../popups"
import "NotificationDaemonHelpers.js" as Helpers
import "NotificationDaemonEntryHelpers.js" as EntryHelpers

// Desktop notification daemon (org.freedesktop.Notifications), Notifications 2.0:
// - Handles D-Bus NotificationServer (body markup, hyperlinks, inline replies, actions, images).
// - Manages live toast entries, notification history, RuntimeState persistence, per-app snooze,
//   optional notification sounds, Hyprland click-to-focus, dsearch event watcher, and IPC.
// - Delegates visual rendering to popups/NotificationToasts.qml and popups/NotificationCenter.qml.
//
// Control from the shell:
//   qs ipc call notifications toggleDnd | setDnd true|false | isDnd | clear | clearHistory
//                             toggleCenter | openCenter | closeCenter | unread
Scope {
    id: root

    // Behaviour (mirrors ~/.config/swaync/config.json).
    readonly property int timeoutNormal: 5000
    readonly property int timeoutLow: 3000
    readonly property int maxVisible: 5
    readonly property int bottomMargin: 15
    readonly property int cardSpacing: 8

    // Do Not Disturb hides ordinary notifications. OSD cards (volume etc.) and
    // critical notifications still show.
    property bool dnd: false
    property bool centerOpen: false
    property int historyRev: 0
    property int entriesRev: 0
    property int snoozeRev: 0
    property int unreadCount: 0
    property int nextHid: 1
    property bool _restored: false
    property bool _notifDirty: false
    property double _lastSoundMs: 0
    readonly property int maxHistory: 50
    readonly property int maxRetentionMs: 90 * 60 * 1000

    // Per-app notification channels, collapsible app groups & scheduled summaries.
    property var summaryQueue: []
    readonly property int summaryCount: summaryQueue.length
    property int summaryRev: 0
    property var appRules: ({})
    property int appRulesRev: 0
    property var expandedGroups: ({})
    property int groupsRev: 0
    property bool _localSummaryEnabled: false
    property var _localSummaryTimes: []
    property string _lastSummaryMinute: ""
    readonly property var groupedHistory: Helpers.groupedHistory(root, _helperEnv)

    // Live Notification objects by entry id. Kept out of the ListModel on purpose: the model
    // holds plain copies for rendering, this map is only used to act on the real objects.
    property var live: ({})
    // Local (in-process) notification callbacks by entry id (e.g. BatteryMonitor countdown).
    property var localCallbacks: ({})
    property int nextEid: 1

    ListModel { id: entriesModel }
    ListModel { id: historyModel }
    readonly property alias entries: entriesModel
    readonly property alias history: historyModel

    readonly property bool hasInlineReplyToast: {
        const _r = root.entriesRev;
        for (let i = 0; i < entriesModel.count; i++) {
            if (entriesModel.get(i).hasInlineReply) return true;
        }
        return false;
    }

    readonly property var targetScreen: ShellState.focusedScreen

    // QML singletons/enums are not visible inside .js resources; pass them to the helpers.
    readonly property var _helperEnv: ({
        Config: Config,
        ShellState: ShellState,
        Notify: Notify,
        RuntimeState: RuntimeState,
        Quickshell: Quickshell,
        DesktopEntries: (typeof DesktopEntries !== "undefined" ? DesktopEntries : null),
        Urgency: ({
            Low: NotificationUrgency.Low,
            Normal: NotificationUrgency.Normal,
            Critical: NotificationUrgency.Critical
        })
    })

    // ---------------------------------------------------------------- persistence

    function persistNotifState(immediate) { return Helpers.persistNotifState(root, _helperEnv, immediate); }

    function restoreNotifState() { return Helpers.restoreNotifState(root, _helperEnv); }

    onDndChanged: persistNotifState(true)
    Component.onCompleted: restoreNotifState()
    Component.onDestruction: if (root._notifDirty) persistNotifState(true)

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded) root.restoreNotifState(); }
    }

    // ---------------------------------------------------------------- center & history

    function openCenter() {
        root.pruneExpiredHistory();
        root.appRulesRev += 1;
        root.summaryRev += 1;
        root.centerOpen = true;
        if (root.unreadCount > 0) {
            root.unreadCount = 0;
            root.persistNotifState(false);
        }
    }

    function pruneExpiredHistory() { return Helpers.pruneExpiredHistory(root, _helperEnv); }

    Timer {
        id: retentionPruneTimer
        interval: 60000
        repeat: true
        running: !ShellState.screenLocked && (root.history.count > 0 || root.summaryQueue.length > 0)
        onTriggered: root.pruneExpiredHistory()
    }
    function closeCenter() { root.centerOpen = false; }
    function toggleCenter() {
        if (root.centerOpen) closeCenter();
        else openCenter();
    }

    function recordHistory(data, isOsd) { return Helpers.recordHistory(root, _helperEnv, data, isOsd); }

    function removeHistory(hid) { return Helpers.removeHistory(root, _helperEnv, hid); }

    function removeAppHistory(appName) { return Helpers.removeAppHistory(root, _helperEnv, appName); }

    // First non-empty icon recorded in history for an app (so every row of an app shows its icon),
    // falling back to theme/desktop-entry lookup for older persisted rows.
    function iconForApp(appName, _rev, desktopEntry) {
        const name = String(appName || "");
        for (let i = 0; i < root.history.count; i++) {
            const it = root.history.get(i);
            if (String(it.appName || "") === name && it.icon && String(it.icon).length > 0) return String(it.icon);
            if (name.length === 0 && desktopEntry && String(it.desktopEntry || "") === String(desktopEntry)
                    && it.icon && String(it.icon).length > 0) return String(it.icon);
        }
        const low = name.toLowerCase();
        if (!name || low === "system" || low === "quickshell") return "";
        return Helpers.resolveThemeIcon(_helperEnv, [String(desktopEntry || ""), name]);
    }

    function clearHistory() { return Helpers.clearHistory(root, _helperEnv); }

    // ---------------------------------------------------------------- per-app channels & summaries

    function appRuleFor(appName) { return Helpers.appRuleFor(root, _helperEnv, appName); }

    function setAppRule(appName, patch) { return Helpers.setAppRule(root, _helperEnv, appName, patch); }

    function knownNotificationApps() { return Helpers.knownApps(root, _helperEnv); }

    function toggleGroup(appName) { return Helpers.toggleGroup(root, _helperEnv, appName); }

    function clearAppGroup(appName) { return Helpers.clearAppGroup(root, _helperEnv, appName); }

    function isSummaryEnabled() { return Helpers.summaryEnabledValue(root, _helperEnv); }

    function setSummaryEnabled(enabled) { return Helpers.setSummaryEnabled(root, _helperEnv, enabled); }

    function summaryTimes() { return Helpers.summaryTimesValue(root, _helperEnv); }

    function toggleSummaryTime(timeStr) { return Helpers.toggleSummaryTime(root, _helperEnv, timeStr); }

    function enqueueSummary(data) { return Helpers.enqueueSummary(root, _helperEnv, data); }

    function deliverSummaryNow() { return Helpers.deliverSummaryNow(root, _helperEnv); }

    function checkScheduledSummary() { return Helpers.checkScheduledSummary(root, _helperEnv); }

    Timer {
        id: summaryScheduleTimer
        interval: 30000
        repeat: true
        running: root.summaryQueue.length > 0
        onTriggered: root.checkScheduledSummary()
    }

    function formatAge(ts) { return Helpers.formatAge(root, _helperEnv, ts); }

    function stripMarkup(raw) { return Helpers.stripMarkup(root, _helperEnv, raw); }

    // ---------------------------------------------------------------- snooze, focus & sound

    function isAppSnoozed(appName) { return Helpers.isAppSnoozed(root, _helperEnv, appName); }

    function unsnoozeApp(appName) { return Helpers.unsnoozeApp(root, _helperEnv, appName); }

    function cycleAppSnooze(appName) { return Helpers.cycleAppSnooze(root, _helperEnv, appName); }

    function sanitizeWindowToken(s) { return Helpers.sanitizeWindowToken(root, _helperEnv, s); }

    function focusAppWindow(desktopEntry, appName) { return Helpers.focusAppWindow(root, _helperEnv, desktopEntry, appName); }

    function playNotificationSound() { return Helpers.playNotificationSound(root, _helperEnv); }

    // ---------------------------------------------------------------- helpers

    function indexOfEid(eid) {
        for (let i = 0; i < entriesModel.count; i++)
            if (entriesModel.get(i).eid === eid) return i;
        return -1;
    }

    function indexOfKey(key) {
        if (!key) return -1;
        for (let i = 0; i < entriesModel.count; i++)
            if (entriesModel.get(i).key === key) return i;
        return -1;
    }

    // Icon string for the card: embedded image, absolute path, or themed icon name.
    // Status notifications often come from small shell scripts without an app icon,
    // so infer a useful symbolic icon from their title/body as a fallback.
    function statusGlyph(n) { return Helpers.statusGlyph(root, _helperEnv, n); }

    function iconSource(n) { return Helpers.iconSource(root, _helperEnv, n); }

    // Milliseconds; 0 = never expires. Explicit app timeouts win.
    function timeoutFor(n, urgency) { return Helpers.timeoutFor(root, _helperEnv, n, urgency); }

    function wire(n, eid) { return EntryHelpers.wire(root, _helperEnv, n, eid); }

    function removeEid(eid) { return EntryHelpers.removeEid(root, _helperEnv, eid); }

    function dismissEid(eid) { return EntryHelpers.dismissEid(root, _helperEnv, eid); }

    function expireEid(eid) { return EntryHelpers.expireEid(root, _helperEnv, eid); }

    function sendReply(eid, replyText) { return EntryHelpers.sendReply(root, _helperEnv, eid, replyText); }

    // Invoke an action by identifier, then close the card (unless notification is resident).
    function invoke(eid, identifier) { return EntryHelpers.invoke(root, _helperEnv, eid, identifier); }

    function isOsdSyncKey(key) { return EntryHelpers.isOsdSyncKey(root, _helperEnv, key); }

    // Create or replace an in-process notification card (no D-Bus/notify-send subprocess).
    function upsertLocal(spec) { return EntryHelpers.upsertLocal(root, _helperEnv, spec); }

    // Fast in-place update for an existing local card (e.g. smooth countdown progress).
    function updateLocal(key, patch) { return EntryHelpers.updateLocal(root, _helperEnv, key, patch); }

    // Programmatically remove a card by sync key without firing onDismiss.
    function closeLocal(key) { return EntryHelpers.closeLocal(root, _helperEnv, key); }

    function clearAll() { return EntryHelpers.clearAll(root, _helperEnv); }

    function announce(title, message) { return EntryHelpers.announce(root, _helperEnv, title, message); }

    function isNativeOsdInterceptKey(key, summary, value) { return EntryHelpers.isNativeOsdInterceptKey(root, _helperEnv, key, summary, value); }

    function add(n) { return EntryHelpers.add(root, _helperEnv, n); }

    // ---------------------------------------------------------------- dsearch daemon events
    // Watches ~/.local/state/dsearch/events.jsonl with zero polling overhead and
    // bounded byte-offset tailing (never reads/splits the entire file on append).
    readonly property string dsearchEventsPath: Quickshell.env("HOME") + "/.local/state/dsearch/events.jsonl"
    property double lastDsearchEventId: -1
    property double _dsearchByteOffset: -1

    function scheduleDsearchTail() { dsearchTail.schedule(); }

    function processDsearchTailOutput(raw) {
        return Helpers.processDsearchTailOutput(root, _helperEnv, raw);
    }

    NotificationDsearchTail {
        id: dsearchTail
        eventsPath: root.dsearchEventsPath
        helperBin: Config.helperBin
        byteOffset: root._dsearchByteOffset
        outputCallback: function (raw) { root.processDsearchTailOutput(raw); }
    }

    // ---------------------------------------------------------------- server & IPC

    NotificationServer {
        id: server
        keepOnReload: false
        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        inlineReplySupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: (n) => root.add(n)
    }

    property var barWindows: []

    IpcHandler {
        target: "notifications"
        function toggleDnd(): void {
            root.dnd = !root.dnd;
            root.announce("Do Not Disturb", root.dnd ? "On" : "Off");
        }
        function setDnd(enabled: bool): void {
            root.dnd = enabled;
            root.announce("Do Not Disturb", root.dnd ? "On" : "Off");
        }
        function isDnd(): bool { return root.dnd; }
        function clear(): void { root.clearAll(); }
        function clearHistory(): void { root.clearHistory(); }
        function toggleCenter(): void { if (!ShellState.screenLocked) root.toggleCenter(); }
        function openCenter(): void { if (!ShellState.screenLocked) root.openCenter(); }
        function closeCenter(): void { root.closeCenter(); }
        function unread(): int { return root.unreadCount; }
        function deliverSummary(): int { return root.deliverSummaryNow(); }
    }

    // ---------------------------------------------------------------- UI views

    NotificationToasts {
        daemon: root
    }

    NotificationCenter {
        daemon: root
    }
}
