.pragma library

// Pure JS item builders for apps, commands, open windows, URLs, web search, dmenu, and root ranking.

function urlItem(q, ctx) {
    const t = q.trim();
    if (/\s/.test(t)) return null;
    if (!/^(https?:\/\/\S+|www\.\S+|[a-z0-9-]+(\.[a-z0-9-]+)*\.(com|org|net|io|dev|app|co|ai|me|edu|gov|xyz|tv|sh|bw|za|uk|de|fr|info|wiki|gg|ly|to)(\/\S*)?)$/i.test(t)) return null;
    const url = /^https?:\/\//i.test(t) ? t : "https://" + t;
    return {
        key: "url", section: "Web", title: "Open " + t, subtitle: url, glyph: "link", badge: "URL", hits: [],
        actions: [
            { label: "Open in Browser", run: () => ctx.openUrl(url) },
            { label: "Copy URL", run: () => ctx.execDetached(["wl-copy", "--", url]) }
        ]
    };
}

function webItems(q, ctx) {
    const url = ctx.searchUrl + encodeURIComponent(q.trim());
    return [{
        key: "web", section: "Web", title: "Search the web for “" + q.trim() + "”", subtitle: "", glyph: "globe",
        badge: "Web", hits: [], actions: [{ label: "Search", run: () => ctx.openUrl(url) }]
    }];
}

function buildAppActions(e, hiddenState, ctx) {
    const key = "app:" + e.id;
    const pinnedState = ctx.isPinned(key);
    const acts = [{ label: "Open", run: () => ctx.launchApp(e) }];
    if (!hiddenState) {
        acts.push({
            label: pinnedState ? "Unpin Favorite (Alt+P)" : "Pin Favorite (Alt+P)",
            keepOpen: true,
            run: () => ctx.togglePinned(key)
        });
        if (ctx.isDockApp && ctx.toggleDockApp) {
            acts.push({
                label: ctx.isDockApp(e.id) ? "Unpin from Dock" : "Pin to Dock",
                keepOpen: true,
                run: () => ctx.toggleDockApp(e.id)
            });
        }
        if (ctx.isDesktopApp && ctx.toggleDesktopApp) {
            acts.push({
                label: ctx.isDesktopApp(e.id) ? "Unpin from Desktop" : "Pin to Desktop",
                keepOpen: true,
                run: () => ctx.toggleDesktopApp(e)
            });
        }
    }
    const da = e.actions || [];
    for (let k = 0; k < da.length; k++) {
        const a = da[k];
        acts.push({
            label: a.name,
            run: () => {
                ctx.bumpApp(e.id);
                const cmd = (a && a.command && a.command.length > 0) ? Array.from(a.command) : null;
                if (cmd) ctx.spawnScoped(e.runInTerminal ? ctx.terminalExecArgs(cmd) : cmd, e.workingDirectory || "");
                else a.execute();
            }
        });
    }
    acts.push({ label: "Copy .desktop Path", run: () => ctx.copyDesktopPath(e.id) });
    acts.push({ label: "Copy Desktop ID", run: () => ctx.execDetached(["wl-copy", "--", e.id]) });
    if (e.execString) {
        acts.push({ label: "Copy Exec Command", run: () => ctx.execDetached(["wl-copy", "--", e.execString]) });
    }
    acts.push({
        label: hiddenState ? "Unhide from Launcher" : "Hide from Launcher",
        keepOpen: true,
        run: () => ctx.setAppHidden(e.id, !hiddenState)
    });
    return acts;
}

function appItems(terms, onlyHidden, ctx) {
    const entries = ctx.desktopEntries || [];
    const out = [];
    const now = Date.now();
    const appStore = (ctx.store && ctx.store.apps) ? ctx.store.apps : ({});
    for (let i = 0; i < entries.length; i++) {
        const e = entries[i];
        if (e.noDisplay) continue;
        const hidden = ctx.isAppHidden(e.id);
        if (onlyHidden ? !hidden : hidden) continue;

        const rec = appStore[e.id];
        let boost = 0;
        if (rec) {
            boost = Math.min(rec.n, 30) * 12;
            const days = (now - rec.t) / 86400000;
            if (days < 7) boost += Math.round((7 - days) * 8);
        }
        let s = 0;
        let hits = [];
        if (terms.length > 0) {
            const m = ctx.helpers.scoreText(e.name, terms, true);
            if (m) { s = m.s; hits = m.hits; }
            else {
                const extra = ((e.genericName || "") + " " + (e.keywords ? e.keywords.join(" ") : "") + " " + (e.comment || "") + " " + e.id).toLowerCase();
                let ok = true;
                for (let t = 0; t < terms.length; t++) if (extra.indexOf(terms[t]) < 0) { ok = false; break; }
                if (!ok) continue;
                s = 60;
            }
        }
        out.push({
            key: "app:" + e.id,
            section: onlyHidden ? "Hidden Applications" : "Applications",
            title: e.name,
            subtitle: e.genericName || e.comment || e.id,
            icon: e.icon,
            iconFb: "application-x-executable",
            glyph: "layout-grid",
            badge: onlyHidden ? "Hidden" : "Application",
            pinned: !onlyHidden && ctx.isPinned("app:" + e.id),
            hits: hits,
            score: s + boost,
            boost: boost,
            actions: buildAppActions(e, hidden, ctx)
        });
    }
    out.sort((a, b) => (b.score - a.score) || a.title.localeCompare(b.title));
    return out;
}

function buildCommandEntry(c, s, hits, ctx) {
    const key = "cmd:" + c.id;
    const pinnedState = ctx.isPinned(key);
    const handlerFn = c.handlerKey && ctx.commandHandlers ? ctx.commandHandlers[c.handlerKey] : null;
    const act = handlerFn
        ? { label: c.title, keepOpen: !!c.keepOpen, run: handlerFn }
        : (c.mode
            ? { label: "Open", keepOpen: true, run: () => ctx.setMode(c.mode) }
            : { label: c.title, confirm: !!c.confirm, run: () => ctx.execDetached(c.cmd) });
    return {
        key: key,
        section: "Commands",
        title: c.title,
        subtitle: c.confirm ? "Asks for confirmation" : "",
        glyph: c.glyph,
        badge: "Command",
        pinned: pinnedState,
        hits: hits || [],
        score: s || 0,
        actions: [
            act,
            {
                label: pinnedState ? "Unpin Favorite (Alt+P)" : "Pin Favorite (Alt+P)",
                keepOpen: true,
                run: () => ctx.togglePinned(key)
            }
        ]
    };
}

function windowItems(terms, limit, ctx) {
    const list = ctx.openWindows || [];
    if (!terms || terms.length === 0 || list.length === 0) return [];
    const out = [];
    for (let i = 0; i < list.length; i++) {
        const w = list[i];
        const mt = ctx.helpers.scoreText(w.title, terms, true);
        const mc = ctx.helpers.scoreText(w.className || w.initialClass, terms, true);
        let s = 0;
        let hits = [];
        if (mt && (!mc || mt.s >= mc.s)) {
            s = mt.s;
            hits = mt.hits;
        } else if (mc) {
            s = mc.s * 0.95;
        } else {
            const hay = (w.title + " " + w.className + " " + w.initialClass + " " + w.wsName).toLowerCase();
            let ok = true;
            for (let t = 0; t < terms.length; t++) {
                if (hay.indexOf(terms[t]) < 0) { ok = false; break; }
            }
            if (!ok) continue;
            s = 70;
        }
        const recency = Math.max(0, 40 - (w.focusHistoryID || 0) * 5);
        const cls = w.className || w.initialClass || "";
        const wsTxt = w.wsName ? ("Workspace " + w.wsName) : "";
        const sub = cls && wsTxt ? (cls + " · " + wsTxt) : (cls || wsTxt);
        const addr = w.address;
        const isMin = !!w.minimized;
        out.push({
            key: "win:" + addr,
            section: "Open Windows",
            title: w.title,
            subtitle: sub,
            icon: cls.toLowerCase(),
            iconFb: "preferences-system-windows",
            glyph: "app-window",
            badge: isMin ? "Minimized" : "Window",
            hits: hits,
            score: s + recency,
            actions: [
                { label: "Switch to Window", run: () => ctx.focusWindow(addr, isMin) },
                { label: "Close Window", confirm: true, run: () => ctx.closeWindow(addr) }
            ]
        });
    }
    out.sort((a, b) => b.score - a.score);
    return out.slice(0, limit || 4);
}

function commandItems(terms, limit, ctx) {
    const out = [];
    const sysCommands = ctx.sysCommands || [];
    for (let i = 0; i < sysCommands.length; i++) {
        const c = sysCommands[i];
        const m = ctx.helpers.scoreText(c.title, terms, true);
        let s;
        let hits = [];
        if (m) { s = m.s; hits = m.hits; }
        else {
            let ok = true;
            for (let t = 0; t < terms.length; t++) if (c.kw.indexOf(terms[t]) < 0) { ok = false; break; }
            if (!ok) continue;
            s = 80;
        }
        const boost = ctx.frecencyBoost("cmd:" + c.id);
        out.push(buildCommandEntry(c, s + boost, hits, ctx));
    }
    out.sort((a, b) => b.score - a.score);
    return out.slice(0, limit);
}

function buildSettingEntry(st, s, hits, ctx) {
    const key = "setting:" + st.id;
    const pinnedState = ctx.isPinned(key);
    return {
        key: key,
        section: "Settings",
        title: st.title,
        subtitle: st.subtitle || "Control Center",
        glyph: st.glyph || "settings",
        badge: "Setting",
        pinned: pinnedState,
        hits: hits || [],
        score: s || 0,
        actions: [
            { label: "Open in Settings", run: () => ctx.openSettings(st.view, st.page, st.item, st.cat, st.subTab) },
            {
                label: pinnedState ? "Unpin Favorite (Alt+P)" : "Pin Favorite (Alt+P)",
                keepOpen: true,
                run: () => ctx.togglePinned(key)
            }
        ]
    };
}

function settingsItems(terms, limit, ctx) {
    const catalog = ctx.settingsCatalog || [];
    if (!terms || terms.length === 0 || catalog.length === 0) return [];
    const out = [];
    for (let i = 0; i < catalog.length; i++) {
        const st = catalog[i];
        const m = ctx.helpers.scoreText(st.title, terms, true);
        let s;
        let hits = [];
        if (m) {
            s = m.s;
            hits = m.hits;
        } else {
            const hay = ((st.subtitle || "") + " " + (st.kw || "")).toLowerCase();
            let ok = true;
            for (let t = 0; t < terms.length; t++) {
                if (hay.indexOf(terms[t]) < 0) { ok = false; break; }
            }
            if (!ok) continue;
            s = 120;
        }
        const boost = ctx.frecencyBoost("setting:" + st.id);
        out.push(buildSettingEntry(st, s + boost, hits, ctx));
    }
    out.sort((a, b) => (b.score - a.score) || a.title.localeCompare(b.title));
    return out.slice(0, limit || 6);
}

function dmenuItems(terms, ctx) {
    const cands = [];
    const dmenuLines = ctx.dmenuLines || [];
    for (let i = 0; i < dmenuLines.length; i++) {
        const line = dmenuLines[i];
        let s = 10000 - i;
        let hits = [];
        if (terms.length > 0) {
            const m = ctx.helpers.scoreText(line, terms, true);
            if (!m) continue;
            s = m.s;
            hits = m.hits;
        }
        cands.push({ i: i, line: line, s: s, hits: hits });
        if (terms.length === 0 && cands.length >= 250) break;
    }
    if (terms.length > 0) cands.sort((a, b) => b.s - a.s);
    const lim = Math.min(cands.length, 250);
    const out = [];
    for (let k = 0; k < lim; k++) {
        const c = cands[k];
        const line = c.line;
        out.push({
            key: "dmenu:" + c.i + ":" + line,
            section: ctx.dmenuPrompt,
            title: line,
            subtitle: "",
            glyph: "list",
            badge: "",
            hits: c.hits,
            score: c.s,
            actions: [
                { label: "Select", run: () => ctx.finishDmenu(line) },
                { label: "Copy & Select", run: () => { ctx.execDetached(["wl-copy", "--", line]); ctx.finishDmenu(line); } }
            ]
        });
    }
    return out;
}

function rootItems(q, terms, ctx) {
    if (q.charAt(0) === "!") return ctx.bangItems(q);
    if (q.charAt(0) === ">") return ctx.runItem(q);
    if (q.charAt(0) === "=") { const c = ctx.calcItem(q); return c ? [c] : []; }

    // Inline dsearch file filters (`type:docx`, `filetype:scrvn`, `ext:pdf`, `after:YYYY-MM`)
    // route directly to file + dsearch results without URL/app/web-search clutter.
    const hasFileFilter = terms.some(t => /^(?:type|filetype|ext|after):/i.test(t));
    if (hasFileFilter) {
        return ctx.fileItemsFromCache(terms, 40);
    }

    const pinned = [];
    const calc = ctx.calcItem(q); if (calc) pinned.push(calc);
    const base = ctx.baseItem(q); if (base) pinned.push(base);
    const unit = ctx.unitItem(q); if (unit) pinned.push(unit);
    const url = urlItem(q, ctx); if (url) pinned.push(url);

    const apps = appItems(terms, false, ctx);
    if (terms.length === 0) {
        const out = pinned.slice();
        const pinKeys = (ctx.store && Array.isArray(ctx.store.pinned)) ? ctx.store.pinned : [];
        const pinnedAppSet = {};
        if (pinKeys.length > 0) {
            const appByKey = {};
            for (let i = 0; i < apps.length; i++) appByKey[apps[i].key] = apps[i];
            const cmdByKey = {};
            const sysCommands = ctx.sysCommands || [];
            for (let i = 0; i < sysCommands.length; i++) cmdByKey["cmd:" + sysCommands[i].id] = sysCommands[i];
            const settingByKey = {};
            const settingsCatalog = ctx.settingsCatalog || [];
            for (let i = 0; i < settingsCatalog.length; i++) settingByKey["setting:" + settingsCatalog[i].id] = settingsCatalog[i];
            for (let i = 0; i < pinKeys.length; i++) {
                const k = pinKeys[i];
                if (appByKey[k]) {
                    out.push(Object.assign({}, appByKey[k], { section: "Pinned", pinned: true }));
                    pinnedAppSet[k] = true;
                } else if (cmdByKey[k]) {
                    const entry = buildCommandEntry(cmdByKey[k], 1000, [], ctx);
                    entry.section = "Pinned";
                    entry.pinned = true;
                    out.push(entry);
                } else if (settingByKey[k]) {
                    const entry = buildSettingEntry(settingByKey[k], 1000, [], ctx);
                    entry.section = "Pinned";
                    entry.pinned = true;
                    out.push(entry);
                }
            }
        }
        let fr = 0;
        for (let i = 0; i < apps.length; i++) {
            const a = apps[i];
            if (pinnedAppSet[a.key]) continue;
            if (a.boost > 0 && fr < 6) { a.section = "Frequently Used"; fr++; }
            out.push(a);
        }
        return out;
    }

    const topApps = apps.slice(0, 6);
    const wins = windowItems(terms, 4, ctx);
    const cmds = commandItems(terms, 4, ctx);
    const settings = settingsItems(terms, 10, ctx);
    // Include dsearch fast lexical/BM25 matches in All mode.
    const files = q.length >= 2 ? ctx.fileItemsFromCache(terms, 24) : [];

    // Score-aware ranking: strong app/window/setting/command matches come first, while exact/prefix
    // filename matches rank ahead of weak fuzzy app/command hits so exact files aren't buried.
    const strongApps = topApps.filter(a => (a.score - (a.boost || 0)) >= 250);
    const weakApps = topApps.filter(a => (a.score - (a.boost || 0)) < 250);
    const strongWins = wins.filter(w => w.score >= 250);
    const weakWins = wins.filter(w => w.score < 250);
    const strongSettings = settings.filter(s => s.score >= 250);
    const weakSettings = settings.filter(s => s.score < 250);
    const strongCmds = cmds.filter(c => c.score >= 250);
    const weakCmds = cmds.filter(c => c.score < 250);
    const exactFiles = files.filter(f => f.score >= 1400);
    const otherFiles = files.filter(f => f.score < 1400);

    let out = pinned.slice();
    out = out.concat(strongApps, strongWins, strongSettings, strongCmds, exactFiles, weakApps, weakWins, weakSettings, weakCmds, otherFiles);
    if (!url) out = out.concat(webItems(q, ctx));
    return out;
}
