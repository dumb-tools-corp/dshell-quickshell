#!/usr/bin/env python3
"""org.freedesktop.ScreenSaver D-Bus bridge + PrepareForSleep audio safety hook.

1. Attempts to own org.freedesktop.ScreenSaver on the session bus
   (/org/freedesktop/ScreenSaver and /ScreenSaver) so browsers, video players,
   and xdg-desktop-portal-gtk can inhibit idle cleanly. If hypridle (or another
   service) already owns that bus name, stays running with SleepAudioGuard active.
2. Bridges active inhibit leases to a logind idle block inhibitor FD rather than
   stopping hypridle.service, so before_sleep_cmd / after_sleep_cmd always fire.
   Automatically releases cookies if an inhibiting client disconnects or crashes.
3. Holds a systemd-logind delay inhibitor on sleep so that before suspend
   (lid close, idle sleep, or power menu) all MPRIS players are paused and
   PipeWire sinks are suspended briefly, preventing Intel SOF/cAVS audio buffer
   screeching on resume.
"""

import os
import signal
import subprocess
import sys
import time
from typing import Dict, List, Optional, Tuple

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

BUS_NAME = "org.freedesktop.ScreenSaver"
IFACE_NAME = "org.freedesktop.ScreenSaver"
RUNTIME_DIR = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
CAFFEINE_FLAG = os.path.join(RUNTIME_DIR, "dshell_caffeine_on")
LEGACY_CAFFEINE_FLAG = "/tmp/caffeine_on"
INHIBIT_STATE_FILE = os.path.join(RUNTIME_DIR, "dshell_screensaver_inhibit")
PRE_SLEEP_CMD_TIMEOUT = 0.8
PRE_SLEEP_DBUS_TIMEOUT = 0.5
PRE_SLEEP_MAX_BUDGET = 2.5


def _cleanup_legacy_caffeine_flag() -> None:
    try:
        if os.path.exists(LEGACY_CAFFEINE_FLAG):
            os.remove(LEGACY_CAFFEINE_FLAG)
    except OSError:
        pass


def _run_quiet(cmd: List[str], timeout: float = PRE_SLEEP_CMD_TIMEOUT) -> Optional[str]:
    try:
        res = subprocess.run(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=timeout,
            check=False,
        )
        return res.stdout
    except Exception:
        return None


def _pause_all_mpris(session_bus: dbus.SessionBus, deadline: float) -> None:
    try:
        bus_obj = session_bus.get_object("org.freedesktop.DBus", "/org/freedesktop/DBus")
        names = dbus.Interface(bus_obj, "org.freedesktop.DBus").ListNames(
            timeout=PRE_SLEEP_DBUS_TIMEOUT
        )
        for name in names:
            if time.monotonic() >= deadline:
                break
            if not str(name).startswith("org.mpris.MediaPlayer2."):
                continue
            try:
                remaining = max(0.1, min(PRE_SLEEP_DBUS_TIMEOUT, deadline - time.monotonic()))
                player = session_bus.get_object(name, "/org/mpris/MediaPlayer2")
                iface = dbus.Interface(player, "org.mpris.MediaPlayer2.Player")
                iface.Pause(timeout=remaining)
            except Exception:
                pass
    except Exception:
        pass


def _suspend_all_sinks(suspend: bool, deadline: Optional[float] = None) -> List[str]:
    cmd_timeout = PRE_SLEEP_CMD_TIMEOUT
    if deadline is not None:
        rem = deadline - time.monotonic()
        if rem <= 0.1:
            return []
        cmd_timeout = min(cmd_timeout, rem)

    out = _run_quiet(["pactl", "list", "short", "sinks"], timeout=cmd_timeout)
    if not out:
        return []
    flag = "1" if suspend else "0"
    touched: List[str] = []
    for line in out.splitlines():
        if deadline is not None:
            rem = deadline - time.monotonic()
            if rem <= 0.1:
                break
            per_cmd_timeout = min(PRE_SLEEP_CMD_TIMEOUT, rem)
        else:
            per_cmd_timeout = PRE_SLEEP_CMD_TIMEOUT
        parts = line.split()
        if not parts:
            continue
        sink_id = parts[0]
        _run_quiet(["pactl", "suspend-sink", sink_id, flag], timeout=per_cmd_timeout)
        touched.append(sink_id)
    return touched


def _resolve_session_path(system_bus: dbus.SystemBus) -> Optional[str]:
    try:
        mgr_obj = system_bus.get_object("org.freedesktop.login1", "/org/freedesktop/login1")
        mgr = dbus.Interface(mgr_obj, "org.freedesktop.login1.Manager")
        session_id = os.environ.get("XDG_SESSION_ID", "").strip()
        if session_id:
            try:
                return str(mgr.GetSession(session_id, timeout=1.0))
            except Exception:
                pass
        return str(mgr.GetSessionByPID(dbus.UInt32(os.getpid()), timeout=1.0))
    except Exception:
        return None


class ScreenSaverBridge(dbus.service.Object):
    SUPPORTS_MULTIPLE_OBJECT_PATHS = True

    def __init__(self, session_bus: dbus.SessionBus, system_bus: Optional[dbus.SystemBus] = None):
        self._bus = session_bus
        self._system_bus = system_bus
        self._bus_name = dbus.service.BusName(BUS_NAME, bus=session_bus, do_not_queue=True)
        super().__init__(session_bus, "/org/freedesktop/ScreenSaver")
        # Also expose at /ScreenSaver for legacy KDE/portal callers
        self.add_to_connection(session_bus, "/ScreenSaver")

        self._next_cookie = 1
        # cookie -> (sender, app, reason)
        self._inhibits: Dict[int, Tuple[str, str, str]] = {}
        self._idle_lock_fd: Optional[int] = None
        self._active_since: Optional[float] = None
        self._login_mgr = None

        session_bus.add_signal_receiver(
            self._on_name_owner_changed,
            signal_name="NameOwnerChanged",
            dbus_interface="org.freedesktop.DBus",
            bus_name="org.freedesktop.DBus",
        )

        self._init_logind_hooks()

    def _init_logind_hooks(self) -> None:
        try:
            if self._system_bus is None:
                self._system_bus = dbus.SystemBus()
            obj = self._system_bus.get_object("org.freedesktop.login1", "/org/freedesktop/login1")
            self._login_mgr = dbus.Interface(obj, "org.freedesktop.login1.Manager")

            session_path = _resolve_session_path(self._system_bus)
            match_kwargs = {
                "dbus_interface": "org.freedesktop.login1.Session",
                "bus_name": "org.freedesktop.login1",
            }
            if session_path:
                match_kwargs["path"] = session_path

            self._system_bus.add_signal_receiver(
                self._on_session_unlock,
                signal_name="Unlock",
                **match_kwargs,
            )
            self._system_bus.add_signal_receiver(
                self._on_session_lock,
                signal_name="Lock",
                **match_kwargs,
            )
        except Exception as exc:
            print(f"screensaver_bridge: logind session hooks unavailable: {exc}", file=sys.stderr, flush=True)

    def _on_session_lock(self) -> None:
        if self._active_since is None:
            self._active_since = time.monotonic()
            self.ActiveChanged(dbus.Boolean(True))

    def _on_session_unlock(self) -> None:
        if self._active_since is not None:
            self._active_since = None
            self.ActiveChanged(dbus.Boolean(False))

    def _acquire_idle_lock(self, reason: str) -> None:
        if self._login_mgr is None or self._idle_lock_fd is not None:
            return
        try:
            unix_fd = self._login_mgr.Inhibit(
                "idle",
                "dshell-screensaver",
                reason or "Application idle inhibit active",
                "block",
                timeout=1.0,
            )
            self._idle_lock_fd = unix_fd.take()
        except Exception as exc:
            print(f"screensaver_bridge: failed to acquire logind idle lock: {exc}", file=sys.stderr, flush=True)

    def _release_idle_lock(self) -> None:
        if self._idle_lock_fd is not None:
            try:
                os.close(self._idle_lock_fd)
            except OSError:
                pass
            self._idle_lock_fd = None

    def _sync_inhibit_state(self) -> None:
        want_inhibit = len(self._inhibits) > 0
        if want_inhibit:
            lines = [f"{app}: {reason}" for _, app, reason in self._inhibits.values()]
            try:
                with open(INHIBIT_STATE_FILE, "w", encoding="utf-8") as f:
                    f.write("\n".join(lines) + "\n")
            except OSError:
                pass
            self._acquire_idle_lock("; ".join(lines[:3]))
        else:
            try:
                if os.path.exists(INHIBIT_STATE_FILE):
                    os.remove(INHIBIT_STATE_FILE)
            except OSError:
                pass
            self._release_idle_lock()

    def _on_name_owner_changed(self, name: str, old_owner: str, new_owner: str) -> None:
        if not old_owner or new_owner:
            return
        stale = [c for c, (sender, _, _) in self._inhibits.items() if sender == old_owner]
        if stale:
            for c in stale:
                self._inhibits.pop(c, None)
            self._sync_inhibit_state()

    @dbus.service.signal(IFACE_NAME, signature="b")
    def ActiveChanged(self, active: bool) -> None:
        pass

    @dbus.service.method(IFACE_NAME, in_signature="ss", out_signature="u", sender_keyword="sender")
    def Inhibit(self, application_name: str, reason_for_inhibit: str, sender: str = "") -> dbus.UInt32:
        cookie = self._next_cookie
        self._next_cookie += 1
        if self._next_cookie >= 0x7FFFFFFF:
            self._next_cookie = 1
        app = str(application_name or "unknown").strip() or "unknown"
        reason = str(reason_for_inhibit or "inhibit").strip() or "inhibit"
        self._inhibits[cookie] = (str(sender), app, reason)
        self._sync_inhibit_state()
        return dbus.UInt32(cookie)

    @dbus.service.method(IFACE_NAME, in_signature="u", out_signature="", sender_keyword="sender")
    def UnInhibit(self, cookie: int, sender: str = "") -> None:
        key = int(cookie)
        entry = self._inhibits.get(key)
        if entry is None:
            return
        owner = entry[0]
        if owner and str(sender) and owner != str(sender):
            return
        self._inhibits.pop(key, None)
        self._sync_inhibit_state()

    @dbus.service.method(IFACE_NAME, in_signature="", out_signature="b")
    def GetActive(self) -> dbus.Boolean:
        return dbus.Boolean(self._active_since is not None)

    @dbus.service.method(IFACE_NAME, in_signature="", out_signature="u")
    def GetActiveTime(self) -> dbus.UInt32:
        if self._active_since is None:
            return dbus.UInt32(0)
        return dbus.UInt32(max(0, int(time.monotonic() - self._active_since)))

    @dbus.service.method(IFACE_NAME, in_signature="b", out_signature="b")
    def SetActive(self, active: bool) -> dbus.Boolean:
        if bool(active):
            self.Lock()
            return dbus.Boolean(True)
        if self._active_since is not None:
            self._active_since = None
            self.ActiveChanged(dbus.Boolean(False))
        return dbus.Boolean(False)

    @dbus.service.method(IFACE_NAME, in_signature="", out_signature="")
    def Lock(self) -> None:
        was_active = self._active_since is not None
        self._active_since = time.monotonic()
        if not was_active:
            self.ActiveChanged(dbus.Boolean(True))
        _run_quiet(["loginctl", "lock-session"], timeout=1.0)

    @dbus.service.method(IFACE_NAME, in_signature="", out_signature="")
    def SimulateUserActivity(self) -> None:
        if self._active_since is not None:
            self._active_since = None
            self.ActiveChanged(dbus.Boolean(False))

    @dbus.service.method(IFACE_NAME, in_signature="", out_signature="a(ss)")
    def GetInhibitors(self) -> List[Tuple[str, str]]:
        return [(app, reason) for _, app, reason in self._inhibits.values()]

    def cleanup(self) -> None:
        self._inhibits.clear()
        self._sync_inhibit_state()


class SleepAudioGuard:
    """Holds a logind delay lock to pause MPRIS + drain PipeWire sinks before suspend."""

    def __init__(self, session_bus: dbus.SessionBus, system_bus: Optional[dbus.SystemBus] = None):
        self._session_bus = session_bus
        self._lock_fd: Optional[int] = None
        self._suspended_sinks: List[str] = []
        self._system_bus: Optional[dbus.SystemBus] = system_bus
        self._login_mgr = None

        try:
            if self._system_bus is None:
                self._system_bus = dbus.SystemBus()
            obj = self._system_bus.get_object("org.freedesktop.login1", "/org/freedesktop/login1")
            self._login_mgr = dbus.Interface(obj, "org.freedesktop.login1.Manager")
            self._system_bus.add_signal_receiver(
                self._on_prepare_for_sleep,
                signal_name="PrepareForSleep",
                dbus_interface="org.freedesktop.login1.Manager",
                bus_name="org.freedesktop.login1",
            )
            self._acquire_delay_lock()
        except Exception as exc:
            print(f"screensaver_bridge: login1 sleep guard unavailable: {exc}", file=sys.stderr, flush=True)

    def _acquire_delay_lock(self) -> None:
        if self._login_mgr is None or self._lock_fd is not None:
            return
        try:
            unix_fd = self._login_mgr.Inhibit(
                "sleep",
                "dshell-screensaver",
                "Pause media and drain audio sinks before suspend",
                "delay",
                timeout=1.0,
            )
            self._lock_fd = unix_fd.take()
        except Exception as exc:
            print(f"screensaver_bridge: failed to acquire sleep delay lock: {exc}", file=sys.stderr, flush=True)

    def _release_delay_lock(self) -> None:
        if self._lock_fd is not None:
            try:
                os.close(self._lock_fd)
            except OSError:
                pass
            self._lock_fd = None

    def _on_prepare_for_sleep(self, going_to_sleep: bool) -> None:
        if bool(going_to_sleep):
            deadline = time.monotonic() + PRE_SLEEP_MAX_BUDGET
            try:
                _pause_all_mpris(self._session_bus, deadline)
                self._suspended_sinks = _suspend_all_sinks(True, deadline)
                # Brief drain window for Intel SOF / HDA DMA buffers, bounded strictly within deadline
                remaining = deadline - time.monotonic()
                if self._suspended_sinks and remaining > 0.05:
                    time.sleep(min(0.15, remaining))
            finally:
                self._release_delay_lock()
        else:
            def _resume_audio() -> bool:
                if self._suspended_sinks:
                    for sink_id in self._suspended_sinks:
                        _run_quiet(["pactl", "suspend-sink", sink_id, "0"], timeout=PRE_SLEEP_CMD_TIMEOUT)
                    self._suspended_sinks = []
                else:
                    _suspend_all_sinks(False)
                self._acquire_delay_lock()
                return False

            GLib.timeout_add(300, _resume_audio)

    def cleanup(self) -> None:
        self._release_delay_lock()


def main() -> int:
    _cleanup_legacy_caffeine_flag()

    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    session_bus = dbus.SessionBus()
    try:
        system_bus: Optional[dbus.SystemBus] = dbus.SystemBus()
    except Exception:
        system_bus = None

    bridge: Optional[ScreenSaverBridge] = None
    try:
        bridge = ScreenSaverBridge(session_bus, system_bus)
    except dbus.exceptions.NameExistsException:
        print(
            "screensaver_bridge: org.freedesktop.ScreenSaver already owned; "
            "keeping SleepAudioGuard active",
            file=sys.stderr,
            flush=True,
        )

    sleep_guard = SleepAudioGuard(session_bus, system_bus)
    loop = GLib.MainLoop()

    def _shutdown(*_args) -> bool:
        if bridge is not None:
            bridge.cleanup()
        sleep_guard.cleanup()
        loop.quit()
        return False

    try:
        from gi.repository import GLibUnix
        GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, _shutdown)
        GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, _shutdown)
    except Exception:
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, _shutdown)
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, _shutdown)

    try:
        loop.run()
    finally:
        if bridge is not None:
            bridge.cleanup()
        sleep_guard.cleanup()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
