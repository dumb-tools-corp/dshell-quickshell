pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Lightweight background calendar companion for proactive reminders (10 min before events)
// and live next-event tracking for the Calendar popup. Two sources are merged:
//   1. dsearch's local calendar API (existing behaviour, unchanged), and
//   2. cloud calendars (CalDAV / ICS / WebCal / local .ics) synced by
//      scripts/calendar-sync.py into ~/.local/state/dshell/calendar-cache.json.
// Cloud events carry meetingUrl/location/description and win de-duplication
// against dsearch events with the same title + start time.
Singleton {
    id: root

    readonly property string dsearchApiBase: "http://127.0.0.1:17891"
    readonly property string tokenPath: Quickshell.env("HOME") + "/.local/state/dsearch/dsearch-api-token"
    readonly property string cachePath: Quickshell.env("HOME") + "/.local/state/dshell/calendar-cache.json"
    readonly property string scriptPath: Quickshell.shellPath("scripts/calendar-sync.py")
    property string apiToken: ""
    property bool tokenReady: false

    property var events: []          // merged [{ id, title, startMs, endMs, allDay, meetingUrl, location, description, accountId, accountName, source }]
    property var dsearchEvents: []   // dsearch-only view (pre-merge)
    property var cloudEvents: []     // calendar-sync.py view (pre-merge, from cache/sync output)
    property var nextEvent: null
    property string nextEventSummary: ""
    property var notifiedIds: ({})
    property var _xhr: null
    property bool _initialFetched: false

    // ---- Cloud sync state (Wave 2 IPC contract) ----
    property var accounts: []        // [{ id, name, type, url, username, color?, enabled }] (passwords masked by the script)
    property bool syncing: false
    property string lastSyncError: ""
    property double lastSyncMs: 0
    // Event with a meetingUrl that is live now or starts within 10 minutes, else null.
    property var activeOrSoonMeeting: null

    property var _scriptQueue: []
    property var _pendingScript: null
    property int _scriptSeq: 0

    function pad(n) { return (n < 10 ? "0" : "") + n; }

    function formatTime(ms) {
        const d = new Date(ms);
        return pad(d.getHours()) + ":" + pad(d.getMinutes());
    }

    function formatRelative(diffMs) {
        const mins = Math.max(0, Math.round(diffMs / 60000));
        if (mins <= 1) return "now";
        if (mins < 60) return "in " + mins + "m";
        const h = Math.floor(mins / 60);
        const r = mins % 60;
        return r > 0 ? ("in " + h + "h " + r + "m") : ("in " + h + "h");
    }

    function normalizeEvent(ev, source) {
        if (!ev) return null;
        let s = Number(ev.startMs);
        if (!isFinite(s) || s <= 0) s = ev.start ? new Date(ev.start).getTime() : NaN;
        if (isNaN(s)) return null;
        let e = Number(ev.endMs);
        if (!isFinite(e) || e <= 0) e = ev.end ? new Date(ev.end).getTime() : (s + 3600000);
        return {
            id: String(ev.id || ev.uid || ((ev.title || ev.summary || "Event") + "@" + s)),
            uid: String(ev.uid || ev.id || ""),
            title: String(ev.title || ev.summary || "Event"),
            startMs: s,
            endMs: isNaN(e) ? (s + 3600000) : e,
            allDay: !!ev.allDay || !!ev.all_day,
            description: String(ev.description || ""),
            location: String(ev.location || ""),
            url: String(ev.url || ""),
            meetingUrl: String(ev.meetingUrl || ev.meeting_url || ""),
            accountId: String(ev.accountId || ev.account_id || ""),
            accountName: String(ev.accountName || ev.account_name || ""),
            source: String(ev.source || source || "")
        };
    }

    function dedupeKey(ev) {
        return String(ev.title || "").trim().toLowerCase() + "|" + Number(ev.startMs || 0);
    }

    // Merge cloud + dsearch, cloud winning identical title+startMs slots.
    function mergeEvents() {
        const byKey = ({});
        const addAll = function (list, force) {
            const arr = Array.isArray(list) ? list : [];
            for (let i = 0; i < arr.length; i++) {
                const ev = arr[i];
                if (!ev) continue;
                const key = root.dedupeKey(ev);
                if (!force && byKey[key]) continue;
                byKey[key] = ev;
            }
        };
        addAll(root.cloudEvents, true);
        addAll(root.dsearchEvents, false);
        const out = Object.keys(byKey).map(function (k) { return byKey[k]; });
        out.sort((a, b) => a.startMs - b.startMs);
        root.events = out;
        root.evaluateUpcoming();
    }

    function findActiveOrSoonMeeting() {
        if (!Config.calendarMeetingLinksEnabled) return null;
        const now = Date.now();
        const leadMs = Math.max(5, Math.min(60, Number(Config.calendarReminderLeadMinutes) || 10)) * 60000;
        let soon = null;
        for (let i = 0; i < root.events.length; i++) {
            const ev = root.events[i];
            if (!ev.meetingUrl) continue;
            const live = ev.startMs <= now && ev.endMs > now;
            if (live) return ev;              // earliest in-progress meeting wins
            if (!soon && ev.startMs > now && ev.startMs <= now + leadMs) soon = ev;
        }
        return soon;
    }

    function parsePayload(raw) {
        try {
            const parsed = JSON.parse(String(raw || "[]"));
            const arr = Array.isArray(parsed) ? parsed : (Array.isArray(parsed.events) ? parsed.events : []);
            const out = [];
            for (let i = 0; i < arr.length; i++) {
                const ev = root.normalizeEvent(arr[i], "dsearch");
                if (ev) out.push(ev);
            }
            out.sort((a, b) => a.startMs - b.startMs);
            root.dsearchEvents = out;
            root.mergeEvents();
        } catch (e) {}
    }

    // Parse a calendar-cache.json / sync payload ({ events: [...] }) into cloudEvents.
    function parseCloudEvents(raw) {
        try {
            const parsed = (typeof raw === "string") ? JSON.parse(raw) : raw;
            if (!parsed) return false;
            const arr = Array.isArray(parsed) ? parsed : (Array.isArray(parsed.events) ? parsed.events : null);
            if (!arr) return false;
            const out = [];
            for (let i = 0; i < arr.length; i++) {
                const ev = root.normalizeEvent(arr[i], "cloud");
                if (ev) out.push(ev);
            }
            out.sort((a, b) => a.startMs - b.startMs);
            root.cloudEvents = out;
            if (Array.isArray(parsed.errors) && parsed.errors.length > 0) {
                const first = parsed.errors[0];
                root.lastSyncError = String((first && (first.error || first.message)) || "Sync partially failed");
            } else if (parsed.syncedAt) {
                root.lastSyncError = "";
            }
            if (parsed.syncedAt) {
                const t = new Date(parsed.syncedAt).getTime();
                if (!isNaN(t)) root.lastSyncMs = t;
            }
            root.mergeEvents();
            return true;
        } catch (e) {
            return false;
        }
    }

    function evaluateUpcoming() {
        const now = Date.now();
        const horizon = now + 24 * 3600000;
        let upcoming = null;

        root.activeOrSoonMeeting = root.findActiveOrSoonMeeting();

        // Prune expired event IDs periodically so notifiedIds stays bounded across multi-day uptime.
        let nextNotified = null;
        const notifiedKeys = Object.keys(root.notifiedIds || ({}));
        for (let k = 0; k < notifiedKeys.length; k++) {
            const id = notifiedKeys[k];
            const exp = Number(root.notifiedIds[id]) || 0;
            if (exp > 0 && exp < now - 3600000) {
                if (!nextNotified) nextNotified = Object.assign({}, root.notifiedIds);
                delete nextNotified[id];
            }
        }

        const leadMs = Math.max(5, Math.min(60, Number(Config.calendarReminderLeadMinutes) || 10)) * 60000;
        const remindersOn = Config.calendarRemindersEnabled !== false;
        const remindAllDay = !!Config.calendarRemindAllDay;
        const meetingLinksOn = Config.calendarMeetingLinksEnabled !== false;

        for (let i = 0; i < root.events.length; i++) {
            const ev = root.events[i];
            if (ev.allDay && !remindAllDay) continue;
            if (ev.startMs >= now - 60000 && ev.startMs <= horizon) {
                if (!upcoming && !ev.allDay) upcoming = ev;
                const diff = ev.startMs - now;
                const alreadySent = nextNotified ? !!nextNotified[ev.id] : !!root.notifiedIds[ev.id];
                if (remindersOn && diff > 0 && diff <= leadMs && !alreadySent) {
                    if (!nextNotified) nextNotified = Object.assign({}, root.notifiedIds);
                    nextNotified[ev.id] = Math.max(ev.endMs || 0, ev.startMs + 3600000);
                    const meetingUrl = meetingLinksOn ? String(ev.meetingUrl || "") : "";
                    const opts = { appName: "Calendar", glyph: "calendar-days", timeout: 15000 };
                    if (meetingUrl.length > 0) {
                        opts.actions = [{ id: "join", text: "Join Meeting" }];
                        opts.onAction = function (id) {
                            if (id === "join") root.joinMeeting(meetingUrl);
                        };
                    }
                    Notify.send(
                        "Upcoming · " + formatRelative(diff),
                        ev.title + " (" + formatTime(ev.startMs) + ")",
                        opts
                    );
                }
            }
        }
        if (nextNotified) root.notifiedIds = nextNotified;
        root.nextEvent = upcoming;
        if (upcoming) {
            root.nextEventSummary = "Next: " + upcoming.title + " · " + formatTime(upcoming.startMs) + " (" + formatRelative(upcoming.startMs - now) + ")";
        } else {
            root.nextEventSummary = "";
        }
    }

    function abortRequest(xhr) {
        if (!xhr) return;
        xhr._abortedByCaller = true;
        try { xhr.abort(); } catch (e) {}
    }

    // Shared authenticated dsearch calendar HTTP helper (returns active XHR or null when no token).
    function requestCalendarJson(fromIso, days, onSuccess, onFailure) {
        if (root.apiToken.length === 0) {
            if (typeof onFailure === "function") onFailure();
            return null;
        }
        const xhr = new XMLHttpRequest();
        xhr._abortedByCaller = false;
        let settled = false;
        xhr.open("GET", root.dsearchApiBase + "/api/calendar?from=" + encodeURIComponent(String(fromIso || ""))
                 + "&days=" + encodeURIComponent(String(days || 3)));
        xhr.timeout = 5000;
        xhr.setRequestHeader("Authorization", "Bearer " + root.apiToken);
        xhr.onabort = function () {
            settled = true;
        };
        xhr.ontimeout = function () {
            if (settled) return;
            settled = true;
            if (typeof onFailure === "function") onFailure();
        };
        xhr.onerror = function () {
            if (settled) return;
            settled = true;
            if (typeof onFailure === "function") onFailure();
        };
        xhr.onreadystatechange = function () {
            if (settled || xhr.readyState !== XMLHttpRequest.DONE) return;
            if (xhr.status >= 200 && xhr.status < 300) {
                settled = true;
                if (typeof onSuccess === "function") onSuccess(xhr.responseText);
            } else if (xhr.status !== 0 || !xhr._abortedByCaller) {
                settled = true;
                if (typeof onFailure === "function") onFailure();
            }
        };
        xhr.send();
        return xhr;
    }

    function refresh() {
        const now = new Date();
        const fromIso = now.getFullYear() + "-" + pad(now.getMonth() + 1) + "-" + pad(now.getDate());
        if (root._xhr) {
            root.abortRequest(root._xhr);
            root._xhr = null;
        }
        if (root.apiToken.length > 0) {
            root._xhr = root.requestCalendarJson(fromIso, 3, function (body) {
                root._xhr = null;
                root.parsePayload(body);
            }, function () {
                root._xhr = null;
            });
        }
        // No CLI fallback: `dsearch calendar` was removed; reminders need the dsearch API token.
    }

    // ---- cloud calendar sync via scripts/calendar-sync.py ----
    // One Process at a time; jobs queue. Passwords travel via
    // Process.environment (DSHELL_CAL_PW), never argv, and are cleared on finish.
    function joinMeeting(url) {
        const u = String(url || "").trim();
        if (u.length === 0) return;
        Quickshell.execDetached(["xdg-open", u]);
    }

    function _enqueueScript(argv, op, cb, password) {
        root._scriptSeq += 1;
        const job = { argv: argv, op: String(op || ""), cb: (typeof cb === "function" ? cb : null),
                      password: String(password || ""), seq: root._scriptSeq };
        const q = (root._scriptQueue || []).slice();
        q.push(job);
        root._scriptQueue = q;
        root._pumpScriptQueue();
    }

    function _pumpScriptQueue() {
        if (root._pendingScript || scriptProc.running) return;
        const q = root._scriptQueue || [];
        if (q.length === 0) return;
        const job = q[0];
        root._scriptQueue = q.slice(1);
        root._pendingScript = job;
        if (job.op === "sync") root.syncing = true;
        scriptProc.environment = job.password.length > 0 ? { "DSHELL_CAL_PW": job.password } : ({});
        scriptProc.command = ["python3", root.scriptPath].concat(job.argv);
        scriptProc.running = true;
    }

    function _finishScript(rawText) {
        const job = root._pendingScript;
        if (!job) return;
        root._pendingScript = null;
        try { scriptProc.environment = ({}); } catch (e) {}
        if (job.op === "sync") root.syncing = false;

        let result = { ok: false, error: "Calendar sync returned no response" };
        const text = String(rawText || "").trim();
        if (text.length > 0) {
            const lines = text.split(/\r?\n/).filter(function (l) { return l.trim().length > 0; });
            for (let i = lines.length - 1; i >= 0; i--) {
                try {
                    const parsed = JSON.parse(lines[i]);
                    if (parsed && typeof parsed === "object") { result = parsed; break; }
                } catch (e2) {}
            }
        }
        if (result.ok === undefined) result.ok = false;

        try {
            if (job.op === "sync") {
                if (result.ok && Array.isArray(result.events)) {
                    root.lastSyncMs = Date.now();
                    root.parseCloudEvents(result);
                } else {
                    root.lastSyncError = String(result.error || result.message || "Sync failed");
                }
            } else if (job.op === "list-accounts") {
                if (result.ok && Array.isArray(result.accounts)) root.accounts = result.accounts;
            } else if (job.op === "add-account") {
                if (result.ok) {
                    if (Array.isArray(result.accounts)) {
                        root.accounts = result.accounts;
                    } else if (result.account) {
                        const list = (root.accounts || []).slice();
                        let replaced = false;
                        for (let i = 0; i < list.length; i++) {
                            if (String(list[i].id || "") === String(result.account.id || "")) { list[i] = result.account; replaced = true; break; }
                        }
                        if (!replaced) list.push(result.account);
                        root.accounts = list;
                    }
                }
            } else if (job.op === "remove-account" || job.op === "update-account") {
                if (result.ok && Array.isArray(result.accounts)) root.accounts = result.accounts;
            } else if (job.op === "clear-cache") {
                if (result.ok) {
                    root.cloudEvents = [];
                    root.lastSyncMs = 0;
                    root.lastSyncError = "";
                    root.mergeEvents();
                }
            } else if (job.op === "create-event") {
                if (result.ok) {
                    if (result.event) {
                        const ev = root.normalizeEvent(result.event, "cloud");
                        if (ev) {
                            const list = (root.cloudEvents || []).slice();
                            let replaced = false;
                            for (let i = 0; i < list.length; i++) {
                                if (root.dedupeKey(list[i]) === root.dedupeKey(ev)) { list[i] = ev; replaced = true; break; }
                            }
                            if (!replaced) list.push(ev);
                            list.sort(function (a, b) { return a.startMs - b.startMs; });
                            root.cloudEvents = list;
                            root.mergeEvents();
                        }
                    }
                    // The script also refreshes calendar-cache.json; pick up any
                    // other changes it made (e.g. CalDAV PUT side effects).
                    Qt.callLater(function () { cacheFile.reload(); });
                }
            }
        } catch (e3) {}

        if (job.cb) {
            try { job.cb(result); } catch (e4) {}
        }
        root._pumpScriptQueue();
    }

    function syncNow(cb) {
        const days = Math.max(7, Math.min(365, Math.round(Number(Config.calendarSyncWindowDays) || 60)));
        root._enqueueScript(["sync", "--days", String(days)], "sync", cb, "");
    }

    function loadAccounts(cb) {
        root._enqueueScript(["list-accounts"], "list-accounts", cb, "");
    }

    function _accountArgs(payload, command) {
        const p = payload || ({});
        const argv = [command,
            "--type", String(p.type || "ics"),
            "--url", String(p.url || "")];
        if (command === "add-account") argv.push("--name", String(p.name || ""));
        if (String(p.username || "").length > 0) argv.push("--username", String(p.username));
        if (String(p.color || "").length > 0) argv.push("--color", String(p.color));
        return argv;
    }

    function addAccount(payload, cb) {
        const p = payload || ({});
        root._enqueueScript(root._accountArgs(p, "add-account"), "add-account", cb, String(p.password || ""));
    }

    function updateAccount(payload, cb) {
        const p = payload || ({});
        const argv = ["update-account", "--id", String(p.id || "")];
        if (p.name !== undefined) argv.push("--name", String(p.name));
        if (p.url !== undefined) argv.push("--url", String(p.url));
        if (p.color !== undefined) argv.push("--color", String(p.color));
        if (p.username !== undefined) argv.push("--username", String(p.username));
        if (p.enabled !== undefined) argv.push("--enabled", p.enabled ? "true" : "false");
        root._enqueueScript(argv, "update-account", cb, String(p.password || ""));
    }

    function clearCache(cb) {
        root._enqueueScript(["clear-cache"], "clear-cache", cb, "");
    }

    function removeAccount(id, cb) {
        root._enqueueScript(["remove-account", "--id", String(id || "")], "remove-account", cb, "");
    }

    function testAccount(payload, cb) {
        const p = payload || ({});
        root._enqueueScript(root._accountArgs(p, "test-account"), "test-account", cb, String(p.password || ""));
    }

    function createEvent(payload, cb) {
        const p = payload || ({});
        const argv = ["create-event",
            "--title", String(p.title || ""),
            "--date", String(p.date || "")];
        if (String(p.start || "").length > 0) argv.push("--start", String(p.start));
        if (String(p.end || "").length > 0) argv.push("--end", String(p.end));
        if (p.allDay) argv.push("--allday");
        if (String(p.location || "").length > 0) argv.push("--location", String(p.location));
        if (String(p.description || "").length > 0) argv.push("--description", String(p.description));
        if (String(p.accountId || "").length > 0) argv.push("--account-id", String(p.accountId));
        if (String(p.meetingUrl || "").length > 0) argv.push("--meeting-url", String(p.meetingUrl));
        root._enqueueScript(argv, "create-event", cb, "");
    }

    Process {
        id: scriptProc
        command: ["python3", root.scriptPath, "list-accounts"]
        stdout: StdioCollector {
            onStreamFinished: root._finishScript(text)
        }
        onExited: {
            // StdioCollector normally settles the job; only clear the flag here.
            if (!root._pendingScript && root._scriptQueue.length === 0) root.syncing = false;
        }
    }

    FileView {
        id: cacheFile
        path: root.cachePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.parseCloudEvents(text())
        onLoadFailed: {}
    }

    FileView {
        id: tokenFile
        path: root.tokenPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            startupFallbackTimer.stop();
            root.apiToken = String(text() || "").trim();
            root.tokenReady = true;
            root._initialFetched = true;
            root.refresh();
        }
        onLoadFailed: {
            startupFallbackTimer.stop();
            root.apiToken = "";
            root.tokenReady = true;
            if (!root._initialFetched) {
                root._initialFetched = true;
                root.refresh();
            }
        }
    }

    // Fallback initial fetch if tokenFile does not exist or fails to notify promptly
    Timer {
        id: startupFallbackTimer
        interval: 600
        running: true
        repeat: false
        onTriggered: {
            root.tokenReady = true;
            if (!root._initialFetched) {
                root._initialFetched = true;
                root.refresh();
            }
        }
    }

    // Refresh agenda from dsearch every 10 minutes (only when unlocked & API token is configured)
    Timer {
        interval: 600000
        running: !ShellState.screenLocked && root.apiToken.length > 0
        repeat: true
        onTriggered: root.refresh()
    }

    // Cloud sync interval driven by Config.calendarSyncIntervalMinutes (0 = manual)
    Timer {
        interval: Math.max(60000, (Number(Config.calendarSyncIntervalMinutes) || 15) * 60000)
        running: !ShellState.screenLocked && root.accounts.length > 0 && (Number(Config.calendarSyncIntervalMinutes) || 0) > 0
        repeat: true
        onTriggered: root.syncNow()
    }

    // Evaluate upcoming reminders, relative labels & active meetings once per minute when events exist
    Timer {
        interval: 60000
        running: root.events.length > 0
        repeat: true
        onTriggered: root.evaluateUpcoming()
    }

    Connections {
        target: ShellState
        function onScreenLockedChanged() {
            if (!ShellState.screenLocked && root.events.length > 0) root.evaluateUpcoming();
        }
    }

    Component.onCompleted: {
        root.loadAccounts();
        root.syncNow();
    }

    Component.onDestruction: {
        if (root._xhr) {
            root.abortRequest(root._xhr);
            root._xhr = null;
        }
        try { scriptProc.running = false; } catch (e) {}
    }
}
