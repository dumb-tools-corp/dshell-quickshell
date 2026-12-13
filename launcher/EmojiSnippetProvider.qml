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

    property var emojiData: []
    property bool _emojiRequested: false
    property string cachedClipboard: ""
    property bool _savePending: false
    property var _pendingList: null
    property string _pendingStatusMsg: ""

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

    FileView {
        id: emojiFile
        path: provider._emojiRequested ? provider.emojiPath : ""
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(String(text() || "[]"));
                provider.emojiData = Array.isArray(parsed) ? parsed : [];
            } catch (e) {
                console.warn("emoji provider: failed parsing emoji.json:", e);
                provider.emojiData = [];
            }
            provider.updated();
        }
        onLoadFailed: {
            provider.emojiData = [];
            provider.updated();
        }
    }

    function copyText(txt, label) {
        const s = String(txt || "");
        if (!s.length) return;
        Quickshell.execDetached(["wl-copy", "--", s]);
        if (label) Notify.status("Copied " + label);
    }

    // Copies an emoji to the active Wayland clipboard while removing only the transient
    // matching entry from cliphist so emoji picker copies never pollute clipboard history.
    function copyEmojiSilent(txt, label) {
        const s = String(txt || "");
        if (!s.length) return;
        const script =
            "printf '%s' \"$1\" | wl-copy --type 'text/plain;charset=utf-8'; " +
            "sleep 0.18; " +
            "first=$(cliphist list 2>/dev/null | head -n 1); " +
            "tab=$(printf '\\t'); " +
            "if [ -n \"$first\" ] && [ \"${first#*\"$tab\"}\" = \"$1\" ]; then " +
            "  printf '%s\\n' \"$first\" | cliphist delete >/dev/null 2>&1 || true; " +
            "fi";
        Quickshell.execDetached(["sh", "-c", script, "_", s]);
        if (label) Notify.status("Copied " + label);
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
                        provider.copyEmojiSilent(e[0], "emoji");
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

}
