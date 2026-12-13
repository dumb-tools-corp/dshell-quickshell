import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import ".."

// ChromeOS Material 3 centered app shelf strip embedded directly inside Classic bar.
// Shows pinned + live Hyprland apps with crisp active indicator bar, focus/launch on click,
// new instance on middle-click, and pin/unpin on right-click.
Row {
    id: shelf

    property var parentBar: null
    spacing: 6

    readonly property var desktopList: (DesktopEntries && DesktopEntries.applications && DesktopEntries.applications.values)
        ? DesktopEntries.applications.values
        : []

    function findEntry(idOrClass) {
        const needle = String(idOrClass || "").trim().toLowerCase();
        if (!needle) return null;
        const list = shelf.desktopList;
        for (let i = 0; i < list.length; i++) {
            const e = list[i];
            if (!e) continue;
            const eid = String(e.id || "").toLowerCase();
            const wm = String(e.startupClass || "").toLowerCase();
            const nm = String(e.name || "").toLowerCase();
            if (eid === needle || eid === (needle + ".desktop") || wm === needle || nm === needle) return e;
        }
        for (let i = 0; i < list.length; i++) {
            const e = list[i];
            if (!e) continue;
            const eid = String(e.id || "").toLowerCase();
            const wm = String(e.startupClass || "").toLowerCase();
            if (eid.indexOf(needle) >= 0 || (wm.length > 0 && wm.indexOf(needle) >= 0)) return e;
        }
        return null;
    }

    function normKey(s) {
        return String(s || "").trim().toLowerCase().replace(/\.desktop$/, "");
    }

    function launchApp(app) {
        if (app.entry && Array.isArray(app.entry.command) && app.entry.command.length > 0) {
            const clean = [];
            for (let i = 0; i < app.entry.command.length; i++) {
                const tok = String(app.entry.command[i] || "");
                if (!/^%[fFuUdDnNickvm]$/.test(tok)) clean.push(tok);
            }
            if (clean.length > 0) {
                Quickshell.execDetached(["systemd-run", "--user", "--scope", "--"].concat(clean));
                return;
            }
        }
        const bin = String(app.appId || "").split(".").pop().toLowerCase();
        if (bin.length > 0) Quickshell.execDetached(["systemd-run", "--user", "--scope", "--", bin]);
    }

    function togglePin(appId) {
        const key = normKey(appId);
        if (!key) return;
        const cur = Array.isArray(Config.shelfPinnedApps) ? Config.shelfPinnedApps.slice() : [];
        let idx = -1;
        for (let i = 0; i < cur.length; i++) {
            if (normKey(cur[i]) === key) { idx = i; break; }
        }
        if (idx >= 0) cur.splice(idx, 1);
        else cur.push(appId);
        Config.set("shelfPinnedApps", cur);
    }

    readonly property var shelfItems: {
        const clients = Array.isArray(ShellState.hyprClients) ? ShellState.hyprClients : [];
        const focusedAddr = (Hyprland.activeToplevel && Hyprland.activeToplevel.address)
            ? String(Hyprland.activeToplevel.address).toLowerCase()
            : "";
        const pinned = Array.isArray(Config.shelfPinnedApps) ? Config.shelfPinnedApps : [];
        const byKey = {};
        const order = [];

        for (let i = 0; i < pinned.length; i++) {
            const pid = String(pinned[i] || "").trim();
            const k = normKey(pid);
            if (!k || byKey[k]) continue;
            const entry = findEntry(pid);
            byKey[k] = {
                key: k, appId: pid, entry: entry,
                title: entry ? String(entry.name || pid) : pid,
                iconName: entry ? String(entry.icon || "") : "",
                pinned: true, addresses: [], focused: false
            };
            order.push(k);
        }

        for (let i = 0; i < clients.length; i++) {
            const c = clients[i];
            if (!c || !c.className) continue;
            const cls = String(c.className).trim();
            const k = normKey(cls);
            const addr = String(c.address || "").toLowerCase();
            const isFoc = focusedAddr.length > 0 && (addr === focusedAddr || ("0x" + addr) === focusedAddr || addr === ("0x" + focusedAddr));
            let target = byKey[k];
            if (!target) {
                for (let j = 0; j < order.length; j++) {
                    const ex = byKey[order[j]];
                    if (ex && (ex.key.indexOf(k) >= 0 || k.indexOf(ex.key) >= 0)) { target = ex; break; }
                }
            }
            if (!target) {
                const entry = findEntry(cls);
                target = {
                    key: k, appId: entry ? String(entry.id || cls) : cls, entry: entry,
                    title: entry ? String(entry.name || c.title || cls) : String(c.title || cls),
                    iconName: entry ? String(entry.icon || "") : "",
                    pinned: false, addresses: [], focused: false
                };
                byKey[k] = target;
                order.push(k);
            }
            target.addresses.push(c.address);
            if (isFoc) target.focused = true;
        }

        const out = [];
        for (let i = 0; i < order.length && out.length < 14; i++) out.push(byKey[order[i]]);
        return out;
    }

    Repeater {
        model: shelf.shelfItems
        delegate: Item {
            id: slot
            required property var modelData
            readonly property bool running: modelData.addresses.length > 0
            readonly property bool focused: modelData.focused
            readonly property bool hovered: slotMa.containsMouse

            width: 36
            height: Theme.barHeight

            Rectangle {
                anchors.centerIn: parent
                width: 34
                height: 34
                radius: Theme.isBrutalist ? 0 : 10
                color: slot.hovered
                    ? Theme.alpha(Theme.foreground, 0.12)
                    : (slot.focused ? Theme.alpha(Theme.foreground, 0.08) : "transparent")
                scale: slotMa.pressed ? 0.90 : 1.0
                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                Behavior on scale { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }

                IconImage {
                    id: appIconImg
                    anchors.centerIn: parent
                    width: 24
                    height: 24
                    source: slot.modelData.iconName.length > 0 ? Quickshell.iconPath(slot.modelData.iconName, true) : ""
                    visible: source.toString().length > 0
                }

                M3Icon {
                    anchors.centerIn: parent
                    visible: !appIconImg.visible
                    icon: "apps"
                    size: 18
                    color: Theme.foreground
                }
            }

            // ChromeOS active / running pill underline
            Rectangle {
                visible: slot.running
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 2
                width: slot.focused ? 14 : 5
                height: 3
                radius: Theme.isBrutalist ? 0 : 2
                color: slot.focused ? Theme.primary : Theme.alpha(Theme.foreground, 0.65)
                Behavior on width { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
            }

            MouseArea {
                id: slotMa
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onEntered: if (shelf.parentBar && shelf.parentBar.showTooltip) shelf.parentBar.showTooltip(slot, slot.modelData.title + (slot.modelData.pinned ? "\nRight-click to unpin" : "\nRight-click to pin"))
                onExited: if (shelf.parentBar && shelf.parentBar.hideTooltip) shelf.parentBar.hideTooltip(slot)
                onClicked: (m) => {
                    if (m.button === Qt.RightButton) {
                        shelf.togglePin(slot.modelData.appId);
                    } else if (m.button === Qt.MiddleButton || !slot.running) {
                        shelf.launchApp(slot.modelData);
                    } else {
                        const addr = String(slot.modelData.addresses[0] || "");
                        if (addr.length > 0) {
                            Hyprland.dispatch("hl.dsp.focus({ window = 'address:" + addr + "' })");
                        }
                    }
                }
            }
        }
    }
}
