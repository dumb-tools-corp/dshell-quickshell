.pragma library

// Pure helper functions for the TinyASR / WhisperFlow dictation service.

var TERMINAL_CLASSES = [
    "ghostty",
    "com.mitchellh.ghostty",
    "kitty",
    "alacritty",
    "foot",
    "footclient",
    "wezterm",
    "org.wezfurlong.wezterm",
    "konsole",
    "org.kde.konsole",
    "gnome-terminal",
    "org.gnome.terminal",
    "org.gnome.console",
    "kgx",
    "tilix",
    "terminator",
    "xterm",
    "urxvt",
    "rio",
    "st",
    "st-256color"
];

function isTerminalWindowClass(winClass) {
    var c = String(winClass || "").trim().toLowerCase();
    if (!c) return false;
    for (var i = 0; i < TERMINAL_CLASSES.length; i++) {
        if (c === TERMINAL_CLASSES[i]) return true;
    }
    return c.indexOf("terminal") >= 0 || c.indexOf("ghostty") >= 0 || c.indexOf("kitty") >= 0;
}

function parseVocabulary(raw) {
    var out = [];
    var seen = {};
    if (Array.isArray(raw)) {
        for (var i = 0; i < raw.length; i++) {
            var w = String(raw[i] || "").trim();
            var k = w.toLowerCase();
            if (w && !seen[k]) {
                seen[k] = true;
                out.push(w);
            }
        }
        return out;
    }
    var parts = String(raw || "").split(/[\n,;]+/);
    for (var j = 0; j < parts.length; j++) {
        var tok = parts[j].trim();
        var lk = tok.toLowerCase();
        if (tok && !seen[lk]) {
            seen[lk] = true;
            out.push(tok);
        }
    }
    return out;
}

function normalizeSnippets(raw) {
    var out = [];
    if (!Array.isArray(raw)) return out;
    for (var i = 0; i < raw.length; i++) {
        var it = raw[i];
        if (!it || typeof it !== "object") continue;
        var trigger = String(it.trigger || "").trim();
        var value = String(it.value || "");
        if (trigger.length > 0 && value.length > 0) {
            out.push({ trigger: trigger, value: value });
        }
    }
    return out;
}

function snippetsToMap(snippets) {
    var norm = normalizeSnippets(snippets);
    var map = {};
    for (var i = 0; i < norm.length; i++) {
        map[norm[i].trigger] = norm[i].value;
    }
    return map;
}

function collectContextWords(vocabRaw, snippetsRaw) {
    var base = parseVocabulary(vocabRaw);
    var seen = {};
    var out = [];
    for (var i = 0; i < base.length; i++) {
        var k = base[i].toLowerCase();
        if (!seen[k]) {
            seen[k] = true;
            out.push(base[i]);
        }
    }
    var snips = normalizeSnippets(snippetsRaw);
    for (var j = 0; j < snips.length; j++) {
        var t = snips[j].trigger;
        var tk = t.toLowerCase();
        if (t && !seen[tk]) {
            seen[tk] = true;
            out.push(t);
        }
    }
    return out;
}

function buildStartCommand(cfg) {
    var c = cfg || {};
    var mode = String(c.lang || "en").trim();
    if (!mode) mode = "en";
    var model = String(c.model || "en-es-it-pt").trim();
    if (!model) model = "en-es-it-pt";
    return {
        cmd: "start",
        model: model,
        lang: mode,
        beam: Math.max(1, Math.min(8, Math.round(Number(c.beam) || 4))),
        auto_para: c.autoPara !== false,
        clean_fillers: c.cleanFillers !== false,
        voice_commands: c.voiceCommands !== false,
        self_corrections: c.selfCorrections !== false,
        source: String(c.source || ""),
        auto_stop_silence_ms: Math.max(0, Math.round(Number(c.autoStopMs) || 0)),
        context_words: collectContextWords(c.vocabulary, c.snippets),
        replacements: snippetsToMap(c.snippets)
    };
}

function formatElapsed(ms) {
    var totalSec = Math.max(0, Math.floor((Number(ms) || 0) / 1000));
    var mins = Math.floor(totalSec / 60);
    var secs = totalSec % 60;
    return mins + ":" + (secs < 10 ? ("0" + secs) : String(secs));
}

function langBadge(lang) {
    var s = String(lang || "en").trim();
    if (!s) return "EN";
    if (s.toLowerCase() === "auto") return "AUTO";
    var base = s.split(/[-_]/)[0];
    return base.toUpperCase().slice(0, 4);
}

function appendHistory(existing, entry, maxItems) {
    var cap = Math.max(1, Number(maxItems) || 40);
    var text = entry && entry.text ? String(entry.text).trim() : "";
    if (!text) return Array.isArray(existing) ? existing.slice(0, cap) : [];
    var item = {
        id: String(entry.id || (Date.now() + "-" + Math.floor(Math.random() * 10000))),
        text: text,
        raw: String(entry.raw || text),
        lang: String(entry.lang || "en"),
        words: Math.max(1, Math.round(Number(entry.words) || text.split(/\s+/).length)),
        durationMs: Math.max(0, Math.round(Number(entry.durationMs) || 0)),
        timestamp: Number(entry.timestamp) || Date.now()
    };
    var out = [item];
    if (Array.isArray(existing)) {
        for (var i = 0; i < existing.length && out.length < cap; i++) {
            var cur = existing[i];
            if (cur && typeof cur === "object" && String(cur.text || "").trim().length > 0) {
                out.push(cur);
            }
        }
    }
    return out;
}

function resolveInjectStrategy(mode, winClass) {
    var m = String(mode || "auto").trim().toLowerCase();
    if (m === "copy") return "copy";
    if (m === "type") return "type";
    // "auto" and "paste" both use clipboard-preserving smart paste (most reliable across
    // Wayland, XWayland, Electron, Chromium, GTK, Qt, and Unicode / multi-paragraph output).
    return isTerminalWindowClass(winClass) ? "paste_terminal" : "paste_gui";
}

function availableLangsForPack(packs, packId) {
    var pid = String(packId || "").trim();
    if (Array.isArray(packs)) {
        for (var i = 0; i < packs.length; i++) {
            if (packs[i] && packs[i].id === pid && Array.isArray(packs[i].langs)) {
                return packs[i].langs.slice();
            }
        }
    }
    return ["en", "es", "it", "pt"];
}
