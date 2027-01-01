import QtQuick
import Quickshell
import Quickshell.Io
import "LauncherHelpers.js" as Helpers
import ".."

// Clipboard history provider backed by `cliphist` + `wl-copy` + `wtype`.
// Handles listing, preview decoding (text & binary images), pinned entries
// (stored in launcher state and surviving Clear History), refocus + terminal-aware
// paste, single-entry deletion, and full history wipe.
Item {
    id: provider

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ""
    property var lines: []
    property var _activePreviewProc: null

    function _cancelPreviewProc() {
        if (provider._activePreviewProc) {
            try {
                provider._activePreviewProc.cb = null;
                provider._activePreviewProc.running = false;
                provider._activePreviewProc.destroy(100);
            } catch (e) {}
            provider._activePreviewProc = null;
        }
    }

    Component.onDestruction: _cancelPreviewProc()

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
                maxLifetimeTimer.stop();
                if (provider._activePreviewProc === cap) provider._activePreviewProc = null;
                if (cap.cb) cap.cb(outText, exitCodeVal, errText);
                cap.destroy(500);
            }

            property Timer maxLifetimeTimer: Timer {
                interval: 15000
                running: true
                repeat: false
                onTriggered: {
                    if (!cap.cbFired) {
                        cap.cb = null;
                        if (provider._activePreviewProc === cap) provider._activePreviewProc = null;
                        if (cap.running) cap.running = false;
                        cap.destroy(200);
                    }
                }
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

    function refresh() {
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

    function editEntry(id, ext) {
        const safeId = String(id || "").replace(/[^0-9a-zA-Z_-]/g, "");
        if (!safeId) return;
        const rawExt = String(ext || "png").toLowerCase().replace(/[^a-z0-9]/g, "") || "png";
        _sh(
            "if [ -n \"$XDG_RUNTIME_DIR\" ]; then d=\"$XDG_RUNTIME_DIR/qs-launcher\"; mkdir -p -m 700 -- \"$d\"; else d=$(mktemp -d); fi; " +
            "raw=\"$d/clip-edit-$1-raw.$2\"; out=\"$d/clip-edit-$1.png\"; " +
            "cliphist decode \"$1\" > \"$raw\" && [ -s \"$raw\" ] || exit 1; " +
            "if [ \"$2\" = \"png\" ]; then mv -f -- \"$raw\" \"$out\"; " +
            "elif command -v magick >/dev/null 2>&1; then magick \"$raw\"[0] \"PNG24:$out\" 2>/dev/null && rm -f -- \"$raw\" || mv -f -- \"$raw\" \"$out\"; " +
            "elif command -v convert >/dev/null 2>&1; then convert \"$raw\"[0] \"PNG24:$out\" 2>/dev/null && rm -f -- \"$raw\" || mv -f -- \"$raw\" \"$out\"; " +
            "else mv -f -- \"$raw\" \"$out\"; fi; " +
            "exec quickshell ipc call capture edit \"$out\"",
            [safeId, rawExt]
        );
    }

    function editPinned(pin) {
        if (!pin || !pin.isImage || !pin.imagePath) return;
        Quickshell.execDetached(["quickshell", "ipc", "call", "capture", "edit", String(pin.imagePath)]);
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
            const rawExt = (Array.isArray(entryInfo.meta) && entryInfo.meta[1]) ? String(entryInfo.meta[1]).toLowerCase().replace(/[^a-z0-9]/g, "") : "";
            const ext = rawExt.length > 0 ? rawExt : "png";
            const destPath = destDir + "/" + pinId + "." + ext;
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
        const tab = String(rawLine).indexOf("\t");
        const id = tab > 0 ? String(rawLine).slice(0, tab).replace(/[^0-9a-zA-Z_-]/g, "") : "";
        provider.lines = provider.lines.filter(l => l !== rawLine);
        provider.updated();
        _runCapture([
            "sh", "-c",
            "printf '%s\\n' \"$1\" | cliphist delete; " +
            "if [ -n \"$2\" ] && [ -n \"$XDG_RUNTIME_DIR\" ]; then rm -f -- \"$XDG_RUNTIME_DIR/qs-launcher/clip-$2\".* 2>/dev/null || true; fi",
            "_", rawLine, id
        ], function () {
            provider.refresh();
        });
    }

    function wipe() {
        provider.lines = [];
        provider.cleared();
        provider.updated();
        _runCapture([
            "sh", "-c",
            "cliphist wipe; wl-copy --clear; if [ -n \"$XDG_RUNTIME_DIR\" ]; then rm -rf -- \"$XDG_RUNTIME_DIR/qs-launcher\"; fi"
        ], function () {
            provider.lines = [];
            provider.refresh();
        });
    }

    readonly property string _cacheAssetScript: Quickshell.shellPath("scripts/cache-asset.py")
    readonly property string _searchEngineAssetsDir: Quickshell.shellPath("assets/search-engines")

    function _bundledFaviconForDomain(domain) {
        const d = String(domain || "").toLowerCase().replace(/^www\./, "");
        if (!d) return "";
        const map = {
            "duckduckgo.com": "duckduckgo.svg",
            "google.com": "google.svg",
            "brave.com": "brave.svg",
            "search.brave.com": "brave.svg",
            "startpage.com": "startpage.svg",
            "kagi.com": "kagi.svg",
            "perplexity.ai": "perplexity.svg"
        };
        if (map[d]) return "file://" + provider._searchEngineAssetsDir + "/" + map[d];
        const keys = Object.keys(map);
        for (let i = 0; i < keys.length; i++) {
            if (d.endsWith("." + keys[i])) return "file://" + provider._searchEngineAssetsDir + "/" + map[keys[i]];
        }
        return "";
    }

    function _linkPreviewBase(url, key) {
        const domain = Helpers.linkDomain(url);
        const cleanUrl = String(url || "").trim();
        const isPublic = Helpers.isPublicWebHost(domain);
        return {
            kind: "link",
            key: key,
            url: cleanUrl,
            domain: domain,
            isPublicHost: isPublic,
            title: domain.length > 0 ? domain : cleanUrl,
            siteName: "",
            description: "",
            image: "",
            favicon: provider._bundledFaviconForDomain(domain),
            meta: [
                ["Type", "Link"],
                ["Domain", domain],
                ["URL", cleanUrl]
            ]
        };
    }

    function fetchLinkPreview(url, itemKey, callback) {
        const target = String(url || "").trim();
        if (!target) return;
        provider._cancelPreviewProc();
        const base = _linkPreviewBase(target, itemKey);
        callback(base);
        if (!base.isPublicHost) return;
        provider._activePreviewProc = _runCapture([
            "python3", provider._cacheAssetScript, "link-preview",
            "--url", target,
            "--assets-dir", provider._searchEngineAssetsDir
        ], function (t, code) {
            if (code !== 0) return;
            try {
                const parsed = JSON.parse(String(t || "{}"));
                if (!parsed || !parsed.ok) return;
                const meta = [
                    ["Type", "Link"],
                    ["Domain", base.domain]
                ];
                if (parsed.siteName && String(parsed.siteName).length > 0) meta.push(["Site", String(parsed.siteName)]);
                meta.push(["URL", target]);
                callback({
                    kind: "link",
                    key: itemKey,
                    url: target,
                    domain: base.domain,
                    title: String(parsed.title || parsed.siteName || base.domain || target),
                    siteName: String(parsed.siteName || ""),
                    description: String(parsed.description || ""),
                    image: String(parsed.imageUrl || ""),
                    favicon: String(parsed.faviconUrl || base.favicon || ""),
                    meta: meta
                });
            } catch (e) {}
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
                const url = String(pv.url || Helpers.detectUrl(p.text || "") || "").trim();
                if (url.length > 0) {
                    fetchLinkPreview(url, itemKey, callback);
                    return;
                }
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
            const safeId = String(pv.id || "").replace(/[^0-9a-zA-Z_-]/g, "");
            if (!safeId) return;
            const rawExt = (m && m[2]) ? String(m[2]).toLowerCase().replace(/[^a-z0-9]/g, "") : "";
            const ext = rawExt.length > 0 ? rawExt : "png";
            provider._cancelPreviewProc();
            provider._activePreviewProc = _runCapture([
                "sh", "-c",
                "if [ -n \"$XDG_RUNTIME_DIR\" ]; then d=\"$XDG_RUNTIME_DIR/qs-launcher\"; mkdir -p -m 700 -- \"$d\"; else d=$(mktemp -d); fi; " +
                "f=\"$d/clip-$1.$2\"; " +
                "if [ ! -s \"$f\" ]; then tmp=$(mktemp \"$d/.clip.XXXXXX\") && cliphist decode \"$1\" > \"$tmp\" && mv -f -- \"$tmp\" \"$f\" || rm -f -- \"$tmp\"; fi; " +
                "case \"$2\" in webp|avif|tif|tiff) p=\"$d/clip-$1.preview.png\"; if [ ! -s \"$p\" ]; then " +
                "(command -v magick >/dev/null 2>&1 && magick \"$f\"[0] -thumbnail '640x520>' \"$p\" 2>/dev/null) || " +
                "(command -v convert >/dev/null 2>&1 && convert \"$f\"[0] -thumbnail '640x520>' \"$p\" 2>/dev/null) || " +
                "(command -v ffmpeg >/dev/null 2>&1 && ffmpeg -y -v error -i \"$f\" -frames:v 1 \"$p\" 2>/dev/null) || true; fi; " +
                "[ -s \"$p\" ] && echo \"$p\" || echo \"$f\" ;; *) echo \"$f\" ;; esac",
                "_", safeId, ext
            ], function (t) {
                const pathOut = String(t || "").trim();
                if (!pathOut) return;
                callback({
                    kind: "image",
                    key: itemKey,
                    source: "file://" + pathOut,
                    meta: [
                        ["Type", "Image"],
                        ["Format", m ? m[2].toUpperCase() : ""],
                        ["Dimensions", m ? m[3] : ""],
                        ["Size", m ? m[1] : ""]
                    ]
                });
            });
        } else {
            const url = String(pv.url || "").trim();
            if (url.length > 0) {
                fetchLinkPreview(url, itemKey, callback);
                return;
            }
            provider._cancelPreviewProc();
            provider._activePreviewProc = _runCapture(["sh", "-c", "cliphist decode \"$1\" | head -c 8000", "_", String(pv.id || "")], function (t) {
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
                { label: "Copy to Clipboard", run: () => provider.copyPinned(pin) }
            );
            if (pin.isImage && pin.imagePath) {
                actions.push({ label: "Edit Image", run: () => provider.editPinned(pin) });
            }
            actions.push(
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
                glyph: pin.isImage ? "image" : (clipUrl ? "link" : "pin"),
                swatchColor: swatchHex,
                badge: pin.isImage ? "Image" : (swatchHex ? swatchHex : (clipUrl ? "URL" : "Pinned")),
                hits: hits,
                copySnippet: text || title,
                preview: { type: "clip", pinnedItem: pin, url: clipUrl },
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
                { label: "Copy to Clipboard", run: () => provider.copyEntry(id) }
            );
            if (img) {
                actions.push({ label: "Edit Image", run: () => provider.editEntry(id, img[2]) });
            }
            actions.push(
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
                section: "Clipboard",
                title: title,
                subtitle: swatchHex ? ("Color swatch · " + swatchHex) : (clipUrl ? "Paste (↵) · Open URL (Ctrl+↵)" : ""),
                glyph: img ? "image" : (clipUrl ? "link" : "clipboard-list"),
                swatchColor: swatchHex,
                badge: img ? "Image" : (swatchHex ? swatchHex : (clipUrl ? "URL" : "")),
                hits: hits,
                copySnippet: text,
                preview: { type: "clip", id: id, image: !!img, meta: img ? img : null, len: text.length, url: clipUrl },
                actions: actions
            });
        }
        return out;
    }
}
