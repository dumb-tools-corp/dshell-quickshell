.pragma library

// Pure JS item builders for dsearch hits, local file index cache, and file actions.

function buildFileActions(p, dir, isDir, name, jump, ctx) {
    const low = String(p || "").toLowerCase();
    const canPageJump = !!(jump && jump.page && (low.endsWith(".pdf") || low.endsWith(".xopp")));
    const canLineJump = !!(jump && jump.line);
    const acts = [
        (canPageJump || canLineJump)
            ? { label: canPageJump ? ("Open at page " + jump.page) : ("Open at line " + jump.line), run: () => ctx.openAtMatch(p, jump) }
            : { label: (jump && jump.page) ? ("Open (page " + jump.page + ")") : "Open", run: () => ctx.openFile(p) }
    ];
    if (canPageJump || canLineJump) {
        acts.push({ label: "Open (no jump)", run: () => ctx.openFile(p) });
    }
    if (ctx.isDockFile && ctx.toggleDockFile) {
        acts.push({
            label: ctx.isDockFile(p) ? "Unpin from Dock" : "Pin to Dock",
            keepOpen: true,
            run: () => ctx.toggleDockFile(p)
        });
    }
    if (ctx.isDesktopFile && ctx.toggleDesktopFile) {
        acts.push({
            label: ctx.isDesktopFile(p) ? "Unpin from Desktop" : "Pin to Desktop",
            keepOpen: true,
            run: () => ctx.toggleDesktopFile(p, isDir)
        });
    }
    if (!isDir && ctx.helpers.isImageName(name)) {
        acts.push(
            { label: "Extract Printed Text (Rust OCR)", run: () => ctx.ocrImageFile(p, false) },
            { label: "Recognise Formula as LaTeX", run: () => ctx.ocrImageFile(p, true) }
        );
        if (ctx.semanticSearchEnabled) {
            acts.push({ label: "Find Visually Similar Images", run: () => ctx.requestImageSearch(p) });
        }
    }
    acts.push(
        { label: "Copy Path (Ctrl+C)", run: () => { ctx.execDetached(["wl-copy", "--", p]); ctx.notify("Copied path"); } },
        { label: "Show in Folder", run: () => ctx.showInFolder(p) },
        { label: "Open Terminal Here", run: () => ctx.spawnScoped(ctx.terminalDirArgs(isDir ? p : dir)) }
    );
    return acts;
}

function dsearchHitToItem(cr, terms, sectionOverride, ctx) {
    if (!cr) return null;
    const kind = String(cr.kind || "file");
    const p = String(cr.path || "");
    const snip = String(cr.snippet || "").trim();
    const score = Number(cr.score) || 0;

    if (kind === "calendar") {
        const title = String(cr.title || "Calendar event");
        const dateOnly = p.length >= 10 ? p.slice(0, 10) : "";
        return {
            key: "cal:" + p + ":" + title,
            section: sectionOverride || "dsearch · Calendar",
            title: title,
            subtitle: snip || p,
            glyph: "calendar",
            badge: "Calendar",
            hits: [],
            score: 9000 + score,
            copyPath: p,
            copySnippet: title + (snip ? (" · " + snip) : ""),
            preview: { type: "dsearch", kind: "calendar", id: p, path: p, title: title, snippet: snip },
            actions: [
                { label: "Open in Calendar", run: () => ctx.execDetached(dateOnly ? [ctx.dsearchBin, "calendar", "open", dateOnly] : [ctx.dsearchBin, "calendar", "open"]) },
                { label: "Copy Event", run: () => { ctx.execDetached(["wl-copy", "--", title + " · " + snip]); ctx.notify("Copied event"); } }
            ]
        };
    }

    if (kind === "conversation" || kind === "answer" || kind === "web_page" || kind === "article") {
        const isConv = kind === "conversation" || kind === "answer";
        const id = String(cr.id || p || "").trim();
        const url = isConv ? "" : (p.indexOf("http") === 0 ? p : String(cr.url || ""));
        const title = String(cr.title || (isConv ? "Saved conversation" : "Saved article")).trim();
        const targetFlag = isConv ? "--conversation" : "--page";
        return {
            key: (isConv ? "conv:" : "web:") + id + ":" + title,
            section: sectionOverride || (isConv ? "dsearch · Conversations" : "dsearch · Web Captures"),
            title: title,
            subtitle: snip || (url || "Saved in dsearch"),
            glyph: isConv ? "message-square" : "globe",
            badge: isConv ? (kind === "answer" ? "Answer" : "Chat") : "Web",
            hits: [],
            score: 8000 + score,
            copyPath: url || id,
            copySnippet: snip || title,
            preview: { type: "dsearch", kind: kind, id: id, path: p, title: title, snippet: snip },
            actions: [
                url
                    ? { label: "Open URL in Browser", run: () => ctx.openUrl(url) }
                    : { label: "Open in dsearch Web UI", run: () => ctx.execDetached([ctx.dsearchBin, "--frontend", targetFlag, id]) },
                { label: "Copy URL / ID", run: () => { ctx.execDetached(["wl-copy", "--", url || id]); ctx.notify("Copied"); } },
                { label: "Copy Snippet", run: () => { ctx.execDetached(["wl-copy", "--", snip || title]); ctx.notify("Copied snippet"); } }
            ]
        };
    }

    if (kind === "dir" || kind === "directory" || kind === "folder") return null;
    if (p.length > 1 && p.charAt(p.length - 1) === "/") return null;
    if (!p) return null;
    const slash = p.lastIndexOf("/");
    const name = String(cr.title || (slash >= 0 ? p.slice(slash + 1) : p));
    const dir = slash > 0 ? p.slice(0, slash) : "/";
    const m = ctx.helpers.scoreText(name, terms, false);
    const hh = m ? m.hits : [];
    const fmt = ctx.helpers.fileFormatInfo(name, false, p);
    const sub = snip ? (snip + " · " + ctx.tilde(dir)) : ctx.tilde(dir);
    const dsBoost = Math.min(550, Math.round(Math.log1p(Math.max(0, score)) * 120));
    const freq = ctx.frecencyBoost("file:" + p);
    const finalScore = (m ? (m.s * 2.2 + dsBoost) : (400 + dsBoost)) + freq;
    return {
        key: "file:" + p,
        section: sectionOverride || "dsearch · Files & Content",
        title: name,
        subtitle: sub,
        icon: fmt.icon,
        iconFb: fmt.iconFb,
        glyph: fmt.glyph,
        badge: kind === "image" ? "OCR" : "",
        hits: hh,
        score: finalScore,
        filePath: p,
        fileLine: 0,
        copyPath: p,
        copySnippet: snip || name,
        preview: { type: "dsearch", kind: kind, id: p, path: p, title: name, snippet: snip, isDir: false },
        actions: buildFileActions(p, dir, false, name, null, ctx)
    };
}

function fileItemsFromCache(terms, limit, ctx) {
    const out = [];
    const seen = {};
    const helpers = ctx.helpers;
    const isAllowed = (fp) => helpers.isFilePathAllowed(fp, ctx.excludedExtensions, ctx.allowedExtensions);

    // Parse inline `type:<ext>`, `filetype:<ext>`, `ext:<ext>` filters
    const parsedFilters = helpers.parseSearchTypeFilters(terms);
    const typeFilters = parsedFilters.typeFilters;
    const textTerms = parsedFilters.textTerms;

    // 1. dsearch lexical/BM25/trigram results
    if (terms.length > 0 && ctx.dsearchActiveFilter === "" && ctx.dsearchResults.length > 0) {
        for (let i = 0; i < ctx.dsearchResults.length; i++) {
            const cr = ctx.dsearchResults[i];
            const idKey = String(cr.path || cr.title || i);
            if (seen[idKey]) continue;
            if (cr.path && !isAllowed(cr.path)) continue;
            seen[idKey] = true;
            const mapped = dsearchHitToItem(cr, textTerms.length > 0 ? textTerms : terms, "", ctx);
            if (mapped) out.push(mapped);
        }
    }

    // 2. Filename / path cache (deduplicated against dsearch hits; folders excluded).
    // Score lightweight candidates first and only materialize full item + action closures for top `limit`.
    const src = ctx.cachedFiles || [];
    const cands = [];
    for (let i = 0; i < src.length; i++) {
        const p = src[i];
        if (p.length > 1 && p.charAt(p.length - 1) === "/") continue;
        if (!isAllowed(p)) continue;
        if (seen[p]) continue;
        if (typeFilters.length > 0) {
            let matchedType = false;
            for (let f = 0; f < typeFilters.length; f++) {
                if (helpers.matchesTypeToken(p, typeFilters[f])) { matchedType = true; break; }
            }
            if (!matchedType) continue;
        }

        const slash = p.lastIndexOf("/");
        const name = p.slice(slash + 1) || p;

        const freq = ctx.frecencyBoost("file:" + p);
        let s = (1000 - i) + freq;
        let hh = [];
        if (textTerms.length > 0) {
            const m = helpers.scoreText(name, textTerms, false);
            if (m) {
                s = m.s * 2.2 + freq;
                hh = m.hits;
            } else {
                const lp = p.toLowerCase();
                let ok = true;
                for (let t = 0; t < textTerms.length; t++) if (lp.indexOf(textTerms[t]) < 0) { ok = false; break; }
                if (!ok) continue;
                s = 120 + freq;
            }
        }
        seen[p] = true;
        cands.push({ p: p, slash: slash, name: name, s: s, hh: hh });
        if (textTerms.length === 0 && (out.length + cands.length) >= limit) break;
    }

    if (terms.length > 0 && cands.length > 1) {
        cands.sort((a, b) => b.s - a.s);
    }
    const maxCands = terms.length > 0 ? Math.min(cands.length, limit) : Math.max(0, limit - out.length);
    for (let j = 0; j < maxCands; j++) {
        const c = cands[j];
        const dir = c.slash > 0 ? c.p.slice(0, c.slash) : "/";
        const fmt = helpers.fileFormatInfo(c.name, false, c.p);
        out.push({
            key: "file:" + c.p,
            section: "Files",
            title: c.name,
            subtitle: ctx.tilde(dir),
            icon: fmt.icon,
            iconFb: fmt.iconFb,
            glyph: fmt.glyph,
            badge: "",
            hits: c.hh,
            score: c.s,
            filePath: c.p,
            fileLine: 0,
            copyPath: c.p,
            copySnippet: c.name,
            preview: { type: "dsearch", kind: "file", id: c.p, path: c.p, title: c.name, snippet: "", isDir: false },
            actions: buildFileActions(c.p, dir, false, c.name, null, ctx)
        });
    }
    if (terms.length > 0) out.sort((a, b) => b.score - a.score);
    return out.slice(0, limit);
}
