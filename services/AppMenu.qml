pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Global app-menu service (#10). Tracks the focused Hyprland window via
// ShellState (active address + client list) and lazily fetches menu items
// from scripts/appmenu-daemon.py only when refresh() is called (i.e. when
// the popup opens) — there is deliberately no background polling.
Singleton {
    id: root

    readonly property string _daemonPath: Quickshell.env("HOME") + "/.config/quickshell/scripts/appmenu-daemon.py"

    function _normAddr(a) {
        return String(a || "").toLowerCase().replace(/^0x/, "").trim();
    }

    // ShellState today exposes activeWindowAddress + hyprClients[]; newer
    // builds may also expose activeWindowClass/activeWindowTitle directly.
    // Reading via bracket access keeps this safe on either shape.
    readonly property var _activeClient: {
        const addr = root._normAddr(ShellState.activeWindowAddress);
        const clients = ShellState.hyprClients || [];
        for (let i = 0; i < clients.length; i++) {
            const c = clients[i];
            if (c && root._normAddr(c.address) === addr && addr.length > 0) return c;
        }
        return null;
    }

    readonly property string activeWindowAddress: "0x" + root._normAddr(ShellState.activeWindowAddress)
    readonly property string activeWindowClass: {
        const direct = ShellState["activeWindowClass"];
        if (typeof direct === "string" && direct.length > 0) return direct;
        const c = root._activeClient;
        return c ? String(c.className || c.initialClass || "") : "";
    }
    readonly property string activeWindowTitle: {
        const direct = ShellState["activeWindowTitle"];
        if (typeof direct === "string" && direct.length > 0) return direct;
        const c = root._activeClient;
        return c ? String(c.title || "") : "";
    }
    readonly property int activeWindowWorkspaceId: {
        const c = root._activeClient;
        return c ? Number(c.wsId) || 0 : Number(ShellState.activeWorkspaceId) || 0;
    }

    readonly property string activeAppLabel: {
        let label = root.activeWindowClass;
        if (!label) return "";
        label = label.split("/").pop().split(".").filter((p) => p.length > 0).pop() || label;
        label = label.replace(/[-_]+/g, " ").trim();
        return label.length > 0 ? label.charAt(0).toUpperCase() + label.slice(1) : label;
    }

    property var menus: []
    property var flattenedItems: []
    property bool loading: false
    property string lastError: ""

    function refresh() {
        if (dumpProc.running) return;
        root.loading = true;
        root.lastError = "";
        dumpProc.command = [
            "python3", root._daemonPath, "dump",
            "--class", root.activeWindowClass,
            "--title", root.activeWindowTitle,
            "--addr", root.activeWindowAddress
        ];
        dumpProc.running = true;
    }

    Process {
        id: dumpProc
        command: ["python3", root._daemonPath, "dump"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                try {
                    const data = JSON.parse(String(text || ""));
                    const menus = (data && Array.isArray(data.menus)) ? data.menus : [];
                    const flat = [];
                    for (let i = 0; i < menus.length; i++) {
                        const menu = menus[i] || {};
                        const label = String(menu.label || "Menu");
                        const items = Array.isArray(menu.items) ? menu.items : [];
                        for (let j = 0; j < items.length; j++) {
                            const it = Object.assign({}, items[j]);
                            it.menuId = String(menu.id || "");
                            it.menuLabel = label;
                            flat.push(it);
                        }
                    }
                    root.menus = menus;
                    root.flattenedItems = flat;
                } catch (e) {
                    root.lastError = "Could not parse app menu";
                    root.menus = [];
                    root.flattenedItems = [];
                }
            }
        }
        onExited: (code) => {
            root.loading = false;
            if (code !== 0 && root.menus.length === 0)
                root.lastError = "App menu daemon unavailable";
        }
    }

    function _hyprDispatch(expr) {
        Quickshell.execDetached(["hyprctl", "dispatch", expr]);
    }

    function activateItem(item) {
        if (!item || typeof item !== "object") return;
        const kind = String(item.kind || "");
        const action = String(item.action || item.id || "");
        if (kind === "dbus") {
            root._activateDbusItem(item);
            return;
        }
        const named = root.activeWindowAddress !== "0x";
        const target = named ? " address:" + root.activeWindowAddress : "";
        const wsCount = Math.max(1, Number(Config.workspaceCount) || 5);
        const curWs = Math.max(1, root.activeWindowWorkspaceId || Number(ShellState.activeWorkspaceId) || 1);
        switch (action) {
        case "close_window":
            root._hyprDispatch("closewindow" + target);
            break;
        case "minimize":
            Quickshell.execDetached(["hyprctl", "dispatch", "movetoworkspacesilent", "special:minimized"]);
            break;
        case "toggle_floating":
            root._hyprDispatch("togglefloating" + target);
            break;
        case "toggle_fullscreen":
            root._hyprDispatch("fullscreen 0" + target);
            break;
        case "pin":
            root._hyprDispatch("pin" + target);
            break;
        case "move_next_workspace": {
            const next = curWs >= wsCount ? 1 : curWs + 1;
            Quickshell.execDetached(["hyprctl", "dispatch", "movetoworkspacesilent", String(next)]);
            break;
        }
        case "move_prev_workspace": {
            const prev = curWs <= 1 ? wsCount : curWs - 1;
            Quickshell.execDetached(["hyprctl", "dispatch", "movetoworkspacesilent", String(prev)]);
            break;
        }
        case "copy_title":
            Quickshell.execDetached([
                "sh", "-c", "printf %s \"$1\" | wl-copy 2>/dev/null || printf %s \"$1\" | xclip -selection clipboard 2>/dev/null || true",
                "_", root.activeWindowTitle
            ]);
            Notify.status("Copied window title");
            break;
        case "expose":
            Quickshell.execDetached(["quickshell", "ipc", "call", "overview", "toggle"]);
            break;
        case "center_window":
            root._hyprDispatch("centerwindow" + target);
            break;
        default:
            Notify.status("No action bound for: " + (item.label || action));
            break;
        }
    }

    function _activateDbusItem(item) {
        const bus = String(item.bus_name || "");
        const path = String(item.object_path || "");
        const nodeId = Number(item.node_id);
        if (bus.length === 0 || path.length === 0 || isNaN(nodeId)) {
            Notify.status(String(item.label || "Menu item") + " (DBus activation unavailable)");
            return;
        }
        Quickshell.execDetached([
            "gdbus", "call", "--session",
            "--dest", bus, "--object-path", path,
            "--method", "com.canonical.dbusmenu.Event",
            "(int32 " + Math.round(nodeId) + ", 'clicked', <0>, uint32 0)"
        ]);
    }

    // Focus changed: cached menus belong to the previous window. Drop them;
    // the popup re-fetches lazily on open via refresh().
    Connections {
        target: ShellState
        function onActiveWindowAddressChanged() {
            root.menus = [];
            root.flattenedItems = [];
        }
    }
}
