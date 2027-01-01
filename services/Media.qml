pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// Centralized MPRIS active-player management with deterministic priority
// (Playing > Paused > first available) and optional manual player selection.
Singleton {
    id: root

    property bool _destroying: false
    readonly property var players: (!root._destroying && Mpris.players && Mpris.players.values) ? Mpris.players.values : []
    property string selectedDbusName: ""

    Component.onDestruction: root._destroying = true

    readonly property var activePlayer: {
        if (root._destroying) return null;
        const list = root.players;
        if (!list || list.length === 0) return null;

        // 1. Honor explicit user selection while that player is still alive
        if (root.selectedDbusName.length > 0) {
            for (let i = 0; i < list.length; i++) {
                const p = list[i];
                if (p && String(p.dbusName || "") === root.selectedDbusName) return p;
            }
        }

        // 2. Deterministic priority: Playing > Paused > first with metadata > first player
        let pausedPlayer = null;
        let titledPlayer = null;
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (!p) continue;
            if (p.isPlaying || p.playbackState === MprisPlaybackState.Playing) return p;
            if (!pausedPlayer && p.playbackState === MprisPlaybackState.Paused) pausedPlayer = p;
            if (!titledPlayer && String(p.trackTitle || "").trim().length > 0) titledPlayer = p;
        }
        return pausedPlayer || titledPlayer || list[0] || null;
    }

    readonly property bool isPlaying: !!(activePlayer && (activePlayer.isPlaying || activePlayer.playbackState === MprisPlaybackState.Playing))
    readonly property string title: activePlayer ? String(activePlayer.trackTitle || "") : ""
    readonly property string artist: activePlayer ? String(activePlayer.trackArtist || "") : ""
    readonly property string album: activePlayer ? String(activePlayer.trackAlbum || "") : ""
    readonly property string rawArtUrl: activePlayer ? String(activePlayer.trackArtUrl || "") : ""
    readonly property string _artCacheScript: Quickshell.shellPath("scripts/cache-asset.py")
    property var _artCacheMap: ({})
    property string _pendingArtUrl: ""

    // Always exposes a local file:// URL (caching remote http(s) MPRIS art to ~/.cache/quickshell/media-art/).
    readonly property string artUrl: {
        const raw = root.rawArtUrl;
        if (raw.length === 0) return "";
        if (!/^https?:\/\//i.test(raw)) return raw;
        return (root._artCacheMap && root._artCacheMap[raw]) ? String(root._artCacheMap[raw]) : "";
    }

    onRawArtUrlChanged: root._ensureArtCached(root.rawArtUrl)

    function _ensureArtCached(url) {
        const raw = String(url || "").trim();
        if (!/^https?:\/\//i.test(raw)) return;
        if (root._artCacheMap && root._artCacheMap[raw]) return;
        if (artCacheProc.running) {
            root._pendingArtUrl = raw;
            return;
        }
        root._pendingArtUrl = "";
        artCacheProc.targetUrl = raw;
        artCacheProc.command = ["python3", root._artCacheScript, "image", "--url", raw, "--bucket", "media-art"];
        artCacheTimeoutTimer.restart();
        artCacheProc.running = true;
    }

    Timer {
        id: artCacheTimeoutTimer
        interval: 10000
        repeat: false
        onTriggered: {
            if (artCacheProc.running) artCacheProc.running = false;
        }
    }

    Process {
        id: artCacheProc
        property string targetUrl: ""
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (obj && obj.ok && obj.fileUrl && artCacheProc.targetUrl.length > 0) {
                        const next = Object.assign({}, root._artCacheMap || ({}));
                        next[artCacheProc.targetUrl] = String(obj.fileUrl);
                        root._artCacheMap = next;
                    }
                } catch (e) {}
            }
        }
        onExited: {
            artCacheTimeoutTimer.stop();
            const queued = root._pendingArtUrl;
            root._pendingArtUrl = "";
            if (queued.length > 0 && queued !== artCacheProc.targetUrl) {
                Qt.callLater(() => root._ensureArtCached(queued));
            }
        }
    }
    readonly property string identity: activePlayer ? String(activePlayer.identity || "") : ""
    readonly property real position: {
        if (root._destroying || !activePlayer) return 0.0;
        const v = Number(activePlayer.position);
        return Number.isFinite(v) ? v : 0.0;
    }
    readonly property real length: {
        if (root._destroying || !activePlayer) return 0.0;
        const v = Number(activePlayer.length);
        return Number.isFinite(v) ? v : 0.0;
    }
    readonly property bool hasMedia: activePlayer !== null && (isPlaying || title.length > 0 || artist.length > 0 || album.length > 0)

    readonly property bool canGoNext: !!(activePlayer && activePlayer.canGoNext)
    readonly property bool canGoPrevious: !!(activePlayer && activePlayer.canGoPrevious)
    readonly property bool canTogglePlaying: !!(activePlayer && (activePlayer.canTogglePlaying || activePlayer.canPlay || activePlayer.canPause))
    readonly property bool canSeek: !!(activePlayer && activePlayer.canSeek)

    function selectPlayer(target) {
        if (target === null || target === undefined || target === "") {
            root.selectedDbusName = "";
            return;
        }
        const list = root.players;
        if (typeof target === "number") {
            const idx = Math.round(target);
            if (idx >= 0 && idx < list.length && list[idx]) {
                root.selectedDbusName = String(list[idx].dbusName || "");
            }
            return;
        }
        if (typeof target === "object") {
            root.selectedDbusName = String(target.dbusName || "");
            return;
        }
        const key = String(target).trim();
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (!p) continue;
            if (String(p.dbusName || "") === key || String(p.identity || "") === key) {
                root.selectedDbusName = String(p.dbusName || "");
                return;
            }
        }
        root.selectedDbusName = key;
    }

    function cyclePlayer() {
        const list = root.players;
        if (!list || list.length < 2) return;
        let idx = -1;
        for (let i = 0; i < list.length; i++) {
            if (list[i] === root.activePlayer) { idx = i; break; }
        }
        const next = list[(idx + 1) % list.length];
        if (next) root.selectedDbusName = String(next.dbusName || "");
    }

    function togglePlaying() {
        const p = root.activePlayer;
        if (!p || !root.canTogglePlaying) return;
        if (typeof p.togglePlaying === "function") {
            p.togglePlaying();
        } else if (root.isPlaying && p.canPause) {
            p.pause();
        } else if (!root.isPlaying && p.canPlay) {
            p.play();
        }
    }

    function play() {
        const p = root.activePlayer;
        if (p && p.canPlay) p.play();
    }

    function pause() {
        const p = root.activePlayer;
        if (p && p.canPause) p.pause();
    }

    function next() {
        const p = root.activePlayer;
        if (p && p.canGoNext) p.next();
    }

    function previous() {
        const p = root.activePlayer;
        if (p && p.canGoPrevious) p.previous();
    }

    function seek(posSeconds) {
        const p = root.activePlayer;
        if (!p || !p.canSeek) return;
        const clamped = Math.max(0, Number(posSeconds) || 0);
        p.position = clamped;
    }
}
