#!/usr/bin/env python3
"""Installed apps, autostart entries and user systemd services helper for Settings.

Commands:
  list-apps
  uninstall-app --source flatpak|pacman|appimage --id <id>
  list-startup
  toggle-startup --source desktop|systemd --id <id> --enabled true|false
  list-services
  control-service --unit <unit.service> --action start|stop|restart

Python 3 stdlib only. All output is structured JSON; subprocesses are invoked
without a shell and every user-supplied id is validated strictly.
"""

import argparse
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import time
import urllib.parse

FLATPAK_ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.-]{0,199}$")
PACMAN_ID_RE = re.compile(r"^[A-Za-z0-9@_][A-Za-z0-9@._+-]{0,199}$")
DESKTOP_ID_RE = re.compile(r"^[A-Za-z0-9_.@+-]{1,180}\.desktop$")
UNIT_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.@:\\-]{0,250}\.service$")
SIZE_RE = re.compile(r"^\s*([0-9]+(?:\.[0-9]+)?)\s*([A-Za-z]*)\s*$")


class JsonArgumentParser(argparse.ArgumentParser):
    def error(self, message):
        raise ValueError(message)


def emit(payload):
    try:
        sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        pass


def run(cmd, timeout=15):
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
    except Exception as exc:  # noqa: BLE001
        return {"rc": -1, "out": "", "err": str(exc), "missing": False}


def home_dir():
    return os.path.realpath(os.path.expanduser("~"))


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


def parse_size_text(text):
    s = str(text or "")
    s = s.replace("\u00a0", " ").replace("\u202f", " ").strip()
    if not s:
        return None
    m = SIZE_RE.match(s)
    if not m:
        return None
    try:
        number = float(m.group(1))
    except ValueError:
        return None
    unit = m.group(2)
    if not unit or unit.upper() == "B":
        return int(number)
    low = unit.lower()
    if low in ("bytes", "byte"):
        return int(number)
    if low.endswith("ib"):
        base = 1024
        prefix = low[0]
    elif low.endswith("b"):
        base = 1000
        prefix = low[0]
    elif len(low) == 1:
        base = 1024
        prefix = low
    else:
        return None
    exponents = {"k": 1, "m": 2, "g": 3, "t": 4, "p": 5, "e": 6}
    exp = exponents.get(prefix)
    if exp is None:
        return None
    return int(number * (base ** exp))


def validate_flatpak_id(value):
    ident = str(value or "")
    if not FLATPAK_ID_RE.match(ident) or ident.startswith("-") or ".." in ident:
        raise ValueError("invalid Flatpak application id")
    return ident


def validate_pacman_id(value):
    ident = str(value or "")
    if not PACMAN_ID_RE.match(ident) or ".." in ident:
        raise ValueError("invalid pacman package name")
    return ident


def validate_desktop_id(value):
    ident = str(value or "")
    if not DESKTOP_ID_RE.match(ident) or ident in (".desktop",) or "/" in ident:
        raise ValueError("invalid autostart desktop id")
    return ident


def validate_unit(value):
    unit = str(value or "")
    if not UNIT_RE.match(unit) or ".." in unit or unit.startswith("-"):
        raise ValueError("invalid systemd unit name")
    return unit


def parse_bool_arg(value):
    text = str(value or "").strip().lower()
    if text in ("true", "1", "yes", "on"):
        return True
    if text in ("false", "0", "no", "off"):
        return False
    raise ValueError("expected true or false")


def _list_flatpak_apps():
    res = run(
        [
            "flatpak",
            "list",
            "--app",
            "--columns=application,name,size,version",
        ],
        timeout=15,
    )
    if res["missing"]:
        return [], "flatpak is not installed"
    if res["rc"] != 0:
        return [], "flatpak list failed: " + (res["err"].strip() or "unknown error")
    apps = []
    for line in res["out"].splitlines():
        if not line.strip():
            continue
        parts = line.split("\t")
        while len(parts) < 4:
            parts.append("")
        app_id = parts[0].strip()
        if not app_id:
            continue
        name = parts[1].strip() or app_id
        size_raw = parts[2].replace("\u00a0", " ").replace("\u202f", " ").strip()
        version = parts[3].strip()
        size_bytes = parse_size_text(size_raw)
        apps.append(
            {
                "source": "flatpak",
                "id": app_id,
                "name": name,
                "version": version,
                "size": size_raw or (fmt_bytes(size_bytes) if size_bytes is not None else "Unknown"),
                "sizeBytes": int(size_bytes) if size_bytes is not None else 0,
                "description": "Flatpak application",
                "path": "",
            }
        )
    return apps, ""


def _list_pacman_packages():
    res = run(["pacman", "-Qei"], timeout=25)
    if res["missing"]:
        return [], "pacman is not installed"
    if res["rc"] != 0 and not res["out"].strip():
        return [], "pacman explicit package query failed: " + (res["err"].strip() or "unknown error")
    apps = []
    blocks = re.split(r"\n\s*\n", res["out"].strip())
    for block in blocks:
        if not block.strip():
            continue
        fields = {}
        for line in block.splitlines():
            if ":" not in line:
                continue
            key, val = line.split(":", 1)
            fields[key.strip()] = val.strip()
        name = fields.get("Name", "").strip()
        if not name:
            continue
        reason = fields.get("Install Reason", "")
        if "explicit" not in reason.lower():
            continue
        size_raw = fields.get("Installed Size", "")
        size_bytes = parse_size_text(size_raw)
        apps.append(
            {
                "source": "pacman",
                "id": name,
                "name": name,
                "version": fields.get("Version", ""),
                "size": size_raw or (fmt_bytes(size_bytes) if size_bytes is not None else "Unknown"),
                "sizeBytes": int(size_bytes) if size_bytes is not None else 0,
                "description": fields.get("Description", ""),
                "path": "",
            }
        )
    return apps, ""


def _is_executable_file(path):
    try:
        st = os.lstat(path)
    except OSError:
        return False
    if not stat.S_ISREG(st.st_mode):
        return False
    return bool(st.st_mode & 0o111)


def _looks_like_appimage(path, name):
    if name.lower().endswith(".appimage"):
        return True
    try:
        with open(path, "rb") as fh:
            head = fh.read(16)
        return b"AI\x02" in head
    except OSError:
        return False


def _appimage_desktop_meta(home):
    """Map real AppImage paths referenced in ~/.local/share/applications/*.desktop (e.g. Gear Lever)."""
    meta = {}
    desktop_dir = os.path.join(home, ".local", "share", "applications")
    if not os.path.isdir(desktop_dir):
        return meta
    try:
        entries = list(os.scandir(desktop_dir))
    except OSError:
        return meta
    for entry in entries:
        if not entry.name.endswith(".desktop") or not entry.is_file():
            continue
        info = _parse_desktop_entry(entry.path)
        exec_line = str(info.get("exec") or "")
        if ".appimage" not in exec_line.lower():
            continue
        # Extract the first token/path ending in .appimage
        m = re.search(r'["\']?(/[^"\']+?\.appimage)["\']?', exec_line, re.IGNORECASE)
        if not m:
            continue
        target = os.path.realpath(m.group(1))
        meta[target] = {
            "name": str(info.get("name") or "").strip(),
            "comment": str(info.get("comment") or "").strip(),
            "managedBy": "Gear Lever" if os.path.dirname(target) == os.path.realpath(os.path.join(home, "AppImages")) else "AppImage",
        }
    return meta


def _list_appimages():
    home = home_dir()
    desktop_meta = _appimage_desktop_meta(home)
    seen = set()
    apps = []
    scan_dirs = (
        os.path.join(home, "AppImages"),
        os.path.join(home, "Applications"),
        os.path.join(home, ".local", "bin"),
    )
    for folder in scan_dirs:
        if not os.path.isdir(folder) or os.path.islink(folder):
            continue
        try:
            entries = list(os.scandir(folder))
        except OSError:
            continue
        for entry in entries:
            if entry.name.startswith("."):
                continue
            try:
                if not entry.is_file(follow_symlinks=False):
                    continue
            except OSError:
                continue
            if not _is_executable_file(entry.path):
                continue
            if not _looks_like_appimage(entry.path, entry.name):
                continue
            real_p = os.path.realpath(entry.path)
            if real_p in seen:
                continue
            seen.add(real_p)
            try:
                st = entry.stat(follow_symlinks=False)
            except OSError:
                continue
            dmeta = desktop_meta.get(real_p, {})
            display = dmeta.get("name") or ""
            if not display:
                display = entry.name
                if display.lower().endswith(".appimage"):
                    display = display[: -len(".appimage")]
                display = display.replace("_", " ").strip() or entry.name
            desc = dmeta.get("comment") or (
                "Managed via Gear Lever" if os.path.basename(folder) == "AppImages" else "AppImage application"
            )
            size_bytes = int(st.st_size)
            apps.append(
                {
                    "source": "appimage",
                    "id": os.path.abspath(entry.path),
                    "name": display,
                    "version": "",
                    "size": fmt_bytes(size_bytes),
                    "sizeBytes": size_bytes,
                    "description": desc,
                    "path": os.path.abspath(entry.path),
                }
            )
    return apps, ""


def list_apps():
    warnings = []
    flatpak_apps, warn = _list_flatpak_apps()
    if warn:
        warnings.append(warn)
    pacman_apps, warn = _list_pacman_packages()
    if warn:
        warnings.append(warn)
    appimage_apps, warn = _list_appimages()
    if warn:
        warnings.append(warn)
    apps = flatpak_apps + pacman_apps + appimage_apps
    apps.sort(key=lambda a: (a["name"].lower(), a["source"]))
    counts = {
        "all": len(apps),
        "flatpak": len(flatpak_apps),
        "pacman": len(pacman_apps),
        "appimage": len(appimage_apps),
    }
    return {"ok": True, "apps": apps, "counts": counts, "warnings": warnings}


def _move_to_trash(path):
    home = home_dir()
    normalized = os.path.abspath(path)
    if not normalized.startswith(home + os.sep):
        raise ValueError("path must be inside home directory")
    try:
        st = os.lstat(normalized)
    except OSError as exc:
        raise ValueError("file not found") from exc
    if stat.S_ISLNK(st.st_mode):
        raise ValueError("refusing to trash a symlink")
    if not stat.S_ISREG(st.st_mode):
        raise ValueError("only regular files can be moved to trash")
    trash_root = os.path.join(home, ".local", "share", "Trash")
    real_trash = os.path.realpath(trash_root)
    if normalized == real_trash or normalized.startswith(real_trash + os.sep):
        raise ValueError("file is already inside Trash")
    files_dir = os.path.join(trash_root, "files")
    info_dir = os.path.join(trash_root, "info")
    os.makedirs(files_dir, exist_ok=True)
    os.makedirs(info_dir, exist_ok=True)
    base = os.path.basename(normalized)
    candidate = base
    counter = 1
    while os.path.lexists(os.path.join(files_dir, candidate)) or os.path.lexists(
        os.path.join(info_dir, candidate + ".trashinfo")
    ):
        candidate = f"{base}.{counter}"
        counter += 1
        if counter > 10000:
            raise ValueError("unable to allocate trash filename")
    info_path = os.path.join(info_dir, candidate + ".trashinfo")
    info_text = (
        "[Trash Info]\n"
        "Path=" + urllib.parse.quote(normalized, safe="/") + "\n"
        "DeletionDate=" + time.strftime("%Y-%m-%dT%H:%M:%S") + "\n"
    )
    with open(info_path, "w", encoding="utf-8") as fh:
        fh.write(info_text)
    try:
        shutil.move(normalized, os.path.join(files_dir, candidate))
    except Exception:
        try:
            os.unlink(info_path)
        except OSError:
            pass
        raise
    return os.path.join(files_dir, candidate)


def uninstall_app(source, ident):
    source = str(source or "").strip().lower()
    if source == "flatpak":
        app_id = validate_flatpak_id(ident)
        if shutil.which("flatpak") is None:
            return {"ok": False, "error": "flatpak is not installed"}
        res = run(["flatpak", "uninstall", "-y", app_id], timeout=120)
        output = (res["out"] + "\n" + res["err"]).strip()[-2000:]
        ok = res["rc"] == 0
        return {
            "ok": ok,
            "source": "flatpak",
            "id": app_id,
            "message": ("Uninstalled Flatpak app " + app_id) if ok else "Failed to uninstall Flatpak app",
            "error": "" if ok else (res["err"].strip() or output or "flatpak uninstall failed"),
            "output": output,
        }
    if source == "pacman":
        pkg = validate_pacman_id(ident)
        if shutil.which("pkexec") is None:
            return {"ok": False, "error": "pkexec is not installed"}
        res = run(["pkexec", "pacman", "-Rns", "--noconfirm", pkg], timeout=180)
        output = (res["out"] + "\n" + res["err"]).strip()[-2000:]
        ok = res["rc"] == 0
        if ok:
            message = "Removed package " + pkg
            error = ""
        elif res["rc"] in (126, 127):
            message = "Authentication cancelled or pkexec unavailable"
            error = res["err"].strip() or message
        else:
            message = "Failed to remove package " + pkg
            error = res["err"].strip() or output or message
        return {
            "ok": ok,
            "source": "pacman",
            "id": pkg,
            "message": message,
            "error": error,
            "output": output,
        }
    if source == "appimage":
        raw_path = str(ident or "")
        if not raw_path or not os.path.isabs(raw_path):
            raise ValueError("invalid AppImage path")
        if ".." in raw_path.split("/"):
            raise ValueError("invalid AppImage path")
        home = home_dir()
        allowed_dirs = [
            os.path.realpath(os.path.join(home, "AppImages")),
            os.path.realpath(os.path.join(home, "Applications")),
            os.path.realpath(os.path.join(home, ".local", "bin")),
        ]
        normalized = os.path.abspath(raw_path)
        parent = os.path.realpath(os.path.dirname(normalized))
        if parent not in allowed_dirs:
            raise ValueError("AppImage must be inside ~/AppImages, ~/Applications, or ~/.local/bin")
        try:
            st = os.lstat(normalized)
        except OSError as exc:
            raise ValueError("AppImage not found") from exc
        if stat.S_ISLNK(st.st_mode) or not stat.S_ISREG(st.st_mode):
            raise ValueError("invalid AppImage file")
        trashed = _move_to_trash(normalized)
        return {
            "ok": True,
            "source": "appimage",
            "id": normalized,
            "message": "Moved " + os.path.basename(normalized) + " to Trash",
            "trashedTo": trashed,
        }
    raise ValueError("unsupported app source")


def _parse_desktop_entry(path):
    info = {
        "name": "",
        "exec": "",
        "hidden": False,
        "xEnabled": True,
        "comment": "",
        "icon": "",
        "type": "",
    }
    in_desktop = False
    seen_section = False
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            lines = fh.read().splitlines()
    except OSError:
        return info
    for raw in lines:
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1].strip()
            if section == "Desktop Entry":
                in_desktop = True
                seen_section = True
            elif seen_section:
                break
            continue
        if not in_desktop or "=" not in line:
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        val = val.strip()
        if key == "Name" and not info["name"]:
            info["name"] = val
        elif key == "Exec" and not info["exec"]:
            info["exec"] = val
        elif key == "Hidden":
            info["hidden"] = val.lower() in ("true", "1", "yes")
        elif key == "X-GNOME-Autostart-enabled":
            info["xEnabled"] = False if val.lower() in ("false", "0", "no") else True
        elif key == "Comment":
            info["comment"] = val
        elif key == "Icon":
            info["icon"] = val
        elif key == "Type":
            info["type"] = val
    return info


def _update_desktop_enabled(path, enabled):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            raw_text = fh.read()
    except OSError as exc:
        raise ValueError("cannot read autostart entry") from exc
    lines = raw_text.splitlines()
    start = -1
    for idx, line in enumerate(lines):
        if line.strip() == "[Desktop Entry]":
            start = idx
            break

    desired_hidden = "Hidden=false" if enabled else "Hidden=true"
    desired_x = "X-GNOME-Autostart-enabled=true" if enabled else "X-GNOME-Autostart-enabled=false"

    if start < 0:
        # Create a minimal Desktop Entry section while preserving existing lines.
        new_lines = ["[Desktop Entry]", desired_hidden, desired_x] + lines
        lines = new_lines
    else:
        end = len(lines)
        for idx in range(start + 1, len(lines)):
            stripped = lines[idx].strip()
            if stripped.startswith("[") and stripped.endswith("]"):
                end = idx
                break
        body = lines[start + 1 : end]
        filtered = []
        for line in body:
            stripped = line.strip()
            if stripped.startswith("Hidden=") or stripped.startswith("X-GNOME-Autostart-enabled="):
                continue
            filtered.append(line)
        filtered.append(desired_hidden)
        filtered.append(desired_x)
        lines = lines[: start + 1] + filtered + lines[end:]

    new_text = "\n".join(lines).rstrip("\n") + "\n"
    tmp_path = path + ".tmp." + str(os.getpid())
    try:
        mode = stat.S_IMODE(os.stat(path).st_mode)
    except OSError:
        mode = 0o644
    try:
        with open(tmp_path, "w", encoding="utf-8") as fh:
            fh.write(new_text)
        os.chmod(tmp_path, mode)
        os.replace(tmp_path, path)
    except OSError as exc:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise ValueError("failed to update autostart entry: " + str(exc)) from exc


def _list_desktop_startup():
    home = home_dir()
    folder = os.path.join(home, ".config", "autostart")
    items = []
    warnings = []
    if not os.path.isdir(folder):
        return items, warnings
    try:
        names = sorted(os.listdir(folder))
    except OSError as exc:
        return items, ["cannot read ~/.config/autostart: " + str(exc)]
    for name in names:
        if not name.endswith(".desktop"):
            continue
        full = os.path.join(folder, name)
        if not os.path.isfile(full):
            continue
        meta = _parse_desktop_entry(full)
        enabled = (not meta["hidden"]) and meta["xEnabled"]
        items.append(
            {
                "source": "desktop",
                "id": name,
                "name": meta["name"] or name[: -len(".desktop")],
                "exec": meta["exec"],
                "enabled": enabled,
                "hidden": meta["hidden"],
                "xEnabled": meta["xEnabled"],
                "comment": meta["comment"],
                "path": full,
            }
        )
    return items, warnings


def _systemd_unit_states():
    res = run(
        [
            "systemctl",
            "--user",
            "list-unit-files",
            "--type=service",
            "--no-legend",
            "--no-pager",
        ],
        timeout=12,
    )
    states = {}
    if res["rc"] != 0:
        return states, (res["err"].strip() or ("systemctl not found" if res["missing"] else "systemctl failed"))
    for line in res["out"].splitlines():
        line = line.strip()
        if not line or line.startswith("UNIT FILE"):
            continue
        parts = line.split()
        if len(parts) < 2:
            continue
        unit, state = parts[0], parts[1]
        states[unit] = state
    return states, ""


def _list_systemd_startup():
    items = []
    states, warn = _systemd_unit_states()
    warnings = [warn] if warn else []
    for unit, state in sorted(states.items()):
        if state not in ("enabled", "enabled-runtime"):
            continue
        if not UNIT_RE.match(unit):
            continue
        items.append(
            {
                "source": "systemd",
                "id": unit,
                "name": unit[: -len(".service")] if unit.endswith(".service") else unit,
                "exec": "systemctl --user",
                "enabled": True,
                "state": state,
            }
        )
    return items, warnings


def _parse_hypr_autostart():
    home = home_dir()
    path = os.path.join(home, ".config", "hypr", "conf", "autostart.lua")
    if not os.path.isfile(path):
        return {"exists": False, "path": "~/.config/hypr/conf/autostart.lua", "entries": []}
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            text = fh.read()
    except OSError as exc:
        return {
            "exists": True,
            "path": "~/.config/hypr/conf/autostart.lua",
            "entries": [],
            "error": str(exc),
        }
    # Ignore the session_env_vars helper block so env var names do not pollute entries.
    cleaned = re.sub(
        r"local\s+session_env_vars\s*=\s*table\.concat\(\s*\{.*?\}\s*,\s*\"[^\"]*\"\s*\)",
        "",
        text,
        flags=re.S,
    )
    block = cleaned
    m = re.search(r"autostart_apps\s*=\s*\{", cleaned)
    if m:
        start = m.end() - 1
        depth = 0
        in_str = None
        escape = False
        idx = start
        while idx < len(cleaned):
            ch = cleaned[idx]
            if in_str:
                if escape:
                    escape = False
                elif ch == "\\":
                    escape = True
                elif ch == in_str:
                    in_str = None
            else:
                if ch in ('"', "'"):
                    in_str = ch
                elif ch == "{":
                    depth += 1
                elif ch == "}":
                    depth -= 1
                    if depth == 0:
                        block = cleaned[start : idx + 1]
                        break
            idx += 1
    entries = []
    for match in re.finditer(r'"((?:[^"\\]|\\.)*)"|\'((?:[^\'\\]|\\.)*)\'', block):
        raw = match.group(1) if match.group(1) is not None else match.group(2)
        if raw is None:
            continue
        val = raw.replace('\\"', '"').replace("\\'", "'").replace("\\\\", "\\")
        after = block[match.end() : match.end() + 50]
        if re.match(r"\s*\.\.\s*session_env_vars", after):
            val = val.rstrip() + " ${SESSION_ENV}"
        val = " ".join(val.strip().split())
        if not val:
            continue
        if re.match(r"^[A-Z][A-Z0-9_]+$", val):
            continue
        if val in (";", "; ", ","):
            continue
        if val not in entries:
            entries.append(val)
        if len(entries) >= 100:
            break
    return {
        "exists": True,
        "path": "~/.config/hypr/conf/autostart.lua",
        "entries": entries,
    }


def list_startup():
    desktop_items, desktop_warn = _list_desktop_startup()
    systemd_items, systemd_warn = _list_systemd_startup()
    hypr = _parse_hypr_autostart()
    warnings = [w for w in (desktop_warn + systemd_warn) if w]
    return {
        "ok": True,
        "items": desktop_items + systemd_items,
        "desktop": desktop_items,
        "systemd": systemd_items,
        "hypr": hypr,
        "counts": {
            "desktop": len(desktop_items),
            "systemd": len(systemd_items),
            "hypr": len(hypr.get("entries", [])),
        },
        "warnings": warnings,
    }


def toggle_startup(source, ident, enabled):
    source = str(source or "").strip().lower()
    if source == "desktop":
        name = validate_desktop_id(ident)
        folder = os.path.join(home_dir(), ".config", "autostart")
        path = os.path.join(folder, name)
        if os.path.realpath(os.path.dirname(path)) != os.path.realpath(folder):
            raise ValueError("invalid autostart path")
        if not os.path.isfile(path):
            raise ValueError("autostart entry not found")
        _update_desktop_enabled(path, bool(enabled))
        return {
            "ok": True,
            "source": "desktop",
            "id": name,
            "enabled": bool(enabled),
            "message": (name + (" enabled" if enabled else " disabled")),
        }
    if source == "systemd":
        unit = validate_unit(ident)
        verb = "enable" if enabled else "disable"
        res = run(["systemctl", "--user", verb, unit], timeout=15)
        ok = res["rc"] == 0
        output = (res["out"] + "\n" + res["err"]).strip()[-1500:]
        return {
            "ok": ok,
            "source": "systemd",
            "id": unit,
            "enabled": bool(enabled),
            "message": (unit + (" enabled" if enabled else " disabled")) if ok else ("Failed to " + verb + " " + unit),
            "error": "" if ok else (res["err"].strip() or output or "systemctl failed"),
            "output": output,
        }
    raise ValueError("unsupported startup source")


def _list_running_units():
    res = run(
        [
            "systemctl",
            "--user",
            "list-units",
            "--type=service",
            "--all",
            "--no-legend",
            "--no-pager",
        ],
        timeout=12,
    )
    units = []
    if res["rc"] != 0:
        return units, (res["err"].strip() or "systemctl list-units failed")
    for line in res["out"].splitlines():
        line = line.strip().lstrip("●").strip()
        if not line:
            continue
        parts = line.split(None, 4)
        if len(parts) < 4:
            continue
        unit, load, active, sub = parts[0], parts[1], parts[2], parts[3]
        desc = parts[4] if len(parts) > 4 else ""
        if not UNIT_RE.match(unit):
            continue
        units.append(
            {
                "unit": unit,
                "load": load,
                "active": active,
                "sub": sub,
                "description": desc,
            }
        )
    return units, ""


def _parse_show_output(text):
    result = {}
    current = {}
    for line in text.splitlines():
        if not line.strip():
            if current:
                uid = current.get("Id")
                if uid:
                    result[uid] = current
                current = {}
            continue
        if "=" in line:
            key, val = line.split("=", 1)
            current[key.strip()] = val.strip()
    if current:
        uid = current.get("Id")
        if uid:
            result[uid] = current
    return result


def list_services():
    unit_states, warn1 = _systemd_unit_states()
    running_units, warn2 = _list_running_units()
    warnings = [w for w in (warn1, warn2) if w]
    if shutil.which("systemctl") is None:
        return {"ok": True, "services": [], "warnings": ["systemctl is not installed"]}
    selected = {}
    for info in running_units:
        unit = info["unit"]
        state = unit_states.get(unit, "")
        is_enabled = state in ("enabled", "enabled-runtime")
        if info["active"] in ("active", "activating", "failed") or is_enabled:
            selected[unit] = info
    for unit, state in unit_states.items():
        if state in ("enabled", "enabled-runtime") and UNIT_RE.match(unit) and unit not in selected:
            selected[unit] = {
                "unit": unit,
                "load": "loaded",
                "active": "inactive",
                "sub": "dead",
                "description": "",
            }
    units = sorted(selected.keys())
    if not units:
        return {"ok": True, "services": [], "warnings": warnings}
    # Keep argv safely under typical limits.
    units = units[:200]
    res = run(
        [
            "systemctl",
            "--user",
            "show",
            "--no-pager",
            "-p",
            "Id,LoadState,ActiveState,SubState,UnitFileState,MemoryCurrent,MainPID,Description",
            *units,
        ],
        timeout=15,
    )
    show_map = _parse_show_output(res["out"]) if res["out"] else {}
    if res["rc"] != 0 and res["err"].strip():
        warnings.append("systemctl show: " + res["err"].strip()[:200])
    services = []
    for unit in units:
        base = selected[unit]
        detail = show_map.get(unit, {})
        active_state = detail.get("ActiveState") or base.get("active") or "unknown"
        sub_state = detail.get("SubState") or base.get("sub") or ""
        file_state = detail.get("UnitFileState") or unit_states.get(unit, "")
        mem_raw = detail.get("MemoryCurrent", "")
        memory_bytes = None
        if re.match(r"^[0-9]+$", str(mem_raw)):
            try:
                memory_bytes = int(mem_raw)
            except ValueError:
                memory_bytes = None
        description = detail.get("Description") or base.get("description") or ""
        main_pid = None
        if re.match(r"^[0-9]+$", str(detail.get("MainPID", ""))):
            try:
                pid_val = int(detail.get("MainPID"))
                main_pid = pid_val if pid_val > 0 else None
            except ValueError:
                main_pid = None
        services.append(
            {
                "unit": unit,
                "id": unit[: -len(".service")] if unit.endswith(".service") else unit,
                "description": description,
                "activeState": active_state,
                "subState": sub_state,
                "unitFileState": file_state,
                "enabled": file_state in ("enabled", "enabled-runtime"),
                "memoryBytes": memory_bytes,
                "memoryText": fmt_bytes(memory_bytes) if memory_bytes is not None else "—",
                "mainPid": main_pid,
            }
        )
    services.sort(
        key=lambda s: (
            0 if s["activeState"] == "active" else 1,
            -(s["memoryBytes"] or 0),
            s["unit"],
        )
    )
    return {"ok": True, "services": services, "warnings": warnings}


def control_service(unit, action):
    unit = validate_unit(unit)
    act = str(action or "").strip().lower()
    if act not in ("start", "stop", "restart"):
        raise ValueError("action must be start, stop, or restart")
    res = run(["systemctl", "--user", act, unit], timeout=25)
    ok = res["rc"] == 0
    output = (res["out"] + "\n" + res["err"]).strip()[-1500:]
    return {
        "ok": ok,
        "unit": unit,
        "action": act,
        "message": (unit + " " + act + (" requested" if ok else " failed")),
        "error": "" if ok else (res["err"].strip() or output or "systemctl failed"),
        "output": output,
    }


def main():
    parser = JsonArgumentParser(prog="apps-info.py")
    sub = parser.add_subparsers(dest="command")
    sub.add_parser("list-apps")

    un_p = sub.add_parser("uninstall-app")
    un_p.add_argument("--source", required=True)
    un_p.add_argument("--id", required=True, dest="ident")

    sub.add_parser("list-startup")

    tog_p = sub.add_parser("toggle-startup")
    tog_p.add_argument("--source", required=True)
    tog_p.add_argument("--id", required=True, dest="ident")
    tog_p.add_argument("--enabled", required=True)

    sub.add_parser("list-services")

    ctl_p = sub.add_parser("control-service")
    ctl_p.add_argument("--unit", required=True)
    ctl_p.add_argument("--action", required=True)

    try:
        args = parser.parse_args()
        if args.command == "list-apps":
            emit(list_apps())
            return 0
        if args.command == "uninstall-app":
            result = uninstall_app(args.source, args.ident)
            emit(result)
            return 0 if result.get("ok") else 1
        if args.command == "list-startup":
            emit(list_startup())
            return 0
        if args.command == "toggle-startup":
            enabled = parse_bool_arg(args.enabled)
            result = toggle_startup(args.source, args.ident, enabled)
            emit(result)
            return 0 if result.get("ok") else 1
        if args.command == "list-services":
            emit(list_services())
            return 0
        if args.command == "control-service":
            result = control_service(args.unit, args.action)
            emit(result)
            return 0 if result.get("ok") else 1
        raise ValueError("missing command")
    except ValueError as exc:
        emit({"ok": False, "error": str(exc)})
        return 2
    except Exception as exc:  # noqa: BLE001
        emit({"ok": False, "error": "apps helper failed: " + str(exc)})
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
