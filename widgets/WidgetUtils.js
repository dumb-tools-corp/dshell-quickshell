.pragma library

// Shared helpers for launching terminals, browsers, and files safely across setups.

function terminalExecArgs(termCmd, execArgv) {
    const raw = String(termCmd || "ghostty").trim() || "ghostty";
    const parts = raw.split(/\s+/).filter(function (s) { return s.length > 0; });
    const bin = parts.length > 0 ? parts[0] : "ghostty";
    const extra = parts.slice(1);
    const base = bin.slice(bin.lastIndexOf("/") + 1).toLowerCase();
    const argv = Array.isArray(execArgv) ? execArgv.map(function (a) { return String(a); }) : [];

    if (argv.length === 0) {
        return parts;
    }

    // Terminals that take `start -- <cmd...>`
    if (base === "wezterm") {
        if (extra.length > 0 && extra[0] === "start") {
            return [bin].concat(extra, ["--"], argv);
        }
        return [bin].concat(extra, ["start", "--"], argv);
    }

    // Terminals that take `-- <cmd...>` directly (no -e flag)
    if (base === "kitty" || base === "gnome-terminal" || base === "ptyxis" || base === "kgx") {
        return [bin].concat(extra, ["--"], argv);
    }

    // Default (`ghostty`, `alacritty`, `foot`, `footclient`, `konsole`, `xterm`, `urxvt`, `st`, etc.)
    return [bin].concat(extra, ["-e"], argv);
}

function browserLaunchCmd(configuredBrowser) {
    const cfg = String(configuredBrowser || "").trim();
    return [
        "sh", "-c",
        "if [ -n \"$1\" ] && command -v \"$1\" >/dev/null 2>&1; then exec \"$1\"; " +
        "elif [ -n \"$BROWSER\" ]; then " +
        "  b=\"${BROWSER%%:*}\"; " +
        "  if [ -n \"$b\" ] && command -v \"$b\" >/dev/null 2>&1; then exec \"$b\"; fi; " +
        "fi; " +
        "if command -v xdg-open >/dev/null 2>&1; then exec xdg-open https://; " +
        "else exec firefox; fi",
        "_", cfg
    ];
}

function fileManagerLaunchCmd(targetPath) {
    const p = String(targetPath || "").trim();
    return [
        "sh", "-c",
        "target=\"$1\"; [ -z \"$target\" ] && target=\"$HOME\"; " +
        "if command -v xdg-open >/dev/null 2>&1; then exec xdg-open \"$target\"; " +
        "elif command -v nautilus >/dev/null 2>&1; then exec nautilus \"$target\"; " +
        "elif command -v thunar >/dev/null 2>&1; then exec thunar \"$target\"; " +
        "elif command -v dolphin >/dev/null 2>&1; then exec dolphin \"$target\"; " +
        "fi",
        "_", p
    ];
}

// Parse a Freedesktop .desktop file ([Desktop Entry] and [Desktop Action <id>] groups).
function parseDesktopEntry(rawText) {
    const text = String(rawText || "");
    if (!text.trim()) {
        return { valid: false, type: "", name: "", comment: "", icon: "", exec: "", url: "", terminal: false, workDir: "", actions: [] };
    }
    const lines = text.split(/\r?\n/);
    let section = "";
    const entry = {};
    const actionMap = {};

    for (let i = 0; i < lines.length; i++) {
        const line = lines[i].trim();
        if (!line || line.charAt(0) === "#") continue;
        if (line.charAt(0) === "[" && line.charAt(line.length - 1) === "]") {
            section = line.slice(1, -1).trim();
            continue;
        }
        const eq = line.indexOf("=");
        if (eq <= 0) continue;
        const key = line.slice(0, eq).trim();
        const val = line.slice(eq + 1).trim();
        // Skip localized keys like Name[fr] so the canonical unlocalized value always wins
        if (key.indexOf("[") >= 0) continue;

        if (section === "Desktop Entry") {
            if (!entry.hasOwnProperty(key)) entry[key] = val;
        } else if (section.indexOf("Desktop Action ") === 0) {
            const actId = section.slice("Desktop Action ".length).trim();
            if (!actId) continue;
            if (!actionMap[actId]) actionMap[actId] = {};
            if (!actionMap[actId].hasOwnProperty(key)) actionMap[actId][key] = val;
        }
    }

    const rawActions = String(entry.Actions || "").split(";").map(function (s) { return s.trim(); }).filter(function (s) { return s.length > 0; });
    const actions = [];
    for (let j = 0; j < rawActions.length; j++) {
        const id = rawActions[j];
        const a = actionMap[id];
        if (!a || !a.Exec) continue;
        actions.push({
            id: id,
            name: String(a.Name || id),
            exec: String(a.Exec || ""),
            icon: String(a.Icon || "")
        });
    }

    const type = String(entry.Type || "Application");
    const name = String(entry.Name || entry.GenericName || "");
    const exec = String(entry.Exec || "");
    const url = String(entry.URL || "");
    const valid = name.length > 0 || exec.length > 0 || url.length > 0;

    return {
        valid: valid,
        type: type,
        name: name,
        comment: String(entry.Comment || entry.GenericName || ""),
        icon: String(entry.Icon || ""),
        exec: exec,
        url: url,
        terminal: String(entry.Terminal || "").toLowerCase() === "true",
        workDir: String(entry.Path || ""),
        actions: actions
    };
}

// Tokenize and expand a Freedesktop .desktop Exec= string into an argv array.
function parseDesktopExecArgs(execStr, desktopFilePath, appName, iconName) {
    const s = String(execStr || "").trim();
    if (!s) return [];
    const tokens = [];
    let cur = "";
    let inDouble = false;
    let inSingle = false;
    let hasToken = false;

    for (let i = 0; i < s.length; i++) {
        const ch = s.charAt(i);
        if (inDouble) {
            if (ch === "\\" && i + 1 < s.length) {
                cur += s.charAt(++i);
            } else if (ch === "\"") {
                inDouble = false;
            } else {
                cur += ch;
            }
            hasToken = true;
        } else if (inSingle) {
            if (ch === "'") {
                inSingle = false;
            } else {
                cur += ch;
            }
            hasToken = true;
        } else if (ch === "\"") {
            inDouble = true;
            hasToken = true;
        } else if (ch === "'") {
            inSingle = true;
            hasToken = true;
        } else if (ch === "\\" && i + 1 < s.length) {
            cur += s.charAt(++i);
            hasToken = true;
        } else if (/\s/.test(ch)) {
            if (hasToken) {
                tokens.push(cur);
                cur = "";
                hasToken = false;
            }
        } else {
            cur += ch;
            hasToken = true;
        }
    }
    if (hasToken) tokens.push(cur);

    const out = [];
    const dropCodes = { "%f": true, "%F": true, "%u": true, "%U": true, "%d": true, "%D": true, "%n": true, "%N": true, "%v": true, "%m": true };
    for (let j = 0; j < tokens.length; j++) {
        const tok = tokens[j];
        if (dropCodes[tok]) continue;
        if (tok === "%i") {
            if (iconName) {
                out.push("--icon");
                out.push(String(iconName));
            }
            continue;
        }
        if (tok === "%c") {
            if (appName) out.push(String(appName));
            continue;
        }
        if (tok === "%k") {
            if (desktopFilePath) out.push(String(desktopFilePath));
            continue;
        }
        const expanded = tok
            .replace(/%c/g, String(appName || ""))
            .replace(/%k/g, String(desktopFilePath || ""))
            .replace(/%[fFuUdDnNvm]/g, "")
            .replace(/%%/g, "%");
        if (expanded.length > 0) out.push(expanded);
    }
    return out;
}
