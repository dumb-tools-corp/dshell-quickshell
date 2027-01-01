import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import ".."
import "DsearchConfig.js" as DsearchConfig

// Launcher & dsearch settings panel with a grouped hub and logically ordered sub-pages.
// Launcher options persist via Config (settings.json); dsearch options are mirrored from
// `dsearch config show` and saved via `dsearch config set` or `dctl dsearch-settings toml-set`.
ColumnLayout {
    id: root

    property bool showBack: true
    property bool embeddedInSettings: false
    property bool active: false
    property string page: ""          // "" = hub
    readonly property string subPageTitle: (page !== "" && pageMeta[page]) ? pageMeta[page].title : ""
    signal backClicked()

    property var activeEditor: null
    readonly property bool editingText: activeEditor !== null

    function setEditing(item, isEditing) {
        if (isEditing) root.activeEditor = item;
        else if (root.activeEditor === item) root.activeEditor = null;
    }

    // Directional page transition: identical to the Control Center view animation
    // (16px slide + 0.25 -> 1 fade, 195 ms OutCubic).
    property int pageDir: 1
    property real pageAnim: 1.0
    NumberAnimation {
        id: pageTransition
        target: root
        property: "pageAnim"
        from: 0.0
        to: 1.0
        duration: 195
        easing.type: Easing.OutCubic
    }

    readonly property var cliKeys: [
        "search.default_limit", "search.include_hidden", "indexing.embeddings_enabled",
        "indexing.pdf.enabled", "indexing.pdf.ocr_scanned_pages", "indexing.pdf.page_limit",
        "indexing.notes.enabled", "indexing.notes.ocr_pages", "indexing.notes.binary",
        "indexing.images.enabled", "indexing.images.ocr", "models.inference_threads",
        "resources.pause_on_battery", "resources.max_cpu_load_per_core", "resources.model_idle_timeout_seconds"
    ]

    readonly property var pageMeta: ({
        "":         { title: "Launcher",             glyph: "search",        subtitle: "" },
        launcher:   { title: "General",              glyph: "search",        subtitle: "LAUNCHER" },
        bangs:      { title: "Bangs (!)",            glyph: "zap",           subtitle: "LAUNCHER" },
        open:       { title: "Opening Files",        glyph: "external-link", subtitle: "LAUNCHER" },
        filters:    { title: "Result Filters",       glyph: "filter",        subtitle: "LAUNCHER" },
        folders:    { title: "Folders & Exclusions", glyph: "folder",        subtitle: "DSEARCH" },
        search:     { title: "Search & Watcher",     glyph: "file-search",   subtitle: "DSEARCH" },
        pdfnotes:   { title: "PDFs & Notes",         glyph: "file-text",     subtitle: "DSEARCH" },
        media:      { title: "Documents & Images",   glyph: "image",         subtitle: "DSEARCH" },
        models:     { title: "Models & Resources",   glyph: "cpu",           subtitle: "DSEARCH" }
    })

    property var dsearchValues: ({})
    property bool dsearchLoaded: false
    property string dsearchError: ""
    property var pendingWrites: []

    readonly property int bangCount: bangEditorPage.activeCount
    readonly property bool isDsearchPage: ["folders", "search", "pdfnotes", "media", "models"].indexOf(page) >= 0

    spacing: 12

    // Slide + fade the whole panel on hub <-> sub-page changes, keeping layout untouched.
    transform: Translate { x: Math.round((1.0 - root.pageAnim) * 16 * root.pageDir) }
    opacity: 0.25 + 0.75 * root.pageAnim

    function valueFor(key) { return root.dsearchValues[key]; }
    function boolVal(key) { return !!root.dsearchValues[key]; }
    function numVal(key, fallback) {
        const v = root.dsearchValues[key];
        return (v !== undefined && v !== null && !isNaN(Number(v))) ? Number(v) : fallback;
    }
    function strVal(key) {
        const v = root.dsearchValues[key];
        return v !== undefined && v !== null ? String(v) : "";
    }
    function listFor(key) { const v = root.dsearchValues[key]; return Array.isArray(v) ? v : []; }

    function searchHost() {
        const raw = String(Config.launcherSearchUrl || "https://duckduckgo.com/?q=");
        const m = raw.match(/^https?:\/\/([^/?#]+)/i);
        return m ? m[1].replace(/^www\./, "") : raw;
    }

    function editorSummary() {
        const cmd = String(Config.launcherEditorCmd || "nvim").trim().split(/\s+/)[0] || "nvim";
        return cmd + (Config.launcherEditorInTerminal ? " · in terminal" : "");
    }

    function filterSummary() {
        const ex = Array.isArray(Config.launcherExcludedExtensions) ? Config.launcherExcludedExtensions.length : 0;
        const al = Array.isArray(Config.launcherAllowedExtensions) ? Config.launcherAllowedExtensions.length : 0;
        if (al > 0) return ex + " hidden · " + al + " allowed";
        return ex > 0 ? (ex + " hidden · all others shown") : "No extension filters";
    }

    function reload() {
        if (!showProc.running) showProc.running = true;
    }

    function navigate(id) {
        if (id === root.page) return;
        root.activeEditor = null;
        root.pageDir = (id === "") ? -1 : 1;
        root.page = id;
        pageTransition.restart();
    }

    function goBack() {
        root.activeEditor = null;
        if (root.page !== "") root.navigate("");
        else root.backClicked();
    }

    function writeSetting(key, value) {
        const next = Object.assign({}, root.dsearchValues);
        next[key] = value;
        root.dsearchValues = next;
        const viaCli = root.cliKeys.indexOf(key) >= 0 && !Array.isArray(value);
        root.pendingWrites = root.pendingWrites.concat([{
            cmd: viaCli ? ["dsearch", "config", "set", key, String(value)]
                        : [Config.helperBin, "dsearch-settings", "toml-set", key, JSON.stringify(value)]
        }]);
        runNextWrite();
    }

    function addToList(key, text, normalize) {
        let t = String(text || "").trim();
        if (normalize === "ext") t = t.replace(/^[*.\s]+/, "").toLowerCase();
        if (normalize === "path") t = Config.expandHome(t).replace(/\/+$/, "");
        if (t.length === 0) return;
        const cur = listFor(key);
        if (cur.indexOf(t) >= 0) return;
        writeSetting(key, cur.concat([t]));
    }

    function removeFromList(key, text) {
        writeSetting(key, listFor(key).filter(x => x !== text));
    }

    // Launcher-side lists (settings.json).
    function addToConfigList(prop, text) {
        const t = String(text || "").trim().replace(/^[*.\s]+/, "").toLowerCase();
        const cur = Array.isArray(Config[prop]) ? Config[prop] : [];
        if (t.length === 0 || cur.indexOf(t) >= 0) return;
        Config.set(prop, cur.concat([t]));
    }
    function removeFromConfigList(prop, text) {
        const cur = Array.isArray(Config[prop]) ? Config[prop] : [];
        Config.set(prop, cur.filter(x => x !== text));
    }

    function runNextWrite() {
        if (setProc.running || root.pendingWrites.length === 0) return;
        const job = root.pendingWrites[0];
        root.pendingWrites = root.pendingWrites.slice(1);
        setProc.command = job.cmd;
        setProc.running = true;
    }

    onActiveChanged: {
        if (active) reload();
        else { page = ""; activeEditor = null; }
    }
    onPageChanged: root.activeEditor = null
    Component.onCompleted: if (active) reload()

    Process {
        id: showProc
        command: ["dsearch", "config", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.dsearchValues = DsearchConfig.parseToml(text);
                root.dsearchLoaded = Object.keys(root.dsearchValues).length > 0;
                root.dsearchError = root.dsearchLoaded ? "" : "Could not read dsearch config";
            }
        }
        onExited: (code) => { if (code !== 0) root.dsearchError = "dsearch is unavailable"; }
    }

    Process {
        id: setProc
        stderr: StdioCollector {
            onStreamFinished: root.dsearchError = String(text || "").trim()
        }
        onExited: {
            if (root.pendingWrites.length > 0) Qt.callLater(root.runNextWrite);
            else root.reload();
        }
    }

    PanelHeader {
        visible: !root.embeddedInSettings
        showBack: root.showBack || root.page !== ""
        glyph: (root.pageMeta[root.page] && root.pageMeta[root.page].glyph) || "search"
        title: (root.pageMeta[root.page] && root.pageMeta[root.page].title) || "Launcher"
        subtitle: root.page === ""
            ? (root.dsearchLoaded ? "LAUNCHER & DSEARCH" : (root.dsearchError.length > 0 ? "DSEARCH OFFLINE" : "LOADING DSEARCH…"))
            : ((root.pageMeta[root.page] && root.pageMeta[root.page].subtitle) || "")
        onBackClicked: root.goBack()

        BaseIconButton {
            visible: root.page === "" || root.isDsearchPage
            variant: "outlined"
            iconSize: Math.max(12, Theme.sf(14))
            icon: "refresh-cw"
            accessibleName: "Reload dsearch configuration"
            onClicked: root.reload()
        }
    }

    BaseDivider { visible: !root.embeddedInSettings }

    // Hub view (extracted to LauncherSettingsHub.qml)
    LauncherSettingsHub {
        panel: root
    }

    // Launcher settings pages (extracted to LauncherSettingsLauncherPages.qml)
    LauncherSettingsLauncherPages {
        panel: root
    }

    // Bangs (!) editor sub-page
    LauncherBangEditorPage {
        id: bangEditorPage
        panel: root
    }

    // Dsearch settings pages (extracted to LauncherSettingsDsearchPages.qml)
    LauncherSettingsDsearchPages {
        panel: root
    }

    // Error banner (shown on hub or any dsearch sub-page when dsearch fails)
    Rectangle {
        visible: (root.page === "" || root.isDsearchPage) && root.dsearchError.length > 0
        Layout.fillWidth: true
        implicitHeight: errTxt.implicitHeight + 14
        radius: Theme.windowRounding
        color: Theme.alpha(Theme.error, 0.14)
        border.width: 1
        border.color: Theme.alpha(Theme.error, 0.5)

        Text {
            id: errTxt
            anchors.fill: parent
            anchors.margins: 7
            wrapMode: Text.WordWrap
            text: root.dsearchError
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            color: Theme.error
        }
    }
}
