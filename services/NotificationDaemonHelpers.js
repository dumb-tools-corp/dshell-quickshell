.pragma library

// History persistence/formatting, markup stripping, per-app snooze, window focus,
// sound playback, and dsearch event parsing for NotificationDaemon.qml.
// QML singletons (Config, RuntimeState, Notify, ShellState, Quickshell, enums) are
// passed in `env` because JavaScript resources cannot access the QML context directly.

var _themeIconCache = Object.create(null);
var _themeIconCacheCount = 0;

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
            ts: Number(it.ts) || Date.now()
        });
    }
    env.RuntimeState.set("notifications", {
        dnd: root.dnd,
        unreadCount: root.unreadCount,
        history: items
    }, !!immediate);
}

function restoreNotifState(root, env) {
    if (!env.RuntimeState.isLoaded || root._restored) return;
    const saved = env.RuntimeState.get("notifications", null);
    if (saved && typeof saved === "object") {
        root.dnd = !!saved.dnd;
        const arr = Array.isArray(saved.history) ? saved.history : [];
        root.history.clear();
        for (let i = 0; i < Math.min(arr.length, root.maxHistory); i++) {
            const it = arr[i];
            if (!it || typeof it !== "object") continue;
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
                ts: Number(it.ts) || Date.now()
            });
        }
        root.unreadCount = Math.min(root.history.count, Math.max(0, Number(saved.unreadCount) || 0));
        root.historyRev += 1;
    }
    root._restored = true;
}

function recordHistory(root, env, data, isOsd) {
    if (isOsd) return;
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
