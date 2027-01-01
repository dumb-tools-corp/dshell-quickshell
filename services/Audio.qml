pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import ".."

// Single source of truth for PipeWire audio devices, volume/effects helpers,
// and PipeWire-backed privacy indicators (mic, camera, screen-share).
Singleton {
    id: root

    function _nodeName(node) {
        if (!node) return "";
        const p = node.properties || ({});
        return String(p["node.name"] || node.name || "");
    }

    function _isEasyEffectsSink(node) {
        if (!node) return false;
        const nm = _nodeName(node).toLowerCase();
        return nm === "easyeffects_sink" || nm.indexOf("easyeffects_sink") === 0;
    }

    // When EasyEffects is active, Pipewire.defaultAudioSink points to the virtual
    // `easyeffects_sink` filter whose volume does not control hardware output.
    // Resolve through PipeWire links (ee_soe_* -> physical sink) so volume keys,
    // OSD, and mute always control the actual active hardware sink.
    readonly property var sink: {
        const def = Pipewire.defaultAudioSink;
        if (!def || !_isEasyEffectsSink(def)) return def;

        const lgs = allLinkGroups;
        for (let i = 0; i < lgs.length; i++) {
            const lg = lgs[i];
            if (!lg || !lg.source || !lg.target) continue;
            const srcName = _nodeName(lg.source).toLowerCase();
            if (srcName.indexOf("ee_soe_") === 0 || srcName.indexOf("easyeffects") >= 0) {
                const tgt = lg.target;
                if (tgt.isSink && !tgt.isStream && tgt.audio && !_isEasyEffectsSink(tgt)) {
                    return tgt;
                }
            }
        }

        const outs = _categorizedNodes.outputs;
        let fallback = null;
        for (let j = 0; j < outs.length; j++) {
            const n = outs[j];
            if (!n || !n.audio || _isEasyEffectsSink(n)) continue;
            const nm = _nodeName(n).toLowerCase();
            if (nm.indexOf("bluez_output") === 0) return n;
            if (!fallback) fallback = n;
        }
        return fallback || def;
    }
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var allNodes: (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : []
    readonly property var allLinkGroups: (Pipewire.linkGroups && Pipewire.linkGroups.values) ? Pipewire.linkGroups.values : []

    readonly property var _categorizedNodes: {
        const outputs = [];
        const inputs = [];
        const inputStreams = [];
        const videos = [];
        const list = allNodes;
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (!n) continue;
            if (n.audio) {
                if (n.isStream) {
                    if (!n.isSink) inputStreams.push(n);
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

    function isEarbudsNode(node) {
        if (!node) return false;
        const p = node.properties || ({});
        const nodeName = String(p["node.name"] || node.name || "").toLowerCase();
        const iconName = String(p["device.icon_name"] || p["device.icon-name"] || "").toLowerCase();
        const formFactor = String(p["device.form_factor"] || p["device.form-factor"] || "").toLowerCase();
        const bus = String(p["device.bus"] || "").toLowerCase();
        const hay = (
            nodeName + " " +
            String(node.nickname || "") + " " +
            String(node.description || "") + " " +
            String(p["node.description"] || "") + " " +
            String(p["device.description"] || "") + " " +
            String(p["device.product.name"] || "") + " " +
            String(p["device.profile.description"] || "")
        ).toLowerCase();

        if (/earbud|earphone|in-ear|\bbuds\b|airpod|\bpods\b|\btws\b|freebud|linkbud|pixel\s*bud|galaxy\s*bud|nothing\s*ear|\bwf-\d|beats\s*fit|powerbeats|jabra\s*elite|soundcore|earfun|tozo|moondrop|\bcmf\b|redmi|xiaomi|realme|oppo.*enco|oneplus.*bud|sony.*wf/.test(hay)) {
            return true;
        }
        const isSpeaker = /speaker|soundbar|boombox|homepod|sonos|marshall|jbl\s*(flip|charge|go|clip|xtreme|partybox)/.test(hay);
        const isBluetooth = nodeName.indexOf("bluez_output") === 0 || nodeName.indexOf("bluez.") === 0 || bus === "bluetooth";
        if (isBluetooth && !isSpeaker) {
            return true;
        }
        if (iconName.indexOf("earbud") >= 0 || iconName.indexOf("headset") >= 0 || iconName.indexOf("headphone") >= 0) {
            return true;
        }
        if (formFactor === "headset" || formFactor === "headphone") {
            return true;
        }
        return false;
    }

    readonly property bool sinkIsEarbuds: isEarbudsNode(sink)
    readonly property string outputDeviceIcon: sinkIsEarbuds ? "earbuds" : "speaker"
    function outputIconFor(node) { return isEarbudsNode(node) ? "earbuds" : "speaker"; }

    // Popups, Settings, Control Center & OSD use Lucide icon names.
    readonly property string volumeIcon: sinkMuted ? "volume-x" : outputDeviceIcon
    // Top bar ALWAYS uses JetBrainsMono Nerd Font glyphs.
    readonly property string barVolumeIcon: sinkMuted ? "" : (sinkVolume <= 0.01 ? "" : (sinkVolume < 0.5 ? "" : ""))

    readonly property string micIcon: sourceMuted ? "mic-off" : "mic"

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

    // ---- Audio Cards, Port Availability & Effects (pactl) ----

    property var audioCards: []
    property var unavailableSinkNames: ({})
    property var unavailableSourceNames: ({})
    property bool _cardsRefreshPending: false
    property bool _portsRefreshPending: false

    // ---- Mic Voice Isolation & Output EQ Preset ----
    property bool voiceIsolationEnabled: false
    property string voiceIsolationStatus: "Off"
    property string _voiceIsoModuleId: ""
    property string _voiceIsoPrevSource: ""
    property string eqPreset: "flat"     // "flat" | "bass" | "vocal" | "treble" | "cinema"
    property string eqStatus: "Flat (Default)"

    function _hasConfigKey(key) {
        const keys = Config.persistedKeys;
        return Array.isArray(keys) && keys.indexOf(key) >= 0;
    }

    function _writeConfigKey(key, value) {
        if (root._hasConfigKey(key) && typeof Config.set === "function") {
            Config.set(key, value);
        }
    }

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

    // ---- Mic Voice Isolation (module-echo-cancel WebRTC AEC) ----

    function toggleVoiceIsolation() {
        setVoiceIsolation(!root.voiceIsolationEnabled);
    }

    function setVoiceIsolation(enable) {
        const want = !!enable;
        if (voiceIsoProc.running) return;
        if (want) {
            const curSrc = (root.source && root.source.name) ? String(root.source.name) : "";
            if (curSrc && curSrc !== "dshell_voice_iso") {
                root._voiceIsoPrevSource = curSrc;
            }
            root.voiceIsolationStatus = "Enabling…";
            voiceIsoProc.command = [
                "sh", "-c",
                "EXISTING=$(pactl list short modules 2>/dev/null | awk '$2==\"module-echo-cancel\" && $0 ~ /dshell_voice_iso/ {print $1; exit}'); " +
                "if [ -n \"$EXISTING\" ]; then MOD=\"$EXISTING\"; " +
                "else MOD=$(pactl load-module module-echo-cancel source_name=dshell_voice_iso aec_method=webrtc 2>&1); RC=$?; " +
                "  if [ \"$RC\" -ne 0 ]; then printf 'ERR:%s\\n' \"$MOD\"; exit 1; fi; fi; " +
                "pactl set-default-source dshell_voice_iso >/dev/null 2>&1 || true; " +
                "printf 'OK:%s\\n' \"$MOD\""
            ];
            voiceIsoProc._targetEnabled = true;
            voiceIsoProc.running = true;
        } else {
            root.voiceIsolationStatus = "Disabling…";
            const modId = String(root._voiceIsoModuleId || "").replace(/[^0-9]/g, "");
            const prevSrc = String(root._voiceIsoPrevSource || "");
            voiceIsoProc.command = [
                "sh", "-c",
                "MOD=\"$1\"; PREV=\"$2\"; " +
                "if [ -z \"$MOD\" ]; then MOD=$(pactl list short modules 2>/dev/null | awk '$2==\"module-echo-cancel\" && $0 ~ /dshell_voice_iso/ {print $1; exit}'); fi; " +
                "if [ -n \"$MOD\" ]; then pactl unload-module \"$MOD\" >/dev/null 2>&1 || true; fi; " +
                "if [ -n \"$PREV\" ]; then pactl set-default-source \"$PREV\" >/dev/null 2>&1 || true; fi; " +
                "printf 'OFF\\n'",
                "sh", modId, prevSrc
            ];
            voiceIsoProc._targetEnabled = false;
            voiceIsoProc.running = true;
        }
    }

    Process {
        id: voiceIsoProc
        property bool _targetEnabled: false
        property string _out: ""
        stdout: StdioCollector {
            onStreamFinished: voiceIsoProc._out = String(text || "").trim()
        }
        onExited: function (exitCode) {
            const out = voiceIsoProc._out;
            voiceIsoProc._out = "";
            if (voiceIsoProc._targetEnabled) {
                if (exitCode === 0 && out.indexOf("OK:") === 0) {
                    root._voiceIsoModuleId = out.slice(3).trim();
                    root.voiceIsolationEnabled = true;
                    root.voiceIsolationStatus = "Active (WebRTC Echo Cancel)";
                    root._writeConfigKey("audioVoiceIsolation", true);
                } else {
                    root.voiceIsolationEnabled = false;
                    root.voiceIsolationStatus = "Unavailable (module-echo-cancel not supported)";
                    root._writeConfigKey("audioVoiceIsolation", false);
                }
            } else {
                root._voiceIsoModuleId = "";
                root.voiceIsolationEnabled = false;
                root.voiceIsolationStatus = "Off";
                root._writeConfigKey("audioVoiceIsolation", false);
            }
            cardsRefreshDelay.restart();
        }
    }

    // ---- Output Audio EQ Preset (EasyEffects or PipeWire fallback) ----

    readonly property var eqPresetLabels: ({
        flat: "Flat",
        bass: "Bass",
        vocal: "Vocal",
        treble: "Treble",
        cinema: "Cinema"
    })

    function setEqPreset(preset) {
        const raw = String(preset || "flat").trim().toLowerCase();
        const valid = (raw === "flat" || raw === "bass" || raw === "vocal" || raw === "treble" || raw === "cinema")
            ? raw
            : "flat";
        root.eqPreset = valid;
        root._writeConfigKey("audioEqPreset", valid);
        if (eqProc.running) return;
        eqProc._preset = valid;
        if (valid === "flat") {
            eqProc.command = [
                "sh", "-c",
                "if command -v easyeffects >/dev/null 2>&1; then " +
                "  easyeffects -b 1 >/dev/null 2>&1 || true; " +
                "  printf 'EE_FLAT\\n'; " +
                "else printf 'PW_FLAT\\n'; fi"
            ];
        } else {
            const eeName = root.eqPresetLabels[valid] || valid;
            eqProc.command = [
                "sh", "-c",
                "PRESET=\"$1\"; " +
                "if command -v easyeffects >/dev/null 2>&1; then " +
                "  easyeffects -b 2 >/dev/null 2>&1 || true; " +
                "  if easyeffects -l \"$PRESET\" >/dev/null 2>&1; then printf 'EE_OK\\n'; " +
                "  else printf 'EE_NOPRESET\\n'; fi; " +
                "else printf 'PW_FALLBACK\\n'; fi",
                "sh", eeName
            ];
        }
        eqProc.running = true;
    }

    Process {
        id: eqProc
        property string _preset: "flat"
        property string _out: ""
        stdout: StdioCollector {
            onStreamFinished: eqProc._out = String(text || "").trim()
        }
        onExited: {
            const out = eqProc._out;
            eqProc._out = "";
            const lbl = root.eqPresetLabels[eqProc._preset] || "Flat";
            if (out === "EE_FLAT") {
                root.eqStatus = "Flat (EasyEffects bypassed)";
            } else if (out === "EE_OK") {
                root.eqStatus = lbl + " (EasyEffects active)";
            } else if (out === "EE_NOPRESET") {
                root.eqStatus = lbl + " (create preset in EasyEffects)";
            } else if (out === "PW_FLAT") {
                root.eqStatus = "Flat (Default)";
            } else {
                root.eqStatus = lbl + " (PipeWire fallback — install easyeffects for live EQ)";
            }
        }
    }

    Component.onCompleted: {
        root.refreshCards();
        const cfgPreset = Config["audioEqPreset"];
        if (cfgPreset !== undefined && cfgPreset !== null && String(cfgPreset).length > 0) {
            const p = String(cfgPreset).toLowerCase();
            if (p === "flat" || p === "bass" || p === "vocal" || p === "treble" || p === "cinema") {
                root.eqPreset = p;
                root.eqStatus = (root.eqPresetLabels[p] || "Flat") + (p === "flat" ? " (Default)" : " (Saved)");
            }
        }
        const cfgIso = Config["audioVoiceIsolation"];
        if (cfgIso !== undefined && cfgIso !== null && !!cfgIso) {
            root.setVoiceIsolation(true);
        }
    }

    // ---- Node Label & Volume Helpers ----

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
