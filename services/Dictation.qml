pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import ".."
import "DictationHelper.js" as Helper

// Local WhisperFlow-style voice dictation engine powered by Telegram TinyASR (`dflow`).
// Manages a warm daemon process, live streaming transcripts, audio level bars,
// smart Wayland text injection, model pack downloads, and persistent dictation history.
Singleton {
    id: root

    readonly property string binPath: (Quickshell.env("HOME") || "") + "/.local/bin/dflow"
    readonly property string historyPath: (Quickshell.env("HOME") || "") + "/.local/state/quickshell/dictation-history.json"

    // Public reactive state
    property string state: "idle" // "idle" | "loading" | "listening" | "processing" | "done" | "error"
    property string activeLang: "en"
    property string liveCommitted: ""
    property string livePartial: ""
    property string displayText: ""
    property string lastFinalText: ""
    property string lastRawText: ""
    property int lastWordCount: 0
    property int lastDurationMs: 0
    property string lastLang: "en"
    property string lastError: ""
    property int elapsedMs: 0
    property real rms: 0.0
    property real peak: 0.0
    property bool speechActive: false
    property var bars: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]

    // Engine & model inventory
    property bool engineAvailable: true
    property bool daemonReady: false
    property int tinyasrVersion: 10
    property string loadedPack: ""
    property string modelsDir: ""
    property bool hasVad: false
    property bool hasPara: false
    property bool hasLid: false
    property var installedPacks: []
    property var allPacks: []

    // Active model download state
    property string downloadingPack: ""
    property string downloadItem: ""
    property int downloadPct: 0

    // Persistent recent dictations
    property var history: []

    // Internal coordination
    property bool _holdMode: false
    property bool _pausedMedia: false
    property var _pendingCommands: []
    property string _injectPendingText: ""
    property string _injectPendingMode: "auto"

    readonly property bool active: state === "loading" || state === "listening" || state === "processing"
    readonly property bool overlayVisible: active || state === "done" || state === "error" || downloadingPack.length > 0

    // ---- Public API ----

    function toggle() {
        if (ShellState.screenLocked) return;
        if (state === "listening" || state === "loading") {
            stop();
        } else if (state === "processing") {
            return;
        } else {
            _holdMode = false;
            start();
        }
    }

    function holdStart() {
        if (ShellState.screenLocked) return;
        if (state === "listening" || state === "loading" || state === "processing") return;
        _holdMode = true;
        start();
    }

    function holdStop() {
        if (!_holdMode) return;
        _holdMode = false;
        if (state === "listening" || state === "loading") stop();
    }

    function start() {
        if (ShellState.screenLocked) return;
        doneTimer.stop();
        errorTimer.stop();
        idleUnloadTimer.stop();
        lastError = "";
        liveCommitted = "";
        livePartial = "";
        displayText = "";
        elapsedMs = 0;
        speechActive = false;
        bars = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
        activeLang = "en";
        state = "loading";

        if (Config.dictationPauseMedia) _maybePauseMedia();

        const cmd = Helper.buildStartCommand({
            model: Config.dictationModel,
            lang: "en",
            beam: 4,
            autoPara: Config.dictationAutoPara,
            cleanFillers: Config.dictationCleanFillers,
            voiceCommands: Config.dictationVoiceCommands,
            selfCorrections: Config.dictationSelfCorrections,
            autoStopMs: Config.dictationAutoStopMs,
            vocabulary: Config.dictationVocabulary,
            snippets: Config.dictationSnippets
        });
        _sendCommand(cmd);
    }

    function stop() {
        _holdMode = false;
        if (state !== "listening" && state !== "loading") return;
        state = "processing";
        _sendCommand({ cmd: "stop" });
    }

    function cancel() {
        _holdMode = false;
        doneTimer.stop();
        errorTimer.stop();
        _maybeResumeMedia();
        if (daemonProc.running && (state === "listening" || state === "loading" || state === "processing")) {
            _sendCommand({ cmd: "cancel" });
        }
        state = "idle";
        liveCommitted = "";
        livePartial = "";
        displayText = "";
        speechActive = false;
        _scheduleIdleUnload();
    }

    function refreshStatus() {
        _sendCommand({ cmd: "status" });
    }

    function warmup() {
        _sendCommand({
            cmd: "warmup",
            model: Config.dictationModel || "en-es-it-pt",
            auto_para: Config.dictationAutoPara
        });
    }

    function unloadModel() {
        if (daemonProc.running && !active) {
            _sendCommand({ cmd: "unload" });
        }
    }

    function downloadPack(packId) {
        const pid = String(packId || "").trim();
        if (!pid || downloadingPack.length > 0) return;
        downloadingPack = pid;
        downloadItem = pid;
        downloadPct = 5;
        _sendCommand({ cmd: "download", pack: pid });
    }

    function deletePack(packId) {
        const pid = String(packId || "").trim();
        if (!pid) return;
        _sendCommand({ cmd: "delete_pack", pack: pid });
    }

    function copyText(txt) {
        const s = String(txt || "");
        if (!s) return;
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy --type 'text/plain;charset=utf-8'", "--", s]);
    }

    function pasteText(txt) {
        const s = String(txt || "");
        if (!s) return;
        _injectText(s, "paste");
    }

    function deleteHistoryItem(idx) {
        const arr = Array.isArray(history) ? history.slice() : [];
        if (idx < 0 || idx >= arr.length) return;
        arr.splice(idx, 1);
        history = arr;
        _saveHistory();
    }

    function clearHistory() {
        history = [];
        _saveHistory();
    }

    function statusSummaryJson() {
        return JSON.stringify({
            state: state,
            lang: activeLang,
            model: Config.dictationModel,
            loadedPack: loadedPack,
            installedPacks: installedPacks,
            daemonRunning: daemonProc.running,
            lastWordCount: lastWordCount,
            historyCount: Array.isArray(history) ? history.length : 0
        });
    }

    // ---- Internal daemon communication ----

    function _ensureDaemon() {
        if (!daemonProc.running) {
            daemonReady = false;
            daemonProc.running = true;
        }
    }

    function _sendCommand(obj) {
        const payload = JSON.stringify(obj);
        if (daemonProc.running && daemonReady) {
            daemonProc.write(payload + "\n");
        } else {
            const q = (_pendingCommands || []).slice();
            q.push(payload);
            _pendingCommands = q;
            _ensureDaemon();
        }
    }

    function _flushPending() {
        if (!daemonProc.running || !daemonReady) return;
        const q = _pendingCommands || [];
        _pendingCommands = [];
        for (let i = 0; i < q.length; i++) {
            daemonProc.write(q[i] + "\n");
        }
    }

    function _scheduleIdleUnload() {
        if (!Config.dictationKeepWarm && daemonProc.running && !active && downloadingPack.length === 0) {
            idleUnloadTimer.restart();
        }
    }

    function _handleDaemonLine(rawLine) {
        const s = String(rawLine || "").trim();
        if (!s || s.charAt(0) !== "{") return;
        let msg = null;
        try {
            msg = JSON.parse(s);
        } catch (e) {
            return;
        }
        const t = String(msg.type || "");
        if (t === "ready") {
            daemonReady = true;
            engineAvailable = true;
            tinyasrVersion = Number(msg.tinyasr_version) || 10;
            hasVad = !!msg.vad;
            hasPara = !!msg.para;
            hasLid = !!msg.lid;
            if (Array.isArray(msg.installed)) installedPacks = msg.installed;
            _flushPending();
            return;
        }
        if (t === "status") {
            tinyasrVersion = Number(msg.version) || 10;
            modelsDir = String(msg.models_dir || "");
            loadedPack = String(msg.loaded || "");
            hasVad = !!msg.vad;
            hasPara = !!msg.para;
            hasLid = !!msg.lid;
            if (Array.isArray(msg.installed)) installedPacks = msg.installed;
            if (Array.isArray(msg.packs)) allPacks = msg.packs;
            return;
        }
        if (t === "state") {
            const nextState = String(msg.state || "idle");
            if (nextState === "listening") {
                state = "listening";
                if (msg.message) activeLang = String(msg.message);
            } else if (nextState === "loading") {
                state = "loading";
            } else if (nextState === "processing") {
                state = "processing";
            } else if (nextState === "idle") {
                if (state !== "done" && state !== "error") state = "idle";
                _maybeResumeMedia();
                _scheduleIdleUnload();
            }
            return;
        }
        if (t === "level") {
            rms = Number(msg.rms) || 0;
            peak = Number(msg.peak) || 0;
            speechActive = !!msg.speech;
            elapsedMs = Number(msg.elapsed_ms) || elapsedMs;
            if (Array.isArray(msg.bars) && msg.bars.length === 16) {
                bars = msg.bars;
            }
            return;
        }
        if (t === "partial") {
            liveCommitted = String(msg.committed || "");
            livePartial = String(msg.partial || "");
            displayText = String(msg.display || "");
            if (msg.lang) activeLang = String(msg.lang);
            return;
        }
        if (t === "final") {
            _maybeResumeMedia();
            const text = String(msg.text || "").trim();
            const raw = String(msg.raw || text);
            const words = Number(msg.words) || 0;
            const dur = Number(msg.duration_ms) || 0;
            const lng = String(msg.lang || activeLang || "en");

            if (text.length > 0) {
                lastFinalText = text;
                lastRawText = raw;
                lastWordCount = words;
                lastDurationMs = dur;
                lastLang = lng;
                displayText = text;
                history = Helper.appendHistory(history, {
                    text: text,
                    raw: raw,
                    lang: lng,
                    words: words,
                    durationMs: dur,
                    timestamp: Date.now()
                }, 40);
                _saveHistory();
                _injectText(text, Config.dictationInjectMode);
                state = "done";
                doneTimer.restart();
            } else {
                state = "idle";
            }
            _scheduleIdleUnload();
            return;
        }
        if (t === "download_progress") {
            const done = !!msg.done;
            const err = String(msg.error || "");
            downloadPct = Number(msg.pct) || 0;
            downloadItem = String(msg.item || msg.pack || "");
            if (done) {
                downloadingPack = "";
                if (err.length > 0) {
                    lastError = err;
                    state = "error";
                    errorTimer.restart();
                } else {
                    refreshStatus();
                }
            }
            return;
        }
        if (t === "error") {
            _maybeResumeMedia();
            lastError = String(msg.message || "Dictation error");
            state = "error";
            errorTimer.restart();
            _scheduleIdleUnload();
        }
    }

    // ---- Smart Wayland Text Injection ----

    function _activeWindowClass() {
        try {
            const tl = Hyprland.activeToplevel;
            if (tl && tl.lastIpcObject && tl.lastIpcObject["class"]) {
                return String(tl.lastIpcObject["class"]);
            }
        } catch (e) {}
        try {
            const addr = String(ShellState.activeWindowAddress || "").toLowerCase();
            const clients = ShellState.hyprClients || [];
            if (addr.length > 0 && Array.isArray(clients)) {
                for (let i = 0; i < clients.length; i++) {
                    const c = clients[i];
                    if (c && String(c.address || "").toLowerCase() === addr) {
                        return String(c.className || c.initialClass || "");
                    }
                }
            }
        } catch (e) {}
        return "";
    }

    function _injectText(text, mode) {
        const s = String(text || "");
        if (!s) return;
        const winClass = _activeWindowClass();
        const strategy = Helper.resolveInjectStrategy(mode, winClass);
        if (strategy === "copy") {
            Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy --type 'text/plain;charset=utf-8'", "--", s]);
            return;
        }
        if (strategy === "type") {
            Quickshell.execDetached(["wtype", "--", s]);
            return;
        }
        // Smart Wayland paste via wl-copy + wtype:
        // Copies text to the Wayland clipboard (making it the #1 entry in clipboard/cliphist),
        // then sends Ctrl+V (or Ctrl+Shift+V for terminals) to the focused background app.
        const isTerminal = (strategy === "paste_terminal") ? "1" : "0";
        const preserve = Config.dictationPreserveClipboard ? "1" : "0";
        const script = [
            "set -u",
            "TEXT=\"$1\"",
            "IS_TERM=\"$2\"",
            "PRESERVE=\"$3\"",
            "OLD=\"\"",
            "HAD_OLD=0",
            "if [ \"$PRESERVE\" = \"1\" ]; then",
            "  if OLD=$(wl-paste --no-newline --type text/plain 2>/dev/null); then HAD_OLD=1; fi",
            "fi",
            "printf '%s' \"$TEXT\" | wl-copy --type 'text/plain;charset=utf-8'",
            "sleep 0.08",
            "if [ \"$IS_TERM\" = \"1\" ]; then",
            "  wtype -M ctrl -M shift v -m shift -m ctrl >/dev/null 2>&1 || true",
            "else",
            "  wtype -M ctrl v -m ctrl >/dev/null 2>&1 || true",
            "fi",
            "if [ \"$PRESERVE\" = \"1\" ] && [ \"$HAD_OLD\" = \"1\" ]; then",
            "  (sleep 0.50 && printf '%s' \"$OLD\" | wl-copy --type 'text/plain;charset=utf-8') >/dev/null 2>&1 &",
            "fi"
        ].join("\n");
        Quickshell.execDetached(["sh", "-c", script, "--", s, isTerminal, preserve]);
    }

    // ---- Media auto-pause ----

    function _maybePauseMedia() {
        _pausedMedia = false;
        mediaCheckProc.running = true;
    }

    function _maybeResumeMedia() {
        if (!_pausedMedia) return;
        _pausedMedia = false;
        Quickshell.execDetached(["playerctl", "play"]);
    }

    Process {
        id: mediaCheckProc
        command: ["playerctl", "status"]
        stdout: SplitParser {
            onRead: (line) => {
                if (String(line || "").trim() === "Playing" && root.active) {
                    root._pausedMedia = true;
                    Quickshell.execDetached(["playerctl", "pause"]);
                }
            }
        }
    }

    // ---- Persistent daemon process ----

    Process {
        id: daemonProc
        command: [root.binPath, "daemon"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: (line) => root._handleDaemonLine(line)
        }
        stderr: SplitParser {
            onRead: (line) => {
                const msg = String(line || "").trim();
                if (msg.length > 0) console.warn("dflow:", msg);
            }
        }
        onExited: (code) => {
            daemonReady = false;
            if (root.active) {
                root.lastError = (code === 127)
                    ? "dflow engine not found in ~/.local/bin/dflow"
                    : ("dflow stopped unexpectedly (exit " + code + ")");
                root.state = "error";
                errorTimer.restart();
            }
            if (code === 127) root.engineAvailable = false;
        }
    }

    // ---- Timers ----

    Timer {
        id: doneTimer
        interval: UxTokens.dictationDoneMs
        repeat: false
        onTriggered: {
            if (root.state === "done") {
                root.state = "idle";
                root.displayText = "";
                root.liveCommitted = "";
                root.livePartial = "";
            }
        }
    }

    Timer {
        id: errorTimer
        interval: 3800
        repeat: false
        onTriggered: {
            if (root.state === "error") {
                root.state = "idle";
                root.lastError = "";
            }
        }
    }

    Timer {
        id: idleUnloadTimer
        interval: 60000
        repeat: false
        onTriggered: {
            if (!Config.dictationKeepWarm && !root.active && root.downloadingPack.length === 0 && daemonProc.running) {
                root.unloadModel();
            }
        }
    }

    // ---- Screen lock safety ----

    Connections {
        target: ShellState
        function onScreenLockedChanged() {
            if (ShellState.screenLocked && root.active) root.cancel();
        }
    }

    // ---- Persistent dictation history ----

    FileView {
        id: historyFile
        path: root.historyPath
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(String(text() || "[]"));
                if (Array.isArray(parsed)) root.history = parsed.slice(0, 40);
            } catch (e) {
                root.history = [];
            }
        }
    }

    AtomicFileWriter {
        id: historyWriter
        targetPath: root.historyPath
        label: "Dictation"
    }

    function _saveHistory() {
        historyWriter.write(JSON.stringify(root.history || [], null, 2));
    }
}
