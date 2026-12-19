import QtQuick
import "LauncherHelpers.js" as Helpers
import ".."

// Debounced async preview loader for files, rich documents (PDF/Office/notes),
// dsearch web/conversation/calendar results, and clipboard entries.
Item {
    id: ctrl

    property bool showPreview: false
    property var currentItem: null
    property var runCaptureFn: null
    property var dsearch: null
    property var clipboardProvider: null

    property var previewData: ({ kind: "none", key: "" })
    property int previewSeq: 0

    Timer {
        id: previewDebounce
        interval: 90
        repeat: false
        onTriggered: ctrl.load()
    }

    function schedule() {
        previewDebounce.restart();
    }

    function clear() {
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

    function loadRichDocPreview(path, pageNum, itKey, fallbackSnippet, extraMeta, setFn) {
        if (!runCaptureFn) return;
        const pg = Math.max(1, Number(pageNum) || 1);
        runCaptureFn([Config.helperBin, "doc-preview", "file", String(path), "--page", String(pg), "--scale", "600"], function (raw) {
            try {
                const doc = JSON.parse(raw);
                if (!doc || doc.kind === "missing") return;
                const meta = [
                    ["Kind", String(doc.format || doc.kind || "Document")]
                ];
                if (doc.title && String(doc.title).length > 0) {
                    meta.push(["Title", String(doc.title)]);
                }
                meta.push(["Size", String(doc.sizeText || "—")]);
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
                    setFn({
                        kind: "html",
                        isPage: true,
                        key: itKey,
                        source: (doc.thumbPath && doc.thumbPath.length > 0) ? ("file://" + doc.thumbPath) : "",
                        ocrText: body,
                        htmlSource: String(doc.source || fallbackSnippet || ""),
                        meta: meta
                    });
                } else if (doc.thumbPath && doc.thumbPath.length > 0) {
                    setFn({
                        kind: "image",
                        isPage: doc.kind === "pdf" || doc.kind === "note",
                        key: itKey,
                        source: "file://" + doc.thumbPath,
                        ocrText: body,
                        meta: meta
                    });
                } else if (body.length > 0) {
                    setFn({
                        kind: "text",
                        key: itKey,
                        text: body,
                        meta: meta
                    });
                } else {
                    setFn({ kind: "info", key: itKey, meta: meta });
                }
            } catch (e) {}
        });
    }

    function load() {
        const it = ctrl.currentItem;
        if (!ctrl.showPreview || !it || !it.preview) return;
        if (previewData.key === it.key) return;
        const pv = it.preview;
        const my = ++previewSeq;
        const set = (d) => { if (my === ctrl.previewSeq) ctrl.previewData = d; };

        if (pv.type === "dsearch") {
            if (pv.kind === "calendar") {
                set({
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
            if (!pv.isDir && Helpers.isTranscodedImageName(pvPath)) {
                set({ kind: "image", key: it.key, source: "", ocrText: String(pv.snippet || ""), meta: immediateMeta });
                loadRichDocPreview(pvPath, 1, it.key, String(pv.snippet || ""), [], set);
                return;
            } else if (!pv.isDir && Helpers.isImageName(pvPath)) {
                set({ kind: "image", key: it.key, source: "file://" + pvPath, ocrText: String(pv.snippet || ""), meta: immediateMeta });
            } else if (!pv.isDir && Helpers.isHtmlName(pvPath)) {
                set({ kind: "html", loading: true, key: it.key, source: "", ocrText: String(pv.snippet || "Rendering HTML preview…"), htmlSource: String(pv.snippet || ""), meta: immediateMeta });
                loadRichDocPreview(pvPath, 1, it.key, String(pv.snippet || ""), [], set);
                return;
            } else if (!pv.isDir && Helpers.isRichDocName(pvPath)) {
                set({ kind: "text", key: it.key, text: String(pv.snippet || "Rendering document preview…"), meta: immediateMeta });
                loadRichDocPreview(pvPath, pv.page || 1, it.key, String(pv.snippet || ""), pv.page ? [["Match", "Page " + pv.page]] : [], set);
                return;
            } else {
                set({ kind: "text", key: it.key, text: String(pv.snippet || "Loading preview…"), meta: immediateMeta });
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
                    set({ kind: "image", key: it.key, source: "file://" + resolvedPath, ocrText: ocrCombined || String(pv.snippet || ""), meta: meta });
                } else {
                    const body = String(data.excerpt || ocrCombined || pv.snippet || "");
                    set({ kind: body.length > 0 ? "text" : "info", key: it.key, text: body, meta: meta });
                }
            });
        } else if (pv.type === "clip" && ctrl.clipboardProvider) {
            ctrl.clipboardProvider.fetchPreview(pv, it.key, set);
        }
    }
}
