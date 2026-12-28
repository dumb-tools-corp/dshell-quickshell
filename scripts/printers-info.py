#!/usr/bin/env python3
"""CUPS printers and print queue helper for the Quickshell Settings app.

Commands:
  status
  discover
  start-cups
  set-default --name <printer>
  set-paused --name <printer> --paused true|false
  print-test --name <printer>
  cancel-job --id <job>
  add-printer --name <name> --uri <uri>
  remove-printer --name <printer>

All output is a single structured JSON document. Commands are executed without
a shell and every user-supplied printer/job/uri value is validated strictly.
"""

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import urllib.parse

PRINTER_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_.@+-]{0,126}$")
JOB_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.-]{0,127}$")
URI_RE = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*:[^\s\x00-\x1f\x7f]{1,2047}$")
AUTH_MARKERS = (
    "unauthorized",
    "forbidden",
    "permission denied",
    "not authorized",
    "access denied",
    "operation not permitted",
    "must be root",
    "you must be root",
    "requires root",
)
ALLOWED_DISCOVER_SCHEMES = {
    "ipp",
    "ipps",
    "ipp14",
    "ippusb",
    "usb",
    "dnssd",
    "socket",
    "lpd",
    "smb",
    "https",
    "http",
}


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


def validate_printer(value):
    name = str(value or "")
    if not PRINTER_RE.match(name) or name.startswith("-") or ".." in name:
        raise ValueError("invalid printer name")
    return name


def validate_job(value):
    job = str(value or "")
    if not JOB_RE.match(job) or job.startswith("-") or ".." in job:
        raise ValueError("invalid job id")
    return job


def validate_uri(value):
    uri = str(value or "").strip()
    if len(uri) > 2048 or not URI_RE.match(uri):
        raise ValueError("invalid printer URI")
    if uri.startswith("-"):
        raise ValueError("invalid printer URI")
    return uri


def parse_bool_arg(value):
    text = str(value or "").strip().lower()
    if text in ("true", "1", "yes", "on"):
        return True
    if text in ("false", "0", "no", "off"):
        return False
    raise ValueError("expected true or false")


def _short_output(res, limit=2000):
    return (res["out"] + "\n" + res["err"]).strip()[-limit:]


def _run_admin(cmd, timeout=25):
    """Run a CUPS admin command directly, retrying via pkexec on auth failure."""
    res = run(cmd, timeout=timeout)
    method = "direct"
    if res["rc"] == 0:
        return res, method
    combined = ((res["out"] or "") + "\n" + (res["err"] or "")).lower()
    if any(marker in combined for marker in AUTH_MARKERS):
        if shutil.which("pkexec") is None:
            return res, method
        pres = run(["pkexec"] + cmd, timeout=timeout + 30)
        return pres, "pkexec"
    return res, method


def _parse_lpstat(text):
    printers = {}
    default = ""
    last_printer = ""
    for raw_line in text.splitlines():
        indented = raw_line[:1].isspace()
        line = raw_line.strip()
        if not line:
            continue
        if indented and last_printer and last_printer in printers:
            if line.lower().startswith("reason:"):
                printers[last_printer]["reason"] = line.split(":", 1)[1].strip()
            continue
        m = re.match(r"^device for\s+(\S+):\s*(.*)$", line)
        if m:
            name, uri = m.group(1), m.group(2).strip()
            entry = printers.setdefault(
                name,
                {
                    "name": name,
                    "uri": "",
                    "state": "unknown",
                    "enabled": True,
                    "paused": False,
                    "isDefault": False,
                    "statusText": "",
                    "reason": "",
                },
            )
            entry["uri"] = uri
            continue
        m = re.match(r"^system default destination:\s*(\S+)\s*$", line)
        if m:
            default = m.group(1)
            continue
        if line.lower().startswith("no system default destination"):
            default = ""
            continue
        m = re.match(r"^printer\s+(\S+)\s+(.*)$", line)
        if m:
            name = m.group(1)
            rest = m.group(2).strip()
            low = rest.lower()
            enabled = "disabled" not in low
            if "now printing" in low:
                state = "printing"
            elif "is idle" in low:
                state = "idle"
            elif not enabled or "stopped" in low:
                state = "stopped"
            else:
                state = "unknown"
            entry = printers.setdefault(
                name,
                {
                    "name": name,
                    "uri": "",
                    "state": "unknown",
                    "enabled": True,
                    "paused": False,
                    "isDefault": False,
                    "statusText": "",
                    "reason": "",
                },
            )
            entry["state"] = state
            entry["enabled"] = enabled
            entry["paused"] = not enabled
            entry["statusText"] = rest
            last_printer = name
    for name, entry in printers.items():
        entry["isDefault"] = bool(default) and name == default
    return printers, default


def _parse_lpq(text):
    jobs = []
    for raw in text.splitlines():
        line = raw.strip()
        if not line:
            continue
        if line.lower().startswith("rank") or line.lower().startswith("printer"):
            continue
        # Rank Owner Job File(s) TotalSize bytes
        m = re.match(
            r"^(\S+)\s+(\S+)\s+(\S+)\s+(.*?)\s+(\d+)\s+(?:bytes|B)\b",
            line,
            flags=re.I,
        )
        if not m:
            continue
        rank, owner, job_id, files, size_raw = m.groups()
        try:
            size_bytes = int(size_raw)
        except ValueError:
            size_bytes = 0
        jobs.append(
            {
                "id": job_id,
                "jobNumber": job_id,
                "printer": "",
                "rank": rank,
                "owner": owner,
                "files": files.strip() or "Print job",
                "sizeBytes": size_bytes,
                "sizeText": f"{size_bytes} B",
                "date": "",
            }
        )
    return jobs


def _parse_lpstat_jobs(text):
    jobs = []
    for raw in text.splitlines():
        line = raw.strip()
        if not line:
            continue
        m = re.match(
            r"^([A-Za-z0-9_.@+-]+)-(\d+)\s+(\S+)\s+(\d+)\s+(.*)$",
            line,
        )
        if not m:
            continue
        printer, num, owner, size_raw, date_text = m.groups()
        try:
            size_bytes = int(size_raw)
        except ValueError:
            size_bytes = 0
        jobs.append(
            {
                "id": printer + "-" + num,
                "jobNumber": num,
                "printer": printer,
                "rank": "queued",
                "owner": owner,
                "files": "Print job",
                "sizeBytes": size_bytes,
                "sizeText": f"{size_bytes} B",
                "date": date_text.strip(),
            }
        )
    return jobs


def _merge_jobs(lpq_jobs, lpstat_jobs):
    if not lpstat_jobs:
        return lpq_jobs
    if not lpq_jobs:
        return lpstat_jobs
    by_num = {j["jobNumber"]: j for j in lpstat_jobs}
    merged = []
    used = set()
    for lj in lpq_jobs:
        match = by_num.get(lj["jobNumber"])
        if match:
            item = dict(match)
            item["rank"] = lj.get("rank") or item["rank"]
            item["files"] = lj.get("files") or item["files"]
            if lj.get("sizeBytes"):
                item["sizeBytes"] = lj["sizeBytes"]
                item["sizeText"] = lj["sizeText"]
            merged.append(item)
            used.add(match["id"])
        else:
            merged.append(lj)
            if lj["id"] in by_num:
                used.add(lj["id"])
    for sj in lpstat_jobs:
        if sj["id"] not in used:
            merged.append(sj)
    return merged


def status():
    warnings = []
    cups_state = "unknown"
    systemctl = shutil.which("systemctl")
    if systemctl:
        res = run(["systemctl", "is-active", "cups"], timeout=6)
        state = (res["out"].strip().splitlines() or [""])[0].strip()
        if state:
            cups_state = state
        elif res["rc"] != 0:
            cups_state = "inactive"
    else:
        warnings.append("systemctl is not installed")
    cups_running = cups_state == "active"

    lpstat = shutil.which("lpstat")
    printers = {}
    default = ""
    scheduler_running = cups_running
    job_lines = ""
    if lpstat:
        res = run(["lpstat", "-p", "-d", "-v"], timeout=8)
        err_low = (res["err"] or "").lower()
        if "scheduler is not running" in err_low or "unable to connect" in err_low:
            scheduler_running = False
            if cups_running:
                warnings.append("CUPS service is active but the scheduler is not responding")
        elif res["rc"] != 0 and not res["out"].strip():
            scheduler_running = False
            warnings.append("lpstat failed: " + (res["err"].strip() or "unknown error"))
        else:
            scheduler_running = True
            printers, default = _parse_lpstat(res["out"])
        if scheduler_running:
            job_res = run(["lpstat", "-W", "not-completed", "-o"], timeout=8)
            if job_res["rc"] == 0:
                job_lines = job_res["out"]
    else:
        warnings.append("lpstat is not installed")

    lpq_jobs = []
    if shutil.which("lpq") and scheduler_running:
        lpq_res = run(["lpq", "-a"], timeout=8)
        if lpq_res["rc"] == 0:
            lpq_jobs = _parse_lpq(lpq_res["out"])
        elif lpq_res["err"].strip():
            warnings.append("lpq: " + lpq_res["err"].strip()[:200])
    elif not shutil.which("lpq"):
        warnings.append("lpq is not installed")

    lpstat_jobs = _parse_lpstat_jobs(job_lines)
    jobs = _merge_jobs(lpq_jobs, lpstat_jobs)

    printer_list = list(printers.values())
    for p in printer_list:
        p["paused"] = not bool(p.get("enabled", True))
    printer_list.sort(key=lambda p: (0 if p.get("isDefault") else 1, p["name"].lower()))

    return {
        "ok": True,
        "cupsActive": cups_state,
        "cupsRunning": cups_running,
        "schedulerRunning": scheduler_running,
        "defaultPrinter": default,
        "printers": printer_list,
        "jobs": jobs,
        "warnings": warnings,
    }


def _suggest_printer_name(uri):
    scheme = ""
    try:
        parsed = urllib.parse.urlsplit(uri)
        scheme = (parsed.scheme or "").lower()
        host = parsed.hostname or ""
        path_parts = [p for p in parsed.path.split("/") if p]
        if scheme == "usb":
            raw = urllib.parse.unquote(path_parts[-1]) if path_parts else host
        else:
            raw = host or (urllib.parse.unquote(path_parts[-1]) if path_parts else "")
    except ValueError:
        raw = ""
    if not raw:
        raw = re.sub(r"[^A-Za-z0-9]+", "_", uri.split(":", 1)[0] or "printer")
    clean = re.sub(r"[^A-Za-z0-9_.-]+", "_", raw).strip("._-")
    if not clean:
        clean = "printer"
    if not clean[0].isalnum():
        clean = "printer_" + clean
    return clean[:40]


def discover():
    if shutil.which("lpinfo") is None:
        return {"ok": False, "printers": [], "error": "lpinfo is not installed"}
    res = run(["lpinfo", "-v"], timeout=18)
    if res["rc"] != 0:
        err = (res["err"].strip() or res["out"].strip() or "lpinfo failed")
        lower = err.lower()
        if "scheduler is not running" in lower or "unable to connect" in lower:
            err = "CUPS scheduler is not running. Start CUPS first."
        return {"ok": False, "printers": [], "error": err[:400]}
    found = []
    seen = set()
    for raw in res["out"].splitlines():
        line = raw.strip()
        if not line:
            continue
        parts = line.split(None, 1)
        if len(parts) < 2:
            continue
        backend, uri = parts[0].strip(), parts[1].strip()
        if "://" not in uri:
            continue
        scheme = uri.split(":", 1)[0].lower()
        if scheme not in ALLOWED_DISCOVER_SCHEMES:
            continue
        if uri in seen:
            continue
        seen.add(uri)
        kind = "USB" if scheme == "usb" else ("Network" if scheme in ("ipp", "ipps", "ipp14", "ippusb", "dnssd", "socket", "lpd", "smb", "http", "https") else backend)
        found.append(
            {
                "uri": uri,
                "backend": backend,
                "kind": kind,
                "suggestedName": _suggest_printer_name(uri),
            }
        )
    return {"ok": True, "printers": found, "error": ""}


def start_cups():
    if shutil.which("pkexec") is None:
        return {"ok": False, "message": "pkexec is not installed", "error": "pkexec is not installed"}
    res = run(["pkexec", "systemctl", "enable", "--now", "cups"], timeout=40)
    ok = res["rc"] == 0
    output = _short_output(res)
    if ok:
        message = "CUPS service started"
        error = ""
    elif res["rc"] in (126, 127):
        message = "Authentication cancelled or pkexec unavailable"
        error = res["err"].strip() or message
    else:
        message = "Failed to start CUPS service"
        error = res["err"].strip() or output or message
    return {"ok": ok, "message": message, "error": error, "output": output}


def set_default(name):
    printer = validate_printer(name)
    res, method = _run_admin(["lpadmin", "-d", printer], timeout=20)
    ok = res["rc"] == 0
    output = _short_output(res)
    return {
        "ok": ok,
        "action": "set-default",
        "printer": printer,
        "method": method,
        "message": ("Default printer set to " + printer) if ok else "Failed to set default printer",
        "error": "" if ok else (res["err"].strip() or output or "lpadmin failed"),
        "output": output,
    }


def set_paused(name, paused):
    printer = validate_printer(name)
    if paused:
        cmd = ["cupsdisable", printer]
        done_msg = "Paused " + printer
        fail_msg = "Failed to pause " + printer
    else:
        cmd = ["cupsenable", printer]
        done_msg = "Resumed " + printer
        fail_msg = "Failed to resume " + printer
    res, method = _run_admin(cmd, timeout=20)
    ok = res["rc"] == 0
    output = _short_output(res)
    return {
        "ok": ok,
        "action": "set-paused",
        "printer": printer,
        "paused": bool(paused),
        "method": method,
        "message": done_msg if ok else fail_msg,
        "error": "" if ok else (res["err"].strip() or output or "cups command failed"),
        "output": output,
    }


def print_test(name):
    printer = validate_printer(name)
    test_file = "/usr/share/cups/data/testprint"
    if not os.path.isfile(test_file):
        test_file = "/usr/share/cups/data/default-testpage.pdf"
    if not os.path.isfile(test_file):
        return {
            "ok": False,
            "action": "print-test",
            "printer": printer,
            "error": "CUPS test page file was not found",
            "message": "Test page file missing",
        }
    res = run(["lp", "-d", printer, test_file], timeout=20)
    ok = res["rc"] == 0
    output = _short_output(res)
    job = (res["out"].strip().splitlines() or [""])[0].strip()
    return {
        "ok": ok,
        "action": "print-test",
        "printer": printer,
        "job": job,
        "message": ("Test page sent to " + printer) if ok else "Failed to print test page",
        "error": "" if ok else (res["err"].strip() or output or "lp failed"),
        "output": output,
    }


def cancel_job(job_id):
    job = validate_job(job_id)
    res = run(["cancel", job], timeout=15)
    ok = res["rc"] == 0
    output = _short_output(res)
    return {
        "ok": ok,
        "action": "cancel-job",
        "job": job,
        "message": ("Cancelled job " + job) if ok else "Failed to cancel job " + job,
        "error": "" if ok else (res["err"].strip() or output or "cancel failed"),
        "output": output,
    }


def add_printer(name, uri):
    printer = validate_printer(name)
    printer_uri = validate_uri(uri)
    if shutil.which("pkexec") is None:
        return {"ok": False, "action": "add-printer", "printer": printer, "message": "pkexec is not installed", "error": "pkexec is not installed"}
    res = run(
        ["pkexec", "lpadmin", "-p", printer, "-E", "-v", printer_uri, "-m", "everywhere"],
        timeout=45,
    )
    ok = res["rc"] == 0
    output = _short_output(res)
    if ok:
        message = "Added printer " + printer
        error = ""
    elif res["rc"] in (126, 127):
        message = "Authentication cancelled or pkexec unavailable"
        error = res["err"].strip() or message
    else:
        message = "Failed to add printer " + printer
        error = res["err"].strip() or output or message
    return {
        "ok": ok,
        "action": "add-printer",
        "printer": printer,
        "uri": printer_uri,
        "message": message,
        "error": error,
        "output": output,
    }


def remove_printer(name):
    printer = validate_printer(name)
    if shutil.which("pkexec") is None:
        return {"ok": False, "action": "remove-printer", "printer": printer, "message": "pkexec is not installed", "error": "pkexec is not installed"}
    res = run(["pkexec", "lpadmin", "-x", printer], timeout=30)
    ok = res["rc"] == 0
    output = _short_output(res)
    if ok:
        message = "Removed printer " + printer
        error = ""
    elif res["rc"] in (126, 127):
        message = "Authentication cancelled or pkexec unavailable"
        error = res["err"].strip() or message
    else:
        message = "Failed to remove printer " + printer
        error = res["err"].strip() or output or message
    return {
        "ok": ok,
        "action": "remove-printer",
        "printer": printer,
        "message": message,
        "error": error,
        "output": output,
    }


def main():
    parser = JsonArgumentParser(prog="printers-info.py")
    sub = parser.add_subparsers(dest="command")

    sub.add_parser("status")
    sub.add_parser("discover")
    sub.add_parser("start-cups")

    sd = sub.add_parser("set-default")
    sd.add_argument("--name", required=True)

    sp = sub.add_parser("set-paused")
    sp.add_argument("--name", required=True)
    sp.add_argument("--paused", required=True)

    pt = sub.add_parser("print-test")
    pt.add_argument("--name", required=True)

    cj = sub.add_parser("cancel-job")
    cj.add_argument("--id", required=True, dest="job_id")

    ap = sub.add_parser("add-printer")
    ap.add_argument("--name", required=True)
    ap.add_argument("--uri", required=True)

    rp = sub.add_parser("remove-printer")
    rp.add_argument("--name", required=True)

    try:
        args = parser.parse_args()
        if args.command == "status":
            emit(status())
            return 0
        if args.command == "discover":
            result = discover()
            emit(result)
            return 0 if result.get("ok") else 1
        if args.command == "start-cups":
            result = start_cups()
            emit(result)
            return 0 if result.get("ok") else 1
        if args.command == "set-default":
            result = set_default(args.name)
            emit(result)
            return 0 if result.get("ok") else 1
        if args.command == "set-paused":
            paused = parse_bool_arg(args.paused)
            result = set_paused(args.name, paused)
            emit(result)
            return 0 if result.get("ok") else 1
        if args.command == "print-test":
            result = print_test(args.name)
            emit(result)
            return 0 if result.get("ok") else 1
        if args.command == "cancel-job":
            result = cancel_job(args.job_id)
            emit(result)
            return 0 if result.get("ok") else 1
        if args.command == "add-printer":
            result = add_printer(args.name, args.uri)
            emit(result)
            return 0 if result.get("ok") else 1
        if args.command == "remove-printer":
            result = remove_printer(args.name)
            emit(result)
            return 0 if result.get("ok") else 1
        raise ValueError("missing command")
    except ValueError as exc:
        emit({"ok": False, "error": str(exc)})
        return 2
    except Exception as exc:  # noqa: BLE001
        emit({"ok": False, "error": "printers helper failed: " + str(exc)})
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
