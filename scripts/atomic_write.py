#!/usr/bin/env python3
"""Atomic file writer for Quickshell services.

Reads target path from argv[1] and payload bytes from stdin, ensures the parent
directory exists, writes to a unique temporary file in the same directory,
calls fsync(), and atomically replaces the target with os.replace().
"""

import os
import stat
import sys
import tempfile


def main() -> int:
    if len(sys.argv) < 2 or not sys.argv[1].strip():
        sys.stderr.write("usage: atomic_write.py <target_path> [mode_octal]\n")
        return 2

    target = os.path.abspath(os.path.expanduser(sys.argv[1]))
    explicit_mode = None
    if len(sys.argv) >= 3 and sys.argv[2].strip():
        try:
            explicit_mode = int(sys.argv[2].strip(), 8)
        except ValueError:
            sys.stderr.write(f"invalid mode: {sys.argv[2]}\n")
            return 2

    payload = sys.stdin.buffer.read()
    parent = os.path.dirname(target) or "."
    os.makedirs(parent, exist_ok=True)

    mode = explicit_mode
    if mode is None:
        try:
            mode = stat.S_IMODE(os.stat(target).st_mode)
        except OSError:
            mode = 0o644

    base = os.path.basename(target) or "file"
    fd, tmp_path = tempfile.mkstemp(prefix=f".{base}.", suffix=".tmp", dir=parent)
    try:
        try:
            os.fchmod(fd, mode)
        except OSError:
            pass
        with os.fdopen(fd, "wb") as handle:
            handle.write(payload)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(tmp_path, target)
    except Exception:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
