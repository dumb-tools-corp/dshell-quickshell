#!/usr/bin/env python3
"""Privacy / Security / Users audit backend for the Quickshell Settings app.

Commands (all emit a single JSON object on stdout):
  summary
  set-flatpak-perm --app <id> --perm <camera|pulseaudio|network|home|host> --allow <true|false>
  revoke-portal-perm --table <t> --id <id> --app <app>
  toggle-firewall --enable <true|false>
  change-fullname --user <u> --name <n>
  change-password --user <u>            (new password read from stdin, NEVER argv)
  create-user --username <u> --fullname <n> --admin <true|false>   (password from stdin)

Stdlib only. Missing binaries / permission errors degrade to structured
{"ok": false, ...} / empty collections instead of tracebacks.
"""

import argparse
import grp
import json
import os
import pwd
import re
import shutil
import subprocess
import sys

USERNAME_RE = re.compile(r"^[a-z_][a-z0-9_-]{0,31}$")
FLATPAK_APP_RE = re.compile(r"^[A-Za-z0-9_.-]+$")
PORTAL_TABLES = ("notifications", "camera", "location", "background", "screencast", "screenshot")


def emit(payload):
    sys.stdout.write(json.dumps(payload) + "\n")
    sys.stdout.flush()


def run(cmd, timeout=8, inp=None):
    """Return (returncode, stdout, stderr); missing binary -> (-1, '', msg)."""
    if shutil.which(cmd[0]) is None:
        return -1, "", f"{cmd[0]} not found"
    try:
        proc = subprocess.run(
            cmd, capture_output=True, text=True, timeout=timeout, input=inp,
        )
        return proc.returncode, proc.stdout or "", proc.stderr or ""
    except Exception as exc:
        return -1, "", str(exc)


def read_password_from_stdin():
    try:
        raw = sys.stdin.readline()
    except Exception:
        return ""
    return raw.rstrip("\r\n") if raw else ""


# ---------------------------------------------------------------- summary ---

def _flatpak_apps():
    rc, out, _err = run(["flatpak", "list", "--app", "--columns=application,name"], timeout=10)
    apps = []
    if rc != 0:
        return apps
    for line in out.splitlines():
        parts = line.strip().split("\t")
        if not parts or not parts[0].strip():
            continue
        app_id = parts[0].strip()
        name = parts[1].strip() if len(parts) > 1 else app_id
        perms = {"shared": "", "sockets": "", "devices": "", "filesystems": ""}
        rc2, info, _e2 = run(["flatpak", "info", "--show-permissions", app_id], timeout=10)
        if rc2 == 0:
            in_context = False
            for raw in info.splitlines():
                line_stripped = raw.strip()
                if line_stripped.startswith("["):
                    in_context = line_stripped == "[Context]"
                    continue
                if in_context and "=" in line_stripped:
                    key, _, val = line_stripped.partition("=")
                    key = key.strip()
                    if key in perms:
                        perms[key] = val.strip()
        sockets = perms["sockets"]
        filesystems = perms["filesystems"]
        devices = perms["devices"]
        shared = perms["shared"]
        apps.append({
            "id": app_id,
            "name": name,
            "permissions": perms,
            "flags": {
                "camera": "video" in devices or devices.strip().rstrip(";") == "all",
                "pulseaudio": "pulseaudio" in sockets.split(";"),
                "network": "network" in shared.split(";") or "network" in sockets.split(";"),
                "home": "home" in filesystems.split(";") or "host" in filesystems.split(";"),
                "host": "host" in filesystems.split(";"),
            },
        })
    return apps


def _portal_permissions():
    """XDG PermissionStore entries; any failure degrades to []."""
    entries = []
    base = [
        "gdbus", "call", "--session",
        "-d", "org.freedesktop.impl.portal.PermissionStore",
        "-o", "/org/freedesktop/impl/portal/PermissionStore",
        "-m", "org.freedesktop.impl.portal.PermissionStore",
    ]
    for table in PORTAL_TABLES:
        rc, out, _err = run(base + [".List", table], timeout=6)
        if rc != 0:
            # Older stores expose ListPermissionEntries; try it before giving up.
            rc, out, _err = run(base + [".ListPermissionEntries", table], timeout=6)
            if rc != 0:
                continue
        ids = re.findall(r"'([^']+)'", out or "")
        for entry_id in ids:
            rc2, out2, _e2 = run(base + [".Lookup", table, entry_id], timeout=6)
            if rc2 != 0:
                continue
            found = re.findall(r"'([^']+)'\s*:\s*\[([^\]]*)\]", out2 or "")
            if found:
                for app, vals in found:
                    perms = re.findall(r"'([^']+)'", vals)
                    entries.append({
                        "table": table, "id": entry_id, "app": app,
                        "permissions": perms,
                        "value": perms[0] if perms else "",
                    })
            else:
                entries.append({
                    "table": table, "id": entry_id, "app": "",
                    "permissions": [], "value": "",
                })
    return entries


def _firewall():
    def _active(unit):
        _rc, out, _err = run(["systemctl", "is-active", unit], timeout=5)
        return out.strip() == "active"

    _rc, status_out, status_err = run(["ufw", "status"], timeout=6)
    rules = []
    readable = _rc == 0
    text = (status_out or "").strip()
    if readable and text:
        for line in text.splitlines():
            stripped = line.strip()
            if stripped and not stripped.lower().startswith("status"):
                rules.append(stripped)
    clean_status = text if readable else ""
    return {
        "ufw": {"active": _active("ufw"), "statusReadable": readable,
                "status": clean_status},
        "nftables": {"active": _active("nftables")},
        "rules": rules,
    }


def _encryption():
    rc, out, _err = run(
        ["lsblk", "-J", "-o", "NAME,FSTYPE,MOUNTPOINT,SIZE,TYPE,MODEL"], timeout=8,
    )
    volumes = []

    def _walk(devs):
        for dev in devs or []:
            if not isinstance(dev, dict):
                continue
            fstype = str(dev.get("fstype") or "")
            name = str(dev.get("name") or "")
            encrypted = (
                fstype == "crypto_LUKS" or "crypt" in fstype.lower()
                or name.startswith("dm-")
            )
            volumes.append({
                "name": name,
                "fstype": fstype,
                "mountpoint": str(dev.get("mountpoint") or ""),
                "size": str(dev.get("size") or ""),
                "type": str(dev.get("type") or ""),
                "model": str(dev.get("model") or ""),
                "encrypted": encrypted,
            })
            _walk(dev.get("children"))

    if rc == 0:
        try:
            _walk((json.loads(out or "{}") or {}).get("blockdevices"))
        except Exception:
            pass
    return volumes


def _group_names_for(user, gid):
    names = []
    try:
        for g in os.getgrouplist(user, gid):
            try:
                names.append(grp.getgrgid(g).gr_name)
            except KeyError:
                names.append(str(g))
    except Exception:
        pass
    return names


def _users():
    users = []
    try:
        with open("/etc/passwd", encoding="utf-8", errors="ignore") as f:
            lines = f.read().splitlines()
    except OSError:
        lines = []
    for line in lines:
        parts = line.split(":")
        if len(parts) < 7:
            continue
        try:
            uid = int(parts[2])
            gid = int(parts[3])
        except ValueError:
            continue
        if not (1000 <= uid < 65534):
            continue
        users.append({
            "username": parts[0],
            "fullname": parts[4].split(",")[0].strip(),
            "uid": uid,
            "gid": gid,
            "home": parts[5],
            "shell": parts[6],
            "groups": _group_names_for(parts[0], gid),
        })

    current = {"username": "", "fullname": "", "uid": -1, "gid": -1,
               "home": "", "shell": "", "groups": []}
    try:
        pw = pwd.getpwuid(os.getuid())
        current = {
            "username": pw.pw_name,
            "fullname": (pw.pw_gecos or "").split(",")[0].strip(),
            "uid": pw.pw_uid,
            "gid": pw.pw_gid,
            "home": pw.pw_dir,
            "shell": pw.pw_shell,
            "groups": _group_names_for(pw.pw_name, pw.pw_gid),
        }
    except Exception:
        pass
    return {"current": current, "list": users}


def _sessions():
    rc, out, _err = run(["loginctl", "list-sessions", "--json=short"], timeout=8)
    if rc == 0:
        try:
            data = json.loads(out or "[]")
            if isinstance(data, list):
                return data
        except Exception:
            pass
    return []


def _parse_desktop_app(path):
    name = ""
    icon = ""
    exec_cmd = ""
    app_type = ""
    no_display = False
    hidden = False
    in_entry = False
    try:
        with open(path, encoding="utf-8", errors="ignore") as fh:
            for raw in fh:
                line = raw.strip()
                if not line or line.startswith("#"):
                    continue
                if line.startswith("["):
                    in_entry = line == "[Desktop Entry]"
                    continue
                if not in_entry or "=" not in line:
                    continue
                key, _, val = line.partition("=")
                key = key.strip()
                val = val.strip()
                if key == "Name" and not name:
                    name = val
                elif key == "Icon" and not icon:
                    icon = val
                elif key == "Exec" and not exec_cmd:
                    exec_cmd = val
                elif key == "Type":
                    app_type = val
                elif key == "NoDisplay" and val.lower() == "true":
                    no_display = True
                elif key == "Hidden" and val.lower() == "true":
                    hidden = True
    except OSError:
        return None
    if app_type != "Application" or no_display or hidden or not name:
        return None
    return {"name": name, "icon": icon, "exec": exec_cmd}


def _all_installed_apps(flatpak_apps, portal_perms):
    """Combine Flatpak apps (sandboxed, editable) with all installed desktop/AppImage apps."""
    portal_by_app = {}
    for p in portal_perms or []:
        key = str(p.get("app") or "").strip().lower()
        if not key:
            continue
        portal_by_app.setdefault(key, []).append(p)

    apps = []
    seen_ids = set()
    seen_names = set()

    for fp in flatpak_apps or []:
        app_id = str(fp.get("id") or "")
        name = str(fp.get("name") or app_id)
        seen_ids.add(app_id.lower())
        seen_names.add(name.lower())
        apps.append({
            "id": app_id,
            "name": name,
            "icon": app_id,
            "sandboxed": True,
            "flags": fp.get("flags") or {},
            "portalPerms": portal_by_app.get(app_id.lower(), []),
        })

    home = os.path.realpath(os.path.expanduser("~"))
    desktop_dirs = [
        os.path.join(home, ".local", "share", "applications"),
        "/usr/share/applications",
    ]
    for d in desktop_dirs:
        if not os.path.isdir(d):
            continue
        try:
            entries = sorted(os.scandir(d), key=lambda e: e.name.lower())
        except OSError:
            continue
        for entry in entries:
            if not entry.name.endswith(".desktop") or not entry.is_file():
                continue
            desktop_id = entry.name[:-8]
            if desktop_id.lower() in seen_ids:
                continue
            parsed = _parse_desktop_app(entry.path)
            if not parsed:
                continue
            if parsed["name"].lower() in seen_names:
                continue
            # Skip Flatpak .desktop wrappers already represented above
            if "flatpak run" in parsed["exec"].lower():
                continue
            seen_ids.add(desktop_id.lower())
            seen_names.add(parsed["name"].lower())
            p_list = portal_by_app.get(desktop_id.lower(), []) or portal_by_app.get(parsed["name"].lower(), [])
            apps.append({
                "id": desktop_id,
                "name": parsed["name"],
                "icon": parsed["icon"],
                "sandboxed": False,
                "flags": {
                    "camera": True,
                    "pulseaudio": True,
                    "network": True,
                    "home": True,
                    "host": True,
                },
                "portalPerms": p_list,
            })

    apps.sort(key=lambda a: (0 if a["sandboxed"] else 1, a["name"].lower()))
    return apps


def cmd_summary(_args):
    fp = _flatpak_apps()
    portals = _portal_permissions()
    emit({
        "ok": True,
        "flatpakApps": fp,
        "installedApps": _all_installed_apps(fp, portals),
        "portalPermissions": portals,
        "firewall": _firewall(),
        "encryption": _encryption(),
        "users": _users(),
        "sessions": _sessions(),
    })
    return 0


# --------------------------------------------------------------- mutations ---

def _fail(msg, **extra):
    payload = {"ok": False, "error": msg}
    payload.update(extra)
    emit(payload)
    return 1


def _pkexec(cmd, inp=None, timeout=120):
    if shutil.which("pkexec") is None:
        return -1, "", "pkexec not found"
    return run(["pkexec"] + cmd, timeout=timeout, inp=inp)


def _parse_bool(text):
    return str(text or "").strip().lower() in ("1", "true", "yes", "on")


def _parse_bool_strict(text):
    """Return True/False for recognized spellings, else None (reject input)."""
    value = str(text or "").strip().lower()
    if value in ("1", "true", "yes", "on"):
        return True
    if value in ("0", "false", "no", "off"):
        return False
    return None


FLATPAK_PERM_FLAGS = {
    # perm: (allow flag, deny flag prefix)
    "camera": ("--device=video", "--nodevice=video"),
    "pulseaudio": ("--socket=pulseaudio", "--nosocket=pulseaudio"),
    "network": ("--share=network", "--unshare=network"),
    "home": ("--filesystem=home", "--nofilesystem=home"),
    "host": ("--filesystem=host", "--nofilesystem=host"),
}


def cmd_set_flatpak_perm(args):
    app = str(args.app or "").strip()
    perm = str(args.perm or "").strip().lower()
    allow = _parse_bool_strict(args.allow)
    if allow is None or not app or not FLATPAK_APP_RE.match(app) or perm not in FLATPAK_PERM_FLAGS:
        return _fail("invalid app or permission", app=app, perm=perm)
    flag = FLATPAK_PERM_FLAGS[perm][0 if allow else 1]
    rc, out, err = run(
        ["flatpak", "override", "--user", flag, app], timeout=30,
    )
    if rc != 0:
        return _fail((err or out or "flatpak override failed").strip(), app=app, perm=perm)
    emit({"ok": True, "app": app, "perm": perm, "allow": allow})
    return 0


def cmd_revoke_portal_perm(args):
    table = str(args.table or "").strip()
    entry_id = str(args.id or "").strip()
    app = str(args.app or "").strip()
    if table not in PORTAL_TABLES or not entry_id or not app:
        return _fail("invalid table, id or app", table=table, id=entry_id, app=app)
    rc, out, err = run([
        "gdbus", "call", "--session",
        "-d", "org.freedesktop.impl.portal.PermissionStore",
        "-o", "/org/freedesktop/impl/portal/PermissionStore",
        "-m", "org.freedesktop.impl.portal.PermissionStore.DeletePermission",
        table, entry_id, app,
    ], timeout=15)
    if rc != 0:
        return _fail((err or out or "DeletePermission failed").strip(),
                     table=table, id=entry_id, app=app)
    emit({"ok": True, "table": table, "id": entry_id, "app": app})
    return 0


def cmd_toggle_firewall(args):
    enable = _parse_bool_strict(args.enable)
    if enable is None:
        return _fail("invalid --enable value (expected true|false)")
    rc, out, err = _pkexec(["ufw", "--force", "enable" if enable else "disable"])
    if rc != 0:
        return _fail((err or out or "ufw toggle failed").strip(), enable=enable)
    emit({"ok": True, "enable": enable})
    return 0


def _valid_username(name):
    return bool(USERNAME_RE.match(str(name or "")))


def cmd_change_fullname(args):
    user = str(args.user or "").strip()
    name = str(args.name or "").strip()
    if not _valid_username(user) or not name or "\n" in name or "\r" in name:
        return _fail("invalid user or name", user=user)
    rc, out, err = _pkexec(["usermod", "-c", name, user])
    if rc != 0:
        return _fail((err or out or "usermod failed").strip(), user=user)
    emit({"ok": True, "user": user, "name": name})
    return 0


def cmd_change_password(args):
    user = str(args.user or "").strip()
    password = read_password_from_stdin()
    if not _valid_username(user):
        return _fail("invalid user", user=user)
    if not password:
        return _fail("empty password", user=user)
    rc, out, err = _pkexec(["chpasswd"], inp=f"{user}:{password}\n")
    password = ""
    if rc != 0:
        return _fail((err or out or "chpasswd failed").strip(), user=user)
    emit({"ok": True, "user": user})
    return 0


def cmd_create_user(args):
    username = str(args.username or "").strip()
    fullname = str(args.fullname or "").strip()
    admin = _parse_bool_strict(args.admin)
    password = read_password_from_stdin()
    if admin is None:
        password = ""
        return _fail("invalid --admin value (expected true|false)", user=username)
    if not _valid_username(username) or not password:
        return _fail("invalid username or empty password", user=username)
    if "\n" in fullname or "\r" in fullname:
        return _fail("invalid fullname", user=username)
    cmd = ["useradd", "-m"]
    if fullname:
        cmd += ["-c", fullname]
    if admin:
        cmd += ["-G", "wheel"]
    cmd.append(username)
    rc, out, err = _pkexec(cmd)
    if rc != 0:
        password = ""
        return _fail((err or out or "useradd failed").strip(), user=username)
    rc, out, err = _pkexec(["chpasswd"], inp=f"{username}:{password}\n")
    password = ""
    if rc != 0:
        return _fail((err or out or "chpasswd failed").strip(), user=username)
    emit({"ok": True, "user": username, "admin": admin})
    return 0


def main():
    parser = argparse.ArgumentParser(description="Quickshell security audit backend")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("summary")

    p = sub.add_parser("set-flatpak-perm")
    p.add_argument("--app", required=True)
    p.add_argument("--perm", required=True)
    p.add_argument("--allow", required=True)

    p = sub.add_parser("revoke-portal-perm")
    p.add_argument("--table", required=True)
    p.add_argument("--id", required=True)
    p.add_argument("--app", required=True)

    p = sub.add_parser("toggle-firewall")
    p.add_argument("--enable", required=True)

    p = sub.add_parser("change-fullname")
    p.add_argument("--user", required=True)
    p.add_argument("--name", required=True)

    p = sub.add_parser("change-password")
    p.add_argument("--user", required=True)

    p = sub.add_parser("create-user")
    p.add_argument("--username", required=True)
    p.add_argument("--fullname", default="")
    p.add_argument("--admin", default="false")

    args = parser.parse_args()
    handlers = {
        "summary": cmd_summary,
        "set-flatpak-perm": cmd_set_flatpak_perm,
        "revoke-portal-perm": cmd_revoke_portal_perm,
        "toggle-firewall": cmd_toggle_firewall,
        "change-fullname": cmd_change_fullname,
        "change-password": cmd_change_password,
        "create-user": cmd_create_user,
    }
    try:
        return handlers[args.command](args)
    except Exception as exc:
        return _fail(str(exc))


if __name__ == "__main__":
    sys.exit(main())
