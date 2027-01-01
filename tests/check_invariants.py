#!/usr/bin/env python3
"""Structural invariant checks for Quickshell QML and Hyprland Lua configs.

Catches recurring bug classes before reload:
  1. Missing relative root import (`import ".."` / `import "../.."`) in nested QML
     files that reference root singletons (Config, Theme, ShellState, etc.).
  2. Duplicate `Component.onCompleted` / `Component.onDestruction` handlers on the
     same QML object block.
  3. Broken Hyprland Lua syntax or invalid `hyprctl dispatch 'hl.` calls.
  4. Optional `--live-log` scan of the running Quickshell reload log for
     ReferenceError / failed reload / property set multiple times.
"""

import argparse
import glob
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EXCLUDED_PREFIXES = ("sddm/", "widgets/examples/", ".git/", "tests/", "docs/")

ROOT_SINGLETONS = (
    "Config",
    "Theme",
    "ShellState",
    "ShellGeometry",
    "UxTokens",
    "HyprSettings",
    "Notify",
    "Audio",
    "Dictation",
    "Battery",
    "Brightness",
    "NightLight",
    "Caffeine",
    "FocusModes",
    "Network",
    "Bluetooth",
    "IconMap",
    "PrivacyMonitor",
    "Accessibility",
    "AppMenu",
    "MonitorTopology",
    "Drives",
)
SINGLETON_RE = re.compile(r"\b(" + "|".join(ROOT_SINGLETONS) + r")\.")


def _strip_comments(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    text = re.sub(r"//[^\n]*", "", text)
    return text


def check_root_imports() -> list[str]:
    errors: list[str] = []
    for path in sorted(glob.glob("**/*.qml", recursive=True)):
        if path.startswith(EXCLUDED_PREFIXES):
            continue
        depth = path.count("/")
        if depth == 0:
            continue
        with open(path, "r", encoding="utf-8") as f:
            raw = f.read()
        code = _strip_comments(raw)
        if re.search(r"^\s*Singleton\s*\{", code, flags=re.M) and not re.search(
            r"^\s*import\s+Quickshell\b", code, flags=re.M
        ):
            errors.append(f"{path}: uses `Singleton {{ ... }}` without `import Quickshell`")
        used = sorted(set(SINGLETON_RE.findall(code)))
        if not used:
            continue
        expected_rel = "/".join([".."] * depth)
        has_import = bool(
            re.search(rf'^\s*import\s+"{re.escape(expected_rel)}"', code, flags=re.M)
        )
        if not has_import:
            errors.append(
                f"{path}: references root singleton(s) {', '.join(used)} without `import \"{expected_rel}\"`"
            )
    return errors


def check_duplicate_lifecycle_handlers() -> list[str]:
    errors: list[str] = []
    for path in sorted(glob.glob("**/*.qml", recursive=True)):
        if path.startswith(EXCLUDED_PREFIXES):
            continue
        with open(path, "r", encoding="utf-8") as f:
            lines = f.read().splitlines()

        # Track brace-depth scopes; each entry maps handler name -> first line number
        stack: list[dict[str, int]] = []
        in_block_comment = False
        for lineno, line in enumerate(lines, 1):
            clean = line
            if in_block_comment:
                end = clean.find("*/")
                if end < 0:
                    continue
                clean = clean[end + 2 :]
                in_block_comment = False
            while "/*" in clean:
                start = clean.find("/*")
                end = clean.find("*/", start + 2)
                if end < 0:
                    clean = clean[:start]
                    in_block_comment = True
                    break
                clean = clean[:start] + clean[end + 2 :]
            clean = re.sub(r"//.*$", "", clean)
            # Strip string literals so braces inside strings don't skew depth
            clean_nobrace = re.sub(r'"(?:\\.|[^"\\])*"', '""', clean)
            clean_nobrace = re.sub(r"'(?:\\.|[^'\\])*'", "''", clean_nobrace)

            m = re.match(r"^\s*Component\.(onCompleted|onDestruction)\s*:", clean_nobrace)
            if m and stack:
                handler = m.group(1)
                scope = stack[-1]
                if handler in scope:
                    errors.append(
                        f"{path}:{lineno}: duplicate Component.{handler} (first defined at line {scope[handler]})"
                    )
                else:
                    scope[handler] = lineno

            for ch in clean_nobrace:
                if ch == "{":
                    stack.append({})
                elif ch == "}":
                    if stack:
                        stack.pop()
    return errors


NON_PERSISTED_CONFIG_KEYS = {
    "isLoaded",
    "notificationSnoozedUntil",
    "desktopWidgetData",
    "desktopLayoutRevision",
}


def check_config_persisted_keys() -> list[str]:
    """Ensure Config.qml writable public properties, persistedKeys, and Config.set() calls stay in sync."""
    errors: list[str] = []
    config_path = "Config.qml"
    if not os.path.isfile(config_path):
        return errors
    with open(config_path, "r", encoding="utf-8") as f:
        raw = f.read()
    code = _strip_comments(raw)

    # Extract top-level writable public properties (brace depth 1 inside Singleton { ... })
    writable_props: set[str] = set()
    depth = 0
    for line in code.splitlines():
        if depth == 1:
            m = re.match(
                r"^\s*property\s+(?:bool|int|real|double|string|var|color|url)\s+([A-Za-z][A-Za-z0-9_]*)\b",
                line,
            )
            if m and not m.group(1).startswith("_"):
                writable_props.add(m.group(1))
        no_str = re.sub(r'"(?:\\.|[^"\\])*"', '""', line)
        no_str = re.sub(r"'(?:\\.|[^'\\])*'", "''", no_str)
        depth += no_str.count("{") - no_str.count("}")

    m_pk = re.search(r"readonly\s+property\s+var\s+persistedKeys\s*:\s*\[(.*?)\]", code, flags=re.S)
    if not m_pk:
        return ["Config.qml: could not locate `persistedKeys` array"]

    pk_list = re.findall(r'"([^"]+)"', m_pk.group(1))
    seen: set[str] = set()
    dupes: list[str] = []
    for k in pk_list:
        if k in seen:
            dupes.append(k)
        seen.add(k)
    if dupes:
        errors.append(f"Config.qml: duplicate key(s) in persistedKeys: {', '.join(sorted(set(dupes)))}")

    missing_props = sorted(seen - writable_props)
    if missing_props:
        errors.append(f"Config.qml: persistedKeys contains undeclared/readonly property(ies): {', '.join(missing_props)}")

    untracked_props = sorted(writable_props - seen - NON_PERSISTED_CONFIG_KEYS)
    if untracked_props:
        errors.append(
            f"Config.qml: writable property(ies) missing from persistedKeys (or NON_PERSISTED_CONFIG_KEYS): {', '.join(untracked_props)}"
        )

    # Check literal Config.set("key", ...) calls across QML/JS files
    set_re = re.compile(r'\bConfig\.set\(\s*"([^"]+)"')
    for ext in ("**/*.qml", "**/*.js"):
        for path in sorted(glob.glob(ext, recursive=True)):
            if path.startswith(EXCLUDED_PREFIXES):
                continue
            with open(path, "r", encoding="utf-8") as f:
                txt = _strip_comments(f.read())
            for k in set_re.findall(txt):
                if k not in seen and k not in NON_PERSISTED_CONFIG_KEYS:
                    errors.append(f"{path}: Config.set(\"{k}\", ...) targets a key not in Config.persistedKeys")
    return errors


def check_hypr_lua() -> list[str]:
    errors: list[str] = []
    hypr_dir = os.path.expanduser("~/.config/hypr")
    if not os.path.isdir(hypr_dir):
        return errors

    lua_files = []
    main_lua = os.path.join(hypr_dir, "hyprland.lua")
    if os.path.isfile(main_lua):
        lua_files.append(main_lua)
    lua_files.extend(sorted(glob.glob(os.path.join(hypr_dir, "conf", "*.lua"))))

    luac = shutil.which("luac")
    if luac and lua_files:
        res = subprocess.run([luac, "-p"] + lua_files, capture_output=True, text=True)
        if res.returncode != 0:
            errors.append(f"luac syntax check failed:\n{res.stderr.strip()}")

    for lf in lua_files:
        with open(lf, "r", encoding="utf-8") as f:
            txt = f.read()
        for lineno, line in enumerate(txt.splitlines(), 1):
            stripped = line.strip()
            if stripped.startswith("--"):
                continue
            if re.search(r"hyprctl\s+dispatch\s+['\"]hl\.", line):
                errors.append(
                    f"{lf}:{lineno}: invalid `hyprctl dispatch 'hl....'` (use `hyprctl eval 'hl.dispatch(...)'`)"
                )
            if "(true|false)" in line:
                errors.append(
                    f"{lf}:{lineno}: Lua patterns do not support `(true|false)` alternation"
                )
    return errors


def check_live_log() -> list[str]:
    errors: list[str] = []
    uid = os.getuid()
    log_paths = sorted(glob.glob(f"/run/user/{uid}/quickshell/by-pid/*/log.log"))
    if not log_paths:
        return errors
    # Inspect the most recently modified live log
    log_path = max(log_paths, key=os.path.getmtime)
    with open(log_path, "r", encoding="utf-8", errors="replace") as f:
        lines = f.read().splitlines()

    start_idx = 0
    for idx, line in enumerate(lines):
        if "INFO: Reloading configuration..." in line:
            start_idx = idx
    tail = lines[start_idx:]
    bad_patterns = (
        "ReferenceError:",
        "TypeError:",
        "Unable to assign",
        "Cannot specify",
        "Binding loop",
        "ERROR: Failed to load configuration",
        "Property value set multiple times",
    )
    for line in tail:
        if any(p in line for p in bad_patterns):
            errors.append(f"{log_path}: {line}")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description="Check Quickshell & Hyprland structural invariants.")
    parser.add_argument("--live-log", action="store_true", help="Also verify the latest live Quickshell reload log has zero errors.")
    args = parser.parse_args()

    os.chdir(ROOT)
    all_errors: list[str] = []
    all_errors.extend(check_root_imports())
    all_errors.extend(check_duplicate_lifecycle_handlers())
    all_errors.extend(check_config_persisted_keys())
    all_errors.extend(check_hypr_lua())
    if args.live_log:
        all_errors.extend(check_live_log())

    if all_errors:
        print("Structural invariant check FAILED:", file=sys.stderr)
        for err in all_errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    scope = "QML imports, lifecycle handlers, Hyprland Lua" + (", live log" if args.live_log else "")
    print(f"Structural invariants OK ({scope}).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
