#!/usr/bin/env python3
"""BlueZ D-Bus Pairing Agent (org.bluez.Agent1) with JSON stdio bridge for Quickshell.

Registers at /org/dshell/BluetoothAgent with KeyboardDisplay capability and requests
default agent status via org.bluez.AgentManager1.

Stdout emits one flushed JSON object per line for pairing events:
  {"type":"confirm_passkey","id":N,"device":"...","address":"...","passkey":"123456"}
  {"type":"request_pin","id":N,"device":"...","address":"..."}
  {"type":"request_passkey","id":N,"device":"...","address":"..."}
  {"type":"display_passkey","id":N,"device":"...","address":"...","passkey":"123456","entered":0}
  {"type":"authorize","id":N,"device":"...","address":"...","uuid":"..."}
  {"type":"cancel","id":N}

Stdin accepts one JSON object per line:
  {"id":N,"accept":true,"value":"..."}
"""

import json
import os
import re
import signal
import sys

try:
    import dbus
    import dbus.mainloop.glib
    import dbus.service
    from gi.repository import GLib
except ImportError as exc:
    sys.stderr.write(f"bluez_agent: missing dependency ({exc}); install python-dbus and python-gobject\n")
    sys.stderr.flush()
    raise SystemExit(1)

AGENT_INTERFACE = "org.bluez.Agent1"
AGENT_MANAGER_INTERFACE = "org.bluez.AgentManager1"
DEVICE_INTERFACE = "org.bluez.Device1"
PROPS_INTERFACE = "org.freedesktop.DBus.Properties"
BLUEZ_SERVICE = "org.bluez"
AGENT_PATH = "/org/dshell/BluetoothAgent"
CAPABILITY = "KeyboardDisplay"
REQUEST_TIMEOUT_SECONDS = 60


class Rejected(dbus.DBusException):
    _dbus_error_name = "org.bluez.Error.Rejected"


class Canceled(dbus.DBusException):
    _dbus_error_name = "org.bluez.Error.Canceled"


def emit(payload: dict) -> None:
    try:
        sys.stdout.write(json.dumps(payload, separators=(",", ":")) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        pass


def fallback_address_from_path(device_path: str) -> str:
    m = re.search(r"dev_([0-9A-Fa-f_]{17})$", str(device_path))
    if m:
        return m.group(1).replace("_", ":").upper()
    return ""


def resolve_device_info(bus: dbus.SystemBus, device_path: str) -> tuple[str, str]:
    addr = fallback_address_from_path(device_path)
    name = ""
    try:
        obj = bus.get_object(BLUEZ_SERVICE, device_path)
        props = dbus.Interface(obj, PROPS_INTERFACE)
        dev_props = props.GetAll(DEVICE_INTERFACE)
        if "Address" in dev_props and str(dev_props["Address"]):
            addr = str(dev_props["Address"])
        alias = str(dev_props.get("Alias", "") or "").strip()
        dev_name = str(dev_props.get("Name", "") or "").strip()
        name = dev_name or alias
    except Exception:
        pass
    if not name:
        name = addr or "Bluetooth Device"
    return name, addr


class QuickshellBluetoothAgent(dbus.service.Object):
    def __init__(self, bus: dbus.SystemBus, path: str, mainloop: GLib.MainLoop):
        super().__init__(bus, path)
        self._bus = bus
        self._mainloop = mainloop
        self._next_id = 1
        self._pending: dict[int, dict] = {}
        self._display_requests: dict[int, str] = {}
        self._device_display_id: dict[str, int] = {}

    def _alloc_id(self) -> int:
        req_id = self._next_id
        self._next_id += 1
        return req_id

    def _add_pending(self, kind: str, reply_cb, error_cb, device_path: str) -> int:
        req_id = self._alloc_id()
        timeout_id = GLib.timeout_add_seconds(
            REQUEST_TIMEOUT_SECONDS, self._on_timeout, req_id
        )
        self._pending[req_id] = {
            "kind": kind,
            "reply_cb": reply_cb,
            "error_cb": error_cb,
            "timeout_id": timeout_id,
            "device_path": str(device_path),
        }
        return req_id

    def _on_timeout(self, req_id: int) -> bool:
        entry = self._pending.pop(req_id, None)
        if entry is not None:
            try:
                entry["error_cb"](Canceled("Pairing request timed out"))
            except Exception:
                pass
            emit({"type": "cancel", "id": req_id})
        return False

    def _cancel_all(self, reason: str, notify_ui: bool = True) -> None:
        ids = list(self._pending.keys())
        for req_id in ids:
            entry = self._pending.pop(req_id, None)
            if entry is None:
                continue
            try:
                GLib.source_remove(entry["timeout_id"])
            except Exception:
                pass
            try:
                entry["error_cb"](Canceled(reason))
            except Exception:
                pass
            if notify_ui:
                emit({"type": "cancel", "id": req_id})

        disp_ids = list(self._display_requests.keys())
        self._display_requests.clear()
        self._device_display_id.clear()
        if notify_ui:
            for req_id in disp_ids:
                emit({"type": "cancel", "id": req_id})
            if not ids and not disp_ids:
                emit({"type": "cancel", "id": 0})

    def handle_response(self, msg: dict) -> None:
        try:
            req_id = int(msg.get("id", 0))
        except (TypeError, ValueError):
            return
        accept = bool(msg.get("accept", False))
        value = msg.get("value", "")

        if req_id in self._display_requests:
            dev_path = self._display_requests.pop(req_id)
            if self._device_display_id.get(dev_path) == req_id:
                self._device_display_id.pop(dev_path, None)
            if not accept:
                try:
                    obj = self._bus.get_object(BLUEZ_SERVICE, dev_path)
                    dev = dbus.Interface(obj, DEVICE_INTERFACE)
                    dev.CancelPairing()
                except Exception:
                    pass
            return

        entry = self._pending.pop(req_id, None)
        if entry is None:
            return
        try:
            GLib.source_remove(entry["timeout_id"])
        except Exception:
            pass

        kind = entry["kind"]
        reply_cb = entry["reply_cb"]
        error_cb = entry["error_cb"]

        if not accept:
            error_cb(Rejected("Pairing rejected by user"))
            return

        if kind in ("confirm_passkey", "authorize"):
            reply_cb()
        elif kind == "request_pin":
            pin = str(value or "").strip()
            if not pin:
                error_cb(Rejected("Empty PIN"))
                return
            reply_cb(dbus.String(pin))
        elif kind == "request_passkey":
            raw = str(value or "").strip()
            if not raw.isdigit():
                error_cb(Rejected("Passkey must be numeric"))
                return
            num = int(raw)
            if num < 0 or num > 999999:
                error_cb(Rejected("Passkey out of range"))
                return
            reply_cb(dbus.UInt32(num))
        else:
            error_cb(Rejected("Unsupported request type"))

    @dbus.service.method(AGENT_INTERFACE, in_signature="", out_signature="")
    def Release(self):
        self._cancel_all("Agent released", notify_ui=True)
        self._mainloop.quit()

    @dbus.service.method(
        AGENT_INTERFACE,
        in_signature="o",
        out_signature="s",
        async_callbacks=("reply_cb", "error_cb"),
    )
    def RequestPinCode(self, device, reply_cb, error_cb):
        name, addr = resolve_device_info(self._bus, device)
        req_id = self._add_pending("request_pin", reply_cb, error_cb, device)
        emit({
            "type": "request_pin",
            "id": req_id,
            "device": name,
            "address": addr,
        })

    @dbus.service.method(AGENT_INTERFACE, in_signature="os", out_signature="")
    def DisplayPinCode(self, device, pincode):
        name, addr = resolve_device_info(self._bus, device)
        dev_key = str(device)
        req_id = self._device_display_id.get(dev_key)
        if req_id is None:
            req_id = self._alloc_id()
            self._device_display_id[dev_key] = req_id
        self._display_requests[req_id] = dev_key
        emit({
            "type": "display_passkey",
            "id": req_id,
            "device": name,
            "address": addr,
            "passkey": str(pincode),
            "entered": 0,
        })

    @dbus.service.method(
        AGENT_INTERFACE,
        in_signature="o",
        out_signature="u",
        async_callbacks=("reply_cb", "error_cb"),
    )
    def RequestPasskey(self, device, reply_cb, error_cb):
        name, addr = resolve_device_info(self._bus, device)
        req_id = self._add_pending("request_passkey", reply_cb, error_cb, device)
        emit({
            "type": "request_passkey",
            "id": req_id,
            "device": name,
            "address": addr,
        })

    @dbus.service.method(AGENT_INTERFACE, in_signature="ouq", out_signature="")
    def DisplayPasskey(self, device, passkey, entered):
        name, addr = resolve_device_info(self._bus, device)
        dev_key = str(device)
        req_id = self._device_display_id.get(dev_key)
        if req_id is None:
            req_id = self._alloc_id()
            self._device_display_id[dev_key] = req_id
        self._display_requests[req_id] = dev_key
        emit({
            "type": "display_passkey",
            "id": req_id,
            "device": name,
            "address": addr,
            "passkey": f"{int(passkey):06d}",
            "entered": int(entered),
        })

    @dbus.service.method(
        AGENT_INTERFACE,
        in_signature="ou",
        out_signature="",
        async_callbacks=("reply_cb", "error_cb"),
    )
    def RequestConfirmation(self, device, passkey, reply_cb, error_cb):
        name, addr = resolve_device_info(self._bus, device)
        req_id = self._add_pending("confirm_passkey", reply_cb, error_cb, device)
        emit({
            "type": "confirm_passkey",
            "id": req_id,
            "device": name,
            "address": addr,
            "passkey": f"{int(passkey):06d}",
        })

    @dbus.service.method(
        AGENT_INTERFACE,
        in_signature="o",
        out_signature="",
        async_callbacks=("reply_cb", "error_cb"),
    )
    def RequestAuthorization(self, device, reply_cb, error_cb):
        name, addr = resolve_device_info(self._bus, device)
        req_id = self._add_pending("authorize", reply_cb, error_cb, device)
        emit({
            "type": "authorize",
            "id": req_id,
            "device": name,
            "address": addr,
            "uuid": "",
        })

    @dbus.service.method(
        AGENT_INTERFACE,
        in_signature="os",
        out_signature="",
        async_callbacks=("reply_cb", "error_cb"),
    )
    def AuthorizeService(self, device, uuid, reply_cb, error_cb):
        name, addr = resolve_device_info(self._bus, device)
        req_id = self._add_pending("authorize", reply_cb, error_cb, device)
        emit({
            "type": "authorize",
            "id": req_id,
            "device": name,
            "address": addr,
            "uuid": str(uuid),
        })

    @dbus.service.method(AGENT_INTERFACE, in_signature="", out_signature="")
    def Cancel(self):
        self._cancel_all("Canceled by BlueZ", notify_ui=True)


def main() -> int:
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    mainloop = GLib.MainLoop()

    try:
        bus = dbus.SystemBus()
    except Exception as exc:
        sys.stderr.write(f"bluez_agent: failed to connect to system D-Bus: {exc}\n")
        sys.stderr.flush()
        return 1

    agent = QuickshellBluetoothAgent(bus, AGENT_PATH, mainloop)
    state = {"manager": None, "registered": False, "reregister_timer": 0}

    def register_agent() -> bool:
        state["reregister_timer"] = 0
        try:
            obj = bus.get_object(BLUEZ_SERVICE, "/org/bluez")
            mgr = dbus.Interface(obj, AGENT_MANAGER_INTERFACE)
            try:
                mgr.RegisterAgent(AGENT_PATH, CAPABILITY)
            except dbus.DBusException as exc:
                if exc.get_dbus_name() != "org.bluez.Error.AlreadyExists":
                    raise
            state["manager"] = mgr
            state["registered"] = True
            try:
                mgr.RequestDefaultAgent(AGENT_PATH)
            except Exception as exc:
                sys.stderr.write(f"bluez_agent: RequestDefaultAgent warning: {exc}\n")
                sys.stderr.flush()
            return False
        except Exception as exc:
            state["manager"] = None
            state["registered"] = False
            sys.stderr.write(f"bluez_agent: failed to register agent: {exc}\n")
            sys.stderr.flush()
            return False

    def on_name_owner_changed(name: str, old_owner: str, new_owner: str) -> None:
        if str(name) != BLUEZ_SERVICE:
            return
        if not str(new_owner):
            state["registered"] = False
            state["manager"] = None
            agent._cancel_all("Bluetooth daemon stopped", notify_ui=True)
            return
        if state["reregister_timer"]:
            try:
                GLib.source_remove(state["reregister_timer"])
            except Exception:
                pass
        state["reregister_timer"] = GLib.timeout_add(300, register_agent)

    bus.add_signal_receiver(
        on_name_owner_changed,
        signal_name="NameOwnerChanged",
        dbus_interface="org.freedesktop.DBus",
        arg0=BLUEZ_SERVICE,
    )

    register_agent()

    shutting_down = {"flag": False}

    def shutdown(*_args) -> bool:
        if shutting_down["flag"]:
            return False
        shutting_down["flag"] = True
        if state["reregister_timer"]:
            try:
                GLib.source_remove(state["reregister_timer"])
            except Exception:
                pass
            state["reregister_timer"] = 0
        agent._cancel_all("Agent shutting down", notify_ui=False)
        if state["registered"] and state["manager"] is not None:
            try:
                state["manager"].UnregisterAgent(AGENT_PATH)
            except Exception:
                pass
        if mainloop.is_running():
            mainloop.quit()
        return False

    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, shutdown)
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, shutdown)

    stdin_fd = sys.stdin.fileno()
    try:
        os.set_blocking(stdin_fd, False)
    except OSError:
        pass
    stdin_buf = bytearray()

    def on_stdin(_fd: int, condition: GLib.IOCondition) -> bool:
        if condition & GLib.IO_IN:
            try:
                chunk = os.read(stdin_fd, 4096)
            except BlockingIOError:
                return True
            except OSError:
                shutdown()
                return False

            if not chunk:
                shutdown()
                return False

            stdin_buf.extend(chunk)
            while True:
                nl = stdin_buf.find(b"\n")
                if nl < 0:
                    break
                raw_line = bytes(stdin_buf[:nl]).decode("utf-8", errors="replace").strip()
                del stdin_buf[: nl + 1]
                if not raw_line:
                    continue
                try:
                    msg = json.loads(raw_line)
                    if isinstance(msg, dict):
                        agent.handle_response(msg)
                except Exception as exc:
                    sys.stderr.write(f"bluez_agent: invalid stdin JSON: {exc}\n")
                    sys.stderr.flush()

        if condition & (GLib.IO_HUP | GLib.IO_ERR):
            shutdown()
            return False
        return True

    GLib.io_add_watch(
        stdin_fd,
        GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR,
        on_stdin,
    )

    try:
        mainloop.run()
    finally:
        shutdown()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
