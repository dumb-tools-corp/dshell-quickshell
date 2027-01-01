import QtQuick
import Quickshell.Io
import ".."

// File index cache watcher + dsearch index / semantic / visual search orchestration.
Item {
    id: fp

    property string dsearchStateDir: ""
    property string fileCachePath: ""
    property string dsearchBin: "dsearch"
    property bool watchIndexRev: false
    property var dsearch: null
    property var runCaptureFn: null

    property var cachedFiles: []
    property double fileCacheTime: 0
    property bool _cacheRequested: false
    property bool fileIndexing: false
    property bool imageIndexing: false
    property bool semanticSetupRunning: false
    property string observedIndexRevision: ""
    readonly property bool busy: fileIndexing || imageIndexing || semanticSetupRunning

    signal updated()
    signal queryRefreshRequested()

    function _firstErrLine(errText, fallback) {
        const s = String(errText || "").trim();
        if (!s) return fallback;
        const ln = s.split("\n")[0].trim();
        return ln.length > 90 ? (ln.slice(0, 90) + "…") : ln;
    }

    // dsearch updates index.rev after every successful sync. Keep the local filename
    // cache coherent with the daemon (zero subprocesses via FileView).
    FileView {
        id: indexRevFile
        path: (fp._cacheRequested && fp.dsearchStateDir.length > 0) ? (fp.dsearchStateDir + "/index.rev") : ""
        watchChanges: fp.watchIndexRev
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const rev = String(text() || "").trim();
            if (!rev || rev === fp.observedIndexRevision) return;
            fp.observedIndexRevision = rev;
            fileCacheView.reload();
        }
    }

    FileView {
        id: fileCacheView
        path: fp._cacheRequested ? fp.fileCachePath : ""
        printErrors: false
        onLoaded: {
            fp.cachedFiles = String(text() || "").split("\n").filter(l => l.length > 0 && l.charAt(l.length - 1) !== "/");
            fp.fileCacheTime = Date.now();
            fp.queryRefreshRequested();
        }
    }

    function ensureFileCache() {
        const now = Date.now();
        if (fileCacheTime > 0 && (now - fileCacheTime) < 600000) return;
        if (!_cacheRequested) {
            _cacheRequested = true;
            return;
        }
        fileCacheView.reload();
    }

    function clearFileCache() {
        cachedFiles = [];
        fileCacheTime = 0;
        if (dsearch) dsearch.clearSearch();
    }

    function rebuildFileCache(force) {
        if (fileIndexing || !runCaptureFn) return;
        const now = Date.now();
        if (!force && cachedFiles.length > 0 && (now - fileCacheTime) < 600000) return;

        fileIndexing = true;
        runCaptureFn([dsearchBin, "index", "sync"], function (syncOut, exitCode, errText) {
            fp.fileIndexing = false;
            if (exitCode !== 0) {
                Notify.status("Reindex failed: " + fp._firstErrLine(errText, "dsearch unavailable"));
                return;
            }
            if (!fp._cacheRequested) fp._cacheRequested = true;
            else fileCacheView.reload();
            if (force) Notify.status("File index refreshed");
        });
    }

    function rebuildImageIndex() {
        if (imageIndexing || !runCaptureFn) return;
        imageIndexing = true;
        runCaptureFn([dsearchBin, "index", "sync-images"], function (_out, exitCode, errText) {
            fp.imageIndexing = false;
            if (exitCode !== 0) {
                Notify.status("Image index failed: " + fp._firstErrLine(errText, "dsearch unavailable"));
                return;
            }
            Notify.status("Image index refreshed");
            fp.queryRefreshRequested();
        });
    }

    function buildSemanticIndex() {
        if (semanticSetupRunning || !runCaptureFn) return;
        semanticSetupRunning = true;
        fileIndexing = true;
        const script = "\"$1\" config set indexing.embeddings_enabled true && \"$1\" index sync && \"$1\" index embed";
        runCaptureFn(["sh", "-c", script, "_", dsearchBin], function (_raw, exitCode, errText) {
            fp.semanticSetupRunning = false;
            fp.fileIndexing = false;
            if (exitCode !== 0) {
                Notify.status("Semantic index failed: " + fp._firstErrLine(errText, "dsearch unavailable"));
                return;
            }
            Notify.status("Semantic & visual index ready");
            if (fp.dsearch) fp.dsearch.loadConfig();
            if (!fp._cacheRequested) fp._cacheRequested = true;
            else fileCacheView.reload();
        });
    }

    function disableSemanticSearch() {
        if (!runCaptureFn) return;
        runCaptureFn([dsearchBin, "config", "set", "indexing.embeddings_enabled", "false"], function (_raw, exitCode, errText) {
            if (exitCode !== 0) {
                Notify.status("Failed to disable semantic search: " + fp._firstErrLine(errText, "dsearch unavailable"));
                return;
            }
            Notify.status("Semantic search disabled");
            if (fp.dsearch) fp.dsearch.loadConfig();
            fp.queryRefreshRequested();
        });
    }

    function startDsearchDaemon() {
        if (!runCaptureFn) return;
        runCaptureFn(["systemctl", "--user", "start", "dsearch-serve.service"], function (_out, exitCode, errText) {
            if (exitCode === 0) {
                Notify.status("Started dsearch-serve.service");
                if (fp.dsearch) fp.dsearch.loadConfig();
                fp.queryRefreshRequested();
            } else {
                Notify.status("Failed to start dsearch daemon: " + fp._firstErrLine(errText, "check systemd unit"));
            }
        });
    }

    function requestImageSearch(imagePath, currentQuery) {
        if (!dsearch || !dsearch.semanticSearchEnabled || !imagePath || !runCaptureFn) return;
        runCaptureFn([dsearchBin, "query", "--image", String(imagePath)], function (raw) {
            try {
                const parsed = JSON.parse(raw);
                fp.dsearch.results = Array.isArray(parsed)
                    ? parsed.map(h => ({ title: h.name, path: h.path, kind: h.source || "image", snippet: h.snippet || "", score: h.score || 0 }))
                    : [];
                fp.dsearch.activeQuery = String(currentQuery || "").trim();
                fp.dsearch.activeFilter = "";
                fp.updated();
            } catch (e) {
                console.warn("launcher: visual search returned invalid JSON:", e);
            }
        });
    }

    function dispatchDsearchForQuery(rawQuery, mode, bangCalc) {
        if (!dsearch) return;
        const q = String(rawQuery || "").trim();
        const bangInfo = bangCalc ? bangCalc.parseDsearchBang(q) : null;
        if (bangInfo) {
            if (bangInfo.bang.type === "dsearch-filter") {
                dsearch.scheduleSearch(bangInfo.body, String(bangInfo.bang.filter || ""), 20);
            }
            return;
        }

        if ((mode !== "files" && mode !== "all") || q.length < 2 || q.charAt(0) === "!" || q.charAt(0) === ">" || q.charAt(0) === "=") {
            dsearch.clearSearch();
            return;
        }
        ensureFileCache();
        dsearch.scheduleSearch(q, "", mode === "files" ? 24 : 12);
    }
}
