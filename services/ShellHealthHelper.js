.pragma library

// Pure parsing, issue-tracking, and probe-command helpers for ShellHealth.qml.

var WATCHED_UNITS = [
    "dshell-screensaver.service",
    "cliphist.service",
    "dtheme-watch.service",
    "hypridle.service",
    "awww-daemon.service"
];

var CORE_TOOLS = ["hyprctl", "python3", "pactl"];

var UPDATES_PROBE_SCRIPT =
    "if command -v checkupdates >/dev/null 2>&1; then " +
    "  c=$(timeout 15 checkupdates 2>/dev/null | wc -l); echo \"PACMAN|1|${c:-0}\"; " +
    "elif command -v pacman >/dev/null 2>&1; then " +
    "  c=$(timeout 10 pacman -Qu 2>/dev/null | wc -l); echo \"PACMAN|1|${c:-0}\"; " +
    "else echo 'PACMAN|0|0'; fi; " +
    "if command -v paru >/dev/null 2>&1; then " +
    "  c=$(timeout 15 paru -Qua 2>/dev/null | wc -l); echo \"YAY|1|${c:-0}\"; " +
    "elif command -v yay >/dev/null 2>&1; then " +
    "  c=$(timeout 15 yay -Qua 2>/dev/null | wc -l); echo \"YAY|1|${c:-0}\"; " +
    "else echo 'YAY|0|0'; fi; " +
    "if command -v flatpak >/dev/null 2>&1; then " +
    "  c=$(timeout 15 flatpak remote-ls --updates --columns=application 2>/dev/null | grep -c '\\S' || true); echo \"FLATPAK|1|${c:-0}\"; " +
    "else echo 'FLATPAK|0|0'; fi";

var SERVICE_WATCHDOG_SCRIPT =
    "command -v systemctl >/dev/null 2>&1 || exit 0; " +
    "raw=$(systemctl --user show --property=Id,LoadState,ActiveState --value " +
    "dsearch.service dsearch-daemon.service dshell-screensaver.service cliphist.service dtheme-watch.service hypridle.service awww-daemon.service 2>/dev/null); " +
    "dunit=''; dst=''; " +
    "printf '%s\\n\\n' \"$raw\" | awk -v RS='' -v FS='\\n' '{" +
    "  id=$1; load=$2; act=$3; " +
    "  if (load != \"loaded\") next; " +
    "  if (id == \"dsearch.service\" || id == \"dsearch-daemon.service\") { " +
    "    if (!dseen) { dseen=1; print \"DSEARCH_CAND|\" id \"|\" act; } " +
    "  } else { " +
    "    print \"UNIT|\" id \"|\" (act != \"\" ? act : \"unknown\"); " +
    "  }" +
    "}' | while IFS='|' read -r kind a b; do " +
    "  if [ \"$kind\" = DSEARCH_CAND ]; then " +
    "    if [ \"$b\" = active ]; then echo 'DSEARCH|active'; " +
    "    elif systemctl --user start \"$a\" >/dev/null 2>&1; then echo 'DSEARCH|restarted'; " +
    "    else echo 'DSEARCH|failed'; fi; " +
    "  else printf '%s|%s|%s\\n' \"$kind\" \"$a\" \"$b\"; fi; " +
    "done; " +
    "SDIR=\"$1\"; TDIR=/usr/share/sddm/themes/quickshell-lock; " +
    "if [ -d \"$SDIR\" ] && [ -d \"$TDIR\" ]; then " +
    "  drifted=0; " +
    "  for f in \"$SDIR\"/*.qml \"$SDIR\"/*.js; do " +
    "    [ -f \"$f\" ] || continue; " +
    "    bn=$(basename -- \"$f\"); " +
    "    if [ ! -f \"$TDIR/$bn\" ] || ! cmp -s -- \"$f\" \"$TDIR/$bn\"; then " +
    "      if [ -w \"$TDIR\" ]; then " +
    "        tmp=$(mktemp \"$TDIR/.sync.XXXXXX\" 2>/dev/null) || tmp=''; " +
    "        if [ -n \"$tmp\" ] && cp -f -- \"$f\" \"$tmp\" && chmod 664 -- \"$tmp\" && mv -f -- \"$tmp\" \"$TDIR/$bn\"; then :; else rm -f -- \"$tmp\" 2>/dev/null || true; drifted=1; fi; " +
    "      else drifted=1; fi; " +
    "    fi; " +
    "  done; " +
    "  if [ \"$drifted\" = 0 ]; then echo 'SDDM|synced'; else echo 'SDDM|drifted'; fi; " +
    "fi";

var DEPENDENCY_PROBE_SCRIPT =
    "for bin in hyprctl python3 pactl nmcli bluetoothctl powerprofilesctl brightnessctl grim slurp wl-copy cliphist awww dsearch; do " +
    "  command -v \"$bin\" >/dev/null 2>&1 || printf '%s\\n' \"$bin\"; " +
    "done";

function countAlerts(issues) {
    var c = 0;
    if (!Array.isArray(issues)) return 0;
    for (var i = 0; i < issues.length; i++) {
        var it = issues[i];
        if (it && (it.severity === "error" || it.severity === "warning")) c++;
    }
    return c;
}

function computeAlertSeverity(issues) {
    var sev = "";
    if (!Array.isArray(issues)) return "";
    for (var i = 0; i < issues.length; i++) {
        var it = issues[i];
        if (!it) continue;
        if (it.severity === "error") return "error";
        if (it.severity === "warning") sev = "warning";
    }
    return sev;
}

function upsertIssue(issues, id, msg, severity, nowMs) {
    var key = String(id || "").trim();
    var message = String(msg || "").trim();
    if (!key || !message) return null;
    var sev = (severity === "error" || severity === "info") ? severity : "warning";
    var next = Array.isArray(issues) ? issues.slice() : [];
    var found = false;
    for (var i = 0; i < next.length; i++) {
        if (next[i] && next[i].id === key) {
            next[i] = { id: key, message: message, severity: sev, ts: nowMs };
            found = true;
            break;
        }
    }
    if (!found) {
        next.push({ id: key, message: message, severity: sev, ts: nowMs });
    }
    return next;
}

function removeIssue(issues, id) {
    var key = String(id || "").trim();
    if (!key || !Array.isArray(issues) || issues.length === 0) return null;
    var next = issues.filter(function (it) { return it && it.id !== key; });
    return next.length !== issues.length ? next : null;
}

function buildUpgradePlan(pacmanUpdates, hasPacman, yayUpdates, hasYay, flatpakUpdates, hasFlatpak) {
    var flags = [];
    var parts = [];
    var needPacman = pacmanUpdates > 0 && hasPacman;
    var needYay = yayUpdates > 0 && hasYay;
    var needFlatpak = flatpakUpdates > 0 && hasFlatpak;
    if (needPacman) {
        flags.push("--pacman");
        parts.push(pacmanUpdates + " Pacman");
    }
    if (needYay) {
        flags.push("--yay");
        parts.push(yayUpdates + " AUR");
    }
    if (needFlatpak) {
        flags.push("--flatpak");
        parts.push(flatpakUpdates + " Flatpak");
    }
    return {
        flags: flags,
        parts: parts,
        flatpakOnly: !needPacman && !needYay && needFlatpak
    };
}

function parseUpgradeLine(rawLine) {
    var line = String(rawLine || "").trim();
    if (!line) return null;
    if (line === "AUTH_OK") return { kind: "auth_ok" };
    if (line === "AUTH_FAIL") return { kind: "auth_fail" };
    if (line.indexOf("STAGE|") === 0) return { kind: "stage", text: line.slice(6) };
    if (line.indexOf("LOG|") === 0) return { kind: "log", text: line.slice(4) };
    if (line.indexOf("DONE|") === 0) {
        var rest = line.slice(5);
        var sep = rest.indexOf("|");
        var rc = sep >= 0 ? (parseInt(rest.slice(0, sep)) || 0) : (parseInt(rest) || 0);
        var msg = sep >= 0 ? rest.slice(sep + 1).trim() : "";
        return { kind: "done", rc: rc, msg: msg };
    }
    return null;
}

function parseProcStatus(raw) {
    var out = { hasRss: false, rssMb: 0, hasAnon: false, anonMb: 0 };
    var lines = String(raw || "").split(/\r?\n/);
    for (var i = 0; i < lines.length; i++) {
        var ln = lines[i];
        if (ln.indexOf("VmRSS:") === 0) {
            out.hasRss = true;
            out.rssMb = (parseFloat(ln.slice(6).trim()) || 0) / 1024.0;
        } else if (ln.indexOf("RssAnon:") === 0) {
            out.hasAnon = true;
            out.anonMb = (parseFloat(ln.slice(8).trim()) || 0) / 1024.0;
        }
    }
    return out;
}

function parseUpdatesProbe(raw) {
    var out = {};
    var lines = String(raw || "").split(/\r?\n/);
    for (var i = 0; i < lines.length; i++) {
        var p = lines[i].trim().split("|");
        if (p.length < 3) continue;
        var avail = p[1] === "1";
        var cnt = Math.max(0, parseInt(p[2]) || 0);
        if (p[0] === "PACMAN") { out.hasPacman = avail; out.pacmanUpdates = cnt; }
        else if (p[0] === "YAY") { out.hasYay = avail; out.yayUpdates = cnt; }
        else if (p[0] === "FLATPAK") { out.hasFlatpak = avail; out.flatpakUpdates = cnt; }
    }
    return out;
}

function parseServiceWatchdog(raw) {
    var lines = String(raw || "").split(/\r?\n/);
    var map = {};
    var sawDsearch = false;
    var dsearchFailed = false;
    var sddmState = "";
    var unitIssues = [];
    for (var i = 0; i < lines.length; i++) {
        var ln = lines[i].trim();
        if (!ln) continue;
        var parts = ln.split("|");
        if (parts[0] === "DSEARCH" && parts.length >= 2) {
            sawDsearch = true;
            dsearchFailed = parts[1].trim() === "failed";
        } else if (parts[0] === "SDDM" && parts.length >= 2) {
            sddmState = parts[1].trim();
        } else if (parts[0] === "UNIT" && parts.length >= 3) {
            var u = parts[1].trim();
            var st = parts[2].trim();
            map[u] = st;
            unitIssues.push({ unit: u, state: st });
        }
    }
    return {
        sawDsearch: sawDsearch,
        dsearchFailed: dsearchFailed,
        sddmState: sddmState,
        unitStates: map,
        unitIssues: unitIssues
    };
}

function parseMissingTools(raw) {
    var lines = String(raw || "").split(/\r?\n/)
        .map(function (s) { return s.trim(); })
        .filter(function (s) { return s.length > 0; });
    var missingCore = [];
    for (var i = 0; i < CORE_TOOLS.length; i++) {
        if (lines.indexOf(CORE_TOOLS[i]) >= 0) missingCore.push(CORE_TOOLS[i]);
    }
    var optionalMissing = lines.filter(function (t) { return CORE_TOOLS.indexOf(t) < 0; });
    return {
        missingTools: lines,
        missingCore: missingCore,
        optionalMissing: optionalMissing
    };
}
