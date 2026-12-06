import QtQuick
import Quickshell
import Quickshell.Io
import "LauncherHelpers.js" as Helpers
import ".."

// Configurable !bangs loader (`data/bangs.json` + optional `~/.config/quickshell/bangs.json` overrides),
// math calculator evaluation, unit conversion, and `>` shell command helper.
Item {
    id: provider

    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string bundledBangsPath: Quickshell.shellPath("data/bangs.json")
    readonly property string userBangsPath: homeDir + "/.config/quickshell/bangs.json"

    property var bangConfig: []
    property var _bundledBangs: []
    property var _userBangs: []

    signal updated()

    function _isValidBang(b) {
        return !!b
            && /^[a-z0-9_-]+$/i.test(String(b.bang || ""))
            && ["cmd", "command", "sh", "shell", "url", "dsearch-rag", "dsearch-filter"].indexOf(b.type) >= 0;
    }

    function _rebuildBangs() {
        const merged = [];
        const indexByKey = {};
        const addAll = (list) => {
            if (!Array.isArray(list)) return;
            for (let i = 0; i < list.length; i++) {
                const b = list[i];
                if (!_isValidBang(b)) continue;
                const key = String(b.bang).toLowerCase();
                if (indexByKey[key] !== undefined) {
                    merged[indexByKey[key]] = b;
                } else {
                    indexByKey[key] = merged.length;
                    merged.push(b);
                }
            }
        };
        addAll(_bundledBangs);
        addAll(_userBangs);
        provider.bangConfig = merged;
        provider.updated();
    }

    FileView {
        id: bundledBangsFile
        path: provider.bundledBangsPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(String(text() || "[]"));
                provider._bundledBangs = Array.isArray(parsed) ? parsed.filter(provider._isValidBang) : [];
            } catch (e) {
                console.warn("bang provider: invalid data/bangs.json:", e);
                provider._bundledBangs = [];
            }
            provider._rebuildBangs();
        }
        onLoadFailed: {
            provider._bundledBangs = [];
            provider._rebuildBangs();
        }
    }

    FileView {
        id: userBangsFile
        path: provider.userBangsPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(String(text() || "[]"));
                provider._userBangs = Array.isArray(parsed) ? parsed.filter(provider._isValidBang) : [];
            } catch (e) {
                console.warn("bang provider: invalid user bangs.json; using defaults:", e);
                provider._userBangs = [];
            }
            provider._rebuildBangs();
        }
        onLoadFailed: {
            provider._userBangs = [];
            provider._rebuildBangs();
        }
    }

    function loadBangConfig() {
        bundledBangsFile.reload();
        userBangsFile.reload();
    }

    function findBang(name) {
        const key = String(name || "").toLowerCase();
        for (let i = 0; i < bangConfig.length; i++) {
            const b = bangConfig[i];
            if (String(b.bang || "").toLowerCase() === key) return b;
            const aliases = Array.isArray(b.aliases) ? b.aliases : [];
            if (aliases.some(alias => String(alias).toLowerCase() === key)) return b;
        }
        return null;
    }

    function currentBangType(rawQuery) {
        const match = /^!([a-z0-9_-]+)/i.exec(String(rawQuery || "").trim());
        const entry = match ? findBang(match[1]) : null;
        return entry ? entry.type : "";
    }

    function parseDsearchBang(rawQuery) {
        const trimmed = String(rawQuery || "").trim();
        const match = /^!([a-z0-9_-]+)(?:\s+(.*))?$/i.exec(trimmed);
        if (!match) return null;
        const bang = findBang(match[1]);
        if (!bang) return null;
        if (bang.type !== "dsearch-rag" && bang.type !== "dsearch-filter") return null;
        return { bang: bang, body: String(match[2] || "").trim() };
    }

    function isRagBangActive(rawQuery) {
        const b = parseDsearchBang(rawQuery);
        return !!b && b.bang.type === "dsearch-rag";
    }

    // ---- Calculator & Unit Conversion ----
    function calcEval(src) {
        return Helpers.calcEval(src);
    }

    function calcItem(q) {
        const body = q.charAt(0) === "=" ? q.slice(1).trim() : q;
        if (body.length === 0) return null;
        const forced = q.charAt(0) === "=";
        if (!forced && !/[-+*\/^%()×÷]/.test(body.replace(/^[-+]/, ""))) return null;
        if (!forced && /^[a-z ]+$/i.test(body)) return null;
        const v = Helpers.calcEval(body);
        if (isNaN(v)) return null;
        const txt = Helpers.fmtNum(v);
        const actions = [{
            label: "Copy Result",
            run: () => {
                Quickshell.execDetached(["wl-copy", txt]);
                Notify.status("Copied " + txt);
            }
        }];
        if (isFinite(v) && Math.round(v) === v && Math.abs(v) <= Number.MAX_SAFE_INTEGER) {
            const hex = (v < 0 ? "-" : "") + "0x" + Math.abs(v).toString(16).toUpperCase();
            actions.push({
                label: "Copy Hex (" + hex + ")",
                run: () => {
                    Quickshell.execDetached(["wl-copy", hex]);
                    Notify.status("Copied " + hex);
                }
            });
        }
        return {
            key: "calc",
            section: "Calculator",
            title: txt,
            subtitle: body + " =",
            glyph: "󰃬",
            badge: "Result",
            hits: [],
            actions: actions
        };
    }

    function baseItem(q) {
        const conv = Helpers.convertBase(q);
        if (!conv) return null;
        return {
            key: "base",
            section: "Base Conversion",
            title: conv.title,
            subtitle: conv.subtitle,
            glyph: "󰘧",
            badge: "Base",
            hits: [],
            actions: [
                {
                    label: "Copy Result (" + conv.resultText + ")",
                    run: () => {
                        Quickshell.execDetached(["wl-copy", conv.resultText]);
                        Notify.status("Copied " + conv.resultText);
                    }
                },
                {
                    label: "Copy Decimal (" + conv.dec + ")",
                    run: () => {
                        Quickshell.execDetached(["wl-copy", conv.dec]);
                        Notify.status("Copied " + conv.dec);
                    }
                },
                {
                    label: "Copy Hex (" + conv.hex + ")",
                    run: () => {
                        Quickshell.execDetached(["wl-copy", conv.hex]);
                        Notify.status("Copied " + conv.hex);
                    }
                },
                {
                    label: "Copy Binary (" + conv.bin + ")",
                    run: () => {
                        Quickshell.execDetached(["wl-copy", conv.bin]);
                        Notify.status("Copied " + conv.bin);
                    }
                },
                {
                    label: "Copy Octal (" + conv.oct + ")",
                    run: () => {
                        Quickshell.execDetached(["wl-copy", conv.oct]);
                        Notify.status("Copied " + conv.oct);
                    }
                }
            ]
        };
    }

    function unitItem(q) {
        const conv = Helpers.convertUnit(q);
        if (!conv) return null;
        return {
            key: "unit",
            section: "Conversion",
            title: conv.title,
            subtitle: "Unit conversion",
            glyph: "󰓡",
            badge: "Result",
            hits: [],
            actions: [{
                label: "Copy Result",
                run: () => {
                    Quickshell.execDetached(["wl-copy", conv.resultText]);
                    Notify.status("Copied " + conv.resultText);
                }
            }]
        };
    }

    // ---- `>` Shell Command Helper ----
    function spawnScoped(args) {
        if (!Array.isArray(args) || args.length === 0) return;
        const cmd = ["systemd-run", "--user", "--scope", "--slice=app.slice", "--collect", "--"];
        for (let i = 0; i < args.length; i++) cmd.push(String(args[i]));
        Quickshell.execDetached(cmd);
    }

    function runItem(q, terminalExecArgsFn) {
        const cmd = String(q || "").slice(1).trim();
        if (cmd.length === 0) return [];
        return [{
            key: "run",
            section: "Run",
            title: cmd,
            subtitle: "Run shell command",
            glyph: "󰆍",
            badge: "Command",
            hits: [],
            actions: [
                { label: "Run", run: () => provider.spawnScoped(["sh", "-c", cmd]) },
                {
                    label: "Run in Terminal",
                    run: () => provider.spawnScoped(terminalExecArgsFn(["sh", "-c", cmd + "; echo; printf 'Press Enter to close…'; read _"]))
                }
            ]
        }];
    }

    // ---- `!` Bangs Builder ----
    function bangItems(q, ctx) {
        const trimmed = String(q || "").trim();
        const match = /^!([a-z0-9_-]*)(?:\s+(.*))?$/i.exec(trimmed);
        if (!match) return [];
        const name = match[1].toLowerCase();
        const body = String(match[2] || "").trim();
        const dsearch = ctx.dsearch;

        if (!name) {
            const list = bangConfig.map(b => {
                const isCmd = b.type === "cmd" || b.type === "command";
                const isSh = b.type === "sh" || b.type === "shell";
                const isRag = b.type === "dsearch-rag";
                const isDsearch = b.type === "dsearch-filter";
                const sub = b.description || (isCmd ? ("Run: " + (b.cmd || "")) : ("Search " + (b.label || b.bang)));
                const boost = (ctx && typeof ctx.frecencyBoost === "function") ? ctx.frecencyBoost("bang:" + String(b.bang).toLowerCase()) : 0;
                return {
                    key: "bang-hint:" + b.bang,
                    section: "Available !bangs",
                    title: "!" + b.bang + (b.label ? " · " + b.label : ""),
                    subtitle: sub,
                    glyph: isRag ? "󰚩" : (isDsearch ? "󰍉" : ((isCmd || isSh) ? "󰆍" : "󰖟")),
                    badge: isRag ? "RAG" : (isDsearch ? "dsearch" : ((isCmd || isSh) ? "Command" : "Bang")),
                    hits: [],
                    score: boost,
                    actions: [{
                        label: "Use !" + b.bang,
                        keepOpen: true,
                        run: () => ctx.setSearchText("!" + b.bang + " ")
                    }]
                };
            });
            list.sort((a, b) => (b.score || 0) - (a.score || 0));
            return list;
        }

        const bang = findBang(name);
        if (!bang) {
            return [{
                key: "bang-unknown:" + name,
                section: "Bangs",
                title: "Unknown bang: !" + name,
                subtitle: "Edit ~/.config/quickshell/bangs.json or data/bangs.json to add it. Try !ask, !ocr, !web, !cal, !sh or !yt.",
                glyph: "󰋔",
                badge: "Help",
                hits: [],
                actions: [{ label: "Open launcher documentation", run: () => ctx.openUrl("file://" + Quickshell.shellPath("docs/LAUNCHER.md")) }]
            }];
        }

        if (bang.type === "dsearch-rag") {
            const items = [];
            if (!body) {
                items.push({
                    key: "bang-rag-hint",
                    section: "dsearch · Streamed RAG (!ask)",
                    title: "!ask <question>",
                    subtitle: "Stream a grounded local answer with clickable source citations in the preview pane",
                    glyph: "󰚩",
                    badge: "RAG",
                    hits: [],
                    preview: { kind: "rag", status: "idle", answer: "", sources: [], error: "" },
                    actions: [{ label: "Type a question", keepOpen: true, run: () => {} }]
                });
                return items;
            }
            const sameQ = dsearch.ragQuery === body;
            const status = sameQ ? dsearch.ragStatus : "idle";
            const answer = sameQ ? dsearch.ragAnswer : "";
            const sources = sameQ ? dsearch.ragSources : [];
            items.push({
                key: "bang-rag:" + body,
                section: "dsearch · Streamed RAG (!ask)",
                title: status === "streaming" || status === "retrieving" || status === "thinking"
                    ? ("Streaming answer for “" + body + "”…")
                    : (status === "ready" ? ("Answer ready: " + body) : ("Ask dsearch AI: " + body)),
                subtitle: answer ? answer.replace(/\s+/g, " ").slice(0, 110) : ("Press Enter to stream via " + ctx.answerModel),
                glyph: "󰚩",
                badge: status === "ready" ? "Ready" : "RAG",
                hits: [],
                copySnippet: answer || body,
                copyPath: body,
                preview: { kind: "rag", status: status, answer: answer, sources: sources, error: sameQ ? dsearch.ragError : "" },
                actions: [
                    { label: status === "streaming" ? "Stop Stream" : "Stream Answer", keepOpen: true, run: () => { if (dsearch.ragStreaming) dsearch.abortRag(); else ctx.requestAiAnswer(body); } },
                    { label: "Open in dsearch Web UI", run: () => Quickshell.execDetached([ctx.dsearchBin, "--frontend", "--ask", body]) },
                    { label: "Copy Answer", run: () => { Quickshell.execDetached(["wl-copy", answer || body]); Notify.status("Copied answer"); } }
                ]
            });
            for (let i = 0; i < sources.length; i++) {
                const s = sources[i];
                const sPath = String(s.path || s.url || "");
                const loc = s.page ? ("p." + s.page + " · ") : (s.line ? ("L" + s.line + " · ") : "");
                items.push({
                    key: "rag-src:" + i + ":" + sPath,
                    section: "Cited Sources",
                    title: "[" + (s.id || (i + 1)) + "] " + String(s.name || sPath || "Source"),
                    subtitle: loc + String(s.snippet || sPath),
                    glyph: s.url ? "󰖟" : "󰈦",
                    badge: s.page ? ("p." + s.page) : "Source",
                    hits: [],
                    filePath: s.path || "",
                    fileLine: Number(s.line) || 0,
                    copyPath: sPath,
                    copySnippet: String(s.snippet || ""),
                    preview: { kind: "rag", status: status, answer: answer, sources: sources, error: sameQ ? dsearch.ragError : "" },
                    actions: [
                        { label: "Open Source", run: () => ctx.openRagSource(s) },
                        { label: "Open in Neovim", run: () => { if (s.path) ctx.openInNeovim(s.path, Number(s.line) || 0); } },
                        { label: "Copy Source Path", run: () => { Quickshell.execDetached(["wl-copy", sPath]); Notify.status("Copied path"); } }
                    ]
                });
            }
            return items;
        }

        if (bang.type === "dsearch-filter") {
            const filter = String(bang.filter || "");
            const terms = body.toLowerCase().split(/\s+/).filter(t => t.length > 0);
            const items = [];
            if (dsearch.activeFilter === filter && dsearch.results.length > 0) {
                for (let i = 0; i < dsearch.results.length; i++) {
                    const mapped = ctx.dsearchHitToItem(dsearch.results[i], terms, "dsearch · " + (bang.label || name));
                    if (mapped) items.push(mapped);
                }
            }
            if (items.length === 0) {
                items.push({
                    key: "bang-ds-empty:" + name + ":" + body,
                    section: "dsearch · " + (bang.label || name),
                    title: dsearch.searching ? ("Searching " + (bang.label || name) + "…")
                        : (body ? ("No matches in " + (bang.label || name) + " for “" + body + "”")
                                : ("!" + name + " <query>")),
                    subtitle: bang.description || ("Filter: " + filter),
                    glyph: name === "cal" ? "󰃭" : (name === "web" ? "󰖟" : "󰋩"),
                    badge: bang.label || "dsearch",
                    hits: [],
                    actions: [{ label: "Open in dsearch Web UI", run: () => Quickshell.execDetached([ctx.dsearchBin, "--frontend"]) }]
                });
            }
            return items;
        }

        if (bang.type === "cmd" || bang.type === "command") {
            const rawCmd = String(bang.cmd || "").trim();
            if (!rawCmd) return [];
            const hasPlaceholder = rawCmd.indexOf("{query}") >= 0;
            if (hasPlaceholder && !body) {
                return [{
                    key: "bang-cmd-hint:" + name,
                    section: bang.label || name,
                    title: "!" + name + " <args>",
                    subtitle: bang.description || ("Runs: " + rawCmd),
                    glyph: "󰆍",
                    badge: "Command",
                    hits: [],
                    actions: [{ label: "Type arguments", keepOpen: true, run: () => {} }]
                }];
            }
            // The query is passed to the shell as a positional argument ("$1") and is never
            // spliced into the script text, so `!bang foo; rm -rf ~` cannot run extra commands.
            const script = hasPlaceholder ? rawCmd.replace(/\{query\}/g, () => '"$1"') : (body ? rawCmd + ' "$1"' : rawCmd);
            const quoted = "'" + body.replace(/'/g, "'\\''") + "'";
            const shownCmd = hasPlaceholder ? rawCmd.replace(/\{query\}/g, () => quoted) : (body ? rawCmd + " " + quoted : rawCmd);
            const label = bang.label || name;
            return [{
                key: "bang-cmd:" + name + ":" + shownCmd,
                section: label,
                title: label + (body && !hasPlaceholder ? " (" + body + ")" : ""),
                subtitle: "$ " + shownCmd,
                glyph: "󰆍",
                badge: "Command",
                hits: [],
                actions: [
                    { label: "Run " + label, confirm: !!bang.confirm, run: () => provider.spawnScoped(["sh", "-c", script, "_", body]) },
                    { label: "Run in Terminal", confirm: !!bang.confirm, run: () => provider.spawnScoped(ctx.terminalExecArgs(["sh", "-c", script + "; echo; printf 'Press Enter to close…'; read _", "_", body])) },
                    { label: "Copy Command", run: () => { Quickshell.execDetached(["wl-copy", shownCmd]); Notify.status("Copied command"); } }
                ]
            }];
        }

        if (bang.type === "sh" || bang.type === "shell") {
            if (!body) {
                return [{
                    key: "bang-sh-hint:" + name,
                    section: bang.label || "Shell Command",
                    title: "!" + name + " <command>",
                    subtitle: "Type a shell command to execute",
                    glyph: "󰆍",
                    badge: "Command",
                    hits: [],
                    actions: [{ label: "Type a command", keepOpen: true, run: () => {} }]
                }];
            }
            return [{
                key: "bang-sh:" + body,
                section: bang.label || "Shell Command",
                title: body,
                subtitle: "Run shell command",
                glyph: "󰆍",
                badge: "Command",
                hits: [],
                actions: [
                    { label: "Run", run: () => provider.spawnScoped(["sh", "-c", body]) },
                    { label: "Run in Terminal", run: () => provider.spawnScoped(ctx.terminalExecArgs(["sh", "-c", body + "; echo; printf 'Press Enter to close…'; read _"])) },
                    { label: "Copy Command", run: () => { Quickshell.execDetached(["wl-copy", body]); Notify.status("Copied command"); } }
                ]
            }];
        }

        if (bang.type === "url") {
            const emptyUrl = String(bang.emptyUrl || "").trim();
            if (!body) {
                return [{
                    key: "bang-url-hint:" + name,
                    section: bang.label || name,
                    title: emptyUrl ? ("Open " + (bang.label || name)) : ("!" + name + " <query>"),
                    subtitle: emptyUrl ? emptyUrl : "Type a search term after the bang",
                    glyph: "󰖟",
                    badge: bang.label || name,
                    hits: [],
                    actions: [emptyUrl ? { label: "Open " + (bang.label || name), run: () => ctx.openUrl(emptyUrl) } : { label: "Type a query", keepOpen: true, run: () => {} }]
                }];
            }
            const template = String(bang.template || "");
            const url = template.replace(/\{query\}/g, encodeURIComponent(body));
            return [{
                key: "bang-url:" + name + ":" + body,
                section: bang.label || name,
                title: "Search " + (bang.label || name) + " for “" + body + "”",
                subtitle: url,
                glyph: "󰖟",
                badge: bang.label || name,
                hits: [],
                actions: [{ label: "Search " + (bang.label || name), run: () => ctx.openUrl(url) }]
            }];
        }

        return [];
    }
}
