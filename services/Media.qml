pragma Singleton
import QtQuick
import Quickshell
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
    readonly property string artUrl: activePlayer ? String(activePlayer.trackArtUrl || "") : ""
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
