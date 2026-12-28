#!/usr/bin/env python3
"""Storage inspector and safe cleanup helper for the Quickshell Settings app.

Commands:
  summary
  smart-check --device /dev/sdX
  cleanup --target trash|thumbnails|cache|pacman-cache

All output is a single JSON document on stdout. External tools are optional and
invoked without a shell; user-supplied paths/devices/targets are validated
strictly before use.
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

PERMISSION_MARKERS = (
    "permission denied",
    "operation not permitted",
    "must be root",
    "requires root",
    "you must be root",
    "not authorized",
)

DEVICE_RE = re.compile(r"^/dev/[A-Za-z0-9._/-]+$")


class JsonArgumentParser(argparse.ArgumentParser):
    """ArgumentParser that reports errors as JSON instead of exiting with usage."""

    def error(self, message):
        raise ValueError(message)


def emit(payload):
    try:
        sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        pass


def run(cmd, timeout=10):
    """Run argv without a shell, returning a structured result and never raising."""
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


def path_size(path, max_depth=12, skip_git=True, max_entries=140000):
    """Iterative directory size walk; ignores symlinks and permission errors."""
    try:
        if not os.path.lexists(path) or os.path.islink(path):
            return 0
        if os.path.isfile(path):
            return os.lstat(path).st_size
    except OSError:
        return 0
    total = 0
    seen = 0
    stack = [(path, 0)]
    while stack:
        dirpath, depth = stack.pop()
        try:
            iterator = os.scandir(dirpath)
        except OSError:
            continue
        try:
            with iterator:
                for entry in iterator:
                    seen += 1
                    if seen > max_entries:
                        return total
                    try:
                        st = entry.stat(follow_symlinks=False)
                    except OSError:
                        continue
                    mode = st.st_mode
                    if stat.S_ISLNK(mode):
                        continue
                    if stat.S_ISREG(mode):
                        total += st.st_size
                    elif stat.S_ISDIR(mode):
                        if skip_git and entry.name in (".git", ".hg", ".svn"):
                            continue
                        if depth < max_depth:
                            stack.append((entry.path, depth + 1))
        except OSError:
            continue
    return total


def _normalize_size_text(text):
    return (
        str(text or "")
        .replace("\u00a0", " ")
        .replace("\u202f", " ")
        .strip()
    )


def _lsblk_flatten(nodes, inherited=None, out=None):
    if out is None:
        out = []
    inherited = inherited or {}
    if not isinstance(nodes, list):
        return out
    for node in nodes:
        if not isinstance(node, dict):
            continue
        merged = dict(inherited)
        for key in ("model", "tran", "rota", "size", "type"):
            val = node.get(key)
            if val not in (None, ""):
                merged[key] = val
        item = dict(node)
        for key in ("model", "tran", "rota", "type"):
            if item.get(key) in (None, "") and key in merged:
                item[key] = merged[key]
        out.append(item)
        children = node.get("children")
        if isinstance(children, list) and children:
            _lsblk_flatten(children, merged, out)
    return out


def _statvfs_entry(mountpoint):
    try:
        st = os.statvfs(mountpoint)
        frsize = st.f_frsize or st.f_bsize
        total = st.f_blocks * frsize
        free = st.f_bavail * frsize
        free_all = st.f_bfree * frsize
        used = max(0, total - free_all)
        pct = (used / total * 100.0) if total > 0 else 0.0
        return {
            "totalBytes": int(total),
            "usedBytes": int(used),
            "freeBytes": int(free),
            "percent": round(pct, 1),
            "totalText": fmt_bytes(total),
            "usedText": fmt_bytes(used),
            "freeText": fmt_bytes(free),
        }
    except (OSError, ValueError, ZeroDivisionError):
        return None


def get_mounts():
    res = run(
        [
            "lsblk",
            "-J",
            "-b",
            "-o",
            "NAME,MODEL,SIZE,FSTYPE,MOUNTPOINT,LABEL,UUID,ROTA,TRAN,TYPE",
        ],
        timeout=6,
    )
    mounts = []
    if res["rc"] == 0 and res["out"].strip().startswith("{"):
        try:
            data = json.loads(res["out"])
            nodes = _lsblk_flatten(data.get("blockdevices"))
        except (ValueError, TypeError):
            nodes = []
        for node in nodes:
            mountpoint = node.get("mountpoint")
            fstype = node.get("fstype") or ""
            if not isinstance(mountpoint, str) or not mountpoint.startswith("/"):
                continue
            if fstype in ("swap", "swapfs"):
                continue
            stats = _statvfs_entry(mountpoint)
            if not stats:
                continue
            name = str(node.get("name") or "")
            model = node.get("model")
            if isinstance(model, str):
                model = model.strip()
            entry = {
                "name": name,
                "device": "/dev/" + name if name and not name.startswith("/dev/") else name,
                "model": model or ("Block device" if name.startswith("loop") else "Unknown"),
                "fstype": fstype or "unknown",
                "mountpoint": mountpoint,
                "label": node.get("label") or "",
                "uuid": node.get("uuid") or "",
                "rota": bool(node.get("rota")),
                "tran": node.get("tran") or "",
                "type": node.get("type") or "",
                "sizeBytes": int(node.get("size") or 0) if str(node.get("size") or "").isdigit() else 0,
            }
            entry.update(stats)
            mounts.append(entry)

    if mounts:
        # / first, then other mounts alphabetically
        mounts.sort(key=lambda m: (0 if m["mountpoint"] == "/" else 1, m["mountpoint"]))
        return mounts

    # Fallback: /proc/mounts for real block filesystems when lsblk is unavailable.
    pseudo = {
        "proc", "sysfs", "devtmpfs", "devpts", "tmpfs", "cgroup", "cgroup2",
        "securityfs", "pstore", "debugfs", "tracefs", "configfs", "fusectl",
        "mqueue", "hugetlbfs", "binfmt_misc", "autofs", "efivarfs", "ramfs",
        "rpc_pipefs", "nsfs", "overlay", "squashfs", "erofs", "fuse.portal",
        "fuse.gvfsd-fuse", "bpf",
    }
    try:
        with open("/proc/mounts", "r", encoding="utf-8", errors="replace") as fh:
            for line in fh:
                parts = line.split()
                if len(parts) < 3:
                    continue
                dev = parts[0]
                mnt = re.sub(r"\\0([0-7]{3})", lambda m: chr(int(m.group(1), 8)), parts[1])
                fstype = parts[2]
                if not mnt.startswith("/") or fstype in pseudo:
                    continue
                if not (dev.startswith("/dev/") or fstype in ("ext4", "ext3", "ext2", "btrfs", "xfs", "vfat", "ntfs", "ntfs3", "exfat", "f2fs", "zfs")):
                    continue
                stats = _statvfs_entry(mnt)
                if not stats:
                    continue
                name = os.path.basename(dev)
                entry = {
                    "name": name,
                    "device": dev,
                    "model": "Unknown",
                    "fstype": fstype,
                    "mountpoint": mnt,
                    "label": "",
                    "uuid": "",
                    "rota": False,
                    "tran": "",
                    "type": "part",
                    "sizeBytes": stats["totalBytes"],
                }
                entry.update(stats)
                mounts.append(entry)
    except OSError:
        pass
    mounts.sort(key=lambda m: (0 if m["mountpoint"] == "/" else 1, m["mountpoint"]))
    return mounts


def home_categories(home):
    specs = [
        {
            "id": "documents",
            "label": "Documents",
            "paths": [os.path.join(home, "Documents")],
        },
        {
            "id": "downloads",
            "label": "Downloads",
            "paths": [os.path.join(home, "Downloads")],
        },
        {
            "id": "media",
            "label": "Pictures, Videos & Music",
            "paths": [
                os.path.join(home, "Pictures"),
                os.path.join(home, "Videos"),
                os.path.join(home, "Music"),
            ],
        },
        {
            "id": "apps",
            "label": "Apps, Flatpak & App Data",
            "paths": [
                os.path.join(home, ".local", "share", "flatpak"),
                os.path.join(home, ".var"),
            ],
        },
        {
            "id": "caches",
            "label": "Caches",
            "paths": [os.path.join(home, ".cache")],
        },
        {
            "id": "trash",
            "label": "Trash",
            "paths": [os.path.join(home, ".local", "share", "Trash")],
        },
    ]
    out = []
    for spec in specs:
        total = 0
        exists = False
        for path in spec["paths"]:
            if os.path.exists(path) and not os.path.islink(path):
                exists = True
                total += path_size(path, max_depth=12, skip_git=True)
        display_paths = ["~" + p[len(home):] if p.startswith(home) else p for p in spec["paths"]]
        out.append(
            {
                "id": spec["id"],
                "label": spec["label"],
                "bytes": int(total),
                "sizeText": fmt_bytes(total),
                "paths": display_paths,
                "exists": exists,
            }
        )
    return out


def _smart_parse(data):
    st = data.get("smart_status")
    passed = None
    if isinstance(st, dict) and isinstance(st.get("passed"), bool):
        passed = st["passed"]

    temperature = None
    temp_obj = data.get("temperature")
    if isinstance(temp_obj, dict):
        temp = temp_obj.get("current")
        if isinstance(temp, (int, float)):
            temperature = temp

    power_hours = None
    pwr_obj = data.get("power_on_time")
    if isinstance(pwr_obj, dict):
        hours = pwr_obj.get("hours")
        if isinstance(hours, (int, float)):
            power_hours = hours

    nvme = data.get("nvme_smart_health_information_log")
    if not isinstance(nvme, dict):
        nvme = {}
    if temperature is None and isinstance(nvme.get("temperature"), (int, float)):
        temperature = nvme.get("temperature")
    if power_hours is None and isinstance(nvme.get("power_on_hours"), (int, float)):
        power_hours = nvme.get("power_on_hours")

    attributes = []
    ata = data.get("ata_smart_attributes")
    table = ata.get("table") if isinstance(ata, dict) else None
    if isinstance(table, list):
        wanted = {
            "Reallocated_Sector_Ct",
            "Current_Pending_Sector",
            "Offline_Uncorrectable",
            "Media_Wearout_Indicator",
            "Wear_Leveling_Count",
            "Temperature_Celsius",
            "Power_On_Hours",
            "UDMA_CRC_Error_Count",
        }
        for entry in table:
            if not isinstance(entry, dict):
                continue
            name = str(entry.get("name") or "")
            if name not in wanted:
                continue
            raw = entry.get("raw") if isinstance(entry.get("raw"), dict) else {}
            val = raw.get("string", raw.get("value", ""))
            attributes.append({"name": name, "value": str(val)})

    available = passed is not None
    if passed is True:
        status_text = "Passed"
    elif passed is False:
        status_text = "Failed"
    else:
        status_text = "Unavailable"

    info = {
        "available": available,
        "passed": passed,
        "statusText": status_text,
        "temperatureC": temperature,
        "powerOnHours": power_hours,
        "criticalWarning": nvme.get("critical_warning"),
        "mediaErrors": nvme.get("media_errors"),
        "percentageUsed": nvme.get("percentage_used"),
        "attributes": attributes,
        "needsAdmin": False,
        "error": "",
    }
    return info


def _smart_messages(data):
    smartctl = data.get("smartctl") if isinstance(data, dict) else None
    messages = smartctl.get("messages") if isinstance(smartctl, dict) else None
    if not isinstance(messages, list):
        return ""
    chunks = []
    for msg in messages:
        if isinstance(msg, dict) and msg.get("string"):
            chunks.append(str(msg["string"]))
    return " ".join(chunks)


def _unwrap_busctl_variant(val):
    if isinstance(val, dict) and set(val.keys()) == {"type", "data"}:
        return _unwrap_busctl_variant(val["data"])
    if isinstance(val, dict):
        return {k: _unwrap_busctl_variant(v) for k, v in val.items()}
    if isinstance(val, list):
        return [_unwrap_busctl_variant(v) for v in val]
    return val


def _busctl_json(args, timeout=5):
    if shutil.which("busctl") is None:
        return None
    res = run(["busctl", "--json=short", *args], timeout=timeout)
    if res["rc"] != 0:
        return None
    out = res["out"].strip()
    if not out.startswith("{"):
        return None
    try:
        return json.loads(out)
    except (ValueError, TypeError):
        return None


def _smart_probe_udisks(device, refresh=False):
    dev_name = os.path.basename(os.path.realpath(device))
    if not dev_name:
        return None
    block_obj = "/org/freedesktop/UDisks2/block_devices/" + dev_name
    drv_resp = _busctl_json(
        ["get-property", "org.freedesktop.UDisks2", block_obj, "org.freedesktop.UDisks2.Block", "Drive"],
        timeout=4,
    )
    drive_path = _unwrap_busctl_variant(drv_resp) if drv_resp is not None else None
    if not isinstance(drive_path, str) or not drive_path.startswith("/org/freedesktop/UDisks2/drives/"):
        return None

    # NVMe path via UDisks2 (works without setuid pkexec/smartctl).
    nvme_iface = "org.freedesktop.UDisks2.NVMe.Controller"
    if refresh:
        run(
            [
                "busctl", "call", "org.freedesktop.UDisks2", drive_path, nvme_iface,
                "SmartUpdate", "a{sv}", "1", "auth.no_user_interaction", "b", "true",
            ],
            timeout=6,
        )
    nvme_props_resp = _busctl_json(
        ["call", "org.freedesktop.UDisks2", drive_path, "org.freedesktop.DBus.Properties", "GetAll", "s", nvme_iface],
        timeout=4,
    )
    nvme_props_data = _unwrap_busctl_variant(nvme_props_resp) if nvme_props_resp is not None else None
    props = nvme_props_data[0] if isinstance(nvme_props_data, list) and nvme_props_data and isinstance(nvme_props_data[0], dict) else None
    if props and (
        (isinstance(props.get("SmartUpdated"), (int, float)) and props["SmartUpdated"] > 0)
        or "State" in props
        or "SmartTemperature" in props
        or "SmartCriticalWarning" in props
    ):
        warnings = [str(w) for w in (props.get("SmartCriticalWarning") or []) if str(w).strip()]
        passed = len(warnings) == 0
        temp_k = props.get("SmartTemperature")
        temperature_c = int(round(temp_k - 273.15)) if isinstance(temp_k, (int, float)) and temp_k > 100 else None
        poh_raw = props.get("SmartPowerOnHours")
        power_on_hours = int(poh_raw) if isinstance(poh_raw, (int, float)) and poh_raw >= 0 else None

        attrs_resp = _busctl_json(
            ["call", "org.freedesktop.UDisks2", drive_path, nvme_iface, "SmartGetAttributes", "a{sv}", "0"],
            timeout=4,
        )
        attrs_data = _unwrap_busctl_variant(attrs_resp) if attrs_resp is not None else None
        attrs = attrs_data[0] if isinstance(attrs_data, list) and attrs_data and isinstance(attrs_data[0], dict) else {}

        percentage_used = int(attrs["percent_used"]) if isinstance(attrs.get("percent_used"), (int, float)) else None
        media_errors = int(attrs["media_errors"]) if isinstance(attrs.get("media_errors"), (int, float)) else None

        attributes = []
        if isinstance(attrs.get("avail_spare"), (int, float)):
            attributes.append({"name": "Available Spare", "value": f"{int(attrs['avail_spare'])}%"})
        if isinstance(attrs.get("media_errors"), (int, float)):
            attributes.append({"name": "Media Errors", "value": str(int(attrs["media_errors"]))})
        if isinstance(attrs.get("power_cycles"), (int, float)):
            attributes.append({"name": "Power Cycles", "value": str(int(attrs["power_cycles"]))})
        if isinstance(attrs.get("total_data_read"), (int, float)):
            attributes.append({"name": "Data Read", "value": fmt_bytes(attrs["total_data_read"])})
        if isinstance(attrs.get("total_data_written"), (int, float)):
            attributes.append({"name": "Data Written", "value": fmt_bytes(attrs["total_data_written"])})
        if isinstance(attrs.get("unsafe_shutdowns"), (int, float)):
            attributes.append({"name": "Unsafe Shutdowns", "value": str(int(attrs["unsafe_shutdowns"]))})
        selftest = str(props.get("SmartSelftestStatus") or "").strip()
        if selftest:
            attributes.append({"name": "Self-Test", "value": selftest})

        return {
            "available": True,
            "passed": passed,
            "statusText": "Passed" if passed else ("Warning: " + ", ".join(warnings)),
            "temperatureC": temperature_c,
            "powerOnHours": power_on_hours,
            "criticalWarning": len(warnings),
            "mediaErrors": media_errors,
            "percentageUsed": percentage_used,
            "attributes": attributes,
            "needsAdmin": False,
            "error": "",
            "source": "udisks2",
        }

    # ATA/SATA fallback path via UDisks2.
    ata_iface = "org.freedesktop.UDisks2.Drive.Ata"
    if refresh:
        run(
            [
                "busctl", "call", "org.freedesktop.UDisks2", drive_path, ata_iface,
                "SmartUpdate", "a{sv}", "1", "auth.no_user_interaction", "b", "true",
            ],
            timeout=6,
        )
    ata_props_resp = _busctl_json(
        ["call", "org.freedesktop.UDisks2", drive_path, "org.freedesktop.DBus.Properties", "GetAll", "s", ata_iface],
        timeout=4,
    )
    ata_props_data = _unwrap_busctl_variant(ata_props_resp) if ata_props_resp is not None else None
    aprops = ata_props_data[0] if isinstance(ata_props_data, list) and ata_props_data and isinstance(ata_props_data[0], dict) else None
    if aprops and aprops.get("SmartSupported") and aprops.get("SmartEnabled") and (
        (isinstance(aprops.get("SmartUpdated"), (int, float)) and aprops["SmartUpdated"] > 0)
        or isinstance(aprops.get("SmartFailing"), bool)
    ):
        passed = not bool(aprops.get("SmartFailing", False))
        temp_k = aprops.get("SmartTemperature")
        temperature_c = int(round(temp_k - 273.15)) if isinstance(temp_k, (int, float)) and temp_k > 100 else None
        pwr_s = aprops.get("SmartPowerOnSeconds")
        power_on_hours = int(pwr_s // 3600) if isinstance(pwr_s, (int, float)) and pwr_s > 0 else None

        attributes = []
        bad_sectors = aprops.get("SmartNumBadSectors")
        if isinstance(bad_sectors, (int, float)) and bad_sectors >= 0:
            attributes.append({"name": "Bad Sectors", "value": str(int(bad_sectors))})
        failing_attrs = aprops.get("SmartNumAttributesFailing")
        if isinstance(failing_attrs, (int, float)) and failing_attrs >= 0:
            attributes.append({"name": "Failing Attributes", "value": str(int(failing_attrs))})

        return {
            "available": True,
            "passed": passed,
            "statusText": "Passed" if passed else "Failed",
            "temperatureC": temperature_c,
            "powerOnHours": power_on_hours,
            "criticalWarning": None,
            "mediaErrors": None,
            "percentageUsed": None,
            "attributes": attributes,
            "needsAdmin": False,
            "error": "",
            "source": "udisks2",
        }

    return None


def smart_probe(device, admin=False):
    udisks_info = _smart_probe_udisks(device, refresh=admin)
    if udisks_info and udisks_info.get("available"):
        return udisks_info

    if admin:
        if shutil.which("pkexec") is None:
            return {
                "available": False,
                "passed": None,
                "statusText": "pkexec unavailable",
                "needsAdmin": False,
                "error": "pkexec is not installed",
                "temperatureC": None,
                "powerOnHours": None,
                "attributes": [],
            }
        cmd = ["pkexec", "smartctl", "-H", "-A", "-j", device]
        timeout = 25
    else:
        cmd = ["smartctl", "-H", "-A", "-j", device]
        timeout = 5
    res = run(cmd, timeout=timeout)
    out = res["out"].strip()
    err = res["err"].strip()
    data = None
    if out.startswith("{"):
        try:
            data = json.loads(out)
        except (ValueError, TypeError):
            data = None

    combined = (out + "\n" + err + ("\n" + _smart_messages(data) if data else "")).lower()
    permission = any(marker in combined for marker in PERMISSION_MARKERS)

    if res["missing"] or (admin and res["rc"] == 127):
        return {
            "available": False,
            "passed": None,
            "statusText": "smartctl unavailable",
            "needsAdmin": False,
            "error": res["err"] or "smartctl is not installed",
            "temperatureC": None,
            "powerOnHours": None,
            "attributes": [],
        }

    if data is not None:
        info = _smart_parse(data)
        if info["available"]:
            info["error"] = ""
            return info
        messages = _smart_messages(data)
        if permission:
            info["statusText"] = "Administrator privileges required"
            info["needsAdmin"] = True
            info["error"] = messages or "Permission denied"
            return info
        if admin and res["rc"] in (126, 127):
            info["statusText"] = "Authentication cancelled"
            info["error"] = messages or err or "pkexec authentication failed"
            return info
        info["statusText"] = messages or ("Unavailable" if res["rc"] != 0 else "Not supported")
        info["error"] = messages or err
        return info

    if permission:
        return {
            "available": False,
            "passed": None,
            "statusText": "Administrator privileges required",
            "needsAdmin": True,
            "error": err or out or "Permission denied",
            "temperatureC": None,
            "powerOnHours": None,
            "attributes": [],
        }
    if admin and res["rc"] in (126, 127):
        return {
            "available": False,
            "passed": None,
            "statusText": "Authentication cancelled",
            "needsAdmin": False,
            "error": err or out or "pkexec authentication failed",
            "temperatureC": None,
            "powerOnHours": None,
            "attributes": [],
        }
    return {
        "available": False,
        "passed": None,
        "statusText": "Unavailable",
        "needsAdmin": False,
        "error": (err or out or "").strip()[:400],
        "temperatureC": None,
        "powerOnHours": None,
        "attributes": [],
    }


def get_drives():
    res = run(
        ["lsblk", "-d", "-J", "-b", "-o", "NAME,MODEL,SIZE,ROTA,TRAN,TYPE"],
        timeout=5,
    )
    nodes = []
    if res["rc"] == 0 and res["out"].strip().startswith("{"):
        try:
            data = json.loads(res["out"])
            nodes = data.get("blockdevices") or []
        except (ValueError, TypeError):
            nodes = []
    drives = []
    if not isinstance(nodes, list):
        return drives
    smart_available = shutil.which("smartctl") is not None
    for node in nodes:
        if not isinstance(node, dict):
            continue
        name = str(node.get("name") or "")
        dtype = str(node.get("type") or "")
        if not name or dtype != "disk":
            continue
        if name.startswith(("zram", "loop", "ram", "sr")):
            continue
        device = "/dev/" + name
        size_bytes = 0
        raw_size = node.get("size")
        if isinstance(raw_size, (int, float)):
            size_bytes = int(raw_size)
        elif isinstance(raw_size, str) and raw_size.isdigit():
            size_bytes = int(raw_size)
        model = node.get("model")
        model = model.strip() if isinstance(model, str) and model.strip() else "Disk"
        smart = smart_probe(device, admin=False)
        if not smart_available and not smart.get("available"):
            smart = {
                "available": False,
                "passed": None,
                "statusText": "smartctl unavailable",
                "needsAdmin": False,
                "error": "smartctl is not installed",
                "temperatureC": None,
                "powerOnHours": None,
                "attributes": [],
            }
        drives.append(
            {
                "name": name,
                "device": device,
                "model": model,
                "sizeBytes": size_bytes,
                "sizeText": fmt_bytes(size_bytes),
                "rota": bool(node.get("rota")),
                "tran": node.get("tran") or "",
                "type": dtype,
                "smart": smart,
            }
        )
    drives.sort(key=lambda d: d["name"])
    return drives


def summary():
    home = home_dir()
    mounts = get_mounts()
    categories = home_categories(home)
    drives = get_drives()
    return {
        "ok": True,
        "generatedAt": int(time.time()),
        "home": home,
        "mounts": mounts,
        "categories": categories,
        "categoriesTotalBytes": int(sum(c["bytes"] for c in categories)),
        "drives": drives,
    }


def remove_tree_entry(path):
    try:
        st = os.lstat(path)
    except OSError:
        return 0
    if stat.S_ISDIR(st.st_mode) and not stat.S_ISLNK(st.st_mode):
        size = path_size(path, max_depth=24, skip_git=False, max_entries=400000)
        shutil.rmtree(path)
        return size
    size = int(st.st_size) if stat.S_ISREG(st.st_mode) else 0
    os.unlink(path)
    return size


def empty_dir_contents(path, skip_locked=False):
    freed = 0
    removed = 0
    skipped = []
    if not os.path.isdir(path) or os.path.islink(path):
        return freed, removed, skipped
    try:
        entries = list(os.scandir(path))
    except OSError as exc:
        skipped.append({"name": os.path.basename(path), "error": str(exc)})
        return freed, removed, skipped
    for entry in entries:
        if skip_locked and "lock" in entry.name.lower():
            skipped.append({"name": entry.name, "error": "locked"})
            continue
        try:
            freed += remove_tree_entry(entry.path)
            removed += 1
        except OSError as exc:
            skipped.append({"name": entry.name, "error": str(exc)})
    return freed, removed, skipped


def cleanup_local(folder, skip_locked=False):
    freed, removed, skipped = empty_dir_contents(folder, skip_locked=skip_locked)
    return freed, removed, skipped


def cleanup_pacman_cache():
    paccache = shutil.which("paccache")
    if paccache:
        cmd = ["pkexec", paccache, "-rk2"]
        method = "paccache -rk2"
    else:
        cmd = ["pkexec", "pacman", "-Sc", "--noconfirm"]
        method = "pacman -Sc --noconfirm"
    if shutil.which("pkexec") is None:
        return {
            "ok": False,
            "target": "pacman-cache",
            "method": method,
            "error": "pkexec is not installed",
            "message": "Administrator helper pkexec is unavailable",
            "output": "",
        }
    res = run(cmd, timeout=180)
    output = (res["out"] + "\n" + res["err"]).strip()
    if len(output) > 4000:
        output = output[-4000:]
    ok = res["rc"] == 0
    if ok:
        message = "Package cache cleaned (" + method + ")"
    elif res["rc"] in (126, 127):
        message = "Authentication cancelled or pkexec unavailable"
    else:
        message = "Package cache cleanup failed (exit " + str(res["rc"]) + ")"
    return {
        "ok": ok,
        "target": "pacman-cache",
        "method": method,
        "rc": res["rc"],
        "message": message,
        "error": "" if ok else (res["err"].strip() or message),
        "output": output,
    }


def do_cleanup(target):
    home = home_dir()
    if target == "trash":
        trash_root = os.path.join(home, ".local", "share", "Trash")
        total_freed = 0
        total_removed = 0
        all_skipped = []
        for sub in ("files", "info"):
            freed, removed, skipped = cleanup_local(os.path.join(trash_root, sub))
            total_freed += freed
            total_removed += removed
            all_skipped.extend(skipped)
        return {
            "ok": True,
            "target": target,
            "freedBytes": int(total_freed),
            "freedText": fmt_bytes(total_freed),
            "removed": total_removed,
            "skipped": all_skipped,
            "message": f"Trash emptied ({fmt_bytes(total_freed)} freed)"
            if total_removed else "Trash is already empty",
        }
    if target == "thumbnails":
        folder = os.path.join(home, ".cache", "thumbnails")
        freed, removed, skipped = cleanup_local(folder)
        return {
            "ok": True,
            "target": target,
            "freedBytes": int(freed),
            "freedText": fmt_bytes(freed),
            "removed": removed,
            "skipped": skipped,
            "message": f"Thumbnail cache cleared ({fmt_bytes(freed)} freed)"
            if removed else "Thumbnail cache is already empty",
        }
    if target == "cache":
        folder = os.path.join(home, ".cache")
        freed, removed, skipped = cleanup_local(folder, skip_locked=True)
        return {
            "ok": True,
            "target": target,
            "freedBytes": int(freed),
            "freedText": fmt_bytes(freed),
            "removed": removed,
            "skipped": skipped,
            "message": f"Cache cleared ({fmt_bytes(freed)} freed, {removed} entries)"
            if removed else "Cache is already empty",
        }
    if target == "pacman-cache":
        return cleanup_pacman_cache()
    raise ValueError("unsupported cleanup target")


def validate_device(device):
    if not isinstance(device, str) or not DEVICE_RE.match(device):
        raise ValueError("invalid device path")
    if ".." in device.split("/") or device.startswith("//"):
        raise ValueError("invalid device path")
    real = os.path.realpath(device)
    if not real.startswith("/dev/"):
        raise ValueError("device must be inside /dev")
    if not os.path.exists(device):
        raise ValueError("device does not exist")
    return device


def main():
    parser = JsonArgumentParser(prog="storage-info.py")
    sub = parser.add_subparsers(dest="command")

    sub.add_parser("summary")
    smart_p = sub.add_parser("smart-check")
    smart_p.add_argument("--device", required=True)
    clean_p = sub.add_parser("cleanup")
    clean_p.add_argument("--target", required=True)

    try:
        args = parser.parse_args()
        if args.command == "summary":
            emit(summary())
            return 0
        if args.command == "smart-check":
            device = validate_device(args.device)
            info = smart_probe(device, admin=True)
            ok = bool(info.get("available")) or not info.get("needsAdmin")
            emit(
                {
                    "ok": not bool(info.get("needsAdmin")) and bool(info.get("available")),
                    "device": device,
                    "smart": info,
                }
            )
            return 0 if info.get("available") else 1
        if args.command == "cleanup":
            target = str(args.target or "").strip().lower()
            if target not in ("trash", "thumbnails", "cache", "pacman-cache"):
                raise ValueError("unsupported cleanup target")
            result = do_cleanup(target)
            emit(result)
            return 0 if result.get("ok") else 1
        raise ValueError("missing command (use summary, smart-check, or cleanup)")
    except ValueError as exc:
        emit({"ok": False, "error": str(exc)})
        return 2
    except Exception as exc:  # noqa: BLE001
        emit({"ok": False, "error": "storage helper failed: " + str(exc)})
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
