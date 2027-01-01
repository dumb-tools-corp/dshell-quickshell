"""Shared CLI/JSON/subprocess utilities for structured Settings helper scripts."""

import argparse
import json
import os
import subprocess
import sys


class JsonArgumentParser(argparse.ArgumentParser):
    """ArgumentParser that reports errors via ValueError instead of exiting with usage."""

    def error(self, message):
        raise ValueError(message)


def emit(payload):
    """Write a single JSON object line to stdout, ignoring BrokenPipeError."""
    try:
        sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        pass


def run(cmd, timeout=15):
    """Run argv without a shell, returning a structured dict and never raising."""
    try:
        proc = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            errors="replace",
            timeout=timeout,
        )
        return {
            "rc": proc.returncode,
            "out": proc.stdout or "",
            "err": proc.stderr or "",
            "missing": False,
        }
    except FileNotFoundError:
        return {
            "rc": 127,
            "out": "",
            "err": "command not found: " + str(cmd[0]),
            "missing": True,
        }
    except subprocess.TimeoutExpired:
        return {"rc": 124, "out": "", "err": "command timed out", "missing": False}
    except Exception as exc:  # noqa: BLE001 - never leak tracebacks to QML
        return {"rc": -1, "out": "", "err": str(exc), "missing": False}


def fmt_bytes(num):
    try:
        value = float(num or 0)
    except (TypeError, ValueError):
        value = 0.0
    if value < 1024:
        return f"{int(value)} B"
    units = ["B", "KiB", "MiB", "GiB", "TiB", "PiB"]
    idx = 0
    while value >= 1024 and idx < len(units) - 1:
        value /= 1024.0
        idx += 1
    return f"{value:.1f} {units[idx]}"


def home_dir():
    return os.path.realpath(os.path.expanduser("~"))


def parse_bool_arg(value):
    text = str(value or "").strip().lower()
    if text in ("true", "1", "yes", "on"):
        return True
    if text in ("false", "0", "no", "off"):
        return False
    raise ValueError("expected true or false")
