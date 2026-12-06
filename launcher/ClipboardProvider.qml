import QtQuick
import Quickshell
import Quickshell.Io
import "LauncherHelpers.js" as Helpers
import ".."

// Clipboard history provider backed by `cliphist` + `wl-copy` + `wtype`.
// Handles listing, preview decoding (text & binary images), pinned entries
// (stored in launcher state and surviving Clear History), incognito pause/resume
// via `cliphist.service`, refocus + terminal-aware paste, single-entry deletion,
// and full history wipe.
Item {
    id: provider

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    property var lines: []
    property bool paused: false
    property bool pauseBusy: false

    signal updated()
    signal cleared()

    Component {
        id: capComp
        Process {
            id: cap
            property var cb: null
            property string outText: ""
            property string errText: ""
            property int exitCodeVal: 0
            property bool outDone: false
            property bool exitedDone: false
            property bool cbFired: false

            function maybeFinish() {
                if (cbFired || !exitedDone || !outDone) return;
                cbFired = true;
                if (cap.cb) cap.cb(outText, exitCodeVal, errText);
                cap.destroy(500);
            }

            property Timer finishFallbackTimer: Timer {
                id: finishFallback
                interval: 250
                repeat: false
                onTriggered: {
                    cap.outDone = true;
                    cap.maybeFinish();
                }
            }

            stdout: StdioCollector {
                onStreamFinished: {
                    cap.outText = text;
                    cap.outDone = true;
                    cap.maybeFinish();
                }
            }
            stderr: StdioCollector {
                onStreamFinished: {
                    cap.errText = text;
                    if (text && text.trim().length > 0) {
                        console.warn("clipboard provider stderr:", text.trim());
                    }
                }
            }
            onExited: (code) => {
                cap.exitCodeVal = code;
                cap.exitedDone = true;
                cap.maybeFinish();
                if (!cap.cbFired) finishFallback.start();
            }
        }
    }

    function _runCapture(cmd, cb) {
        return capComp.createObject(provider, { command: cmd, cb: cb, running: true });
    }

    function _sh(script, args) {
        Quickshell.execDetached(["sh", "-c", script, "_"].concat(args || []));
    }

    function refreshPausedState() {
        _runCapture(["systemctl", "--user", "is-active", "cliphist.service"], function (t, code) {
            const state = String(t || "").trim();
            const nextPaused = (code !== 0 || state !== "active");
            if (provider.paused !== nextPaused) {
                provider.paused = nextPaused;
                provider.updated();
            }
        });
    }

    function togglePaused() {
        if (provider.pauseBusy) return;
        provider.pauseBusy = true;
        const nextPaused = !provider.paused;
        const action = nextPaused ? "stop" : "start";
        _runCapture(["systemctl", "--user", action, "cliphist.service"], function (_t, code) {
            provider.pauseBusy = false;
            if (code === 0) {
                provider.paused = nextPaused;
                Notify.status(nextPaused ? "Clipboard recording paused (Incognito)" : "Clipboard recording resumed");
            } else {
                Notify.status("Failed to " + action + " cliphist.service");
                provider.refreshPausedState();
            }
            provider.updated();
        });
    }

    function refresh() {
        refreshPausedState();
        _runCapture(["cliphist", "list"], function (t) {
            provider.lines = String(t || "").split("\n").filter(l => l.length > 0).slice(0, 600);
            provider.updated();
        });
    }

    function copyEntry(id) {
        _sh("cliphist decode \"$1\" | wl-copy", [String(id || "")]);
        Notify.status("Copied clipboard entry");
    }

    function copyPinned(pin) {
        if (!pin) return;
        if (pin.isImage && pin.imagePath) {
            _sh("[ -f \"$1\" ] && wl-copy < \"$1\"", [String(pin.imagePath)]);
        } else {
            _sh("printf '%s' \"$1\" | wl-copy --type 'text/plain;charset=utf-8'", [String(pin.text || "")]);
        }
        Notify.status("Copied pinned clip");
    }

    function _focusAndPasteScript(isTerm) {
        const keySeq = isTerm ? "wtype -M ctrl -M shift v -m shift -m ctrl" : "wtype -M ctrl v -m ctrl";
        return "if [ -n \"$2\" ]; then " +
               "  hyprctl dispatch focuswindow \"address:$2\" >/dev/null 2>&1 || " +
               "  hyprctl eval \"hl.dispatch(hl.dsp.focus({ window = 'address:$2' }))\" >/dev/null 2>&1 || true; " +
               "fi; sleep 0.24; " + keySeq;
    }

    function pasteEntry(id, targetAddress, targetClass) {
        const addr = String(targetAddress || "").replace(/[^0-9a-fxA-FX]/g, "");
        const isTerm = Helpers.isTerminalClass(targetClass);
        _sh(
            "cliphist decode \"$1\" | wl-copy; " + _focusAndPasteScript(isTerm),
            [String(id || ""), addr]
        );
    }

    function pastePinned(pin, targetAddress, targetClass) {
        if (!pin) return;
        const addr = String(targetAddress || "").replace(/[^0-9a-fxA-FX]/g, "");
        const isTerm = Helpers.isTerminalClass(targetClass);
        if (pin.isImage && pin.imagePath) {
            _sh(
                "[ -f \"$1\" ] && wl-copy < \"$1\"; " + _focusAndPasteScript(isTerm),
                [String(pin.imagePath), addr]
            );
        } else {
            _sh(
                "printf '%s' \"$1\" | wl-copy --type 'text/plain;charset=utf-8'; " + _focusAndPasteScript(isTerm),
                [String(pin.text || ""), addr]
            );
        }
    }

    function captureForPin(entryInfo, stateDir, callback) {
        if (!entryInfo || !callback) return;
        const id = String(entryInfo.id || "");
        const title = String(entryInfo.title || "");
        const pinId = "pin-" + Date.now() + "-" + id;
        if (entryInfo.isImage) {
            const destDir = String(stateDir || "") + "/pinned-clips";
            const destPath = destDir + "/" + pinId + ".img";
            _runCapture([
                "sh", "-c",
                "mkdir -p \"$1\" && cliphist decode \"$2\" > \"$3\" && [ -s \"$3\" ] && printf '%s' \"$3\"",
                "_", destDir, id, destPath
            ], function (t, code) {
                const saved = String(t || "").trim();
                if (code === 0 && saved.length > 0) {
                    callback({
                        id: pinId,
                        title: title,
                        isImage: true,
                        imagePath: saved,
                        meta: entryInfo.meta || [],
                        pinnedAt: Date.now()
                    });
                } else {
                    Notify.status("Failed to pin image clip");
                }
            });
        } else {
            _runCapture(["cliphist", "decode", id], function (t, code) {
                if (code === 0) {
                    const body = String(t || "");
                    callback({
                        id: pinId,
                        title: title,
                        text: body,
                        isImage: false,
                        pinnedAt: Date.now()
                    });
                } else {
                    Notify.status("Failed to pin clipboard entry");
                }
            });
        }
    }

    function deleteEntry(rawLine) {
        if (!rawLine) return;
        provider.lines = provider.lines.filter(l => l !== rawLine);
        provider.updated();
        _runCapture(["sh", "-c", "printf '%s\\n' \"$1\" | cliphist delete", "_", rawLine], function () {
            provider.refresh();
        });
    }

    function wipe() {
        provider.lines = [];
        provider.cleared();
        provider.updated();
        _runCapture(["sh", "-c", "cliphist wipe; wl-copy --clear; rm -rf \"${XDG_RUNTIME_DIR:-/tmp}/qs-launcher\""], function () {
            provider.lines = [];
            provider.refresh();
        });
    }

    function fetchPreview(pv, itemKey, callback) {
        if (!pv || !callback) return;
        if (pv.pinnedItem) {
            const p = pv.pinnedItem;
            if (p.isImage && p.imagePath) {
                const m = Array.isArray(p.meta) ? p.meta : [];
                callback({
                    kind: "image",
                    key: itemKey,
                    source: "file://" + String(p.imagePath),
                    meta: [
                        ["Type", "Pinned Image"],
                        ["Format", m[1] ? String(m[1]).toUpperCase() : ""],
                        ["Dimensions", m[2] ? String(m[2]) : ""],
                        ["Size", m[0] ? String(m[0]) : ""]
                    ]
                });
            } else {
                const body = String(p.text || "").slice(0, 8000);
                callback({
                    kind: "text",
                    key: itemKey,
                    text: body,
                    meta: [
                        ["Type", "Pinned Text"],
                        ["Characters", String(String(p.text || "").length)],
                        ["Lines", String(body.split("\n").length)]
                    ]
                });
            }
            return;
        }
        if (pv.image) {
            const m = pv.meta;
            _runCapture([
                "sh", "-c",
                "d=\"${XDG_RUNTIME_DIR:-/tmp}/qs-launcher\"; mkdir -p \"$d\"; f=\"$d/clip-$1.img\"; [ -f \"$f\" ] || cliphist decode \"$1\" > \"$f\"; echo \"$f\"",
                "_", String(pv.id || "")
            ], function (t) {
                callback({
                    kind: "image",
                    key: itemKey,
                    source: "file://" + String(t || "").trim(),
                    meta: [
                        ["Type", "Image"],
                        ["Format", m ? m[2].toUpperCase() : ""],
                        ["Dimensions", m ? m[3] : ""],
                        ["Size", m ? m[1] : ""]
                    ]
                });
            });
        } else {
            _runCapture(["sh", "-c", "cliphist decode \"$1\" | head -c 8000", "_", String(pv.id || "")], function (t) {
                const body = String(t || "");
                callback({
                    kind: "text",
                    key: itemKey,
                    text: body,
                    meta: [
                        ["Type", "Text"],
                        ["Characters", String(pv.len)],
                        ["Lines", String(body.split("\n").length)]
                    ]
                });
            });
        }
    }

    function buildItems(terms, opts) {
        const o = (opts && typeof opts === "object") ? opts : ({});
        const openUrlFn = o.openUrl || null;
        const onDeleteFn = o.onDelete || null;
        const onWipeFn = o.onWipe || null;
        const onTogglePinFn = o.onTogglePin || null;
        const getPasteTargetFn = o.getPasteTarget || (() => ({ address: "", className: "" }));
        const pinnedClips = Array.isArray(o.pinnedClips) ? o.pinnedClips : [];

        const out = [];
        const pinnedTitleSet = {};

        // 1. Pinned clipboard entries (always at top, survive Clear History)
        for (let i = 0; i < pinnedClips.length; i++) {
            const pin = pinnedClips[i];
            if (!pin) continue;
            const text = pin.isImage ? "" : String(pin.text || "");
            const title = String(pin.title || (pin.isImage ? "Pinned Image" : text.replace(/\s+/g, " ").trim()));
            pinnedTitleSet[title] = true;
            let hits = [];
            if (terms && terms.length > 0) {
                const m = Helpers.scoreText(title + (text ? (" " + text.slice(0, 200)) : ""), terms, false);
                if (!m) continue;
                const tm = Helpers.scoreText(title, terms, false);
                hits = tm ? tm.hits : [];
            }
            const swatchHex = pin.isImage ? "" : Helpers.detectColorHex(text);
            const clipUrl = (pin.isImage || swatchHex) ? "" : Helpers.detectUrl(text);
            const actions = [
                {
                    label: "Paste into Previous Window",
                    run: () => {
                        const tgt = getPasteTargetFn();
                        provider.pastePinned(pin, tgt.address, tgt.className);
                    }
                }
            ];
            if (clipUrl && openUrlFn) {
                actions.push({ label: "Open URL (Ctrl+↵)", run: () => openUrlFn(clipUrl) });
            }
            actions.push(
                { label: "Copy to Clipboard", run: () => provider.copyPinned(pin) },
                {
                    label: "Unpin Clip (Alt+P)",
                    keepOpen: true,
                    run: () => { if (onTogglePinFn) onTogglePinFn({ isPinnedClip: true, pinnedClipId: pin.id, imagePath: pin.imagePath || "" }); }
                }
            );
            out.push({
                key: "clip-pin:" + pin.id,
                isPinnedClip: true,
                pinnedClipId: pin.id,
                pinnedClipImagePath: pin.imagePath || "",
                pinned: true,
                section: "Pinned Clipboard",
                title: title,
                subtitle: swatchHex ? ("Color swatch · " + swatchHex) : (clipUrl ? "Paste (↵) · Open URL (Ctrl+↵)" : "Pinned · survives Clear History"),
                glyph: pin.isImage ? "󰋩" : (clipUrl ? "󰌷" : "󰐃"),
                swatchColor: swatchHex,
                badge: pin.isImage ? "Image" : (swatchHex ? swatchHex : (clipUrl ? "URL" : "Pinned")),
                hits: hits,
                copySnippet: text || title,
                preview: { type: "clip", pinnedItem: pin },
                actions: actions
            });
        }

        // 2. Regular cliphist history entries
        const src = provider.lines || [];
        for (let i = 0; i < src.length && out.length < 180; i++) {
            const line = src[i];
            const tab = line.indexOf("\t");
            const id = tab > 0 ? line.slice(0, tab) : "";
            const text = tab > 0 ? line.slice(tab + 1) : line;
            const img = /^\[\[ binary data (.+?) (png|jpe?g|webp|gif|bmp|tiff?) (\d+x\d+) \]\]$/i.exec(text);
            const title = img ? "Image · " + img[2].toUpperCase() + " " + img[3] + " · " + img[1] : text;
            if (pinnedTitleSet[title]) continue;
            let hits = [];
            if (terms && terms.length > 0) {
                const m = Helpers.scoreText(title, terms, false);
                if (!m) continue;
                hits = m.hits;
            }
            const swatchHex = img ? "" : Helpers.detectColorHex(text);
            const clipUrl = (img || swatchHex) ? "" : Helpers.detectUrl(text);
            const clipMeta = { id: id, title: title, isImage: !!img, meta: img ? [img[1], img[2], img[3]] : [] };
            const actions = [
                {
                    label: "Paste into Previous Window",
                    run: () => {
                        const tgt = getPasteTargetFn();
                        provider.pasteEntry(id, tgt.address, tgt.className);
                    }
                }
            ];
            if (clipUrl && openUrlFn) {
                actions.push({ label: "Open URL (Ctrl+↵)", run: () => openUrlFn(clipUrl) });
            }
            actions.push(
                { label: "Copy to Clipboard", run: () => provider.copyEntry(id) },
                {
                    label: "Pin Clip (Alt+P)",
                    keepOpen: true,
                    run: () => { if (onTogglePinFn) onTogglePinFn({ isPinnedClip: false, entry: clipMeta }); }
                },
                {
                    label: "Delete Entry (Del)",
                    keepOpen: true,
                    run: () => { if (onDeleteFn) onDeleteFn(line); else provider.deleteEntry(line); }
                },
                {
                    label: "Clear All History (Ctrl+D)",
                    confirm: true,
                    keepOpen: true,
                    run: () => { if (onWipeFn) onWipeFn(); else provider.wipe(); }
                }
            );
            out.push({
                key: "clip:" + id + ":" + i,
                rawLine: line,
                clipEntryMeta: clipMeta,
                isPinnedClip: false,
                pinned: false,
                section: "Clipboard History",
                title: title,
                subtitle: swatchHex ? ("Color swatch · " + swatchHex) : (clipUrl ? "Paste (↵) · Open URL (Ctrl+↵)" : ""),
                glyph: img ? "󰋩" : (clipUrl ? "󰌷" : "󰅌"),
                swatchColor: swatchHex,
                badge: img ? "Image" : (swatchHex ? swatchHex : (clipUrl ? "URL" : "")),
                hits: hits,
                copySnippet: text,
                preview: { type: "clip", id: id, image: !!img, meta: img ? img : null, len: text.length },
                actions: actions
            });
        }
        return out;
    }
}
