.pragma library

// Live toast entry lifecycle, local in-process cards, inline replies/actions, and
// native-OSD interception for NotificationDaemon.qml.
// QML singletons/enums are passed in `env`; model access goes through root.entries.

function wire(root, env, n, eid) {
    // Fires when the client retracts the notification (CloseNotification) or we close it.
    // Ignore it if this object no longer owns the entry (replaced by a newer one).
    n.closed.connect(function () {
        if (root.live[eid] !== n) return;
        delete root.live[eid];
        root.removeEid(eid);
    });
}

function removeEid(root, env, eid) {
    const i = root.indexOfEid(eid);
    if (i >= 0) {
        root.entries.remove(i);
        root.entriesRev += 1;
    }
}

function dismissEid(root, env, eid) {
    const n = root.live[eid];
    const cb = root.localCallbacks[eid];
    delete root.live[eid];
    delete root.localCallbacks[eid];
    root.removeEid(eid);
    if (n) n.dismiss();
    if (cb && cb.onDismiss) cb.onDismiss();
}

function expireEid(root, env, eid) {
    const n = root.live[eid];
    const cb = root.localCallbacks[eid];
    delete root.live[eid];
    delete root.localCallbacks[eid];
    root.removeEid(eid);
    if (n) n.expire();
    if (cb && cb.onExpire) cb.onExpire();
}

function sendReply(root, env, eid, replyText) {
    const text = String(replyText || "").trim();
    if (text.length === 0) return;
    const n = root.live[eid];
    if (n && typeof n.sendInlineReply === "function") {
        n.sendInlineReply(text);
    }
    root.dismissEid(eid);
}

function invoke(root, env, eid, identifier) {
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
    const entryDesktop = idx >= 0 ? String(root.entries.get(idx).desktopEntry || "") : "";
    const entryApp = idx >= 0 ? String(root.entries.get(idx).appName || "") : "";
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

function isOsdSyncKey(root, env, key) {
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

function upsertLocal(root, env, spec) {
    const s = spec || ({});
    const key = String(s.key || "");
    const rawUrg = (s.urgency === undefined || s.urgency === null) ? env.Urgency.Normal : Number(s.urgency);
    const urgency = Number.isFinite(rawUrg) ? Math.round(rawUrg) : env.Urgency.Normal;
    const rawVal = (s.value !== undefined && s.value !== null) ? Number(s.value) : NaN;
    const hasVal = Number.isFinite(rawVal) && rawVal >= 0;
    const value = hasVal ? Math.max(0, Math.min(100, rawVal)) : -1;
    const isOsd = value >= 0 || root.isOsdSyncKey(key);
    const isTransient = !!s.transient;

    const acts = Array.isArray(s.actions) ? s.actions : [];
    const rawTimeout = (s.timeout !== undefined && s.timeout !== null) ? Number(s.timeout) : NaN;
    const timeout = Number.isFinite(rawTimeout)
                    ? Math.max(0, Math.round(rawTimeout))
                    : (urgency === env.Urgency.Critical ? 0 : (urgency === env.Urgency.Low ? root.timeoutLow : root.timeoutNormal));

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

    if (s.recordHistory && !isTransient) {
        root.recordHistory(data, isOsd);
    }

    if (urgency !== env.Urgency.Critical && !s.bypassDnd && !isOsd) {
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
        const eid = root.entries.get(idx).eid;
        const rev = root.entries.get(idx).rev + (s.preserveTimer ? 0 : 1);
        const old = root.live[eid];
        delete root.live[eid];
        if (old) old.dismiss();
        root.localCallbacks[eid] = cb;
        root.entries.set(idx, Object.assign({}, data, { rev: rev }));
        root.entriesRev += 1;
        return eid;
    }

    const eid = root.nextEid++;
    root.localCallbacks[eid] = cb;
    root.entries.append(Object.assign({ eid: eid, rev: 0 }, data));
    root.entriesRev += 1;

    while (root.entries.count > root.maxVisible) root.dismissEid(root.entries.get(0).eid);
    return eid;
}

function updateLocal(root, env, key, patch) {
    const idx = root.indexOfKey(key);
    if (idx < 0 || !patch) return false;
    for (const k in patch) {
        if (!patch.hasOwnProperty(k)) continue;
        if (k === "actions" && Array.isArray(patch[k])) {
            root.entries.setProperty(idx, "actions", JSON.stringify(patch[k]));
        } else {
            root.entries.setProperty(idx, k, patch[k]);
        }
    }
    return true;
}

function closeLocal(root, env, key) {
    const idx = root.indexOfKey(key);
    if (idx < 0) return;
    const eid = root.entries.get(idx).eid;
    const n = root.live[eid];
    delete root.live[eid];
    delete root.localCallbacks[eid];
    root.entries.remove(idx);
    root.entriesRev += 1;
    if (n) n.dismiss();
}

function clearAll(root, env) {
    while (root.entries.count > 0) root.dismissEid(root.entries.get(0).eid);
}

function announce(root, env, title, message) {
    if (env.Config.nativeOsdEnabled) {
        const lbl = message ? (String(title) + ": " + String(message)) : String(title);
        const ic = root.dnd ? "bell-off" : "bell";
        env.ShellState.osdRequested(ic, lbl, -1, root.dnd ? "warning" : "primary");
        return;
    }
    root.upsertLocal({
        key: "dnd",
        appName: "Quickshell",
        summary: String(title || "Do Not Disturb"),
        body: String(message || ""),
        glyph: root.dnd ? "bell-off" : "bell",
        urgency: env.Urgency.Low,
        timeout: 1500,
        bypassDnd: true,
        transient: true
    });
}

function isNativeOsdInterceptKey(root, env, key, summary, value) {
    if (value >= 0) return true;
    const k = String(key || "").trim().toLowerCase();
    if (k === "volume" || k === "brightness" || k === "light" || k === "mic" || k === "microphone"
            || k === "dnd" || k === "airplane" || k === "touchpad" || k === "display"
            || k === "reload" || k === "caffeine") {
        return true;
    }
    return false;
}

function add(root, env, n) {
    const h = n.hints || ({});
    const key = String(h["x-canonical-private-synchronous"] || h["synchronous"] || h["x-dunst-stack-tag"] || "");
    const rawValue = h["value"];
    const parsedVal = (rawValue === undefined || rawValue === null || rawValue === "") ? NaN : Number(rawValue);
    const value = Number.isFinite(parsedVal) ? Math.round(Math.max(0, Math.min(100, parsedVal))) : -1;
    const rawUrg = Number(n.urgency);
    const urgency = Number.isFinite(rawUrg) ? Math.round(rawUrg) : env.Urgency.Normal;
    const isOsd = value >= 0 || root.isOsdSyncKey(key);
    const isTransient = !!(n.transient || h["transient"]);
    const isTransientOsd = isTransient || isOsd;

    // When native shell OSD is enabled, intercept legacy OSD / hardware toggle notifications
    // (e.g. prgnotifier, sysnotifier, value-bar hints) and route them cleanly to OsdOverlay
    // so there are never duplicate OSD cards.
    if (env.Config.nativeOsdEnabled && urgency !== env.Urgency.Critical
            && root.isNativeOsdInterceptKey(key, n.summary, value)) {
        const glyph = root.statusGlyph(n) || "volume-2";
        const s = String(n.summary || "").trim();
        const b = String(n.body || "").trim();
        const label = (s && b && b !== (value + "%")) ? (s + " · " + b) : (s || b);
        const low = (s + " " + b).toLowerCase();
        const tone = (low.indexOf("muted") >= 0 || low.indexOf("disabled") >= 0) ? "error"
                   : (low.indexOf("brightness") >= 0 || low.indexOf("light") >= 0) ? "warning"
                   : "primary";
        env.ShellState.osdRequested(glyph, label, value, tone);
        return;
    }

    const desktopEntry = String(n.desktopEntry || h["desktop-entry"] || "");
    const appLow = (String(n.appName || "") + " " + desktopEntry).toLowerCase();
    const isBrowser = /(helium|chrom|brave|vivaldi|firefox|zen|librewolf|floorp|opera|edge|epiphany|waterfox|tor-browser|browser)/.test(appLow);

    const acts = [];
    for (let i = 0; i < n.actions.length; i++) {
        const a = n.actions[i];
        const aid = String(a.identifier || "").trim().toLowerCase();
        const atxt = String(a.text || "").trim().toLowerCase();
        if (aid === "default" || aid === "inline-reply") continue;
        if (isBrowser && (aid === "settings" || atxt === "settings" || atxt === "site settings" || atxt === "notification settings")) continue;
        acts.push({ id: a.identifier, text: a.text });
    }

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

    const appRule = (data.appName && typeof root.appRuleFor === "function")
        ? root.appRuleFor(data.appName)
        : { banners: true, sound: true, lockscreen: true, priority: false, summary: false };
    const summaryEnabled = (typeof root.isSummaryEnabled === "function")
        ? root.isSummaryEnabled()
        : !!(env.Config && env.Config["notificationSummaryEnabled"] !== undefined ? env.Config["notificationSummaryEnabled"] : false);
    const shouldDeferSummary = urgency !== env.Urgency.Critical && !isOsd && !isTransient
        && !!appRule.summary && summaryEnabled;

    if (shouldDeferSummary) {
        data.deferred = true;
    }

    if (!isTransient) {
        root.recordHistory(data, isTransientOsd);
    }

    if (shouldDeferSummary) {
        if (typeof root.enqueueSummary === "function") {
            root.enqueueSummary(data);
        }
        return;
    }

    // Suppress popup toast during manual DND, Smart Auto-DND (fullscreen / recording),
    // permanent per-app mute/channel banner off, lockscreen channel off, or temporary per-app snooze.
    // Critical notifications and Priority Apps break through DND (unless explicitly muted).
    if (urgency !== env.Urgency.Critical && !isOsd) {
        if (!appRule.banners) return;
        if (data.appName && root.isAppSnoozed(data.appName)) return;
        if (env.ShellState && env.ShellState.screenLocked && !appRule.lockscreen) return;

        const isPriorityApp = !!appRule.priority;
        const autoDndFs = !!(env.Config && env.Config.notificationAutoDndFullscreen && env.ShellState && env.ShellState.activeWindowFullscreen);
        const autoDndRec = !!(env.Config && env.Config.notificationAutoDndRecording && env.ShellState && (env.ShellState.recording || env.ShellState.screenShareActive));
        if ((root.dnd || autoDndFs || autoDndRec) && !isPriorityApp) return;
    }

    if (!isOsd && !env.ShellState.screenLocked && appRule.sound) {
        root.playNotificationSound();
    }

    n.tracked = true;

    // Same sync key as a card already on screen: update it in place, no flicker.
    const idx = root.indexOfKey(key);
    if (idx >= 0) {
        const eid = root.entries.get(idx).eid;
        const rev = root.entries.get(idx).rev + 1;
        const old = root.live[eid];
        delete root.localCallbacks[eid];
        root.live[eid] = n;                       // old object's closed handler now ignores itself
        if (old && old !== n) old.dismiss();
        root.wire(n, eid);
        root.entries.set(idx, Object.assign({}, data, { rev: rev }));
        root.entriesRev += 1;
        return;
    }

    const eid = root.nextEid++;
    root.live[eid] = n;
    root.wire(n, eid);
    root.entries.append(Object.assign({ eid: eid, rev: 0 }, data));
    root.entriesRev += 1;

    while (root.entries.count > root.maxVisible) root.dismissEid(root.entries.get(0).eid);
}
