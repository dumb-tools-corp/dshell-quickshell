pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import ".."

// Single source of truth for PipeWire audio devices, per-app streams (playback & capture),
// card profiles, volume helpers, and PipeWire-backed privacy indicators (mic, camera, screen-share).
Singleton {
    id: root

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var allNodes: (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : []
    readonly property var allLinkGroups: (Pipewire.linkGroups && Pipewire.linkGroups.values) ? Pipewire.linkGroups.values : []

    readonly property var _categorizedNodes: {
        const outputs = [];
        const inputs = [];
        const appStreams = [];
        const inputStreams = [];
        const videos = [];
        const list = allNodes;
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (!n) continue;
            if (n.audio) {
                if (n.isStream) {
                    if (n.isSink) appStreams.push(n);
                    else inputStreams.push(n);
                } else {
                    if (n.isSink) outputs.push(n);
                    else inputs.push(n);
                }
            }
            const isVideo = ((n.type & PwNodeType.Video) !== 0);
            if (isVideo || (n.isStream && !n.audio)) videos.push(n);
        }
        return {
            outputs: outputs,
            inputs: inputs,
            appStreams: appStreams,
            inputStreams: inputStreams,
            videos: videos
        };
    }

    readonly property var outputDevices: {
        const list = _categorizedNodes.outputs;
        const unavail = root.unavailableSinkNames || ({});
        const activeId = sink ? sink.id : -1;
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (!n) continue;
            const nName = String(n.name || (n.properties && n.properties["node.name"]) || "");
            if (n.id !== activeId && nName && unavail[nName]) continue;
            out.push(n);
        }
        return out;
    }
    readonly property var inputDevices: {
        const list = _categorizedNodes.inputs;
        const unavail = root.unavailableSourceNames || ({});
        const activeId = source ? source.id : -1;
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (!n) continue;
            const nName = String(n.name || (n.properties && n.properties["node.name"]) || "");
            if (n.id !== activeId && nName && unavail[nName]) continue;
            out.push(n);
        }
        return out;
    }
    readonly property var appStreams: _categorizedNodes.appStreams
    readonly property var inputStreams: _categorizedNodes.inputStreams
    readonly property var videoNodes: _categorizedNodes.videos

    readonly property var trackedNodes: {
        const out = [];
        const seen = {};
        function addNode(n) {
            if (!n) return;
            const id = String(n.id);
            if (seen[id]) return;
            seen[id] = true;
            out.push(n);
        }
        addNode(sink);
        addNode(source);
        const rawOutputs = _categorizedNodes.outputs;
        const rawInputs = _categorizedNodes.inputs;
        for (let i = 0; i < rawOutputs.length; i++) addNode(rawOutputs[i]);
        for (let i = 0; i < rawInputs.length; i++) addNode(rawInputs[i]);
        for (let i = 0; i < appStreams.length; i++) addNode(appStreams[i]);
        for (let i = 0; i < inputStreams.length; i++) addNode(inputStreams[i]);
        for (let i = 0; i < videoNodes.length; i++) addNode(videoNodes[i]);
        return out;
    }

    // Single global PipeWire object tracker for the entire shell (audio + privacy streams).
    PwObjectTracker {
        objects: root.trackedNodes
    }

    // ---- Privacy state derived from the single PwObjectTracker ----

    readonly property var micApps: {
        const out = [];
        const lgs = allLinkGroups;
        for (let i = 0; i < inputStreams.length; i++) {
            const n = inputStreams[i];
            if (!n || !n.ready) continue;
            const props = n.properties || ({});
            const mediaClass = String(props["media.class"] || "");
            if (mediaClass.length > 0 && mediaClass.indexOf("Stream/Input/Audio") !== 0) continue;

            // Ignore sink monitor / desktop-audio capture streams (e.g. wf-recorder system audio, cava, pavucontrol)
            if (String(props["stream.capture.sink"] || "").toLowerCase() === "true") continue;

            // If PipeWire links are present, ignore streams only capturing from sinks or playback streams
            let linkedToSource = false;
            let linkedToSinkOnly = false;
            for (let j = 0; j < lgs.length; j++) {
                const lg = lgs[j];
                if (!lg || !lg.target || lg.target.id !== n.id || !lg.source) continue;
                if (lg.source.isSink) {
                    linkedToSinkOnly = true;
                } else {
                    linkedToSource = true;
                }
            }
            if (linkedToSinkOnly && !linkedToSource) continue;

            const appName = String(props["application.name"] || n.nickname || n.description || n.name || "");
            if (appName.toLowerCase().indexOf("quickshell") !== -1) continue;
            const label = appName || "Microphone";
            if (out.indexOf(label) === -1) out.push(label);
        }
        return out;
    }
    readonly property bool micInUse: micApps.length > 0

    function _isPortalScreenNode(n) {
        if (!n) return false;
        const p = n.properties || ({});
        const hay = (
            String(n.name || "") + " " +
            String(n.description || "") + " " +
            String(n.nickname || "") + " " +
            String(p["application.name"] || "") + " " +
            String(p["media.name"] || "") + " " +
            String(p["node.name"] || "") + " " +
            String(p["node.description"] || "")
        ).toLowerCase();
        return hay.indexOf("xdg-desktop-portal") >= 0
            || hay.indexOf("xdph") >= 0
            || hay.indexOf("screencast") >= 0
            || hay.indexOf("screen-cast") >= 0
            || hay.indexOf("pipewire-screen") >= 0
            || hay.indexOf("hyprland-screencopy") >= 0;
    }

    function _isCameraSourceNode(n) {
        if (!n || _isPortalScreenNode(n)) return false;
        const p = n.properties || ({});
        const mediaClass = String(p["media.class"] || "");
        const mediaRole = String(p["media.role"] || "").toLowerCase();
        const nodeName = String(p["node.name"] || n.name || "").toLowerCase();
        const api = String(p["device.api"] || "").toLowerCase();
        if (mediaRole === "camera") return true;
        if (api === "v4l2" || api === "libcamera") return true;
        if (nodeName.indexOf("v4l2_input") === 0 || nodeName.indexOf("libcamera") === 0) return true;
        return mediaClass === "Video/Source" && !n.isStream;
    }

    function _videoClientLabel(n, fallback) {
        if (!n) return fallback;
        const p = n.properties || ({});
        return String(p["application.name"] || n.nickname || n.description || p["node.description"] || n.name || fallback);
    }

    readonly property var cameraApps: {
        const out = [];
        const lgs = allLinkGroups;
        for (let i = 0; i < lgs.length; i++) {
            const lg = lgs[i];
            if (!lg || !lg.source || !lg.target) continue;
            if (!lg.source.ready) continue;
            if (!_isCameraSourceNode(lg.source)) continue;
            const app = _videoClientLabel(lg.target, "Camera");
            const low = app.toLowerCase();
            if (low.indexOf("quickshell") >= 0) continue;
            if (out.indexOf(app) === -1) out.push(app);
        }
        return out;
    }
    readonly property bool cameraInUse: cameraApps.length > 0

    readonly property var screenShareApps: {
        const out = [];
        const lgs = allLinkGroups;
        for (let i = 0; i < lgs.length; i++) {
            const lg = lgs[i];
            if (!lg || !lg.source || !lg.target) continue;
            if (!_isPortalScreenNode(lg.source) && !_isPortalScreenNode(lg.target)) continue;
            const clientNode = _isPortalScreenNode(lg.source) ? lg.target : lg.source;
            const app = _videoClientLabel(clientNode, "Screen Share");
            const low = app.toLowerCase();
            // Exclude shell-internal capture helpers
            if (low.indexOf("quickshell") >= 0 || low.indexOf("wf-recorder") >= 0 || low.indexOf("wl-screenrec") >= 0) continue;
            if (out.indexOf(app) === -1) out.push(app);
        }
        // Fallback: active portal Video/Source node even if linkGroups has not surfaced client yet
        if (out.length === 0) {
            for (let j = 0; j < videoNodes.length; j++) {
                const n = videoNodes[j];
                if (!n || !n.ready) continue;
                const p = n.properties || ({});
                const mc = String(p["media.class"] || "");
                if (mc === "Stream/Input/Video" && _isPortalScreenNode(n)) {
                    const app = _videoClientLabel(n, "Screen Share");
                    const low = app.toLowerCase();
                    if (low.indexOf("quickshell") >= 0 || low.indexOf("wf-recorder") >= 0 || low.indexOf("wl-screenrec") >= 0) continue;
                    if (out.indexOf(app) === -1) out.push(app);
                }
            }
        }
        return out;
    }
    readonly property bool screenShareActive: screenShareApps.length > 0

    // ---- Volume & Device Properties ----

    readonly property real sinkVolume: (sink && sink.audio && Number.isFinite(sink.audio.volume)) ? sink.audio.volume : 0.0
    readonly property bool sinkMuted: !!(sink && sink.audio && sink.audio.muted)
    readonly property real sourceVolume: (source && source.audio && Number.isFinite(source.audio.volume)) ? source.audio.volume : 0.0
    readonly property bool sourceMuted: !!(source && source.audio && source.audio.muted)

    readonly property string volumeIcon: {
        if (sinkMuted) return "";
        if (sinkVolume <= 0.01) return "";
        if (sinkVolume < 0.5) return "";
        return "";
    }

    readonly property string micIcon: sourceMuted ? "󰍭" : "󰍬"

    property bool overAmplification: Config.audioOverAmplification
    readonly property real maxVolume: overAmplification ? 1.5 : 1.0
    readonly property real effectiveMaxVolume: Math.max(1.0, Math.min(1.5, Number(maxVolume) || 1.0))

    onOverAmplificationChanged: {
        if (Config.isLoaded && Config.audioOverAmplification !== root.overAmplification) {
            Config.set("audioOverAmplification", root.overAmplification);
        }
    }

    Connections {
        target: Config
        function onAudioOverAmplificationChanged() {
            if (root.overAmplification !== Config.audioOverAmplification) {
                root.overAmplification = Config.audioOverAmplification;
            }
        }
    }

    // ---- Audio Cards, Port Availability & Profile Switching (pactl) ----

    property var audioCards: []
    property var unavailableSinkNames: ({})
    property var unavailableSourceNames: ({})
    property bool _cardsRefreshPending: false
    property bool _portsRefreshPending: false

    function _parseUnavailableNodes(rawJson) {
        const map = {};
        try {
            const arr = JSON.parse(String(rawJson || "[]"));
            if (!Array.isArray(arr)) return map;
            for (let i = 0; i < arr.length; i++) {
                const item = arr[i];
                if (!item || !item.name) continue;
                const ports = Array.isArray(item.ports) ? item.ports : [];
                if (ports.length === 0) continue;
                let anyAvailable = false;
                for (let j = 0; j < ports.length; j++) {
                    const av = String((ports[j] && ports[j].availability) || "").toLowerCase();
                    if (av !== "not available") {
                        anyAvailable = true;
                        break;
                    }
                }
                if (!anyAvailable) {
                    map[String(item.name)] = true;
                }
            }
        } catch (e) {}
        return map;
    }

    function refreshPortAvailability() {
        if (portsProc.running) {
            root._portsRefreshPending = true;
            return;
        }
        portsProc.running = true;
    }

    function refreshCards() {
        root.refreshPortAvailability();
        if (cardsProc.running) {
            root._cardsRefreshPending = true;
            return;
        }
        cardsProc.running = true;
    }

    onAllNodesChanged: portsDebounce.restart()
    onSinkChanged: portsDebounce.restart()
    onSourceChanged: portsDebounce.restart()

    Timer {
        id: portsDebounce
        interval: 220
        repeat: false
        onTriggered: root.refreshPortAvailability()
    }

    Process {
        id: portsProc
        command: [
            "sh", "-c",
            "pactl -f json list sinks 2>/dev/null; printf '\\n===SPLIT===\\n'; pactl -f json list sources 2>/dev/null"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = String(text || "").split("\n===SPLIT===\n");
                root.unavailableSinkNames = root._parseUnavailableNodes(parts[0] || "[]");
                root.unavailableSourceNames = root._parseUnavailableNodes(parts[1] || "[]");
            }
        }
        onExited: {
            if (root._portsRefreshPending) {
                root._portsRefreshPending = false;
                root.refreshPortAvailability();
            }
        }
    }

    property var _queuedProfile: null

    function setCardProfile(cardName, profileName) {
        const card = String(cardName || "").trim();
        const prof = String(profileName || "").trim();
        if (!card || !prof) return;
        if (profileProc.running) {
            root._queuedProfile = { card: card, prof: prof };
            return;
        }
        profileProc.command = ["pactl", "--", "set-card-profile", card, prof];
        profileProc.running = true;
    }

    Process {
        id: cardsProc
        command: ["pactl", "-f", "json", "list", "cards"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parsed = [];
                try {
                    const raw = JSON.parse(String(text || "[]"));
                    if (Array.isArray(raw)) {
                        for (let i = 0; i < raw.length; i++) {
                            const c = raw[i];
                            if (!c || !c.name) continue;
                            const props = c.properties || ({});
                            const desc = String(
                                props["device.description"]
                                || props["alsa.card_name"]
                                || props["device.nick"]
                                || c.name
                            );
                            const profs = [];
                            const rawProfs = c.profiles || ({});
                            const pKeys = Object.keys(rawProfs);
                            const hasSpeakerOrHp = pKeys.some(k => k.indexOf("Speaker") >= 0 || k.indexOf("Headphones") >= 0);
                            const activeProf = String(c.active_profile || "");
                            for (let j = 0; j < pKeys.length; j++) {
                                const pk = pKeys[j];
                                const pv = rawProfs[pk] || ({});
                                // Hide the non-existent phantom Line Out profile on sof-hda-dsp unless active
                                if (hasSpeakerOrHp && pk !== activeProf && /\bLine\b/.test(pk) && pk.indexOf("Speaker") < 0 && pk.indexOf("Headphones") < 0) {
                                    continue;
                                }
                                profs.push({
                                    name: pk,
                                    description: String(pv.description || pk),
                                    available: pv.available !== false,
                                    priority: Number(pv.priority) || 0
                                });
                            }
                            profs.sort((a, b) => (b.priority - a.priority));
                            parsed.push({
                                index: Number(c.index),
                                name: String(c.name),
                                description: desc,
                                activeProfile: String(c.active_profile || ""),
                                profiles: profs
                            });
                        }
                    }
                } catch (e) {
                    console.warn("Audio: failed to parse pactl cards:", e);
                }
                root.audioCards = parsed;
            }
        }
        onExited: {
            if (root._cardsRefreshPending) {
                root._cardsRefreshPending = false;
                root.refreshCards();
            }
        }
    }

    Process {
        id: profileProc
        onExited: function (exitCode) {
            if (exitCode !== 0) {
                Notify.status("Failed to switch audio profile");
            }
            if (root._queuedProfile) {
                const next = root._queuedProfile;
                root._queuedProfile = null;
                profileProc.command = ["pactl", "--", "set-card-profile", next.card, next.prof];
                profileProc.running = true;
                return;
            }
            cardsRefreshDelay.restart();
        }
    }

    Timer {
        id: cardsRefreshDelay
        interval: 250
        repeat: false
        onTriggered: root.refreshCards()
    }

    Component.onCompleted: root.refreshCards()

    // ---- Stream Routing & Helpers ----

    function _prettifyNodeName(raw) {
        const s = String(raw || "").trim();
        if (!s || s.indexOf(".") < 0 || /\s/.test(s)) return s;
        // Clean dotted PipeWire filter-chain / DSP IDs such as "spotifast.soloist.2eb9691f50d06e8.output"
        const parts = s.split(".").filter(seg => seg.length > 0);
        if (parts.length < 2) return s;
        const cleaned = [];
        for (let i = 0; i < parts.length; i++) {
            const seg = parts[i];
            const low = seg.toLowerCase();
            if (i === parts.length - 1 && (low === "output" || low === "input" || low === "playback" || low === "capture" || low === "sink" || low === "source")) continue;
            if (/^[0-9a-f]{6,}$/i.test(seg) || /^\d+$/.test(seg)) continue;
            cleaned.push(seg.charAt(0).toUpperCase() + seg.slice(1));
        }
        return cleaned.length > 0 ? cleaned.join(" ") : s;
    }

    function nodeLabel(node, fallback) {
        if (!node) return fallback;
        const p = node.properties || ({});
        const raw = String(p["application.name"] || node.nickname || node.description || node.name || fallback);
        return _prettifyNodeName(raw) || fallback;
    }

    function streamTargetSink(streamNode) {
        if (!streamNode) return root.sink;
        const lgs = root.allLinkGroups;
        for (let i = 0; i < lgs.length; i++) {
            const lg = lgs[i];
            if (!lg || !lg.source || !lg.target) continue;
            if (lg.source.id === streamNode.id && lg.target.isSink && !lg.target.isStream) {
                return lg.target;
            }
        }
        return root.sink;
    }

    // Plain JS cache object (mutating inner fields never emits QML property signals, avoiding binding loops).
    readonly property var _iconCache: ({ map: {}, count: 0 })
    readonly property var desktopEntriesList: (typeof DesktopEntries !== "undefined" && DesktopEntries && DesktopEntries.applications)
        ? DesktopEntries.applications.values
        : []
    property int _desktopEntriesRev: 0
    onDesktopEntriesListChanged: {
        root._iconCache.map = {};
        root._iconCache.count = 0;
        root._desktopEntriesRev++;
    }

    // Resolve an application icon (file path / image URL) for a PipeWire stream node, or "".
    function nodeIcon(node) {
        const _rev = root._desktopEntriesRev;
        if (!node) return "";
        const p = node.properties || ({});
        const raw = [
            p["application.icon_name"], p["application.process.binary"], p["application.name"],
            p["application.id"], p["node.name"], node.nickname, node.description
        ];
        const cache = root._iconCache;
        const cacheKey = raw.map(v => String(v || "").trim()).join("\x1f");
        if (cacheKey.length > 0 && Object.prototype.hasOwnProperty.call(cache.map, cacheKey)) {
            return cache.map[cacheKey];
        }
        const seen = {};
        const cands = [];
        function addCandidate(v) {
            const s = String(v || "").trim();
            if (s.length === 0) return;
            if (!seen[s]) { seen[s] = true; cands.push(s); }
            const low = s.toLowerCase();
            if (!seen[low]) { seen[low] = true; cands.push(low); }
        }
        for (let i = 0; i < raw.length; i++) {
            const c = String(raw[i] || "").trim();
            if (c.length === 0) continue;
            addCandidate(c);
            if (/\.desktop$/i.test(c)) addCandidate(c.replace(/\.desktop$/i, ""));
            if (c.indexOf(".") >= 0) addCandidate(c.split(".").pop());
            addCandidate(c.toLowerCase().split(/[\s_-]/)[0]);
        }
        let resolved = "";
        // Prefer desktop-entry lookup first (resolves e.g. Helium Browser -> helium-browser).
        for (let i = 0; i < cands.length; i++) {
            try {
                if (typeof DesktopEntries !== "undefined" && DesktopEntries && typeof DesktopEntries.heuristicLookup === "function") {
                    const entry = DesktopEntries.heuristicLookup(cands[i]);
                    if (entry && entry.icon) {
                        const ep = Quickshell.iconPath(String(entry.icon), true);
                        if (ep && ep.length > 0) { resolved = ep; break; }
                    }
                }
            } catch (e) {}
        }
        if (!resolved) {
            for (let i = 0; i < cands.length; i++) {
                const ip = Quickshell.iconPath(cands[i], true);
                if (ip && ip.length > 0) { resolved = ip; break; }
            }
        }
        if (cacheKey.length > 0 && (resolved.length > 0 || root.desktopEntriesList.length > 0)) {
            if (cache.count >= 128) {
                cache.map = {};
                cache.count = 0;
            }
            cache.map[cacheKey] = resolved;
            cache.count += 1;
        }
        return resolved;
    }

    function moveStreamToSink(streamId, sinkName) {
        let resolvedStream = "";
        if (streamId && typeof streamId === "object") {
            const props = streamId.properties || ({});
            resolvedStream = String(props["object.serial"] || streamId.id || "");
        } else {
            const rawId = String(streamId || "").trim();
            resolvedStream = rawId;
            // If caller passed PipeWire PwNode.id, resolve to pipewire-pulse object.serial
            for (let i = 0; i < appStreams.length; i++) {
                const n = appStreams[i];
                if (n && String(n.id) === rawId) {
                    const serial = n.properties && n.properties["object.serial"];
                    if (serial !== undefined && serial !== null && String(serial).length > 0) {
                        resolvedStream = String(serial);
                    }
                    break;
                }
            }
        }
        let resolvedSink = "";
        if (sinkName && typeof sinkName === "object") {
            resolvedSink = String(sinkName.name || sinkName.id || "");
        } else {
            resolvedSink = String(sinkName || "").trim();
        }
        if (!resolvedStream || !resolvedSink) return false;
        Quickshell.execDetached(["pactl", "--", "move-sink-input", resolvedStream, resolvedSink]);
        return true;
    }

    function setNodeVolume(node, v) {
        if (!node || !node.audio) return;
        const num = Number(v);
        if (!Number.isFinite(num)) return;
        const clamped = Math.max(0.0, Math.min(root.effectiveMaxVolume, num));
        if (clamped > 0) node.audio.muted = false;
        node.audio.volume = clamped;
    }

    function toggleNodeMute(node) {
        if (!node || !node.audio) return;
        node.audio.muted = !node.audio.muted;
    }

    function stepSinkVolume(delta) {
        if (!sink || !sink.audio) return;
        const d = Number(delta);
        if (!Number.isFinite(d) || d === 0) return;
        const cur = Number.isFinite(sink.audio.volume) ? sink.audio.volume : 0.0;
        const next = Math.max(0.0, Math.min(root.effectiveMaxVolume, cur + d));
        if (d > 0 && next > 0 && sink.audio.muted) {
            sink.audio.muted = false;
        }
        sink.audio.volume = next;
    }

    function setDefaultOutput(node) {
        if (node) Pipewire.preferredDefaultAudioSink = node;
    }

    function cycleOutputDevice() {
        const devs = outputDevices;
        if (!devs || devs.length < 2) return false;
        let idx = -1;
        for (let i = 0; i < devs.length; i++) {
            if (sink && devs[i].id === sink.id) { idx = i; break; }
        }
        const next = devs[(idx + 1) % devs.length];
        setDefaultOutput(next);
        Notify.status("Output: " + nodeLabel(next, "Audio Device"));
        return true;
    }

    function setDefaultInput(node) {
        if (node) Pipewire.preferredDefaultAudioSource = node;
    }
}
