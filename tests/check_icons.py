#!/usr/bin/env python3
"""Static Lucide IconMap audit.

Verifies that every icon key passed to Base UI icon-bearing components,
SettingsCatalog, and context menus resolves to a real Lucide codepoint.
"""

import glob
import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EXCLUDED_PREFIXES = ("sddm/", "widgets/examples/", ".git/", "tests/", "docs/")

# Matches lowercase snake_case, kebab-case (Lucide), or single-word ligature names.
ICON_KEY_RE = re.compile(r"^[a-z][a-z0-9]*(?:[-_][a-z0-9]+)*$")

# Block types whose `icon:` / `leadingIcon:` / `trailingIcon:` properties are IconMap keys
# (not freedesktop XDG theme icon names).
ICON_BLOCK_TYPES = (
    "BaseIcon",
    "BaseButton",
    "BaseListItem",
    "BaseIconButton",
    "BaseBadge",
    "BaseChip",
    "BaseNavItem",
    "BaseConnectedButtonGroup",
)

# Files where `icon:` / `glyph:` / `iconName:` string literals are guaranteed IconMap keys.
STRICT_ICON_FILES = {
    "settings/SettingsCatalog.js",
    "widgets/FileContextMenu.qml",
    "widgets/FolderEditDialog.qml",
    "widgets/DesktopContextMenu.qml",
    "widgets/WidgetContextMenu.qml",
    "dock/DockContextMenu.qml",
    "popups/panels/GeneralDockPage.qml",
    "popups/panels/GeneralSettingsPanel.qml",
    "popups/panels/AppearancePanel.qml",
    "settings/SettingsContentPane.qml",
    "settings/ShellChromeVisualCard.qml",
    "settings/DesktopAlertsVisualCard.qml",
    "settings/WindowSnapVisualCard.qml",
    "services/Notify.qml",
    "services/CalendarService.qml",
    "services/NotificationDaemonEntryHelpers.js",
    "services/FocusModes.qml",
    "services/BluetoothPower.qml",
    "ActivityStateHelper.js",
}

# Known non-icon strings that can legitimately appear in `icon:` props (e.g. dynamic empty/state).
IGNORED_KEYS = {"", "none", "auto", "default"}


def _strip_comments(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    text = re.sub(r"//[^\n]*", "", text)
    return text


def _extract_icon_refs(rel_path: str, text: str) -> list[tuple[int, str]]:
    refs: list[tuple[int, str]] = []
    lines = text.splitlines()

    # 1. Explicit `leadingIcon: "..."` / `trailingIcon: "..."` / `iconName: "..."` anywhere
    for lineno, line in enumerate(lines, 1):
        code = re.sub(r"//.*$", "", line)
        for m in re.finditer(r'\b(?:leadingIcon|trailingIcon|iconName)\s*:\s*"([a-z][a-z0-9_-]*)"', code):
            key = m.group(1)
            if key not in IGNORED_KEYS:
                refs.append((lineno, key))
        # Ternary branches on leadingIcon / trailingIcon / iconName
        for m in re.finditer(r'\b(?:leadingIcon|trailingIcon|iconName)\s*:[^\n]*"([a-z][a-z0-9_-]*)"\s*:\s*"([a-z][a-z0-9_-]*)"', code):
            for key in (m.group(1), m.group(2)):
                if key not in IGNORED_KEYS:
                    refs.append((lineno, key))

    # 2. `icon:` inside Base* icon-bearing blocks (brace-tracked)
    stack: list[str] = []
    pending_type = ""
    block_re = re.compile(r"\b(" + "|".join(ICON_BLOCK_TYPES) + r")\s*\{")
    for lineno, line in enumerate(lines, 1):
        code = re.sub(r"//.*$", "", line)
        bm = block_re.search(code)
        if bm:
            pending_type = bm.group(1)
        opens = code.count("{")
        closes = code.count("}")
        for idx in range(opens):
            stack.append(pending_type if (idx == 0 and pending_type) else "")
            if idx == 0:
                pending_type = ""
        in_icon_block = bool(stack and stack[-1] in ICON_BLOCK_TYPES)
        if in_icon_block:
            for m in re.finditer(r'\bicon\s*:\s*"([a-z][a-z0-9_-]*)"', code):
                key = m.group(1)
                if key not in IGNORED_KEYS:
                    refs.append((lineno, key))
            for m in re.finditer(r'\bicon\s*:[^\n]*"([a-z][a-z0-9_-]*)"\s*:\s*"([a-z][a-z0-9_-]*)"', code):
                for key in (m.group(1), m.group(2)):
                    if key not in IGNORED_KEYS:
                        refs.append((lineno, key))
        for _ in range(closes):
            if stack:
                stack.pop()

    # 3. Strict files: object literals `{ icon: "..." }` or `{ glyph: "..." }`
    if rel_path in STRICT_ICON_FILES:
        for lineno, line in enumerate(lines, 1):
            code = re.sub(r"//.*$", "", line)
            for m in re.finditer(r'\b(?:icon|glyph)\s*:\s*"([a-z][a-z0-9_-]*)"', code):
                key = m.group(1)
                if key not in IGNORED_KEYS:
                    refs.append((lineno, key))

    if rel_path == "services/WifiState.qml":
        network_block = re.search(r"property string networkIcon\s*:\s*\{(.*?)\n\s*\}", text, re.S)
        if network_block:
            for key in re.findall(r'return\s+"([a-z][a-z0-9-]*)"', network_block.group(1)):
                refs.append((1, key))

    if rel_path == "services/WifiHelper.js":
        signal_block = re.search(r"function signalGlyph\s*\([^)]*\)\s*\{(.*?)\n\}", text, re.S)
        if signal_block:
            for key in re.findall(r'return\s+"([a-z][a-z0-9-]*)"', signal_block.group(1)):
                refs.append((1, key))

    if rel_path == "services/ShellHealth.qml":
        for lineno, line in enumerate(lines, 1):
            code = re.sub(r"//.*$", "", line)
            for m in re.finditer(r'\bpasswordPromptGlyph\s*(?::|=)\s*"([a-z][a-z0-9_-]*)"', code):
                refs.append((lineno, m.group(1)))

    if rel_path == "services/WidgetRegistryHelper.js":
        permission_block = re.search(r"function permissionGlyph\s*\([^)]*\)\s*\{(.*?)\n\}", text, re.S)
        if permission_block:
            for key in re.findall(r'return\s+"([a-z][a-z0-9-]*)"', permission_block.group(1)):
                refs.append((1, key))
        for lineno, line in enumerate(lines, 1):
            m = re.search(r'\bicon\s*:\s*String\([^;\n]*?"([a-z][a-z0-9-]*)"', line)
            if m:
                refs.append((lineno, m.group(1)))

    # Deduplicate per (line, key)
    seen = set()
    unique: list[tuple[int, str]] = []
    for item in refs:
        if item not in seen:
            seen.add(item)
            unique.append(item)
    return unique


def _check_keys_with_node(keys: list[str]) -> dict[str, dict[str, object]]:
    icon_map_path = os.path.join(ROOT, "IconMap.js")
    with open(icon_map_path, "r", encoding="utf-8") as f:
        src = re.sub(r"^\s*\.pragma\s+library\s*$", "", f.read(), flags=re.M)

    runner = (
        src
        + "\nconst keys = JSON.parse(process.argv[1]);\n"
        + "const out = {};\n"
        + "for (const k of keys) {\n"
        + "  const ok = hasLucide(k);\n"
        + "  const ch = resolveLucide(k);\n"
        + "  const cp = ch.length > 0 ? ch.codePointAt(0) : 0;\n"
        + "  out[k] = { lucideOk: ok, codepoint: cp };\n"
        + "}\n"
        + "process.stdout.write(JSON.stringify(out));\n"
    )
    res = subprocess.run(
        ["node", "-e", runner, json.dumps(keys)],
        check=True,
        capture_output=True,
        text=True,
    )
    return json.loads(res.stdout)


def main() -> int:
    os.chdir(ROOT)
    lucide_json_path = os.path.join(ROOT, "data", "lucide-codepoints.json")
    with open(lucide_json_path, "r", encoding="utf-8") as f:
        icon_codepoints = json.load(f)
    valid_codepoints = set(icon_codepoints.values())

    all_refs: dict[str, list[tuple[str, int]]] = {}
    for pattern in ("**/*.qml", "**/*.js"):
        for path in sorted(glob.glob(pattern, recursive=True)):
            if path.startswith(EXCLUDED_PREFIXES) or path == "IconMap.js":
                continue
            with open(path, "r", encoding="utf-8") as f:
                text = f.read()
            for lineno, key in _extract_icon_refs(path, text):
                if ICON_KEY_RE.match(key):
                    all_refs.setdefault(key, []).append((path, lineno))

    keys = sorted(all_refs.keys())
    if not keys:
        print("IconMap Lucide audit OK: 0 icon keys checked.")
        return 0

    results = _check_keys_with_node(keys)
    failures = []
    for k in keys:
        info = results.get(k, {})
        locs = ", ".join(f"{p}:{ln}" for p, ln in all_refs[k][:4])
        if not info.get("lucideOk"):
            failures.append(f"  - {k!r} has no Lucide mapping (used at {locs})")
        elif info.get("codepoint") not in valid_codepoints:
            failures.append(f"  - {k!r} resolved to invalid codepoint {info.get('codepoint')} (used at {locs})")

    sddm_logic_path = os.path.join(ROOT, "sddm", "quickshell-lock", "SddmThemeLogic.js")
    with open(sddm_logic_path, "r", encoding="utf-8") as f:
        sddm_src = f.read()
    sddm_block = re.search(r"var LUCIDE_CODEPOINTS\s*=\s*\{(.*?)\n\};", sddm_src, re.S)
    if not sddm_block:
        failures.append("  - SDDM LUCIDE_CODEPOINTS table is missing")
    else:
        for name, raw_cp in re.findall(r'"([^"]+)"\s*:\s*(\d+)', sddm_block.group(1)):
            cp = int(raw_cp)
            if icon_codepoints.get(name) != cp:
                failures.append(
                    f"  - SDDM icon {name!r} uses codepoint {cp}, "
                    f"expected {icon_codepoints.get(name)!r} from Lucide"
                )

    if failures:
        print("IconMap Lucide audit FAILED:", file=sys.stderr)
        print("\n".join(failures), file=sys.stderr)
        return 1

    print(f"IconMap Lucide audit OK: {len(keys)} unique icon keys verified against lucide-codepoints.json.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
