import QtQuick
import Quickshell
import Quickshell.Io
import "LauncherHelpers.js" as Helpers
import ".."

// Emoji catalog (`data/emoji.json`) and user text snippets (`snippets.json`) provider.
// Uses FileView (zero subprocesses) with lazy emoji loading, live-reloaded snippets,
// `{clipboard}` expansion via `wl-paste -n`, and atomic create/delete persistence.
Item {
    id: provider

    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string emojiPath: Quickshell.shellPath("data/emoji.json")
    readonly property string snippetsPath: homeDir + "/.config/quickshell/snippets.json"

    property var emojiData: []
    property var snippets: []
    property bool _emojiRequested: false
    property string cachedClipboard: ""
    property bool _savePending: false
    property var _pendingList: null
    property string _pendingStatusMsg: ""
    readonly property bool saving: snippetSaveProc.running

    signal updated()

    Component {
        id: clipReadComp
        Process {
            id: proc
            property var cb: null
            property string outText: ""
            property bool outDone: false
            property bool exitedDone: false
            property bool fired: false

            function finish() {
                if (fired || !exitedDone || !outDone) return;
                fired = true;
                if (proc.cb) proc.cb(outText);
                proc.destroy(500);
            }

            property Timer fallbackTimerObj: Timer {
                id: fallbackTimer
                interval: 250
                repeat: false
                onTriggered: {
                    proc.outDone = true;
                    proc.finish();
                }
            }

            stdout: StdioCollector {
                onStreamFinished: {
                    proc.outText = text;
                    proc.outDone = true;
                    proc.finish();
                }
            }
            onExited: {
                proc.exitedDone = true;
                proc.finish();
                if (!proc.fired) fallbackTimer.start();
            }
        }
    }

    Process {
        id: snippetSaveProc
        property string statusMsg: ""
        command: [
            "python3", "-c",
            "import os, tempfile\n" +
            "target = os.environ['QS_SNIPPETS_PATH']\n" +
            "d = os.path.dirname(target)\n" +
            "os.makedirs(d, exist_ok=True)\n" +
            "fd, tmp = tempfile.mkstemp(prefix='.snippets.', suffix='.tmp', dir=d)\n" +
            "try:\n" +
            "    with os.fdopen(fd, 'w', encoding='utf-8') as f:\n" +
            "        f.write(os.environ['QS_SNIPPETS_JSON'])\n" +
            "    os.replace(tmp, target)\n" +
            "except Exception:\n" +
            "    try:\n" +
            "        os.unlink(tmp)\n" +
            "    except OSError:\n" +
            "        pass\n" +
            "    raise\n"
        ]
        onExited: (code) => {
            if (code === 0) {
                if (snippetSaveProc.statusMsg) Notify.status(snippetSaveProc.statusMsg);
            } else {
                Notify.status("Failed to save snippets.json");
            }
            if (provider._savePending && provider._pendingList) {
                const nextList = provider._pendingList;
                const nextMsg = provider._pendingStatusMsg;
                provider._savePending = false;
                provider._pendingList = null;
                provider._pendingStatusMsg = "";
                provider._persistSnippets(nextList, nextMsg);
            }
        }
    }

    FileView {
        id: emojiFile
        path: provider._emojiRequested ? provider.emojiPath : ""
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(String(text() || "[]"));
                provider.emojiData = Array.isArray(parsed) ? parsed : [];
            } catch (e) {
                console.warn("emoji provider: emoji.json:", e);
                provider.emojiData = [];
            }
            provider.updated();
        }
    }

    FileView {
        id: snippetsFile
        path: provider.snippetsPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            provider.snippets = provider._parseSnippets(String(text() || ""));
            provider.updated();
        }
        onLoadFailed: {
            provider.snippets = [];
            provider.updated();
        }
    }

    function _parseSnippets(raw) {
        const trimmed = String(raw || "").trim();
        if (!trimmed) return [];
        try {
            const parsed = JSON.parse(trimmed);
            const out = [];
            if (Array.isArray(parsed)) {
                for (let i = 0; i < parsed.length; i++) {
                    const item = parsed[i];
                    if (!item || typeof item !== "object") continue;
                    const body = String(item.body !== undefined ? item.body : (item.text !== undefined ? item.text : (item.content || "")));
                    if (!body) continue;
                    const title = String(item.title || item.name || item.trigger || item.keyword || ("Snippet " + (i + 1))).trim();
                    const trigger = String(item.trigger || item.keyword || item.abbr || "").trim();
                    const category = String(item.category || "Snippets").trim() || "Snippets";
                    const tags = Array.isArray(item.tags) ? item.tags.join(" ") : String(item.tags || "");
                    out.push({ id: String(item.id || ("s" + i)), title: title, trigger: trigger, body: body, category: category, tags: tags });
                }
            } else if (parsed && typeof parsed === "object") {
                const keys = Object.keys(parsed);
                for (let i = 0; i < keys.length; i++) {
                    const k = keys[i];
                    const v = parsed[k];
                    if (typeof v === "string" && v.length > 0) {
                        out.push({ id: k, title: k, trigger: k, body: v, category: "Snippets", tags: "" });
                    } else if (v && typeof v === "object") {
                        const body = String(v.body !== undefined ? v.body : (v.text !== undefined ? v.text : (v.content || "")));
                        if (!body) continue;
                        out.push({
                            id: k,
                            title: String(v.title || v.name || k),
                            trigger: String(v.trigger || v.keyword || k),
                            body: body,
                            category: String(v.category || "Snippets"),
                            tags: Array.isArray(v.tags) ? v.tags.join(" ") : String(v.tags || "")
                        });
                    }
                }
            }
            return out;
        } catch (e) {
            console.warn("snippet provider: invalid snippets.json:", e);
            return [];
        }
    }

    function _persistSnippets(list, statusMsg) {
        const clean = (list || []).map(s => ({
            id: String(s.id || ("snip-" + Date.now())),
            title: String(s.title || "Snippet"),
            trigger: String(s.trigger || ""),
            category: String(s.category || "Snippets"),
            body: String(s.body || ""),
            tags: String(s.tags || "")
        }));
        provider.snippets = clean;
        provider.updated();
        if (snippetSaveProc.running) {
            provider._savePending = true;
            provider._pendingList = clean;
            provider._pendingStatusMsg = statusMsg || "";
            return;
        }
        snippetSaveProc.statusMsg = statusMsg || "";
        snippetSaveProc.environment = ({
            QS_SNIPPETS_PATH: provider.snippetsPath,
            QS_SNIPPETS_JSON: JSON.stringify(clean, null, 2) + "\n"
        });
        snippetSaveProc.running = true;
    }

    function addSnippet(title, trigger, category, body) {
        const b = String(body || "");
        if (!b.trim().length) return false;
        const t = String(title || "").trim() || String(trigger || "").trim() || "Untitled Snippet";
        const entry = {
            id: "snip-" + Date.now() + "-" + Math.floor(Math.random() * 1000),
            title: t,
            trigger: String(trigger || "").trim(),
            category: String(category || "").trim() || "Snippets",
            body: b,
            tags: ""
        };
        const next = [entry].concat(provider.snippets || []);
        _persistSnippets(next, "Saved snippet: " + t);
        return true;
    }

    function deleteSnippet(snippetId) {
        const idStr = String(snippetId || "");
        if (!idStr) return;
        const cur = provider.snippets || [];
        let removedTitle = "";
        const next = [];
        for (let i = 0; i < cur.length; i++) {
            if (String(cur[i].id) === idStr) {
                removedTitle = cur[i].title || "snippet";
                continue;
            }
            next.push(cur[i]);
        }
        if (next.length === cur.length) return;
        _persistSnippets(next, "Deleted snippet: " + removedTitle);
    }

    function loadEmoji() {
        if (emojiData.length > 0) return;
        if (!_emojiRequested) _emojiRequested = true;
        else emojiFile.reload();
    }

    function loadSnippets() {
        snippetsFile.reload();
        refreshClipboardPreview();
    }

    function refreshClipboardPreview() {
        clipReadComp.createObject(provider, {
            command: ["wl-paste", "-n"],
            cb: function (txt) {
                const s = String(txt || "").slice(0, 4096);
                if (provider.cachedClipboard !== s) {
                    provider.cachedClipboard = s;
                    provider.updated();
                }
            },
            running: true
        });
    }

    function expandSnippet(rawBody, clipboardOverride) {
        const now = new Date();
        const pad = n => String(n).padStart(2, "0");
        const dateStr = now.getFullYear() + "-" + pad(now.getMonth() + 1) + "-" + pad(now.getDate());
        const timeStr = pad(now.getHours()) + ":" + pad(now.getMinutes());
        const dtStr = dateStr + " " + timeStr;
        const isoStr = now.toISOString();
        const clipVal = clipboardOverride !== undefined
            ? String(clipboardOverride)
            : (provider.cachedClipboard.length > 0 ? provider.cachedClipboard : "[clipboard]");
        return String(rawBody || "")
            .replace(/\{date\}/gi, dateStr)
            .replace(/\{time\}/gi, timeStr)
            .replace(/\{datetime\}/gi, dtStr)
            .replace(/\{iso\}/gi, isoStr)
            .replace(/\{clipboard\}/gi, () => clipVal);
    }

    function expandSnippetAsync(rawBody, callback) {
        const body = String(rawBody || "");
        if (!callback) return;
        if (!/\{clipboard\}/i.test(body)) {
            callback(expandSnippet(body, ""));
            return;
        }
        clipReadComp.createObject(provider, {
            command: ["wl-paste", "-n"],
            cb: function (txt) {
                const clip = String(txt || "");
                provider.cachedClipboard = clip.slice(0, 4096);
                callback(provider.expandSnippet(body, clip));
            },
            running: true
        });
    }

    function copyText(val, label) {
        const content = String(val || "");
        if (!content.length) return;
        Quickshell.execDetached(["wl-copy", content]);
        if (label) Notify.status("Copied " + label);
    }

    function emojiItems(terms, recentEmoji, bumpFn, pasteFn) {
        const out = [];
        const recent = Array.isArray(recentEmoji) ? recentEmoji : [];
        const data = provider.emojiData || [];
        const mk = (e, s, secOverride) => ({
            key: "emoji:" + e[0],
            section: secOverride || e[3],
            title: e[1],
            subtitle: e[3],
            glyph: e[0],
            isEmoji: true,
            badge: "",
            hits: [],
            score: s,
            actions: [
                {
                    label: "Insert into Previous App",
                    run: () => {
                        if (bumpFn) bumpFn(e[0]);
                        if (pasteFn) pasteFn(e[0]);
                    }
                },
                {
                    label: "Copy Emoji Only",
                    run: () => {
                        if (bumpFn) bumpFn(e[0]);
                        provider.copyText(e[0], "emoji");
                    }
                }
            ]
        });

        if (!terms || terms.length === 0) {
            const byGlyph = {};
            for (let i = 0; i < data.length; i++) byGlyph[data[i][0]] = data[i];
            const seenRecent = {};
            for (let i = 0; i < recent.length; i++) {
                const g = recent[i];
                if (seenRecent[g]) continue;
                const e = byGlyph[g];
                if (e) {
                    seenRecent[g] = true;
                    out.push(mk(e, 0, "Recent"));
                }
            }
            for (let i = 0; i < data.length; i++) {
                if (seenRecent[data[i][0]]) continue;
                out.push(mk(data[i], 0, ""));
            }
            return out;
        }

        for (let i = 0; i < data.length; i++) {
            const e = data[i];
            const m = Helpers.scoreText(e[1], terms, false);
            let s;
            if (m) {
                s = m.s;
            } else {
                const hay = (e[2] + " " + e[3]).toLowerCase();
                let ok = true;
                for (let t = 0; t < terms.length; t++) {
                    if (hay.indexOf(terms[t]) < 0) { ok = false; break; }
                }
                if (!ok) continue;
                s = 120;
            }
            const rec = recent.indexOf(e[0]);
            if (rec >= 0) s += 60 - rec;
            out.push(mk(e, s, ""));
        }
        out.sort((a, b) => b.score - a.score);
        return out.slice(0, 300);
    }

    function snippetItems(terms, pasteFn, limit) {
        const src = provider.snippets || [];
        const maxItems = limit || 100;
        const out = [];
        for (let i = 0; i < src.length; i++) {
            const s = src[i];
            let score = 500 - i;
            let hits = [];
            if (terms && terms.length > 0) {
                const m = Helpers.scoreText(s.title, terms, true);
                if (m) {
                    score = m.s;
                    hits = m.hits;
                } else {
                    const hay = (s.trigger + " " + s.category + " " + s.tags + " " + s.body).toLowerCase();
                    let ok = true;
                    for (let t = 0; t < terms.length; t++) {
                        if (hay.indexOf(terms[t]) < 0) { ok = false; break; }
                    }
                    if (!ok) continue;
                    score = 90;
                }
            }
            const rawBody = s.body;
            const snippetId = s.id;
            const previewText = provider.expandSnippet(rawBody);
            const oneLine = previewText.replace(/\s+/g, " ").trim();
            out.push({
                key: "snip:" + snippetId + ":" + s.title,
                snippetId: snippetId,
                section: s.category || "Snippets",
                title: s.title,
                subtitle: oneLine.slice(0, 120),
                glyph: "󰅍",
                badge: s.trigger || "Snippet",
                hits: hits,
                score: score,
                copySnippet: previewText,
                preview: {
                    type: "snippet",
                    title: s.title,
                    trigger: s.trigger,
                    category: s.category,
                    text: previewText
                },
                actions: [
                    {
                        label: "Insert into Previous App",
                        run: () => {
                            provider.expandSnippetAsync(rawBody, (expanded) => {
                                if (pasteFn) pasteFn(expanded);
                                else provider.copyText(expanded, "snippet");
                            });
                        }
                    },
                    {
                        label: "Copy Snippet",
                        run: () => {
                            provider.expandSnippetAsync(rawBody, (expanded) => {
                                provider.copyText(expanded, "snippet");
                            });
                        }
                    },
                    {
                        label: "Delete Snippet (Del)",
                        confirm: true,
                        keepOpen: true,
                        run: () => provider.deleteSnippet(snippetId)
                    }
                ]
            });
        }
        if (terms && terms.length > 0) out.sort((a, b) => b.score - a.score);
        return out.slice(0, maxItems);
    }
}
