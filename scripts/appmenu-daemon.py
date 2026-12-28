#!/usr/bin/env python3
"""Global app-menu data provider for the Quickshell bar.

`dump --class <cls> --title <t> --addr <a>` always returns the standard
window actions, and additionally tries to read an exported DBusMenu
(com.canonical.dbusmenu) via Gio when available. Any failure (no gi,
no bus, no exported menu) degrades gracefully to window actions only.

Stdlib only; `gi` is used opportunistically if already installed.
"""
import argparse
import json
import re
import sys

WINDOW_ACTIONS = [
    ("close_window", "Close Window", ""),
    ("minimize", "Minimize", ""),
    ("toggle_floating", "Toggle Floating", ""),
    ("toggle_fullscreen", "Toggle Fullscreen", ""),
    ("pin", "Pin / Unpin", ""),
    ("move_next_workspace", "Move to Next Workspace", ""),
    ("move_prev_workspace", "Move to Previous Workspace", ""),
    ("copy_title", "Copy Window Title", ""),
    ("expose", "App Exposé", ""),
    ("center_window", "Center Window", ""),
]


def slug(name):
    return re.sub(r"[^a-z0-9]", "", str(name or "").lower())


def window_menu():
    return {
        "id": "window",
        "label": "Window",
        "items": [
            {
                "id": action,
                "label": label,
                "shortcut": shortcut,
                "kind": "window",
                "action": action,
            }
            for action, label, shortcut in WINDOW_ACTIONS
        ],
    }


def _flatten_layout(node, bus_name, object_path, out):
    """Recursively flatten a DBusMenu GetLayout variant into menu items."""
    try:
        node_id = node.get_child_value(0).get_int32()
        props_variant = node.get_child_value(1)
        props = {}
        if props_variant is not None and props_variant.n_children() > 0:
            it = props_variant.iterator()
            while True:
                ok, key, val = it.next_entry()
                if not ok:
                    break
                try:
                    props[key] = val.unpack()
                except Exception:
                    props[key] = ""
        children = node.get_child_value(2)
    except Exception:
        return
    label = str(props.get("label", "") or "").strip()
    if label and props.get("visible", True) is not False:
        out.append(
            {
                "id": "dbus:%d" % node_id,
                "label": label,
                "shortcut": str(props.get("shortcut", "") or ""),
                "kind": "dbus",
                "action": "dbusmenu:%d" % node_id,
                "bus_name": bus_name,
                "object_path": object_path,
                "node_id": node_id,
            }
        )
    if children is not None:
        for i in range(children.n_children()):
            _flatten_layout(children.get_child_value(i), bus_name, object_path, out)


def try_dbusmenu(cls):
    """Best-effort DBusMenu read. Returns (items, reason)."""
    try:
        from gi.repository import Gio  # type: ignore
    except Exception:
        return [], "gi-unavailable"

    try:
        # List session bus names and look for one plausibly owned by the app.
        proxy = Gio.DBusProxy.new_for_bus_sync(
            Gio.BusType.SESSION,
            Gio.DBusProxyFlags.NONE,
            None,
            "org.freedesktop.DBus",
            "/org/freedesktop/DBus",
            "org.freedesktop.DBus",
            None,
        )
        names_variant = proxy.call_sync(
            "ListNames", None, Gio.DBusCallFlags.NONE, 1500, None
        )
        names = []
        if names_variant is not None:
            arr = names_variant.get_child_value(0)
            for i in range(arr.n_children()):
                names.append(str(arr.get_child_value(i).get_string()))
    except Exception:
        return [], "bus-unavailable"

    needle = slug(cls)
    candidates = []
    for name in names:
        if not needle:
            break
        tail = name.rsplit(".", 1)[-1]
        if slug(name).endswith(needle) or slug(tail) == needle:
            candidates.append(name)
    if not candidates:
        return [], "no-dbusmenu-service"

    for bus_name in candidates[:3]:
        for object_path in ("/com/canonical/dbusmenu", "/MenuBar", "/menus/appmenu"):
            try:
                menu_proxy = Gio.DBusProxy.new_for_bus_sync(
                    Gio.BusType.SESSION,
                    Gio.DBusProxyFlags.DO_NOT_CONNECT_SIGNALS,
                    None,
                    bus_name,
                    object_path,
                    "com.canonical.dbusmenu",
                    None,
                )
                layout = menu_proxy.call_sync(
                    "GetLayout",
                    Gio.Variant("(ia{sv}ai)", (0, -1, [], [])),
                    Gio.DBusCallFlags.NONE,
                    1500,
                    None,
                )
                if layout is None or layout.n_children() == 0:
                    continue
                root = layout.get_child_value(0)
                items = []
                _flatten_layout(root, bus_name, object_path, items)
                if items:
                    return items, ""
            except Exception:
                continue
    return [], "dbusmenu-unreadable"


def main() -> int:
    parser = argparse.ArgumentParser(description="Quickshell global app-menu provider")
    sub = parser.add_subparsers(dest="command", required=True)
    dump = sub.add_parser("dump", help="Dump menus for the active window")
    dump.add_argument("--class", dest="cls", default="", help="Active window class")
    dump.add_argument("--title", dest="title", default="", help="Active window title")
    dump.add_argument("--addr", dest="addr", default="", help="Active window address")
    args = parser.parse_args()

    cls = str(args.cls or "").strip()
    menus = []
    dbus_items, _reason = try_dbusmenu(cls)
    if dbus_items:
        menus.append({"id": "dbusmenu", "label": "Menu", "items": dbus_items})
    menus.append(window_menu())

    print(json.dumps({"ok": True, "app": cls, "menus": menus, "addr": str(args.addr or "")}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
