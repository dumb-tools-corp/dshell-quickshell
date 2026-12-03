import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import ".."
import "../popups"

// Desktop notification daemon (org.freedesktop.Notifications), Notifications 2.0:
// - Handles D-Bus NotificationServer (body markup, hyperlinks, inline replies, actions, images).
// - Manages live toast entries, notification history, RuntimeState persistence, per-app snooze/mute,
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
    property bool groupByApp: true
    property var collapsedApps: ({})
    property int historyRev: 0
    property int entriesRev: 0
    property int snoozeRev: 0
    property int unreadCount: 0
    property int nextHid: 1
    property bool _restored: false
    readonly property int maxHistory: 50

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

    readonly property var targetScreen: {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) return Quickshell.screens[i];
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    // ---------------------------------------------------------------- persistence

    function persistNotifState(immediate) {
        if (!root._restored) return;
        const items = [];
        const lim = Math.min(historyModel.count, root.maxHistory);
        for (let i = 0; i < lim; i++) {
            const it = historyModel.get(i);
            items.push({
                key: String(it.key || ""),
                appName: String(it.appName || "System"),
                desktopEntry: String(it.desktopEntry || ""),
                summary: String(it.summary || ""),
                body: String(it.body || ""),
                icon: String(it.icon || ""),
                glyph: String(it.glyph || ""),
                urgency: Number(it.urgency) || 1,
                ts: Number(it.ts) || Date.now()
            });
        }
        RuntimeState.set("notifications", {
            dnd: root.dnd,
            unreadCount: root.unreadCount,
            history: items
        }, !!immediate);
    }

    function restoreNotifState() {
        if (!RuntimeState.isLoaded || root._restored) return;
        const saved = RuntimeState.get("notifications", null);
        if (saved && typeof saved === "object") {
            root.dnd = !!saved.dnd;
            const arr = Array.isArray(saved.history) ? saved.history : [];
            historyModel.clear();
            for (let i = 0; i < Math.min(arr.length, root.maxHistory); i++) {
                const it = arr[i];
                if (!it || typeof it !== "object") continue;
                historyModel.append({
                    hid: root.nextHid++,
                    key: String(it.key || ""),
                    appName: String(it.appName || "System"),
                    desktopEntry: String(it.desktopEntry || ""),
                    summary: String(it.summary || ""),
                    body: String(it.body || ""),
                    icon: String(it.icon || ""),
                    glyph: String(it.glyph || ""),
                    urgency: Number(it.urgency) || 1,
                    ts: Number(it.ts) || Date.now()
                });
            }
            root.unreadCount = Math.min(historyModel.count, Math.max(0, Number(saved.unreadCount) || 0));
            root.historyRev += 1;
        }
        root._restored = true;
    }

    onDndChanged: persistNotifState(true)
    Component.onCompleted: restoreNotifState()
    Component.onDestruction: persistNotifState(true)

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() { if (RuntimeState.isLoaded) root.restoreNotifState(); }
    }

    // ---------------------------------------------------------------- center & history

    function openCenter() {
        root.centerOpen = true;
        root.unreadCount = 0;
        root.persistNotifState(false);
    }
    function closeCenter() { root.centerOpen = false; }
    function toggleCenter() {
        if (root.centerOpen) closeCenter();
        else openCenter();
    }

    function recordHistory(data, isOsd) {
        if (isOsd) return;
        const k = String(data.key || "");
        if (k === "dnd" || k === "battery-critical") return;
        if (!data.summary && !data.body) return;
        if (k.length > 0) {
            for (let i = 0; i < historyModel.count; i++) {
                if (historyModel.get(i).key === k) {
                    historyModel.remove(i);
                    break;
                }
            }
        }
        historyModel.insert(0, {
            hid: root.nextHid++,
            key: k,
            appName: String(data.appName || "System"),
            desktopEntry: String(data.desktopEntry || ""),
            summary: String(data.summary || ""),
            body: String(data.body || ""),
            icon: String(data.icon || ""),
            glyph: String(data.glyph || ""),
            urgency: Number(data.urgency) || 1,
            ts: Date.now()
        });
        while (historyModel.count > root.maxHistory) {
            historyModel.remove(historyModel.count - 1);
        }
        if (!root.centerOpen) root.unreadCount++;
        root.historyRev += 1;
        root.persistNotifState(false);
    }

    function removeHistory(hid) {
        for (let i = 0; i < historyModel.count; i++) {
            if (historyModel.get(i).hid === hid) {
                historyModel.remove(i);
                root.historyRev += 1;
                root.persistNotifState(false);
                return;
            }
        }
    }

    function removeAppHistory(appName) {
        const target = String(appName || "");
        let removed = false;
        for (let i = historyModel.count - 1; i >= 0; i--) {
            if (String(historyModel.get(i).appName || "System") === target) {
                historyModel.remove(i);
                removed = true;
            }
        }
        if (removed) {
            root.historyRev += 1;
            root.persistNotifState(false);
        }
    }

    function toggleAppCollapsed(appName) {
        const key = String(appName || "System");
        const next = Object.assign({}, root.collapsedApps || {});
        next[key] = !next[key];
        root.collapsedApps = next;
    }

    function buildGroupedHistory() {
        const _r = root.historyRev;
        const map = {};
        const order = [];
        for (let i = 0; i < historyModel.count; i++) {
            const it = historyModel.get(i);
            const app = String(it.appName || "System");
            const copy = {
                hid: it.hid,
                appName: app,
                desktopEntry: String(it.desktopEntry || ""),
                summary: String(it.summary || ""),
                body: String(it.body || ""),
                icon: String(it.icon || ""),
                glyph: String(it.glyph || ""),
                urgency: Number(it.urgency) || 1,
                ts: Number(it.ts) || 0
            };
            if (!map[app]) {
                map[app] = { appName: app, icon: copy.icon, glyph: copy.glyph, latestTs: copy.ts, maxUrgency: copy.urgency, items: [] };
                order.push(app);
            } else if (!map[app].icon && copy.icon) {
                map[app].icon = copy.icon;
            }
            map[app].items.push(copy);
            if (copy.urgency > map[app].maxUrgency) map[app].maxUrgency = copy.urgency;
        }
        return order.map(k => map[k]);
    }

    function clearHistory() {
        historyModel.clear();
        root.unreadCount = 0;
        root.historyRev += 1;
        root.persistNotifState(true);
    }

    function formatAge(ts) {
        const diff = Math.max(0, Math.floor((Date.now() - Number(ts || 0)) / 1000));
        if (diff < 60) return "just now";
        if (diff < 3600) return Math.floor(diff / 60) + "m ago";
        if (diff < 86400) return Math.floor(diff / 3600) + "h ago";
        return Math.floor(diff / 86400) + "d ago";
    }

    function stripMarkup(raw) {
        const s = String(raw || "");
        if (s.length === 0) return "";
        return s
            .replace(/<\s*br\s*\/?\s*>/gi, " ")
            .replace(/<[^>]+>/g, "")
            .replace(/&lt;/gi, "<")
            .replace(/&gt;/gi, ">")
            .replace(/&quot;/gi, "\"")
            .replace(/&apos;/gi, "'")
            .replace(/&amp;/gi, "&")
            .replace(/\s+/g, " ")
            .trim();
    }

    // ---------------------------------------------------------------- snooze, focus & sound

    function isAppSnoozed(appName) {
        const name = String(appName || "").trim();
        if (!name) return false;
        if (typeof Config.isNotificationAppSnoozed === "function") {
            return !!Config.isNotificationAppSnoozed(name);
        }
        const map = Config.notificationSnoozedUntil;
        if (map && typeof map === "object") {
            const key = name.toLowerCase();
            const until = Number(map[key]) || Number(map[name]) || 0;
            return until > Date.now();
        }
        return false;
    }

    function unsnoozeApp(appName) {
        const name = String(appName || "").trim();
        if (!name) return;
        if (typeof Config.unsnoozeNotificationApp === "function") {
            Config.unsnoozeNotificationApp(name);
            root.snoozeRev += 1;
            Notify.status("Unsnoozed " + name);
        }
    }

    function cycleAppSnooze(appName) {
        const name = String(appName || "").trim();
        if (!name) return;
        if (typeof Config.snoozeNotificationApp !== "function") return;
        const map = Config.notificationSnoozedUntil;
        const now = Date.now();
        const key = name.toLowerCase();
        const until = (map && typeof map === "object") ? (Number(map[key]) || 0) : 0;
        const remainingMs = until - now;

        if (remainingMs <= 0) {
            Config.snoozeNotificationApp(name, 15 * 60 * 1000);
            root.snoozeRev += 1;
            Notify.status("Snoozed " + name + " for 15m");
        } else if (remainingMs <= 20 * 60 * 1000) {
            Config.snoozeNotificationApp(name, 60 * 60 * 1000);
            root.snoozeRev += 1;
            Notify.status("Snoozed " + name + " for 1h");
        } else if (typeof Config.unsnoozeNotificationApp === "function") {
            Config.unsnoozeNotificationApp(name);
            root.snoozeRev += 1;
            Notify.status("Unsnoozed " + name);
        }
    }

    function sanitizeWindowToken(s) {
        return String(s || "")
            .trim()
            .replace(/\.desktop$/i, "")
            .replace(/[^a-zA-Z0-9._-]/g, "");
    }

    function focusAppWindow(desktopEntry, appName) {
        const de = root.sanitizeWindowToken(desktopEntry);
        const ap = root.sanitizeWindowToken(appName);
        if (!de && !ap) return;
        const primaryLow = (de || ap).toLowerCase();
        if (primaryLow === "system" || primaryLow === "quickshell" || primaryLow === "notify-send") return;

        const candidates = [];
        if (de.length > 0) candidates.push(de);
        if (de.indexOf(".") >= 0) {
            const tail = de.split(".").pop();
            if (tail && tail.length > 1 && candidates.indexOf(tail) < 0) candidates.push(tail);
        }
        if (ap.length > 0 && candidates.indexOf(ap) < 0) candidates.push(ap);
        if (candidates.length === 0) return;

        // Escape literal dots for regex; tokens are strictly [a-zA-Z0-9._-] so no Lua injection is possible.
        const escaped = candidates.map(c => c.replace(/\./g, "\\\\."));
        const regex = "^(?i)(" + escaped.join("|") + ")$";
        const lua = "hl.dispatch(hl.dsp.focus({ window = 'class:" + regex + "' }))";
        Quickshell.execDetached(["hyprctl", "eval", lua]);
    }

    function playNotificationSound() {
        if (Config.notificationSounds !== true) return;
        if (ShellState.screenLocked) return;
        Quickshell.execDetached([
            "sh", "-c",
            "SND='/usr/share/sounds/freedesktop/stereo/message-new-instant.oga'; " +
            "[ -r \"$SND\" ] || exit 0; " +
            "if command -v pw-play >/dev/null 2>&1; then pw-play \"$SND\" >/dev/null 2>&1; " +
            "elif command -v paplay >/dev/null 2>&1; then paplay \"$SND\" >/dev/null 2>&1; fi"
        ]);
    }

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
    function statusGlyph(n) {
        const summary = (n.summary || "").toLowerCase();
        const body = (n.body || "").toLowerCase();
        const text = summary + " " + body;

        if (text.includes("airplane") || text.includes("flight mode")) return "󰀝";
        if (text.includes("caffeine") || text.includes("keep awake")) return "󰅶";

        // Volume OSD: select the speaker glyph from the actual mute state or
        // percentage, rather than assigning the mute glyph to every volume toast.
        if (summary.includes("volume")) {
            if (body.includes("muted")) return "";
            const match = body.match(/(\d+)\s*%/);
            const rawHint = n.hints ? n.hints["value"] : undefined;
            const level = match ? Number(match[1]) : (rawHint !== undefined ? Number(rawHint) : NaN);
            if (Number.isFinite(level)) {
                if (level <= 0) return "";
                if (level <= 30) return "";
                if (level <= 70) return "";
                return "";
            }
            return "";
        }

        // Brightness OSD: crisp Nerd Font sun glyph matching the current level.
        if (summary.includes("brightness") || summary.includes("backlight")) {
            const match = body.match(/(\d+)\s*%/);
            const rawHint = n.hints ? n.hints["value"] : undefined;
            const level = match ? Number(match[1]) : (rawHint !== undefined ? Number(rawHint) : NaN);
            if (Number.isFinite(level)) {
                if (level <= 30) return "󰃞";
                if (level <= 70) return "󰃟";
                return "󰃠";
            }
            return "󰃠";
        }

        if (summary.includes("microphone") || summary === "mic") {
            return body.includes("muted") ? "󰍭" : "󰍬";
        }

        if (text.includes("mute")) return "";
        if (text.includes("caps lock") || text.includes("capslock")) return "󰪛";
        if (text.includes("mouse") || text.includes("touchpad") || text.includes("pointer")) return "󰍽";
        if (text.includes("inotify")) return "󰀦";
        if (text.includes("ocr")) return "󰋩";
        if (text.includes("browser page indexed") || text.includes("conversation captured")) return "󰖟";
        if (text.includes("battery") || text.includes("charger")) {
            if (text.includes("critical") || text.includes("sleeping")) return "󰂃";
            if (text.includes("charger") || text.includes("charging")) return "󰂄";
            return "󰁺";
        }
        if ((n.appName || "").toLowerCase() === "dsearch") return "󰍉";
        return "";
    }

    function iconSource(n) {
        // Prefer semantic Nerd Font glyphs for status notifications, even when
        // notify-send supplied an icon name in the notification image field.
        if (root.statusGlyph(n).length > 0) return "";
        if (n.image && n.image.length > 0) return n.image;
        const ic = n.appIcon || "";
        if (ic.length === 0) {
            return "";
        }
        if (ic.startsWith("/")) return "file://" + ic;
        if (ic.startsWith("file:") || ic.startsWith("image:")) return ic;
        return Quickshell.iconPath(ic, true);
    }

    // Milliseconds; 0 = never expires. Explicit app timeouts win.
    function timeoutFor(n, urgency) {
        const t = Number(n.expireTimeout);
        if (t === 0) return 0;
        if (t > 0) return t >= 100 ? Math.round(t) : Math.round(t * 1000);   // ms (or seconds, defensively)
        if (urgency === NotificationUrgency.Critical) return 0;
        return urgency === NotificationUrgency.Low ? root.timeoutLow : root.timeoutNormal;
    }

    function wire(n, eid) {
        // Fires when the client retracts the notification (CloseNotification) or we close it.
        // Ignore it if this object no longer owns the entry (replaced by a newer one).
        n.closed.connect(function () {
            if (root.live[eid] !== n) return;
            delete root.live[eid];
            root.removeEid(eid);
        });
    }

    function removeEid(eid) {
        const i = root.indexOfEid(eid);
        if (i >= 0) {
            entriesModel.remove(i);
            root.entriesRev += 1;
        }
    }

    function dismissEid(eid) {
        const n = root.live[eid];
        const cb = root.localCallbacks[eid];
        delete root.live[eid];
        delete root.localCallbacks[eid];
        root.removeEid(eid);
        if (n) n.dismiss();
        if (cb && cb.onDismiss) cb.onDismiss();
    }

    function expireEid(eid) {
        const n = root.live[eid];
        const cb = root.localCallbacks[eid];
        delete root.live[eid];
        delete root.localCallbacks[eid];
        root.removeEid(eid);
        if (n) n.expire();
        if (cb && cb.onExpire) cb.onExpire();
    }

    function sendReply(eid, replyText) {
        const text = String(replyText || "").trim();
        if (text.length === 0) return;
        const n = root.live[eid];
        if (n && typeof n.sendInlineReply === "function") {
            n.sendInlineReply(text);
        }
        root.dismissEid(eid);
    }

    // Invoke an action by identifier, then close the card (unless notification is resident).
    function invoke(eid, identifier) {
        const cb = root.localCallbacks[eid];
        if (cb) {
            if (identifier === "default" && cb.ignoreDefaultClick) return;
            const keepResident = !!cb.resident;
            if (!keepResident) {
                delete root.localCallbacks[eid];
                root.removeEid(eid);
            }
            if (cb.onAction) cb.onAction(identifier);
            return;
        }
        const idx = root.indexOfEid(eid);
        const entryDesktop = idx >= 0 ? String(entriesModel.get(idx).desktopEntry || "") : "";
        const entryApp = idx >= 0 ? String(entriesModel.get(idx).appName || "") : "";
        const n = root.live[eid];
        const isResident = !!(n && (n.resident || (n.hints && n.hints["resident"])));
        let matchedAction = false;
        if (n) {
            for (let i = 0; i < n.actions.length; i++) {
                if (n.actions[i].identifier === identifier) {
                    n.actions[i].invoke();
                    matchedAction = true;
                    break;
                }
            }
        }
        if (identifier === "default" && !matchedAction) {
            root.focusAppWindow(entryDesktop, entryApp);
        }
        if (!isResident) {
            root.dismissEid(eid);
        }
    }

    function isOsdSyncKey(key) {
        const k = String(key || "").trim().toLowerCase();
        if (!k) return false;
        if (k === "volume" || k === "brightness" || k === "light" || k === "audio"
                || k === "mic" || k === "microphone" || k === "kbd" || k === "keyboard"
                || k === "osd" || k === "caffeine" || k === "nightlight" || k === "battery"
                || k === "bluetooth" || k === "wifi" || k === "caps" || k === "capslock"
                || k === "numlock" || k === "dnd" || k === "airplane" || k === "touchpad"
                || k === "display" || k === "reload" || k === "battery-critical") {
            return true;
        }
        return k.indexOf("dshell-") === 0 || k.indexOf("sysnotifier-") === 0 || k.indexOf("prgnotifier-") === 0;
    }

    // Create or replace an in-process notification card (no D-Bus/notify-send subprocess).
    function upsertLocal(spec) {
        const s = spec || ({});
        const key = String(s.key || "");
        const urgency = (s.urgency === undefined || s.urgency === null) ? NotificationUrgency.Normal : Math.round(Number(s.urgency));
        const hasVal = s.value !== undefined && s.value !== null && Number(s.value) >= 0;
        const value = hasVal ? Math.max(0, Math.min(100, Number(s.value))) : -1;
        const isOsd = value >= 0 || root.isOsdSyncKey(key);
        const isTransient = !!s.transient;

        const acts = Array.isArray(s.actions) ? s.actions : [];
        const timeout = (s.timeout !== undefined && s.timeout !== null)
                        ? Math.max(0, Math.round(Number(s.timeout)))
                        : (urgency === NotificationUrgency.Critical ? 0 : (urgency === NotificationUrgency.Low ? root.timeoutLow : root.timeoutNormal));

        const data = {
            key: key,
            appName: String(s.appName || "Quickshell"),
            desktopEntry: String(s.desktopEntry || ""),
            summary: String(s.summary || ""),
            body: String(s.body || ""),
            icon: String(s.icon || ""),
            glyph: String(s.glyph || ""),
            urgency: urgency,
            value: value,
            timeout: timeout,
            actions: JSON.stringify(acts),
            hasInlineReply: !!s.hasInlineReply,
            inlineReplyPlaceholder: String(s.inlineReplyPlaceholder || "Reply…")
        };

        if (urgency !== NotificationUrgency.Critical && !isOsd && !s.bypassDnd && data.appName && Config.isNotificationAppMuted(data.appName)) {
            return -1;
        }

        if (s.recordHistory && !isTransient) {
            root.recordHistory(data, isOsd);
        }

        if (urgency !== NotificationUrgency.Critical && !s.bypassDnd && !isOsd) {
            if (root.dnd) return -1;
            if (data.appName && root.isAppSnoozed(data.appName)) return -1;
        }

        const cb = {
            ignoreDefaultClick: !!s.ignoreDefaultClick,
            resident: !!s.resident,
            onDismiss: s.onDismiss || null,
            onExpire: s.onExpire || null,
            onAction: s.onAction || null
        };

        const idx = root.indexOfKey(key);
        if (idx >= 0) {
            const eid = entriesModel.get(idx).eid;
            const rev = entriesModel.get(idx).rev + (s.preserveTimer ? 0 : 1);
            const old = root.live[eid];
            delete root.live[eid];
            if (old) old.dismiss();
            root.localCallbacks[eid] = cb;
            entriesModel.set(idx, Object.assign({}, data, { rev: rev }));
            root.entriesRev += 1;
            return eid;
        }

        const eid = root.nextEid++;
        root.localCallbacks[eid] = cb;
        entriesModel.append(Object.assign({ eid: eid, rev: 0 }, data));
        root.entriesRev += 1;

        while (entriesModel.count > root.maxVisible) root.dismissEid(entriesModel.get(0).eid);
        return eid;
    }

    // Fast in-place update for an existing local card (e.g. smooth countdown progress).
    function updateLocal(key, patch) {
        const idx = root.indexOfKey(key);
        if (idx < 0 || !patch) return false;
        for (const k in patch) {
            if (!patch.hasOwnProperty(k)) continue;
            if (k === "actions" && Array.isArray(patch[k])) {
                entriesModel.setProperty(idx, "actions", JSON.stringify(patch[k]));
            } else {
                entriesModel.setProperty(idx, k, patch[k]);
            }
        }
        return true;
    }

    // Programmatically remove a card by sync key without firing onDismiss.
    function closeLocal(key) {
        const idx = root.indexOfKey(key);
        if (idx < 0) return;
        const eid = entriesModel.get(idx).eid;
        const n = root.live[eid];
        delete root.live[eid];
        delete root.localCallbacks[eid];
        entriesModel.remove(idx);
        root.entriesRev += 1;
        if (n) n.dismiss();
    }

    function clearAll() {
        while (entriesModel.count > 0) root.dismissEid(entriesModel.get(0).eid);
    }

    function announce(title, message) {
        if (Config.nativeOsdEnabled) {
            const lbl = message ? (String(title) + ": " + String(message)) : String(title);
            const ic = root.dnd ? "󰂛" : "󰂚";
            ShellState.osdRequested(ic, lbl, -1, root.dnd ? "warning" : "primary");
            return;
        }
        root.upsertLocal({
            key: "dnd",
            appName: "Quickshell",
            summary: String(title || "Do Not Disturb"),
            body: String(message || ""),
            glyph: root.dnd ? "󰂛" : "󰂚",
            urgency: NotificationUrgency.Low,
            timeout: 1500,
            bypassDnd: true,
            transient: true
        });
    }

    function isNativeOsdInterceptKey(key, summary, value) {
        if (value >= 0) return true;
        const k = String(key || "").trim().toLowerCase();
        if (k === "volume" || k === "brightness" || k === "light" || k === "mic" || k === "microphone"
                || k === "dnd" || k === "airplane" || k === "touchpad" || k === "display"
                || k === "reload" || k === "caffeine") {
            return true;
        }
        return false;
    }

    function add(n) {
        const h = n.hints || ({});
        const key = String(h["x-canonical-private-synchronous"] || h["synchronous"] || h["x-dunst-stack-tag"] || "");
        const rawValue = h["value"];
        const value = (rawValue === undefined || rawValue === null || rawValue === "")
                      ? -1 : Math.round(Math.max(0, Math.min(100, Number(rawValue))));
        const urgency = Math.round(Number(n.urgency));
        const isOsd = value >= 0 || root.isOsdSyncKey(key);
        const isTransient = !!(n.transient || h["transient"]);
        const isTransientOsd = isTransient || isOsd;

        // When native shell OSD is enabled, intercept legacy OSD / hardware toggle notifications
        // (e.g. prgnotifier, sysnotifier, value-bar hints) and route them cleanly to OsdOverlay
        // so there are never duplicate OSD cards.
        if (Config.nativeOsdEnabled && urgency !== NotificationUrgency.Critical
                && root.isNativeOsdInterceptKey(key, n.summary, value)) {
            const glyph = root.statusGlyph(n) || "󰕾";
            const s = String(n.summary || "").trim();
            const b = String(n.body || "").trim();
            const label = (s && b && b !== (value + "%")) ? (s + " · " + b) : (s || b);
            const low = (s + " " + b).toLowerCase();
            const tone = (low.indexOf("muted") >= 0 || low.indexOf("disabled") >= 0) ? "error"
                       : (low.indexOf("brightness") >= 0 || low.indexOf("light") >= 0) ? "warning"
                       : "primary";
            ShellState.osdRequested(glyph, label, value, tone);
            return;
        }

        const acts = [];
        for (let i = 0; i < n.actions.length; i++) {
            const a = n.actions[i];
            if (a.identifier !== "default" && a.identifier !== "inline-reply") {
                acts.push({ id: a.identifier, text: a.text });
            }
        }

        const desktopEntry = String(n.desktopEntry || h["desktop-entry"] || "");
        const data = {
            key: key,
            appName: n.appName || "",
            desktopEntry: desktopEntry,
            summary: n.summary || "",
            body: n.body || "",
            icon: root.iconSource(n),
            glyph: root.statusGlyph(n),
            urgency: urgency,
            value: value,
            timeout: root.timeoutFor(n, urgency),
            actions: JSON.stringify(acts),
            hasInlineReply: !!n.hasInlineReply,
            inlineReplyPlaceholder: String(n.inlineReplyPlaceholder || "Reply…")
        };

        // Muted apps (non-critical, non-OSD) are dropped before history so they never pollute history or unreadCount.
        if (urgency !== NotificationUrgency.Critical && !isOsd && data.appName && Config.isNotificationAppMuted(data.appName)) {
            return;
        }

        if (!isTransient) {
            root.recordHistory(data, isTransientOsd);
        }

        // Suppress popup toast during DND or while the app is snoozed (critical always breaks through).
        if (urgency !== NotificationUrgency.Critical && !isOsd) {
            if (root.dnd) return;
            if (data.appName && root.isAppSnoozed(data.appName)) return;
        }

        if (!isOsd && !ShellState.screenLocked) {
            root.playNotificationSound();
        }

        n.tracked = true;

        // Same sync key as a card already on screen: update it in place, no flicker.
        const idx = root.indexOfKey(key);
        if (idx >= 0) {
            const eid = entriesModel.get(idx).eid;
            const rev = entriesModel.get(idx).rev + 1;
            const old = root.live[eid];
            delete root.localCallbacks[eid];
            root.live[eid] = n;                       // old object's closed handler now ignores itself
            if (old && old !== n) old.dismiss();
            root.wire(n, eid);
            entriesModel.set(idx, Object.assign({}, data, { rev: rev }));
            root.entriesRev += 1;
            return;
        }

        const eid = root.nextEid++;
        root.live[eid] = n;
        root.wire(n, eid);
        entriesModel.append(Object.assign({ eid: eid, rev: 0 }, data));
        root.entriesRev += 1;

        while (entriesModel.count > root.maxVisible) root.dismissEid(entriesModel.get(0).eid);
    }

    // ---------------------------------------------------------------- dsearch daemon events
    // Watches ~/.local/state/dsearch/events.jsonl with zero polling overhead and
    // bounded byte-offset tailing (never reads/splits the entire file on append).
    readonly property string dsearchEventsPath: Quickshell.env("HOME") + "/.local/state/dsearch/events.jsonl"
    property double lastDsearchEventId: -1
    property double _dsearchByteOffset: -1
    property bool _dsearchTailPending: false

    function scheduleDsearchTail() {
        if (dsearchTailProc.running) {
            root._dsearchTailPending = true;
            return;
        }
        dsearchTailProc.command = [
            "python3", "-c",
            "import json, os, sys\n" +
            "path = sys.argv[1]\n" +
            "off = int(float(sys.argv[2]))\n" +
            "MAX_CHUNK = 65536\n" +
            "if not os.path.isfile(path):\n" +
            "    print('META 0 0')\n" +
            "    sys.exit(0)\n" +
            "size = os.path.getsize(path)\n" +
            "if off < 0:\n" +
            "    start = max(0, size - 16384)\n" +
            "    with open(path, 'rb') as f:\n" +
            "        f.seek(start)\n" +
            "        chunk = f.read().decode('utf-8', 'ignore')\n" +
            "    last_id = 0\n" +
            "    for line in reversed(chunk.splitlines()):\n" +
            "        line = line.strip()\n" +
            "        if not line: continue\n" +
            "        try:\n" +
            "            last_id = int(json.loads(line).get('id', 0) or 0)\n" +
            "            break\n" +
            "        except Exception:\n" +
            "            continue\n" +
            "    print(f'INIT {size} {last_id}')\n" +
            "    sys.exit(0)\n" +
            "if size < off:\n" +
            "    off = max(0, size - MAX_CHUNK)\n" +
            "elif size - off > MAX_CHUNK:\n" +
            "    off = size - MAX_CHUNK\n" +
            "if size == off:\n" +
            "    print(f'META {size} 0')\n" +
            "    sys.exit(0)\n" +
            "with open(path, 'rb') as f:\n" +
            "    f.seek(off)\n" +
            "    raw = f.read(MAX_CHUNK)\n" +
            "    new_off = f.tell()\n" +
            "print(f'META {new_off} 1')\n" +
            "text = raw.decode('utf-8', 'ignore')\n" +
            "for line in text.splitlines():\n" +
            "    s = line.strip()\n" +
            "    if s: print(s)\n",
            root.dsearchEventsPath,
            String(root._dsearchByteOffset)
        ];
        dsearchTailProc.running = true;
    }

    function processDsearchTailOutput(raw) {
        const lines = String(raw || "").split("\n");
        if (lines.length === 0) return;
        const header = String(lines[0] || "").trim().split(/\s+/);
        if (header[0] === "INIT") {
            root._dsearchByteOffset = Math.max(0, Number(header[1]) || 0);
            root.lastDsearchEventId = Math.max(0, Number(header[2]) || 0);
            return;
        }
        if (header[0] === "META") {
            root._dsearchByteOffset = Math.max(0, Number(header[1]) || 0);
            if (header[2] !== "1") return;
        }
        for (let i = 1; i < lines.length; i++) {
            const line = lines[i].trim();
            if (!line) continue;
            try {
                const ev = JSON.parse(line);
                const id = Number(ev.id) || 0;
                if (id <= root.lastDsearchEventId) continue;
                root.lastDsearchEventId = id;
                const kind = String(ev.kind || "dsearch");
                if (kind === "ocr_complete") continue;
                const syncKey = kind === "inotify_limit" ? "dsearch-inotify" : "";
                Notify.dsearch(ev.title || "dsearch", ev.body || "", ev.urgency || "low", syncKey);
            } catch (e) {}
        }
    }

    Process {
        id: dsearchTailProc
        stdout: StdioCollector {
            onStreamFinished: root.processDsearchTailOutput(text)
        }
        onExited: {
            if (root._dsearchTailPending) {
                root._dsearchTailPending = false;
                dsearchTailDebounce.restart();
            }
        }
    }

    Timer {
        id: dsearchTailDebounce
        interval: 150
        repeat: false
        onTriggered: root.scheduleDsearchTail()
    }

    FileView {
        id: dsearchEventsFile
        path: root.dsearchEventsPath
        watchChanges: true
        preload: false
        printErrors: false
        onFileChanged: dsearchTailDebounce.restart()
    }

    Timer {
        id: dsearchInitTimer
        interval: 400
        repeat: false
        running: true
        onTriggered: root.scheduleDsearchTail()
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
        function toggleCenter(): void { root.toggleCenter(); }
        function openCenter(): void { root.openCenter(); }
        function closeCenter(): void { root.closeCenter(); }
        function unread(): int { return root.unreadCount; }
    }

    // ---------------------------------------------------------------- UI views

    NotificationToasts {
        daemon: root
    }

    NotificationCenter {
        daemon: root
    }
}
