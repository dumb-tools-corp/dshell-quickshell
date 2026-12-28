#!/usr/bin/env python3
"""Live privacy indicator probe: PipeWire mic / camera / screen-share detection.

Runs `pw-dump` (2s timeout) and inspects PipeWire nodes/links, plus a fast
permission-safe /proc/*/fd scan for direct V4L2 (/dev/video*) holders.
Stdlib only. Always emits one JSON object:
    {"ok": true, "mic": [...], "camera": [...], "screen": [...]}
Each entry: {"app", "binary", "pid", "nodeId", "mediaName"}.
Missing binary / permission errors degrade to empty lists, never a crash.
"""

import json
import os
import shutil
import subprocess
import sys

SCREEN_HINTS = (
    "xdg-desktop-portal", "screencast", "screen-cast", "screen_cast",
    "pipewire-screen", "hyprland-screencopy", "xdph",
)
SCREEN_BINARIES = ("wf-recorder", "gpu-screen-recorder")
EXCLUDED_BINARIES = ("quickshell",)
SELF_PID = os.getpid()


def _props(obj):
    info = obj.get("info") or {}
    props = info.get("props") or obj.get("props") or {}
    return props if isinstance(props, dict) else {}


def _state(obj):
    info = obj.get("info") or {}
    return str(info.get("state") or "")


def _int_or_none(value):
    try:
        return int(value)
    except (TypeError, ValueError):
        return None


def _entry(props, node_id=None, fallback_app="Unknown"):
    binary = str(props.get("application.process.binary") or "")
    pid = _int_or_none(props.get("application.process.id"))
    app = (
        str(props.get("application.name") or "")
        or str(props.get("node.description") or "")
        or str(props.get("node.name") or "")
        or binary
        or fallback_app
    )
    return {
        "app": app,
        "binary": binary,
        "pid": pid,
        "nodeId": _int_or_none(node_id),
        "mediaName": str(props.get("media.name") or props.get("node.name") or ""),
    }


def _is_quickshell(props):
    hay = " ".join(
        str(props.get(k) or "")
        for k in ("application.name", "application.process.binary", "node.name")
    ).lower()
    return "quickshell" in hay


def _haystack(props, node_id=None):
    return " ".join(
        str(props.get(k) or "")
        for k in (
            "application.name", "media.name", "node.name",
            "node.description", "application.process.binary",
        )
    ).lower()


def _is_portal_screen(props):
    hay = _haystack(props)
    return any(hint in hay for hint in SCREEN_HINTS)


def _is_camera_source(props, media_class):
    api = str(props.get("device.api") or "").lower()
    node_name = str(props.get("node.name") or "").lower()
    role = str(props.get("media.role") or "").lower()
    if role == "camera":
        return True
    if api in ("v4l2", "libcamera"):
        return True
    if node_name.startswith("v4l2_input") or node_name.startswith("libcamera"):
        return True
    return media_class == "Video/Source"


def _proc_comm(pid):
    try:
        with open(f"/proc/{pid}/comm", encoding="utf-8", errors="ignore") as f:
            return f.read().strip()
    except OSError:
        return ""


def _scan_video_fd_holders():
    """Direct V4L2 holders via /proc/*/fd (own-user processes only)."""
    found = {}
    try:
        pids = [p for p in os.listdir("/proc") if p.isdigit()]
    except OSError:
        return []
    for name in pids:
        try:
            pid = int(name)
        except ValueError:
            continue
        if pid == SELF_PID:
            continue
        fd_dir = f"/proc/{pid}/fd"
        try:
            fds = os.listdir(fd_dir)
        except OSError:
            continue
        devices = []
        for fd in fds:
            try:
                target = os.readlink(os.path.join(fd_dir, fd))
            except OSError:
                continue
            if target.startswith("/dev/video"):
                devices.append(target)
        if not devices:
            continue
        comm = _proc_comm(pid)
        binary = comm
        app = comm or f"PID {pid}"
        if binary in EXCLUDED_BINARIES or binary == "pipewire":
            continue
        entry = {
            "app": app,
            "binary": binary,
            "pid": pid,
            "nodeId": None,
            "mediaName": devices[0],
        }
        found[(app, pid)] = entry
    return list(found.values())


def _scan_screen_recorder_procs():
    out = []
    try:
        pids = [p for p in os.listdir("/proc") if p.isdigit()]
    except OSError:
        return out
    for name in pids:
        try:
            pid = int(name)
        except ValueError:
            continue
        if pid == SELF_PID:
            continue
        comm = _proc_comm(pid)
        if comm in SCREEN_BINARIES:
            out.append({
                "app": comm,
                "binary": comm,
                "pid": pid,
                "nodeId": None,
                "mediaName": comm,
            })
    return out


def _dedupe(entries):
    seen = {}
    for e in entries:
        key = (e.get("app"), e.get("pid"), e.get("nodeId"), e.get("mediaName"))
        if key not in seen:
            seen[key] = e
    return list(seen.values())


def collect():
    mic, camera, screen = [], [], []
    nodes = {}
    links = []

    pw_dump = shutil.which("pw-dump")
    if pw_dump:
        try:
            proc = subprocess.run(
                [pw_dump], capture_output=True, text=True, timeout=2,
            )
            data = json.loads(proc.stdout or "[]")
        except Exception:
            data = []
        if isinstance(data, list):
            for obj in data:
                if not isinstance(obj, dict):
                    continue
                otype = str(obj.get("type") or "")
                if "Node" in otype:
                    nodes[obj.get("id")] = obj
                elif "Link" in otype:
                    links.append(obj)

    # Linked client lookup: output-node-id (source) -> [input-node-ids]
    links_by_source = {}
    links_by_target = {}
    for link in links:
        info = link.get("info") or {}
        src = info.get("output-node-id")
        dst = info.get("input-node-id")
        if src is not None:
            links_by_source.setdefault(src, []).append(dst)
        if dst is not None:
            links_by_target.setdefault(dst, []).append(src)

    def node_entry(node_id, fallback):
        obj = nodes.get(node_id)
        if not obj:
            return None
        return _entry(_props(obj), node_id, fallback)

    for node_id, obj in nodes.items():
        props = _props(obj)
        if not isinstance(props, dict):
            continue
        media_class = str(props.get("media.class") or "")
        state = _state(obj)
        running = state == "running"
        if _is_quickshell(props):
            continue

        # Microphone: active Stream/Input/Audio capture streams.
        if media_class == "Stream/Input/Audio" and running:
            if str(props.get("stream.capture.sink") or "").lower() == "true":
                continue
            mic.append(_entry(props, node_id, "Microphone"))

        # Screen share: active portal / screencast nodes.
        if running and _is_portal_screen(props) and media_class in (
            "Stream/Input/Video", "Video/Source", "Stream/Output/Video",
        ):
            screen.append(_entry(props, node_id, "Screen Share"))

        # Camera: active direct video capture streams (non-portal).
        if media_class == "Stream/Input/Video" and running and not _is_portal_screen(props):
            camera.append(_entry(props, node_id, "Camera"))

    # Linked camera/screen clients (device node running -> client stream).
    for link in links:
        info = link.get("info") or {}
        src_id = info.get("output-node-id")
        dst_id = info.get("input-node-id")
        src = nodes.get(src_id)
        dst = nodes.get(dst_id)
        if not src:
            continue
        src_props = _props(src)
        src_mc = str(src_props.get("media.class") or "")
        src_running = _state(src) == "running"
        dst_running = bool(dst) and _state(dst) == "running"
        if not (src_running or dst_running):
            continue

        if _is_portal_screen(src_props) or (dst and _is_portal_screen(_props(dst))):
            ent = node_entry(dst_id, "Screen Share") if dst else node_entry(src_id, "Screen Share")
            if ent and not _is_quickshell(_props(dst or src)):
                screen.append(ent)
            continue

        if _is_camera_source(src_props, src_mc):
            ent = node_entry(dst_id, "Camera") if dst else node_entry(src_id, "Camera")
            if ent and not _is_quickshell(_props(dst or src)):
                camera.append(ent)

    # Fast direct-V4L2 fallback (bypasses PipeWire entirely).
    try:
        camera.extend(_scan_video_fd_holders())
    except Exception:
        pass

    # Running external screen recorders.
    try:
        screen.extend(_scan_screen_recorder_procs())
    except Exception:
        pass

    return {
        "ok": True,
        "mic": _dedupe(mic),
        "camera": _dedupe(camera),
        "screen": _dedupe(screen),
    }


def main():
    try:
        result = collect()
    except Exception as exc:  # never crash the poller
        result = {"ok": False, "mic": [], "camera": [], "screen": [], "error": str(exc)}
    sys.stdout.write(json.dumps(result) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
