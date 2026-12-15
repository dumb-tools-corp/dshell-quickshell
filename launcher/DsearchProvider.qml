import QtQuick
import Quickshell
import Quickshell.Io
import "../popups/panels/DsearchConfig.js" as DsearchConfig

// CLI client for `dsearch` (`dsearch query` & `dsearch config show`) with
// 120ms debounce and immediate cancellation of stale searches on new keystrokes.
Item {
    id: provider

    readonly property string dsearchBin: "dsearch"

    property bool semanticSearchEnabled: false

    // Compact launcher search results mapped from `dsearch query` JSON
    property var results: []
    property string activeQuery: ""
    property string activeFilter: ""
    property bool searching: false
    property string lastError: ""

    property string _pendingQuery: ""
    property string _pendingFilter: ""
    property int _pendingLimit: 14
    property int _searchSeq: 0
    property int _inflightSeq: 0
    property string _inflightQuery: ""
    property string _inflightFilter: ""

    signal searchUpdated()

    Timer {
        id: searchDebounce
        interval: 120
        repeat: false
        onTriggered: provider._executeSearch()
    }

    Process {
        id: configProc
        command: [provider.dsearchBin, "config", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = String(text || "").trim();
                if (!raw) return;
                if (raw.charAt(0) === "{") {
                    try {
                        const parsed = JSON.parse(raw);
                        provider.semanticSearchEnabled = !!(parsed.settings &&
                            parsed.settings.indexing &&
                            parsed.settings.indexing.embeddings_enabled);
                        return;
                    } catch (e) {
                        console.warn("dsearch provider: failed parsing JSON config show:", e);
                    }
                }
                const toml = DsearchConfig.parseToml(raw);
                if (toml["indexing.embeddings_enabled"] !== undefined) {
                    provider.semanticSearchEnabled = !!toml["indexing.embeddings_enabled"];
                }
            }
        }
    }

    Process {
        id: searchProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (provider._inflightSeq !== provider._searchSeq) return;
                provider.searching = false;
                provider.activeQuery = provider._inflightQuery;
                provider.activeFilter = provider._inflightFilter;
                const raw = String(text || "").trim();
                if (!raw) {
                    provider.results = [];
                    provider.lastError = "";
                    provider.searchUpdated();
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    const arr = Array.isArray(parsed) ? parsed : (Array.isArray(parsed.results) ? parsed.results : []);
                    provider.results = arr.map(function (h) {
                        const isDir = !!h.isDir;
                        const src = String(h.source || "file");
                        const kind = isDir ? "dir" : (src === "image" ? "image" : "file");
                        return {
                            kind: kind,
                            id: String(h.path || h.id || ""),
                            title: String(h.name || h.title || h.path || ""),
                            path: String(h.path || ""),
                            snippet: String(h.snippet || ""),
                            score: Number(h.score) || 0,
                            page: h.page !== undefined ? h.page : null,
                            line: h.line !== undefined ? h.line : null,
                            preview: String(h.preview || ""),
                            mtime: h.mtime !== undefined ? h.mtime : null,
                            size: h.size !== undefined ? h.size : null,
                            isDir: isDir
                        };
                    });
                    provider.lastError = "";
                } catch (e) {
                    provider.results = [];
                    provider.lastError = "dsearch returned invalid JSON";
                }
                provider.searchUpdated();
            }
        }
        onExited: function (exitCode) {
            if (provider._inflightSeq !== provider._searchSeq) return;
            if (exitCode !== 0 && provider.searching) {
                provider.searching = false;
                provider.results = [];
                provider.lastError = "dsearch query failed (exit " + exitCode + ")";
                provider.searchUpdated();
            }
        }
    }

    function loadConfig() {
        if (!configProc.running) {
            configProc.running = true;
        }
    }

    function abortSearch() {
        searchDebounce.stop();
        _searchSeq++;
        if (searchProc.running) {
            searchProc.running = false;
        }
        searching = false;
    }

    function abortPreview() {}

    function abortAll() {
        abortSearch();
    }

    function clearSearch() {
        abortSearch();
        results = [];
        activeQuery = "";
        activeFilter = "";
        lastError = "";
        searchUpdated();
    }

    function scheduleSearch(rawQuery, filterPrefix, limit) {
        const q = String(rawQuery || "").trim();
        const f = String(filterPrefix || "").trim();
        const lim = limit || 14;

        _searchSeq++;
        if (searchProc.running) {
            searchProc.running = false;
        }

        if (q.length < 2 && f.length === 0) {
            searchDebounce.stop();
            searching = false;
            results = [];
            activeQuery = q;
            activeFilter = f;
            lastError = "";
            searchUpdated();
            return;
        }

        _pendingQuery = q;
        _pendingFilter = f;
        _pendingLimit = lim;
        searching = true;
        searchDebounce.restart();
    }

    function _executeSearch() {
        const q = _pendingQuery;
        const f = _pendingFilter;
        const lim = _pendingLimit;
        const combined = f.length > 0 ? (q.length > 0 ? (f + " " + q) : f) : q;
        if (combined.length === 0) {
            searching = false;
            results = [];
            searchUpdated();
            return;
        }

        _searchSeq++;
        _inflightSeq = _searchSeq;
        _inflightQuery = q;
        _inflightFilter = f;
        if (searchProc.running) {
            searchProc.running = false;
        }
        // Default launcher typing stays on fast lexical/BM25/trigram (`--no-semantic`).
        searchProc.command = [
            provider.dsearchBin,
            "query",
            combined,
            "--limit",
            String(lim),
            "--no-semantic"
        ];
        searchProc.running = true;
    }

    function fetchPreview(item, callback) {
        if (!callback) return;
        if (!item) {
            callback(null);
            return;
        }
        callback({
            kind: String(item.kind || "file"),
            path: String(item.path || ""),
            title: String(item.title || ""),
            excerpt: String(item.snippet || ""),
            size: item.size || 0,
            mtime: item.mtime || 0,
            isDir: !!item.isDir
        });
    }

    Component.onCompleted: loadConfig()
    Component.onDestruction: abortAll()
}
