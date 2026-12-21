import QtQuick
import "LauncherHelpers.js" as Helpers
import ".."

// Fast cached async preview loader for files, rich documents (PDF/Office/notes via rawstroke),
// dsearch web/conversation/calendar results, and clipboard entries.
// Uses a 64-entry in-memory LRU cache (0 ms hits) + dctl persistent disk cache + adjacent prefetching.
Item {
    id: ctrl

    property bool showPreview: false
    property var currentItem: null
    property var results: []
    property int currentIndex: -1
    property var runCaptureFn: null
    property var dsearch: null
    property var clipboardProvider: null

    property var previewData: ({ kind: "none", key: "" })
    property int previewSeq: 0

    onShowPreviewChanged: {
        if (ctrl.showPreview && ctrl.currentItem) ctrl.schedule();
    }
    onCurrentItemChanged: {
        if (ctrl.showPreview && ctrl.currentItem) ctrl.schedule();
    }
    Component.onCompleted: {
        if (ctrl.showPreview && ctrl.currentItem) ctrl.schedule();
    }

    // Bounded in-memory LRU preview cache (key -> previewData)
    property var _cache: ({})
    property var _cacheOrder: []
    property var _inflightKeys: ({})
    property var _activePreviewProc: null
    readonly property int _maxCacheEntries: 64

    function _cancelActivePreview() {
        if (ctrl._activePreviewProc) {
            try {
                ctrl._activePreviewProc.cb = null;
                ctrl._activePreviewProc.running = false;
                ctrl._activePreviewProc.destroy(100);
            } catch (e) {}
            ctrl._activePreviewProc = null;
        }
    }

    Component.onDestruction: _cancelActivePreview()

    function _cacheGet(key) {
        if (!key || !ctrl._cache || !ctrl._cache.hasOwnProperty(key)) return null;
        return ctrl._cache[key];
    }

    function _cachePut(key, data) {
        if (!key || !data || data.loading || data.kind === "none") return;
        const map = ctrl._cache || ({});
        const order = ctrl._cacheOrder || [];
        const existingIdx = order.indexOf(key);
        if (existingIdx >= 0) order.splice(existingIdx, 1);
        order.push(key);
        map[key] = data;
        while (order.length > ctrl._maxCacheEntries) {
            const oldest = order.shift();
            if (oldest !== undefined) delete map[oldest];
        }
        ctrl._cache = map;
        ctrl._cacheOrder = order;
    }

    Timer {
        id: previewDebounce
        interval: 20
        repeat: false
        onTriggered: ctrl.load()
    }

    Timer {
        id: prefetchTimer
        interval: 60
        repeat: false
        onTriggered: ctrl._prefetchAdjacent()
    }

    function schedule() {
        const it = ctrl.currentItem;
        if (ctrl.showPreview && it && it.preview) {
            const hit = ctrl._cacheGet(it.key);
            if (hit) {
                previewDebounce.stop();
                ctrl.previewSeq++;
                ctrl.previewData = hit;
                prefetchTimer.restart();
                return;
            }
        }
        previewDebounce.restart();
    }

    function clear() {
        previewDebounce.stop();
        prefetchTimer.stop();
        _cancelActivePreview();
        previewData = ({ kind: "none", key: "" });
    }

    function formatCompactDateTime(epochSeconds) {
        const sec = Number(epochSeconds);
        if (!isFinite(sec) || sec <= 0) return "";
        const d = new Date(sec * 1000);
        if (isNaN(d.getTime())) return "";
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        const h24 = d.getHours();
        const h12 = ((h24 + 11) % 12) + 1;
        const mins = d.getMinutes() < 10 ? ("0" + d.getMinutes()) : String(d.getMinutes());
        const ampm = h24 >= 12 ? "PM" : "AM";
        return months[d.getMonth()] + " " + d.getDate() + ", " + d.getFullYear()
            + " · " + h12 + ":" + mins + " " + ampm;
    }

    function _parseRichDocPayload(raw, itKey, fallbackSnippet, extraMeta) {
        try {
            const doc = JSON.parse(raw);
            if (!doc || doc.kind === "missing") return null;
            const meta = [
                ["Kind", String(doc.format || doc.kind || "Document")]
            ];
            if (doc.title && String(doc.title).length > 0) {
                meta.push(["Title", String(doc.title)]);
            }
            if (doc.isDir) {
                meta.push(["Items", String(doc.childCount || 0)]);
            } else {
                meta.push(["Size", String(doc.sizeText || "—")]);
            }
            if (doc.pageCount > 0) {
                const unit = (doc.format === "PPTX" || doc.format === "ODP") ? "Slides"
                    : ((doc.format === "XLSX" || doc.format === "ODS") ? "Sheets" : "Pages");
                meta.push([unit, String(doc.pageCount)]);
            }
            if (doc.mtime > 0) {
                meta.push(["Modified", ctrl.formatCompactDateTime(doc.mtime)]);
            }
            if (Array.isArray(extraMeta)) {
                for (let i = 0; i < extraMeta.length; i++) meta.push(extraMeta[i]);
            }

            const body = String(doc.excerpt || fallbackSnippet || "");
            if (doc.kind === "html") {
                return {
                    kind: "html",
                    isPage: true,
                    key: itKey,
                    source: (doc.thumbPath && doc.thumbPath.length > 0) ? ("file://" + doc.thumbPath) : "",
                    ocrText: body,
                    htmlSource: String(doc.source || fallbackSnippet || ""),
                    meta: meta
                };
            }
            if (doc.thumbPath && doc.thumbPath.length > 0) {
                return {
                    kind: "image",
                    isPage: doc.kind === "pdf" || doc.kind === "note",
                    key: itKey,
                    source: "file://" + doc.thumbPath,
                    ocrText: body,
                    meta: meta
                };
            }
            if (body.length > 0) {
                return {
                    kind: "text",
                    key: itKey,
                    text: body,
                    meta: meta
                };
            }
            return { kind: "info", key: itKey, meta: meta };
        } catch (e) {
            return null;
        }
    }

    function loadRichDocPreview(path, pageNum, itKey, fallbackSnippet, extraMeta, setFn) {
        if (!runCaptureFn) return;
        ctrl._cancelActivePreview();
        const pg = Math.max(1, Number(pageNum) || 1);
        const proc = runCaptureFn([Config.helperBin, "doc-preview", "file", String(path), "--page", String(pg), "--scale", "600"], function (raw) {
            if (ctrl._activePreviewProc === proc) ctrl._activePreviewProc = null;
            const parsed = ctrl._parseRichDocPayload(raw, itKey, fallbackSnippet, extraMeta);
            if (!parsed) return;
            ctrl._cachePut(itKey, parsed);
            setFn(parsed);
        });
        ctrl._activePreviewProc = proc;
    }

    function _prefetchAdjacent() {
        if (!ctrl.showPreview || !runCaptureFn) return;
        const list = Array.isArray(ctrl.results) ? ctrl.results : [];
        const idx = ctrl.currentIndex;
        if (idx < 0 || idx + 1 >= list.length) return;
        const nextIt = list[idx + 1];
        if (!nextIt || !nextIt.preview || nextIt.preview.type !== "dsearch") return;
        if (ctrl._cacheGet(nextIt.key) || ctrl._inflightKeys[nextIt.key]) return;
        const pv = nextIt.preview;
        const pvPath = String(pv.path || "");
        if (!pvPath || !pvPath.startsWith("/")) return;
        if (!pv.isDir && Helpers.isImageName(pvPath) && !Helpers.isTranscodedImageName(pvPath)) return;

        ctrl._inflightKeys[nextIt.key] = true;
        const pg = Math.max(1, Number(pv.page) || 1);
        const extra = pv.page ? [["Match", "Page " + pv.page]] : [];
        runCaptureFn([Config.helperBin, "doc-preview", "file", pvPath, "--page", String(pg), "--scale", "600"], function (raw) {
            delete ctrl._inflightKeys[nextIt.key];
            const parsed = ctrl._parseRichDocPayload(raw, nextIt.key, String(pv.snippet || ""), extra);
            if (parsed) ctrl._cachePut(nextIt.key, parsed);
        });
    }

    function load() {
        const it = ctrl.currentItem;
        if (!ctrl.showPreview || !it || !it.preview) return;
        if (previewData.key === it.key) return;

        const cached = ctrl._cacheGet(it.key);
        if (cached) {
            ctrl.previewData = cached;
            prefetchTimer.restart();
            return;
        }

        const pv = it.preview;
        const my = ++previewSeq;
        const set = (d) => {
            if (my === ctrl.previewSeq) {
                ctrl.previewData = d;
                if (!d.loading) prefetchTimer.restart();
            }
        };
        const setFinal = (d) => {
            ctrl._cachePut(it.key, d);
            set(d);
        };

        if (pv.type === "dsearch") {
            if (pv.kind === "calendar") {
                setFinal({
                    kind: "text",
                    key: it.key,
                    text: String(pv.title || "") + "\n\n" + String(pv.snippet || pv.path || ""),
                    meta: [["Kind", "Calendar Event"], ["When", String(pv.path || "")]]
                });
                return;
            }
            const immediateMeta = [
                ["Kind", String(pv.kind || "file")]
            ];
            const pvPath = String(pv.path || "");
            const isLocalPath = pvPath.startsWith("/");
            if (!pv.isDir && Helpers.isTranscodedImageName(pvPath)) {
                set({ kind: "image", loading: true, key: it.key, source: "", ocrText: String(pv.snippet || ""), meta: immediateMeta });
                loadRichDocPreview(pvPath, 1, it.key, String(pv.snippet || ""), [], set);
                return;
            } else if (!pv.isDir && Helpers.isImageName(pvPath)) {
                setFinal({ kind: "image", key: it.key, source: "file://" + pvPath, ocrText: String(pv.snippet || ""), meta: immediateMeta });
                if (isLocalPath) loadRichDocPreview(pvPath, 1, it.key, String(pv.snippet || ""), [], set);
                return;
            } else if (!pv.isDir && Helpers.isHtmlName(pvPath)) {
                set({ kind: "html", loading: true, key: it.key, source: "", ocrText: String(pv.snippet || "Rendering HTML preview…"), htmlSource: String(pv.snippet || ""), meta: immediateMeta });
                loadRichDocPreview(pvPath, 1, it.key, String(pv.snippet || ""), [], set);
                return;
            } else if (isLocalPath) {
                const extra = pv.page ? [["Match", "Page " + pv.page]] : [];
                set({ kind: "text", loading: true, key: it.key, text: String(pv.snippet || "Loading preview…"), meta: immediateMeta });
                loadRichDocPreview(pvPath, pv.page || 1, it.key, String(pv.snippet || ""), extra, set);
                return;
            } else {
                set({ kind: "text", loading: true, key: it.key, text: String(pv.snippet || "Loading preview…"), meta: immediateMeta });
            }
            if (!ctrl.dsearch) return;
            ctrl.dsearch.fetchPreview(pv, function (data) {
                if (!data) return;
                const resolvedPath = String(data.path || data.url || pv.path || "");
                if (!data.isDir && Helpers.isRichDocName(resolvedPath)) {
                    loadRichDocPreview(resolvedPath, pv.page || 1, it.key, String(data.excerpt || pv.snippet || ""), [], set);
                    return;
                }
                const meta = [["Kind", String(data.kind || pv.kind || "file")]];
                if (data.size) meta.push(["Size", Helpers.humanSize(Number(data.size))]);
                if (data.mtime || data.updated_at) {
                    meta.push(["Updated", ctrl.formatCompactDateTime(data.mtime || data.updated_at)]);
                }
                if (data.site_name) meta.push(["Site", String(data.site_name)]);
                if (data.author) meta.push(["Author", String(data.author)]);

                const ocrCombined = [data.caption_text ? ("[Caption] " + data.caption_text) : "", data.ocr_text || ""].filter(s => s.length > 0).join("\n\n");
                if (!data.isDir && Helpers.isTranscodedImageName(resolvedPath)) {
                    loadRichDocPreview(resolvedPath, 1, it.key, ocrCombined || String(pv.snippet || ""), [], set);
                } else if (!data.isDir && Helpers.isImageName(resolvedPath)) {
                    setFinal({ kind: "image", key: it.key, source: "file://" + resolvedPath, ocrText: ocrCombined || String(pv.snippet || ""), meta: meta });
                } else {
                    const body = String(data.excerpt || ocrCombined || pv.snippet || "");
                    setFinal({ kind: body.length > 0 ? "text" : "info", key: it.key, text: body, meta: meta });
                }
            });
        } else if (pv.type === "clip" && ctrl.clipboardProvider) {
            ctrl.clipboardProvider.fetchPreview(pv, it.key, setFinal);
        }
    }
}
