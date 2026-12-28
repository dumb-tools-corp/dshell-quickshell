#!/usr/bin/env python3
"""Shell subsystem watchdog + rendering-backend switcher for Quickshell.

Subcommands:
  status                              Systemd user-unit + RSS + Qt ABI report
  set-backend --mode software|gpu     Write quickshell.service.d/render.conf
  restart-unit --unit <name>          Restart an allowlisted companion unit

Stdlib only. Missing binaries degrade to structured JSON nulls/notes.
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys

ALLOWLISTED_UNITS = [
    "quickshell.service",
    "dtheme-watch.service",
    "cliphist.service",
    "hypridle.service",
]
SYSTEMD_UNITS = ALLOWLISTED_UNITS
RENDER_CONF = os.path.expanduser(
    "~/.config/systemd/user/quickshell.service.d/render.conf"
)


def run(cmd, timeout=8):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return None


def unit_status(unit):
    info = {"unit": unit, "active": False, "state": "unknown", "pid": None, "rssMb": None}
    if shutil.which("systemctl") is None:
        info["state"] = "systemctl-missing"
        return info
    res = run([
        "systemctl", "--user", "show", unit,
        "--property=ActiveState,MainPID", "--no-pager",
    ])
    if res is None:
        info["state"] = "systemctl-error"
        return info
    state = ""
    pid = None
    for line in res.stdout.splitlines():
        if line.startswith("ActiveState="):
            state = line.split("=", 1)[1].strip()
        elif line.startswith("MainPID="):
            try:
                pid = int(line.split("=", 1)[1].strip())
            except ValueError:
                pid = None
    info["active"] = state == "active"
    info["state"] = state or "unknown"
    if pid and pid > 0:
        info["pid"] = pid
        try:
            with open("/proc/%d/status" % pid, encoding="utf-8", errors="ignore") as f:
                for line in f:
                    if line.startswith("VmRSS:"):
                        kb = float(line.split()[1])
                        info["rssMb"] = round(kb / 1024.0, 1)
                        break
        except OSError:
            pass
    return info


def pgrep_status(pattern):
    info = {"unit": pattern, "active": False, "state": "unknown", "pid": None, "rssMb": None}
    if shutil.which("pgrep") is None:
        info["state"] = "pgrep-missing"
        return info
    res = run(["pgrep", "-x", pattern])
    if res is None or res.returncode != 0:
        info["state"] = "inactive"
        return info
    pids = [p for p in res.stdout.split() if p.strip().isdigit()]
    if not pids:
        info["state"] = "inactive"
        return info
    info["active"] = True
    info["state"] = "active"
    info["pid"] = int(pids[0])
    return info


def read_backend():
    if not os.path.isfile(RENDER_CONF):
        return "unknown", False
    try:
        with open(RENDER_CONF, encoding="utf-8", errors="ignore") as f:
            txt = f.read()
    except OSError:
        return "unknown", False
    if re.search(r"QT_QUICK_BACKEND=software", txt):
        return "software", True
    if "QSG_RHI_BACKEND=vulkan" in txt or re.search(r"QT_QUICK_BACKEND=(?!software)", txt):
        return "gpu", True
    return "unknown", True


def qt_report(binary="/usr/bin/quickshell"):
    report = {
        "binary": binary,
        "linkedQt": None,
        "runtimeQt": None,
        "abiCompatible": None,
        "detail": "",
    }
    if not os.path.exists(binary):
        report["detail"] = "quickshell binary not found"
        return report
    # Linked Qt major/minor from SONAMEs in `ldd` output.
    linked = None
    if shutil.which("ldd") is not None:
        res = run(["ldd", binary])
        if res is not None:
            m = re.search(r"libQt6Core\.so\.(\d+)(?:\.(\d+))?", res.stdout)
            if m:
                # Bare SONAMEs (libQt6Core.so.6) carry no minor version.
                linked = "6.%s" % m.group(2) if m.group(2) else "6 (SONAME)"
                report["linkedQtSoname"] = m.group(0)
    else:
        report["detail"] = "ldd missing; "
    # Runtime/installed Qt version from pacman.
    runtime = None
    if shutil.which("pacman") is not None:
        res = run(["pacman", "-Q", "qt6-base"])
        if res is not None and res.returncode == 0:
            parts = res.stdout.strip().split()
            if len(parts) >= 2:
                runtime = parts[1].split("-")[0]
    report["linkedQt"] = linked
    report["runtimeQt"] = runtime
    if linked and runtime:
        installed_major = runtime.split(".")[0]
        report["abiCompatible"] = installed_major == "6"
        report["detail"] = (
            "Qt %s linked vs qt6-base %s installed" % (linked, runtime)
            if report["abiCompatible"]
            else "Major-version drift: linked Qt %s vs qt6-base %s" % (linked, runtime)
        )
    elif linked:
        report["detail"] = "linked Qt %s (runtime version unknown)" % linked
    else:
        report["detail"] = (report["detail"] + "linked Qt version unknown").strip("; ")
    return report


def cmd_status(_args):
    backend, conf_exists = read_backend()
    units = {}
    for unit in SYSTEMD_UNITS:
        units[unit] = unit_status(unit)
    units["dsearch"] = pgrep_status("dsearch")
    payload = {
        "ok": True,
        "backend": backend,
        "renderConf": RENDER_CONF,
        "renderConfExists": conf_exists,
        "units": units,
        "qt": qt_report(),
    }
    print(json.dumps(payload))
    return 0


def cmd_set_backend(args):
    mode = args.mode
    if mode not in ("software", "gpu"):
        print(json.dumps({"ok": False, "error": "mode must be software|gpu"}))
        return 2
    if mode == "software":
        content = "[Service]\nEnvironment=QT_QUICK_BACKEND=software\n"
    else:
        content = (
            "[Service]\n"
            "Environment=QT_QUICK_BACKEND=\n"
            "Environment=QSG_RHI_BACKEND=vulkan\n"
        )
    try:
        os.makedirs(os.path.dirname(RENDER_CONF), exist_ok=True)
        with open(RENDER_CONF, "w", encoding="utf-8") as f:
            f.write(content)
    except OSError as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        return 1
    reloaded = False
    if shutil.which("systemctl") is not None:
        res = run(["systemctl", "--user", "daemon-reload"])
        reloaded = res is not None and res.returncode == 0
    print(json.dumps({
        "ok": True,
        "mode": mode,
        "restartRequired": True,
        "daemonReload": reloaded,
        "renderConf": RENDER_CONF,
    }))
    return 0


def cmd_restart_unit(args):
    unit = args.unit
    if unit not in ALLOWLISTED_UNITS:
        print(json.dumps({
            "ok": False,
            "error": "unit not allowlisted",
            "allowlisted": ALLOWLISTED_UNITS,
        }))
        return 2
    if shutil.which("systemctl") is None:
        print(json.dumps({"ok": False, "error": "systemctl not found", "unit": unit}))
        return 1
    res = run(["systemctl", "--user", "restart", unit], timeout=20)
    if res is None:
        print(json.dumps({"ok": False, "error": "systemctl restart failed", "unit": unit}))
        return 1
    ok = res.returncode == 0
    print(json.dumps({
        "ok": ok,
        "unit": unit,
        "restarted": ok,
        "error": "" if ok else (res.stderr.strip() or "systemctl exited %d" % res.returncode),
    }))
    return 0 if ok else 1


def main() -> int:
    parser = argparse.ArgumentParser(description="Quickshell shell watchdog")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("status", help="Report subsystem + rendering status")
    sb = sub.add_parser("set-backend", help="Set the Qt Quick rendering backend")
    sb.add_argument("--mode", required=True, choices=["software", "gpu"])
    ru = sub.add_parser("restart-unit", help="Restart an allowlisted user unit")
    ru.add_argument("--unit", required=True)
    args = parser.parse_args()

    if args.command == "status":
        return cmd_status(args)
    if args.command == "set-backend":
        return cmd_set_backend(args)
    return cmd_restart_unit(args)


if __name__ == "__main__":
    sys.exit(main())
