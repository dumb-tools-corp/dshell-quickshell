#!/usr/bin/env python3
"""Shake-to-locate cursor helper (direct Hyprland Unix socket + continuous growth).

Reads cursor positions directly from Hyprland's `.socket.sock` (~0.17 ms/call,
zero subprocess forks) at ~60 Hz. Requires a deliberate rapid back-and-forth
shake (multiple strokes with high oscillation ratio and reversal debounce) so
normal mousing, overshoots, straight sweeps, and slow circles never trigger it.
While shaking continues, the cursor grows smoothly and continuously up to the
maximum size; once shaking stops, it smoothly eases back down to the base size.

SIGTERM/SIGINT always restore the base cursor size.
Stdlib only.
"""
import argparse
import json
import math
import os
import shutil
import signal
import socket
import subprocess
import sys
import time
from collections import deque

_stop = False


def _handle_signal(_signum, _frame):
    global _stop
    _stop = True


def resolve_hypr_socket():
    runtime = os.environ.get("XDG_RUNTIME_DIR", "")
    if not runtime:
        return ""
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    if sig:
        candidate = os.path.join(runtime, "hypr", sig, ".socket.sock")
        if os.path.exists(candidate):
            return candidate
    base = os.path.join(runtime, "hypr")
    if not os.path.isdir(base):
        return ""
    best_path = ""
    best_mtime = -1.0
    try:
        for entry in os.scandir(base):
            if not entry.is_dir():
                continue
            sock = os.path.join(entry.path, ".socket.sock")
            if os.path.exists(sock):
                mt = os.path.getmtime(sock)
                if mt > best_mtime:
                    best_mtime = mt
                    best_path = sock
    except OSError:
        return ""
    return best_path


class HyprIpcClient:
    """Fast direct AF_UNIX client for Hyprland with hyprctl fallback."""

    def __init__(self):
        self.socket_path = resolve_hypr_socket()
        self._has_hyprctl = shutil.which("hyprctl") is not None

    def available(self):
        return bool(self.socket_path) or self._has_hyprctl

    def send(self, command: str):
        if self.socket_path:
            sock = None
            try:
                sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
                sock.settimeout(0.15)
                sock.connect(self.socket_path)
                sock.sendall(command.encode("utf-8"))
                chunks = []
                while True:
                    data = sock.recv(256)
                    if not data:
                        break
                    chunks.append(data)
                    if len(data) < 256:
                        break
                return b"".join(chunks).decode("utf-8", errors="ignore")
            except OSError:
                self.socket_path = resolve_hypr_socket()
            finally:
                if sock is not None:
                    try:
                        sock.close()
                    except OSError:
                        pass
        if not self._has_hyprctl:
            return None
        try:
            res = subprocess.run(
                ["hyprctl", *command.split()],
                capture_output=True,
                text=True,
                timeout=1.0,
            )
            return res.stdout if res.returncode == 0 else None
        except (OSError, subprocess.TimeoutExpired):
            return None

    def cursor_pos(self):
        raw = self.send("cursorpos")
        if not raw:
            return None
        parts = raw.strip().split(",")
        if len(parts) < 2:
            return None
        try:
            return float(parts[0].strip()), float(parts[1].strip())
        except ValueError:
            return None

    def set_cursor(self, theme: str, size: int):
        self.send(f"setcursor {theme} {int(size)}")


class ShakeDetector:
    """Strict 2D shake detector with smooth continuous macOS-style growth."""

    def __init__(
        self,
        base_size: int = 32,
        max_size: int = 160,
        window_ms: float = 550.0,
        min_reversals: int = 3,
        min_stroke_px: float = 24.0,
        min_stroke_speed: float = 360.0,
        min_path_px: float = 140.0,
        min_oscillation_ratio: float = 2.2,
        cont_stroke_px: float = 16.0,
        cont_speed: float = 260.0,
        reversal_debounce_px: float = 6.0,
        stop_delay_ms: float = 240.0,
    ):
        self.base_size = max(8, int(base_size))
        self.max_size = max(self.base_size + 8, int(max_size))
        self.window_s = max(0.2, window_ms / 1000.0)
        self.min_reversals = max(2, int(min_reversals))
        self.min_stroke_px = float(min_stroke_px)
        self.min_stroke_speed = float(min_stroke_speed)
        self.min_path_px = float(min_path_px)
        self.min_oscillation_ratio = float(min_oscillation_ratio)
        self.cont_stroke_px = float(cont_stroke_px)
        self.cont_speed = float(cont_speed)
        self.reversal_debounce_px = float(reversal_debounce_px)
        self.stop_delay_s = max(0.08, stop_delay_ms / 1000.0)

        self.active = False
        self.size_f = float(self.base_size)
        self.recent_speed = 0.0
        self.last_shake_t = 0.0
        self.last_move_t = 0.0
        self.prev_tick_t = None
        self.prev_x = None
        self.prev_y = None

        self.seg_dx = 0.0
        self.seg_dy = 0.0
        self.seg_dist = 0.0
        self.seg_start_t = 0.0

        self.opp_dx = 0.0
        self.opp_dy = 0.0
        self.opp_dist = 0.0
        self.opp_start_t = 0.0

        self.reversals = deque()
        self.trail = deque()  # (t, x, y)

    def _window_stats(self):
        if len(self.trail) < 2:
            return 0.0, 0.0
        path_len = 0.0
        px, py = self.trail[0][1], self.trail[0][2]
        for i in range(1, len(self.trail)):
            _, x, y = self.trail[i]
            path_len += math.hypot(x - px, y - py)
            px, py = x, y
        sx, sy = self.trail[0][1], self.trail[0][2]
        ex, ey = self.trail[-1][1], self.trail[-1][2]
        net_disp = math.hypot(ex - sx, ey - sy)
        return path_len, net_disp

    def _is_opposing(self, dx: float, dy: float, mag: float) -> bool:
        seg_mag = math.hypot(self.seg_dx, self.seg_dy)
        if seg_mag < 1e-3 or mag < 1e-3:
            return False
        dot = self.seg_dx * dx + self.seg_dy * dy
        if dot < -0.30 * seg_mag * mag:
            return True
        if abs(self.seg_dx) >= abs(self.seg_dy):
            return (self.seg_dx > 0 and dx < 0) or (self.seg_dx < 0 and dx > 0)
        return (self.seg_dy > 0 and dy < 0) or (self.seg_dy < 0 and dy > 0)

    def _clear_opp(self):
        self.opp_dx = 0.0
        self.opp_dy = 0.0
        self.opp_dist = 0.0
        self.opp_start_t = 0.0

    def _commit_reversal(self, now: float):
        seg_elapsed = max(self.opp_start_t - self.seg_start_t, 0.008)
        seg_speed = self.seg_dist / seg_elapsed
        req_dist = self.cont_stroke_px if self.active else self.min_stroke_px
        req_speed = self.cont_speed if self.active else self.min_stroke_speed

        if self.seg_dist >= req_dist and seg_speed >= req_speed:
            self.recent_speed = (
                seg_speed
                if self.recent_speed <= 0.0
                else (0.6 * self.recent_speed + 0.4 * seg_speed)
            )
            if self.active:
                self.last_shake_t = now
                self.size_f = min(float(self.max_size), self.size_f + 4.0)
            else:
                self.reversals.append(now)
                cutoff = now - self.window_s
                while self.reversals and self.reversals[0] < cutoff:
                    self.reversals.popleft()
                if len(self.reversals) >= self.min_reversals:
                    path_len, net_disp = self._window_stats()
                    osc_ratio = path_len / max(net_disp, 1.0)
                    if (
                        path_len >= self.min_path_px
                        and osc_ratio >= self.min_oscillation_ratio
                    ):
                        self.active = True
                        self.last_shake_t = now
                        self.size_f = max(
                            self.size_f,
                            min(float(self.max_size), float(self.base_size + 6.0)),
                        )
                        self.reversals.clear()

        self.seg_dx = self.opp_dx
        self.seg_dy = self.opp_dy
        self.seg_dist = self.opp_dist
        self.seg_start_t = self.opp_start_t if self.opp_start_t > 0.0 else now
        self._clear_opp()

    def update(self, now: float, x: float, y: float) -> int:
        if self.prev_tick_t is None:
            self.prev_tick_t = now
            self.prev_x = x
            self.prev_y = y
            self.seg_start_t = now
            self.last_move_t = now
            self.trail.append((now, x, y))
            return self.current_size()

        dt = max(0.001, min(0.1, now - self.prev_tick_t))
        self.prev_tick_t = now

        dx = x - self.prev_x
        dy = y - self.prev_y
        step_dist = math.hypot(dx, dy)
        step_speed = step_dist / dt
        self.prev_x = x
        self.prev_y = y

        # Reset stroke accumulator after a genuine idle pause.
        if self.last_move_t and (now - self.last_move_t) > 0.25:
            self.seg_dx = 0.0
            self.seg_dy = 0.0
            self.seg_dist = 0.0
            self.seg_start_t = now
            self._clear_opp()

        if step_dist >= 1.0:
            self.last_move_t = now
            self.trail.append((now, x, y))

            if self.seg_dist <= 0.0:
                self.seg_dx = dx
                self.seg_dy = dy
                self.seg_dist = step_dist
                self.seg_start_t = now
                self._clear_opp()
            elif self._is_opposing(dx, dy, step_dist):
                if self.opp_dist <= 0.0:
                    self.opp_start_t = now
                self.opp_dx += dx
                self.opp_dy += dy
                self.opp_dist += step_dist
                opp_mag = math.hypot(self.opp_dx, self.opp_dy)
                if opp_mag >= self.reversal_debounce_px and self._is_opposing(
                    self.opp_dx, self.opp_dy, opp_mag
                ):
                    self._commit_reversal(now)
            else:
                if self.opp_dist > 0.0:
                    # Cancel transient reversal noise and fold back into current stroke.
                    self.seg_dx += self.opp_dx
                    self.seg_dy += self.opp_dy
                    self.seg_dist += self.opp_dist
                    self._clear_opp()
                self.seg_dx += dx
                self.seg_dy += dy
                self.seg_dist += step_dist

        # Prune stale history outside detection window.
        cutoff = now - self.window_s
        while self.trail and self.trail[0][0] < cutoff:
            self.trail.popleft()
        while self.reversals and self.reversals[0] < cutoff:
            self.reversals.popleft()

        if self.active:
            since_shake = now - self.last_shake_t
            if since_shake <= self.stop_delay_s:
                if step_speed >= 220.0:
                    grow_px_per_sec = max(
                        65.0,
                        min(145.0, 55.0 + 0.045 * max(self.recent_speed, step_speed)),
                    )
                    self.size_f = min(
                        float(self.max_size),
                        self.size_f + grow_px_per_sec * dt,
                    )
            else:
                shrink_step = max(130.0, (self.size_f - self.base_size) * 5.2) * dt
                self.size_f = max(float(self.base_size), self.size_f - shrink_step)
                if self.size_f <= self.base_size + 0.5:
                    self.size_f = float(self.base_size)
                    self.active = False
                    self.recent_speed = 0.0
        else:
            self.size_f = float(self.base_size)

        return self.current_size()

    def current_size(self) -> int:
        if not self.active or self.size_f <= self.base_size + 0.5:
            return self.base_size
        return int(round(max(float(self.base_size), min(float(self.max_size), self.size_f))))


def main() -> int:
    parser = argparse.ArgumentParser(description="Shake-to-locate cursor helper")
    parser.add_argument("--theme", default=os.environ.get("XCURSOR_THEME", "default"))
    parser.add_argument("--size", type=int, default=int(os.environ.get("XCURSOR_SIZE", "24") or "24"))
    parser.add_argument("--scaled-size", type=int, default=0, help="Max enlarged size (default: 5x base, min 160, capped at 192)")
    parser.add_argument("--interval", type=float, default=0.016, help="Poll interval in seconds (~60 Hz)")
    parser.add_argument("--window-ms", type=float, default=550.0, help="Reversal window in milliseconds")
    parser.add_argument("--hold-ms", type=float, default=240.0, help="Stop delay before shrinking (ms)")
    parser.add_argument("--min-reversals", type=int, default=3, help="Direction reversals needed to trigger")
    parser.add_argument("--min-stroke-px", type=float, default=24.0, help="Minimum px per shake stroke")
    parser.add_argument("--min-speed", type=float, default=360.0, help="Minimum px/s stroke speed")
    parser.add_argument("--max-seconds", type=float, default=0.0, help="Stop after N seconds (0 = run until signal)")
    args = parser.parse_args()

    client = HyprIpcClient()
    if not client.available():
        print(json.dumps({"ok": False, "error": "Hyprland IPC socket and hyprctl unavailable"}), file=sys.stderr)
        return 1

    base_size = max(8, args.size)
    max_size = max(base_size + 8, args.scaled_size) if args.scaled_size else min(192, max(base_size * 5, 160))
    theme = args.theme or "default"

    detector = ShakeDetector(
        base_size=base_size,
        max_size=max_size,
        window_ms=args.window_ms,
        min_reversals=args.min_reversals,
        min_stroke_px=args.min_stroke_px,
        min_stroke_speed=args.min_speed,
        stop_delay_ms=args.hold_ms,
    )

    signal.signal(signal.SIGTERM, _handle_signal)
    signal.signal(signal.SIGINT, _handle_signal)

    applied_size = base_size
    last_apply_t = 0.0
    last_x = None
    last_y = None
    started = time.monotonic()
    poll_interval = max(0.008, args.interval)

    try:
        while not _stop:
            now = time.monotonic()
            if args.max_seconds > 0 and (now - started) >= args.max_seconds:
                break

            pos = client.cursor_pos()
            if pos is not None:
                last_x, last_y = pos
            if last_x is not None and last_y is not None:
                desired = detector.update(now, last_x, last_y)
                if desired == base_size and applied_size != base_size:
                    client.set_cursor(theme, base_size)
                    applied_size = base_size
                    last_apply_t = now
                elif abs(desired - applied_size) >= 2 and (now - last_apply_t) >= 0.030:
                    client.set_cursor(theme, desired)
                    applied_size = desired
                    last_apply_t = now

            time.sleep(poll_interval)
    finally:
        # Always restore the original cursor size, including on SIGTERM.
        client.set_cursor(theme, base_size)

    print(json.dumps({"ok": True, "theme": theme, "size": base_size, "maxSize": max_size}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
