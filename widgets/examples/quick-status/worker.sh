#!/usr/bin/sh
# Sandboxed widget helper script executed via `dshell-ctl widget exec`.
# Runs inside bubblewrap (read-only system + package dir, private /tmp,
# network unshared unless `network` permission is also granted).
label="${1:-Widget}"
printf '%s · %s (pid=%s)\n' "$label" "$(date '+%H:%M:%S')" "$$"
