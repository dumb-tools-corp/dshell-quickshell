.pragma library

// History persistence/formatting, markup stripping, per-app snooze, window focus,
// sound playback, dsearch event parsing, per-app channels, grouped stacks, and
// scheduled summaries for NotificationDaemon.qml.
// QML singletons (Config, RuntimeState, Notify, ShellState, Quickshell, enums) are
// passed in `env` because JavaScript resources cannot access the QML context directly.

var _themeIconCache = Object.create(null);
var _themeIconCacheCount = 0;
var _appRuleFields = ["banners", "sound", "lockscreen", "priority", "summary"];

function persistNotifState(root, env, immediate) {
    if (!root._restored) return;
    root._notifDirty = !immediate;
    const items = [];
    const lim = Math.min(root.history.count, root.maxHistory);
    for (let i = 0; i < lim; i++) {
        const it = root.history.get(i);
        items.push({
            key: String(it.key || ""),
            appName: String(it.appName || "System"),
            desktopEntry: String(it.desktopEntry || ""),
            summary: String(it.summary || ""),
            body: String(it.body || ""),
            icon: String(it.icon || ""),
            glyph: String(it.glyph || ""),
            urgency: Number(it.urgency) || 1,
            deferred: !!it.deferred,
            ts: Number(it.ts) || Date.now()
        });
    }
    const queue = [];
    const q = Array.isArray(root.summaryQueue) ? root.summaryQueue : [];
    for (let qIdx = 0; qIdx < Math.min(q.length, 60); qIdx++) {
        const qi = q[qIdx];
        if (!qi || typeof qi !== "object") continue;
        queue.push({
            key: String(qi.key || ""),
            appName: String(qi.appName || "System"),
            desktopEntry: String(qi.desktopEntry || ""),
            summary: String(qi.summary || ""),
            body: String(qi.body || ""),
            icon: String(qi.icon || ""),
            glyph: String(qi.glyph || ""),
            urgency: Number(qi.urgency) || 1,
            ts: Number(qi.ts) || Date.now()
        });
    }
    env.RuntimeState.set("notifications", {
        dnd: root.dnd,
        unreadCount: root.unreadCount,
        history: items,
        summaryQueue: queue,
        appRules: root.appRules || ({}),
        summaryEnabled: !!root._localSummaryEnabled,
        summaryTimes: Array.isArray(root._localSummaryTimes) ? root._localSummaryTimes : []
    }, !!immediate);
}

function pruneExpiredHistory(root, env) {
    const retention = Number(root.maxRetentionMs) || (90 * 60 * 1000);
    const cutoff = Date.now() - retention;
    let removedHistory = 0;
    for (let i = root.history.count - 1; i >= 0; i--) {
        const it = root.history.get(i);
        const ts = Number(it && it.ts) || 0;
        if (ts > 0 && ts < cutoff) {
            root.history.remove(i);
            removedHistory++;
        }
    }
    const q = Array.isArray(root.summaryQueue) ? root.summaryQueue : [];
    const keptQ = q.filter(qi => {
        if (!qi || typeof qi !== "object") return false;
        const ts = Number(qi.ts) || 0;
        return ts === 0 || ts >= cutoff;
    });
    const removedQueue = q.length - keptQ.length;
    if (removedQueue > 0) {
        root.summaryQueue = keptQ;
        root.summaryRev += 1;
    }
    if (removedHistory > 0) {
        root.unreadCount = root.history.count === 0 ? 0 : Math.min(root.unreadCount, root.history.count);
        root.historyRev += 1;
    }
    if (removedHistory > 0 || removedQueue > 0) {
        persistNotifState(root, env, false);
    }
    return removedHistory + removedQueue;
}

function restoreNotifState(root, env) {
    if (!env.RuntimeState.isLoaded || root._restored) return;
    const saved = env.RuntimeState.get("notifications", null);
    let prunedOnRestore = false;
    const retention = Number(root.maxRetentionMs) || (90 * 60 * 1000);
    const cutoff = Date.now() - retention;
    if (saved && typeof saved === "object") {
        root.dnd = !!saved.dnd;
        const arr = Array.isArray(saved.history) ? saved.history : [];
        root.history.clear();
        for (let i = 0; i < Math.min(arr.length, root.maxHistory); i++) {
            const it = arr[i];
            if (!it || typeof it !== "object") continue;
            const ts = Number(it.ts) || 0;
            if (ts > 0 && ts < cutoff) {
                prunedOnRestore = true;
                continue;
            }
            root.history.append({
                hid: root.nextHid++,
                key: String(it.key || ""),
                appName: String(it.appName || "System"),
                desktopEntry: String(it.desktopEntry || ""),
                summary: String(it.summary || ""),
                body: String(it.body || ""),
                icon: String(it.icon || ""),
                glyph: String(it.glyph || ""),
                urgency: Number(it.urgency) || 1,
                deferred: !!it.deferred,
                ts: ts || Date.now()
            });
        }
        root.unreadCount = Math.min(root.history.count, Math.max(0, Number(saved.unreadCount) || 0));
        const savedQueue = Array.isArray(saved.summaryQueue) ? saved.summaryQueue : [];
        const queue = [];
        for (let i = 0; i < Math.min(savedQueue.length, 60); i++) {
            const qi = savedQueue[i];
            if (!qi || typeof qi !== "object") continue;
            const qts = Number(qi.ts) || 0;
            if (qts > 0 && qts < cutoff) {
                prunedOnRestore = true;
                continue;
            }
            queue.push({
                key: String(qi.key || ""),
                appName: String(qi.appName || "System"),
                desktopEntry: String(qi.desktopEntry || ""),
                summary: String(qi.summary || ""),
                body: String(qi.body || ""),
                icon: String(qi.icon || ""),
                glyph: String(qi.glyph || ""),
                urgency: Number(qi.urgency) || 1,
                ts: qts || Date.now()
            });
        }
        root.summaryQueue = queue;
        if (saved.appRules && typeof saved.appRules === "object") {
            root.appRules = Object.assign({}, saved.appRules);
            root.appRulesRev += 1;
        }
        if (saved.summaryEnabled !== undefined) {
            root._localSummaryEnabled = !!saved.summaryEnabled;
        }
        if (Array.isArray(saved.summaryTimes) && saved.summaryTimes.length > 0) {
            root._localSummaryTimes = saved.summaryTimes.slice();
        }
        root.summaryRev += 1;
        root.historyRev += 1;
    }
    root._restored = true;
    if (prunedOnRestore) {
        persistNotifState(root, env, false);
    }
}

function recordHistory(root, env, data, isOsd) {
    if (isOsd) return;
    pruneExpiredHistory(root, env);
    const k = String(data.key || "");
    if (k === "dnd" || k === "battery-critical") return;
    if (!data.summary && !data.body) return;
    if (k.length > 0) {
        for (let i = 0; i < root.history.count; i++) {
            if (root.history.get(i).key === k) {
                root.history.remove(i);
                break;
            }
        }
    }
    root.history.insert(0, {
        hid: root.nextHid++,
        key: k,
        appName: String(data.appName || "System"),
        desktopEntry: String(data.desktopEntry || ""),
        summary: String(data.summary || ""),
        body: String(data.body || ""),
        icon: String(data.icon || ""),
        glyph: String(data.glyph || ""),
        urgency: Number(data.urgency) || 1,
        deferred: !!data.deferred,
        ts: Date.now()
    });
    while (root.history.count > root.maxHistory) {
        root.history.remove(root.history.count - 1);
    }
    if (!root.centerOpen) root.unreadCount++;
    root.historyRev += 1;
    root.persistNotifState(false);
}

function removeHistory(root, env, hid) {
    for (let i = 0; i < root.history.count; i++) {
        if (root.history.get(i).hid === hid) {
            root.history.remove(i);
            root.historyRev += 1;
            root.persistNotifState(false);
            return;
        }
    }
}

function removeAppHistory(root, env, appName) {
    const target = String(appName || "");
    let removed = false;
    for (let i = root.history.count - 1; i >= 0; i--) {
        if (String(root.history.get(i).appName || "System") === target) {
            root.history.remove(i);
            removed = true;
        }
    }
    if (removed) {
        root.historyRev += 1;
        root.persistNotifState(false);
    }
}

function clearHistory(root, env) {
    root.history.clear();
    root.unreadCount = 0;
    root.historyRev += 1;
    root.persistNotifState(true);
}

function formatAge(root, env, ts) {
    const diff = Math.max(0, Math.floor((Date.now() - Number(ts || 0)) / 1000));
    if (diff < 60) return "just now";
    if (diff < 3600) return Math.floor(diff / 60) + "m ago";
    if (diff < 86400) return Math.floor(diff / 3600) + "h ago";
    return Math.floor(diff / 86400) + "d ago";
}

function stripMarkup(root, env, raw) {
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

function isAppSnoozed(root, env, appName) {
    const name = String(appName || "").trim();
    if (!name) return false;
    if (typeof env.Config.isNotificationAppSnoozed === "function") {
        return !!env.Config.isNotificationAppSnoozed(name);
    }
    const map = env.Config.notificationSnoozedUntil;
    if (map && typeof map === "object") {
        const key = name.toLowerCase();
        const until = Number(map[key]) || Number(map[name]) || 0;
        return until > Date.now();
    }
    return false;
}

function unsnoozeApp(root, env, appName) {
    const name = String(appName || "").trim();
    if (!name) return;
    if (typeof env.Config.unsnoozeNotificationApp === "function") {
        env.Config.unsnoozeNotificationApp(name);
        root.snoozeRev += 1;
        env.Notify.status("Unsnoozed " + name);
    }
}

function cycleAppSnooze(root, env, appName) {
    const name = String(appName || "").trim();
    if (!name) return;
    if (typeof env.Config.snoozeNotificationApp !== "function") return;
    const map = env.Config.notificationSnoozedUntil;
    const now = Date.now();
    const key = name.toLowerCase();
    const until = (map && typeof map === "object") ? (Number(map[key]) || 0) : 0;
    const remainingMs = until - now;

    if (remainingMs <= 0) {
        env.Config.snoozeNotificationApp(name, 15 * 60 * 1000);
        root.snoozeRev += 1;
        env.Notify.status("Snoozed " + name + " for 15m");
    } else if (remainingMs <= 20 * 60 * 1000) {
        env.Config.snoozeNotificationApp(name, 60 * 60 * 1000);
        root.snoozeRev += 1;
        env.Notify.status("Snoozed " + name + " for 1h");
    } else if (typeof env.Config.unsnoozeNotificationApp === "function") {
        env.Config.unsnoozeNotificationApp(name);
        root.snoozeRev += 1;
        env.Notify.status("Unsnoozed " + name);
    }
}

function sanitizeWindowToken(root, env, s) {
    return String(s || "")
        .trim()
        .replace(/\.desktop$/i, "")
        .replace(/[^a-zA-Z0-9._-]/g, "");
}

function focusAppWindow(root, env, desktopEntry, appName) {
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
    env.Quickshell.execDetached(["hyprctl", "eval", lua]);
}

function playNotificationSound(root, env) {
    if (env.Config.notificationSounds !== true) return;
    if (env.ShellState.screenLocked) return;
    const now = Date.now();
    if (now - Number(root._lastSoundMs || 0) < 500) return;
    root._lastSoundMs = now;
    env.Quickshell.execDetached([
        "sh", "-c",
        "SND='/usr/share/sounds/freedesktop/stereo/message-new-instant.oga'; " +
        "[ -r \"$SND\" ] || exit 0; " +
        "if command -v pw-play >/dev/null 2>&1; then pw-play \"$SND\" >/dev/null 2>&1; " +
        "elif command -v paplay >/dev/null 2>&1; then paplay \"$SND\" >/dev/null 2>&1; fi"
    ]);
}

// Icon string for the card: embedded image, absolute path, or themed icon name.
// Status notifications often come from small shell scripts without an app icon,
// so infer a useful symbolic icon from their title/body as a fallback.
function statusGlyph(root, env, n) {
    const summary = (n.summary || "").toLowerCase();
    const body = (n.body || "").toLowerCase();
    const text = summary + " " + body;

    if (text.includes("airplane") || text.includes("flight mode")) return "plane";
    if (text.includes("caffeine") || text.includes("keep awake")) return "coffee";

    // Volume OSD: select the speaker glyph from the actual mute state or
    // percentage, rather than assigning the mute glyph to every volume toast.
    if (summary.includes("volume")) {
        if (body.includes("muted")) return "volume-x";
        const match = body.match(/(\d+)\s*%/);
        const rawHint = n.hints ? n.hints["value"] : undefined;
        const level = match ? Number(match[1]) : (rawHint !== undefined ? Number(rawHint) : NaN);
        if (Number.isFinite(level)) {
            if (level <= 0) return "volume-x";
            if (level <= 30) return "volume-1";
            if (level <= 70) return "volume-2";
            return "volume-2";
        }
        return "volume-2";
    }

    // Brightness OSD: choose a Lucide sun icon matching the current level.
    if (summary.includes("brightness") || summary.includes("backlight")) {
        const match = body.match(/(\d+)\s*%/);
        const rawHint = n.hints ? n.hints["value"] : undefined;
        const level = match ? Number(match[1]) : (rawHint !== undefined ? Number(rawHint) : NaN);
        if (Number.isFinite(level)) {
            if (level <= 30) return "sun-dim";
            if (level <= 70) return "sun-medium";
            return "sun";
        }
        return "sun";
    }

    if (summary.includes("microphone") || summary === "mic") {
        return body.includes("muted") ? "mic-off" : "mic";
    }

    if (text.includes("mute")) return "volume-x";
    if (text.includes("caps lock") || text.includes("capslock")) return "lock";
    if (text.includes("mouse") || text.includes("touchpad") || text.includes("pointer")) return "mouse";
    if (text.includes("inotify")) return "bell";
    if (text.includes("ocr")) return "scan-text";
    if (text.includes("browser page indexed") || text.includes("conversation captured")) return "globe";
    if (text.includes("battery") || text.includes("charger")) {
        if (text.includes("critical") || text.includes("sleeping")) return "battery-warning";
        if (text.includes("charger") || text.includes("charging")) return "battery-charging";
        return "battery-low";
    }
    if ((n.appName || "").toLowerCase() === "dsearch") return "search";
    return "";
}

// Resolve a themed application icon path from raw desktop-entry / app-name candidates.
function resolveThemeIcon(env, rawCandidates) {
    if (!env || !env.Quickshell) return "";
    const cacheKey = Array.isArray(rawCandidates) ? rawCandidates.map(v => String(v || "").trim()).join("\x1f") : "";
    if (cacheKey.length > 0 && _themeIconCache[cacheKey] !== undefined) {
        return _themeIconCache[cacheKey];
    }
    const seen = {};
    const cands = [];
    function add(v) {
        const s = String(v || "").trim();
        if (s.length === 0) return;
        if (!seen[s]) { seen[s] = true; cands.push(s); }
        const low = s.toLowerCase();
        if (!seen[low]) { seen[low] = true; cands.push(low); }
    }
    for (let i = 0; i < rawCandidates.length; i++) {
        const c = String(rawCandidates[i] || "").trim();
        if (c.length === 0) continue;
        add(c);
        if (/\.desktop$/i.test(c)) add(c.replace(/\.desktop$/i, ""));
        if (c.indexOf(".") >= 0) add(c.split(".").pop());
        add(c.toLowerCase().split(/[\s_-]/)[0]);
    }
    let resolved = "";
    for (let i = 0; i < cands.length; i++) {
        if (env.DesktopEntries && typeof env.DesktopEntries.heuristicLookup === "function") {
            try {
                const entry = env.DesktopEntries.heuristicLookup(cands[i]);
                if (entry && entry.icon) {
                    const ep = env.Quickshell.iconPath(String(entry.icon), true);
                    if (ep && ep.length > 0) { resolved = ep; break; }
                }
            } catch (e) {}
        }
    }
    if (!resolved) {
        for (let i = 0; i < cands.length; i++) {
            try {
                const ip = env.Quickshell.iconPath(cands[i], true);
                if (ip && ip.length > 0) { resolved = ip; break; }
            } catch (e) {}
        }
    }
    if (cacheKey.length > 0) {
        if (_themeIconCacheCount >= 128) {
            _themeIconCache = Object.create(null);
            _themeIconCacheCount = 0;
        }
        _themeIconCache[cacheKey] = resolved;
        _themeIconCacheCount++;
    }
    return resolved;
}

function iconSource(root, env, n) {
    // Prefer semantic Nerd Font glyphs for status notifications, even when
    // notify-send supplied an icon name in the notification image field.
    if (root.statusGlyph(n).length > 0) return "";
    if (n.image && n.image.length > 0) return n.image;
    const ic = n.appIcon || "";
    if (ic.length > 0) {
        if (ic.startsWith("/")) return "file://" + ic;
        if (ic.startsWith("file:") || ic.startsWith("image:")) return ic;
        const direct = env.Quickshell.iconPath(ic, true);
        if (direct && direct.length > 0) return direct;
    }
    // Fall back to resolving the desktop entry / application name through the icon theme.
    const hints = n.hints || ({});
    const desktopEntry = String(n.desktopEntry || hints["desktop-entry"] || "");
    return resolveThemeIcon(env, [desktopEntry, String(n.appName || "")]);
}

// Milliseconds; 0 = never expires. Explicit app timeouts win.
function timeoutFor(root, env, n, urgency) {
    const t = Number(n.expireTimeout);
    if (t === 0) return 0;
    if (t > 0) return t >= 100 ? Math.round(t) : Math.round(t * 1000);   // ms (or seconds, defensively)
    if (urgency === env.Urgency.Critical) return 0;
    return urgency === env.Urgency.Low ? root.timeoutLow : root.timeoutNormal;
}

function processDsearchTailOutput(root, env, raw) {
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
            env.Notify.dsearch(ev.title || "dsearch", ev.body || "", ev.urgency || "low", syncKey);
        } catch (e) {}
    }
}

// ---------------------------------------------------------------- per-app channels
// Config keys are optional until wired; `_setConfigKey` silently skips unregistered
// keys so Wave 1 features work standalone without console warnings.

function configValue(env, key, fallback) {
    const cfg = env && env.Config;
    if (!cfg || cfg[key] === undefined || cfg[key] === null) return fallback;
    return cfg[key];
}

function setConfigKey(env, key, value) {
    const cfg = env && env.Config;
    if (!cfg || typeof cfg.set !== "function") return false;
    const keys = cfg.persistedKeys;
    if (Array.isArray(keys) && keys.indexOf(key) < 0) return false;
    cfg.set(key, value);
    return true;
}

function appKeyFor(appName) {
    return String(appName || "").trim().toLowerCase();
}

function defaultAppRule(env) {
    return {
        banners: true,
        sound: true,
        lockscreen: true,
        priority: false,
        summary: false
    };
}

function legacyAppMuted(env, name) {
    const cfg = env && env.Config;
    if (!cfg) return false;
    if (typeof cfg.isNotificationAppMuted === "function") return !!cfg.isNotificationAppMuted(name);
    const list = cfg.notificationMutedApps;
    if (!Array.isArray(list)) return false;
    const k = appKeyFor(name);
    return list.some(x => appKeyFor(x) === k);
}

function legacyAppPriority(env, name) {
    const cfg = env && env.Config;
    if (!cfg) return false;
    if (typeof cfg.isNotificationAppPriority === "function") return !!cfg.isNotificationAppPriority(name);
    const list = cfg.notificationPriorityApps;
    if (!Array.isArray(list)) return false;
    const k = appKeyFor(name);
    return list.some(x => appKeyFor(x) === k);
}

function appRuleFor(root, env, appName) {
    const name = String(appName || "").trim();
    const key = appKeyFor(name);
    const rule = defaultAppRule(env);
    if (!key) return rule;
    if (legacyAppMuted(env, name)) rule.banners = false;
    if (legacyAppPriority(env, name)) rule.priority = true;

    const stored = configValue(env, "notificationAppRules", null);
    const candidates = [];
    if (stored && typeof stored === "object") {
        if (stored[key] && typeof stored[key] === "object") candidates.push(stored[key]);
        if (stored[name] && typeof stored[name] === "object") candidates.push(stored[name]);
    }
    const local = root.appRules && root.appRules[key];
    if (local && typeof local === "object") candidates.push(local);
    for (let c = 0; c < candidates.length; c++) {
        for (let i = 0; i < _appRuleFields.length; i++) {
            const f = _appRuleFields[i];
            if (candidates[c][f] !== undefined && candidates[c][f] !== null) {
                rule[f] = !!candidates[c][f];
            }
        }
    }
    return rule;
}

function setAppRule(root, env, appName, patch) {
    const name = String(appName || "").trim();
    const key = appKeyFor(name);
    if (!key || !patch || typeof patch !== "object") return null;
    const merged = appRuleFor(root, env, name);
    for (let i = 0; i < _appRuleFields.length; i++) {
        const f = _appRuleFields[i];
        if (patch[f] !== undefined && patch[f] !== null) merged[f] = !!patch[f];
    }
    const nextLocal = Object.assign({}, root.appRules || ({}));
    nextLocal[key] = merged;
    root.appRules = nextLocal;
    root.appRulesRev += 1;

    const cfgRules = configValue(env, "notificationAppRules", null);
    const nextStored = Object.assign({}, (cfgRules && typeof cfgRules === "object") ? cfgRules : ({}));
    nextStored[key] = merged;
    setConfigKey(env, "notificationAppRules", nextStored);

    // Keep legacy muted/priority arrays in sync for existing consumers.
    const cfg = env && env.Config;
    if (patch.banners !== undefined && cfg && typeof cfg.toggleNotificationAppMuted === "function") {
        if (legacyAppMuted(env, name) !== !merged.banners) cfg.toggleNotificationAppMuted(name);
    }
    if (patch.priority !== undefined && cfg && typeof cfg.toggleNotificationAppPriority === "function") {
        if (legacyAppPriority(env, name) !== merged.priority) cfg.toggleNotificationAppPriority(name);
    }
    if (typeof root.persistNotifState === "function") root.persistNotifState(false);
    return merged;
}

function knownApps(root, env) {
    const _rev = (root.historyRev || 0) + (root.appRulesRev || 0);
    const seen = Object.create(null);
    const out = [];
    function add(name) {
        const s = String(name || "").trim();
        const k = appKeyFor(s);
        if (!k || k === "quickshell" || k === "system" || seen[k]) return;
        seen[k] = true;
        out.push(s);
    }
    const rules = configValue(env, "notificationAppRules", null);
    if (rules && typeof rules === "object") {
        for (const k in rules) {
            if (Object.prototype.hasOwnProperty.call(rules, k)) add(k);
        }
    }
    const local = root.appRules || ({});
    for (const lk in local) {
        if (Object.prototype.hasOwnProperty.call(local, lk)) add(lk);
    }
    const muted = configValue(env, "notificationMutedApps", []);
    const prio = configValue(env, "notificationPriorityApps", []);
    if (Array.isArray(muted)) for (let i = 0; i < muted.length; i++) add(muted[i]);
    if (Array.isArray(prio)) for (let i = 0; i < prio.length; i++) add(prio[i]);
    if (root.history) {
        for (let j = 0; j < root.history.count; j++) add(root.history.get(j).appName);
    }
    out.sort((a, b) => a.toLowerCase().localeCompare(b.toLowerCase()));
    return out;
}

// ---------------------------------------------------------------- grouped app stacks

function groupedHistory(root, env) {
    // Touch all relevant revisions so QML bindings re-evaluate on history/rule/group changes.
    const _rev = (root.historyRev || 0) + (root.groupsRev || 0) + (root.appRulesRev || 0);
    const groups = [];
    const byKey = Object.create(null);
    const expanded = root.expandedGroups || ({});
    if (!root.history) return groups;
    for (let i = 0; i < root.history.count; i++) {
        const it = root.history.get(i);
        const name = String(it.appName || "").trim() || "System";
        const key = appKeyFor(name);
        let g = byKey[key];
        if (!g) {
            g = {
                key: key,
                appName: name,
                count: 0,
                expanded: expanded[key] !== false,
                rule: appRuleFor(root, env, name),
                items: []
            };
            byKey[key] = g;
            groups.push(g);
        }
        g.count += 1;
        g.items.push(Object.assign({}, it, { historyIndex: i }));
    }
    return groups;
}

function toggleGroup(root, env, appName) {
    const key = appKeyFor(appName);
    if (!key) return;
    const next = Object.assign({}, root.expandedGroups || ({}));
    next[key] = next[key] === false;
    root.expandedGroups = next;
    root.groupsRev += 1;
}

function clearAppGroup(root, env, appName) {
    const key = appKeyFor(appName);
    if (!key) return;
    let target = "";
    if (root.history) {
        for (let i = 0; i < root.history.count; i++) {
            const n = String(root.history.get(i).appName || "").trim() || "System";
            if (appKeyFor(n) === key) { target = n; break; }
        }
    }
    if (target) root.removeAppHistory(target);
}

// ---------------------------------------------------------------- scheduled summaries

function summaryEnabledValue(root, env) {
    const v = configValue(env, "notificationSummaryEnabled", undefined);
    if (v !== undefined) return !!v;
    return !!root._localSummaryEnabled;
}

function setSummaryEnabled(root, env, enabled) {
    root._localSummaryEnabled = !!enabled;
    setConfigKey(env, "notificationSummaryEnabled", !!enabled);
    root.summaryRev += 1;
    if (typeof root.persistNotifState === "function") root.persistNotifState(false);
}

function summaryTimesValue(root, env) {
    const v = configValue(env, "notificationSummaryTimes", null);
    if (Array.isArray(v) && v.length > 0) return v.slice();
    if (Array.isArray(root._localSummaryTimes) && root._localSummaryTimes.length > 0) {
        return root._localSummaryTimes.slice();
    }
    return ["09:00", "18:00"];
}

function toggleSummaryTime(root, env, timeStr) {
    const t = String(timeStr || "").trim();
    if (!/^\d{2}:\d{2}$/.test(t)) return;
    const times = summaryTimesValue(root, env);
    const idx = times.indexOf(t);
    if (idx >= 0) times.splice(idx, 1);
    else times.push(t);
    times.sort();
    root._localSummaryTimes = times;
    setConfigKey(env, "notificationSummaryTimes", times);
    root.summaryRev += 1;
    if (typeof root.persistNotifState === "function") root.persistNotifState(false);
}

function enqueueSummary(root, env, data) {
    const q = Array.isArray(root.summaryQueue) ? root.summaryQueue.slice() : [];
    q.unshift({
        key: String(data.key || ""),
        appName: String(data.appName || "System"),
        desktopEntry: String(data.desktopEntry || ""),
        summary: String(data.summary || ""),
        body: String(data.body || ""),
        icon: String(data.icon || ""),
        glyph: String(data.glyph || ""),
        urgency: Number(data.urgency) || 1,
        ts: Number(data.ts) || Date.now()
    });
    while (q.length > 60) q.pop();
    root.summaryQueue = q;
    root.summaryRev += 1;
    if (typeof root.persistNotifState === "function") root.persistNotifState(false);
}

function deliverSummaryNow(root, env) {
    const q = Array.isArray(root.summaryQueue) ? root.summaryQueue.slice() : [];
    if (q.length === 0) return 0;
    const byApp = Object.create(null);
    const order = [];
    for (let i = 0; i < q.length; i++) {
        const it = q[i];
        const app = String(it.appName || "System");
        const key = appKeyFor(app);
        if (!byApp[key]) {
            byApp[key] = { appName: app, count: 0, summary: "" };
            order.push(key);
        }
        byApp[key].count += 1;
        if (!byApp[key].summary) {
            byApp[key].summary = stripMarkup(root, env, it.summary || it.body);
        }
    }
    const lines = [];
    const limit = Math.min(order.length, 6);
    for (let j = 0; j < limit; j++) {
        const g = byApp[order[j]];
        const title = g.summary.length > 0 ? (g.summary.length > 56 ? g.summary.slice(0, 55) + "…" : g.summary) : "notification";
        lines.push(g.appName + (g.count > 1 ? " (" + g.count + ")" : "") + ": " + title);
    }
    if (order.length > limit) lines.push("…and " + (order.length - limit) + " more apps");

    root.summaryQueue = [];
    root.summaryRev += 1;
    if (typeof root.persistNotifState === "function") root.persistNotifState(false);

    if (typeof root.upsertLocal === "function") {
        root.upsertLocal({
            key: "summary-digest",
            appName: "Quickshell",
            summary: "Scheduled Summary · " + q.length + (q.length === 1 ? " notification" : " notifications"),
            body: lines.join("\n"),
            icon: "",
            glyph: "schedule",
            urgency: env.Urgency.Normal,
            timeout: 9000,
            bypassDnd: true,
            recordHistory: true
        });
    }
    return q.length;
}

function checkScheduledSummary(root, env) {
    if (!summaryEnabledValue(root, env)) return;
    const q = Array.isArray(root.summaryQueue) ? root.summaryQueue : [];
    if (q.length === 0) return;
    const now = new Date();
    const pad = n => String(n).padStart(2, "0");
    const hhmm = pad(now.getHours()) + ":" + pad(now.getMinutes());
    const minuteKey = now.getFullYear() + "-" + pad(now.getMonth() + 1) + "-" + pad(now.getDate()) + " " + hhmm;
    if (root._lastSummaryMinute === minuteKey) return;
    const times = summaryTimesValue(root, env);
    for (let i = 0; i < times.length; i++) {
        if (String(times[i]).trim() === hhmm) {
            root._lastSummaryMinute = minuteKey;
            deliverSummaryNow(root, env);
            return;
        }
    }
}
