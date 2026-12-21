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
