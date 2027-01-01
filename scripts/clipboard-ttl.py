#!/usr/bin/env python3
"""Enforce a 90-minute (5400s) TTL on clipboard history (cliphist) and active selection."""

import json
import os
import shutil
import subprocess
import time

TTL_SECONDS = 90 * 60  # 1 hour 30 minutes


def _state_path() -> str:
    base = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
    return os.path.join(base, "dshell", "clipboard-ttl.json")


def _cliphist_db_path() -> str:
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    return os.path.join(base, "cliphist", "db")


def _load_seen(path: str) -> dict[str, float]:
    try:
        with open(path, "r", encoding="utf-8") as f:
            raw = json.load(f)
        if isinstance(raw, dict):
            out: dict[str, float] = {}
            for k, v in raw.items():
                try:
                    out[str(k)] = float(v)
                except (TypeError, ValueError):
                    continue
            return out
    except (OSError, json.JSONDecodeError):
        pass
    return {}


def _save_seen(path: str, seen: dict[str, float]) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(seen, f)
    try:
        os.chmod(tmp, 0o600)
    except OSError:
        pass
    os.replace(tmp, path)


def _wipe_clipboard() -> None:
    if shutil.which("cliphist"):
        subprocess.run(["cliphist", "wipe"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if shutil.which("wl-copy"):
        subprocess.run(["wl-copy", "--clear"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    rt = os.environ.get("XDG_RUNTIME_DIR", "")
    if rt:
        cache_dir = os.path.join(rt, "qs-launcher")
        if os.path.isdir(cache_dir):
            shutil.rmtree(cache_dir, ignore_errors=True)


def _next_check_sec(now: float, seen: dict[str, float]) -> int:
    if not seen:
        return 0
    oldest = min(seen.values())
    rem = int(TTL_SECONDS - (now - oldest)) + 2
    return max(15, min(TTL_SECONDS + 5, rem))


def main() -> int:
    if not shutil.which("cliphist"):
        print(json.dumps({"ok": True, "deleted": 0, "wiped": False, "remaining": 0, "nextCheckSec": 0, "note": "cliphist missing"}))
        return 0

    now = time.time()
    db_path = _cliphist_db_path()
    db_mtime = 0.0
    if os.path.isfile(db_path):
        try:
            db_mtime = float(os.path.getmtime(db_path))
        except OSError:
            db_mtime = 0.0

    state_file = _state_path()
    prev_seen = _load_seen(state_file)
    was_empty = len(prev_seen) == 0

    res = subprocess.run(["cliphist", "list"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    raw_lines = [ln for ln in res.stdout.split(b"\n") if ln]

    if not raw_lines:
        if db_mtime > 0 and (now - db_mtime) >= TTL_SECONDS:
            _wipe_clipboard()
            _save_seen(state_file, {})
            print(json.dumps({"ok": True, "deleted": 0, "wiped": True, "remaining": 0, "nextCheckSec": 0}))
            return 0
        if prev_seen:
            _save_seen(state_file, {})
        print(json.dumps({"ok": True, "deleted": 0, "wiped": False, "remaining": 0, "nextCheckSec": 0}))
        return 0

    next_seen: dict[str, float] = {}
    deleted = 0
    newest_ts = 0.0

    for raw_line in raw_lines:
        tab_idx = raw_line.find(b"\t")
        if tab_idx <= 0:
            continue
        item_id = raw_line[:tab_idx].decode("ascii", errors="ignore").strip()
        if not item_id:
            continue
        if item_id in prev_seen:
            ts = prev_seen[item_id]
        elif was_empty and db_mtime > 0:
            ts = db_mtime
        else:
            ts = now

        if (now - ts) >= TTL_SECONDS:
            subprocess.run(["cliphist", "delete"], input=raw_line, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            deleted += 1
        else:
            next_seen[item_id] = ts
            if ts > newest_ts:
                newest_ts = ts

    wiped = False
    remaining = len(next_seen)
    if remaining == 0 or (db_mtime > 0 and (now - db_mtime) >= TTL_SECONDS) or (newest_ts > 0 and (now - newest_ts) >= TTL_SECONDS):
        _wipe_clipboard()
        next_seen = {}
        remaining = 0
        wiped = True

    _save_seen(state_file, next_seen)
    print(json.dumps({
        "ok": True,
        "deleted": deleted,
        "wiped": wiped,
        "remaining": remaining,
        "nextCheckSec": _next_check_sec(now, next_seen),
    }))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
