import QtQuick
import Quickshell
import Quickshell.Io

// HTTP client for `dsearch serve` using XMLHttpRequest (zero per-keystroke subprocesses).
// Handles 120ms debounced `/api/launcher` queries with xhr.abort() and `/api/preview` lookups.
Item {
    id: provider

    readonly property string apiBase: "http://127.0.0.1:17891"
    readonly property string dsearchBin: "dsearch"
    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string dsearchStateDir: homeDir + "/.local/state/dsearch"
    readonly property string tokenPath: dsearchStateDir + "/dsearch-api-token"

    property string apiToken: ""
    property bool semanticSearchEnabled: false

    // Compact launcher search results from GET /api/launcher
    property var results: []
    property string activeQuery: ""
    property string activeFilter: ""
    property bool searching: false
    property string lastError: ""

    // Internal XHR handles & pending debounced parameters
    property var _searchXhr: null
    property var _previewXhr: null
    property string _pendingQuery: ""
    property string _pendingFilter: ""
    property int _pendingLimit: 14

    signal searchUpdated()

    FileView {
        id: tokenFile
        path: provider.tokenPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            provider.apiToken = String(text() || "").trim();
            provider.loadConfig();
        }
        onLoadFailed: provider.apiToken = ""
    }

    Timer {
        id: searchDebounce
        interval: 120
        repeat: false
        onTriggered: provider._executeSearch()
    }

    function _makeXhr(method, path, timeoutMs) {
        const xhr = new XMLHttpRequest();
        xhr.open(method, apiBase + path);
        if (timeoutMs !== 0) xhr.timeout = timeoutMs > 0 ? timeoutMs : 5000;
        if (apiToken.length > 0) {
            xhr.setRequestHeader("Authorization", "Bearer " + apiToken);
        }
        return xhr;
    }

    function loadConfig() {
        if (apiToken.length === 0) return;
        const xhr = _makeXhr("GET", "/api/settings");
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (xhr.status >= 200 && xhr.status < 300) {
                provider.lastError = "";
                try {
                    const parsed = JSON.parse(xhr.responseText);
                    provider.semanticSearchEnabled = !!(parsed.settings &&
                        parsed.settings.indexing &&
                        parsed.settings.indexing.embeddings_enabled);
                } catch (e) {
                    console.warn("dsearch provider: failed parsing /api/settings:", e);
                }
            }
        };
        xhr.send();
    }

    function abortSearch() {
        searchDebounce.stop();
        if (_searchXhr) {
            const old = _searchXhr;
            _searchXhr = null;
            try { old.abort(); } catch (e) {}
        }
        searching = false;
    }

    function abortPreview() {
        if (_previewXhr) {
            const old = _previewXhr;
            _previewXhr = null;
            try { old.abort(); } catch (e) {}
        }
    }

    function abortAll() {
        abortSearch();
        abortPreview();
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

        // Abort stale in-flight request immediately on every new keystroke.
        if (_searchXhr) {
            const old = _searchXhr;
            _searchXhr = null;
            try { old.abort(); } catch (e) {}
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

        // Default launcher typing stays on fast lexical/BM25 (`semantic=false`).
        const url = "/api/launcher?q=" + encodeURIComponent(combined)
                  + "&limit=" + encodeURIComponent(String(lim))
                  + "&semantic=false";

        const xhr = _makeXhr("GET", url);
        _searchXhr = xhr;
        xhr.onreadystatechange = function () {
            if (xhr !== provider._searchXhr) return;
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            provider._searchXhr = null;
            provider.searching = false;
            provider.activeQuery = q;
            provider.activeFilter = f;
            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    const parsed = JSON.parse(xhr.responseText);
                    provider.results = Array.isArray(parsed.results) ? parsed.results : [];
                    provider.lastError = "";
                } catch (e) {
                    provider.results = [];
                    provider.lastError = "dsearch returned invalid JSON";
                }
            } else if (xhr.status === 0) {
                provider.results = [];
                provider.lastError = "dsearch daemon offline (start dsearch-serve.service)";
            } else {
                provider.results = [];
                provider.lastError = "dsearch daemon error (HTTP " + xhr.status + ")";
            }
            provider.searchUpdated();
        };
        xhr.send();
    }

    function fetchPreview(item, callback) {
        abortPreview();
        if (!item) {
            if (callback) callback(null);
            return;
        }
        const kind = encodeURIComponent(String(item.kind || "file"));
        const id = encodeURIComponent(String(item.id || item.path || ""));
        const path = encodeURIComponent(String(item.path || ""));
        const xhr = _makeXhr("GET", "/api/preview?kind=" + kind + "&id=" + id + "&path=" + path);
        _previewXhr = xhr;
        xhr.onreadystatechange = function () {
            if (xhr !== provider._previewXhr) return;
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            provider._previewXhr = null;
            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    if (callback) callback(JSON.parse(xhr.responseText));
                    return;
                } catch (e) {}
            }
            if (callback) callback(null);
        };
        xhr.send();
    }

    Component.onDestruction: {
        abortSearch();
        abortPreview();
    }
}
