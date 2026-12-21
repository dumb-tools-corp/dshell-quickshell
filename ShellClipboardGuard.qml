import QtQuick
import Quickshell
import Quickshell.Io

// Automatically wipes clipboard history (preserving pinned clips) after 5 hours of inactivity.
Scope {
    id: guard

    Process {
        id: clipboardInactivityGuard
        command: [
            "sh", "-c",
            "DB=\"${XDG_CACHE_HOME:-$HOME/.cache}/cliphist/db\"; " +
            "if [ ! -f \"$DB\" ]; then exit 0; fi; " +
            "MTIME=$(stat -c %Y \"$DB\" 2>/dev/null || echo 0); " +
            "NOW=$(date +%s); " +
            "AGE=$((NOW - MTIME)); " +
            "if [ \"$MTIME\" -gt 0 ] && [ \"$AGE\" -ge 18000 ]; then " +
            "  if [ -n \"$(cliphist list 2>/dev/null | head -n 1)\" ]; then " +
            "    cliphist wipe >/dev/null 2>&1 || true; " +
            "    wl-copy --clear >/dev/null 2>&1 || true; " +
            "    if [ -n \"$XDG_RUNTIME_DIR\" ]; then rm -rf \"$XDG_RUNTIME_DIR/qs-launcher\" >/dev/null 2>&1 || true; fi; " +
            "  fi; " +
            "fi"
        ]
    }

    Timer {
        id: clipboardInactivityBootTimer
        interval: 8000
        repeat: false
        running: true
        onTriggered: if (!clipboardInactivityGuard.running) clipboardInactivityGuard.running = true
    }

    Timer {
        id: clipboardInactivityTimer
        interval: 5 * 60 * 1000
        repeat: true
        running: !ShellState.screenLocked
        onTriggered: if (!clipboardInactivityGuard.running) clipboardInactivityGuard.running = true
    }
}
