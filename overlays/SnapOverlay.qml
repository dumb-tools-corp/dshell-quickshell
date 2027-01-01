import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."

// Windows 11-style Snap Layouts, Directional Split Preview, and Snap Assist overlay
// for Hyprland's `lua:floating` workspace mode.
//
// IPC:
//   quickshell ipc call snap update <json>
//   quickshell ipc call snap assist <json>
//   quickshell ipc call snap hide
Scope {
    id: root

    // "hidden" | "preview" | "assist"
    property string mode: "hidden"
    property string monitorName: ""

    // Preview state (coordinates are monitor-local logical pixels)
    property bool hasPreview: false
    property real px: 0
    property real py: 0
    property real pw: 0
    property real ph: 0
    property string zoneLabel: ""
    property string zoneSublabel: ""
    property string zoneIcon: "grid-2x2"
    property int autoCommitMs: 0
    property int zoneRevision: 0
    property string _lastZoneSig: ""

    // Complementary split outline (shows the other half of a 2-way split visually)
    property bool hasComp: false
    property real cx: 0
    property real cy: 0
    property real cw: 0
    property real ch: 0

    // Top Snap Layouts Bar state
    property bool showTopBar: false
    property real topBarX: 0
    property real topBarY: 8
    property int hoverLayout: -1
    property int hoverSlot: -1

    // Snap Assist companion window picker state
    property real ax: 0
    property real ay: 0
    property real aw: 0
    property real ah: 0
    // Global screen coords passed back to Hyprland when snapping a chosen window
    property real assistGlobalX: 0
    property real assistGlobalY: 0
    property real assistGlobalW: 0
    property real assistGlobalH: 0
    property var assistWindows: []
    property int assistIndex: 0

    // Exact 6 Windows 11-style layout templates (must stay in sync with floating_layout.lua)
    readonly property var snapLayouts: [
        {
            name: "50 / 50",
            slots: [
                { rx: 0.0,   ry: 0.0, rw: 0.5,   rh: 1.0 },
                { rx: 0.5,   ry: 0.0, rw: 0.5,   rh: 1.0 }
            ]
        },
        {
            name: "67 / 33",
            slots: [
                { rx: 0.0,   ry: 0.0, rw: 0.667, rh: 1.0 },
                { rx: 0.667, ry: 0.0, rw: 0.333, rh: 1.0 }
            ]
        },
        {
            name: "50 / 25+25",
            slots: [
                { rx: 0.0,   ry: 0.0, rw: 0.5,   rh: 1.0 },
                { rx: 0.5,   ry: 0.0, rw: 0.5,   rh: 0.5 },
                { rx: 0.5,   ry: 0.5, rw: 0.5,   rh: 0.5 }
            ]
        },
        {
            name: "3 Cols",
            slots: [
                { rx: 0.0,   ry: 0.0, rw: 0.333, rh: 1.0 },
                { rx: 0.333, ry: 0.0, rw: 0.334, rh: 1.0 },
                { rx: 0.667, ry: 0.0, rw: 0.333, rh: 1.0 }
            ]
        },
        {
            name: "2×2 Grid",
            slots: [
                { rx: 0.0,   ry: 0.0, rw: 0.5,   rh: 0.5 },
                { rx: 0.5,   ry: 0.0, rw: 0.5,   rh: 0.5 },
                { rx: 0.0,   ry: 0.5, rw: 0.5,   rh: 0.5 },
                { rx: 0.5,   ry: 0.5, rw: 0.5,   rh: 0.5 }
            ]
        },
        {
            name: "Top / Bot",
            slots: [
                { rx: 0.0,   ry: 0.0, rw: 1.0,   rh: 0.5 },
                { rx: 0.0,   ry: 0.5, rw: 1.0,   rh: 0.5 }
            ]
        }
    ]

    Timer {
        id: assistTimeout
        interval: 9000
        repeat: false
        onTriggered: {
            if (root.mode === "assist") root.hideAll();
        }
    }

    function hideAll() {
        assistTimeout.stop();
        root.mode = "hidden";
        root.hasPreview = false;
        root.hasComp = false;
        root.showTopBar = false;
        root.hoverLayout = -1;
        root.hoverSlot = -1;
        root.assistWindows = [];
    }

    function applyPreviewPayload(rawJson) {
        try {
            const d = JSON.parse(String(rawJson || "{}"));
            if (!d || d.active === false) {
                hideAll();
                return;
            }
            assistTimeout.stop();
            root.monitorName = String(d.mon || "");
            root.showTopBar = !!d.topBar;
            root.topBarX = Number(d.tbx) || 0;
            root.topBarY = Number(d.tby) || 8;
            root.hoverLayout = (d.hl !== undefined && d.hl !== null) ? Math.round(Number(d.hl)) : -1;
            root.hoverSlot = (d.hs !== undefined && d.hs !== null) ? Math.round(Number(d.hs)) : -1;

            if (d.box && Number(d.box.w) > 0 && Number(d.box.h) > 0) {
                root.px = Number(d.box.x) || 0;
                root.py = Number(d.box.y) || 0;
                root.pw = Number(d.box.w) || 0;
                root.ph = Number(d.box.h) || 0;
                root.hasPreview = true;
            } else {
                root.hasPreview = false;
            }

            if (d.comp && Number(d.comp.w) > 0 && Number(d.comp.h) > 0) {
                root.cx = Number(d.comp.x) || 0;
                root.cy = Number(d.comp.y) || 0;
                root.cw = Number(d.comp.w) || 0;
                root.ch = Number(d.comp.h) || 0;
                root.hasComp = true;
            } else {
                root.hasComp = false;
            }

            root.zoneLabel = String(d.label || "");
            root.zoneSublabel = String(d.sublabel || "");
            root.zoneIcon = String(d.icon || "grid-2x2");
            root.autoCommitMs = Math.max(0, Math.round(Number(d.autoCommitMs) || 0));
            const nextSig = root.hasPreview
                ? (root.monitorName + "|" + Math.round(root.px) + "," + Math.round(root.py) + "," + Math.round(root.pw) + "," + Math.round(root.ph))
                : "";
            if (nextSig !== root._lastZoneSig) {
                root._lastZoneSig = nextSig;
                root.zoneRevision++;
            }
            root.mode = (root.hasPreview || root.showTopBar) ? "preview" : "hidden";
        } catch (e) {
            hideAll();
        }
    }

    readonly property bool assistBoxValid: root.mode === "assist" && root.aw > 120 && root.ah > 120 && Array.isArray(root.assistWindows) && root.assistWindows.length > 0

    function iconForClass(appClass) {
        const raw = String(appClass || "").trim();
        if (!raw) return "";
        try {
            if (typeof DesktopEntries !== "undefined" && DesktopEntries && typeof DesktopEntries.heuristicLookup === "function") {
                const entry = DesktopEntries.heuristicLookup(raw);
                if (entry && entry.icon) {
                    const ep = Quickshell.iconPath(entry.icon, true);
                    if (ep && ep.length > 0) return ep;
                }
            }
        } catch (e) {}
        const candidates = [raw, raw.toLowerCase()];
        const parts = raw.split(".");
        if (parts.length > 1) {
            const last = parts[parts.length - 1];
            candidates.push(last, last.toLowerCase());
        }
        for (let i = 0; i < candidates.length; i++) {
            const p = Quickshell.iconPath(candidates[i], true);
            if (p && p.length > 0) return p;
        }
        return "";
    }

    function applyAssistPayload(rawJson) {
        try {
            const d = JSON.parse(String(rawJson || "{}"));
            if (!d || !d.box || !Array.isArray(d.windows) || d.windows.length === 0) {
                hideAll();
                return;
            }
            const bw = Number(d.box.w) || 0;
            const bh = Number(d.box.h) || 0;
            if (!(bw > 120 && bh > 120)) {
                hideAll();
                return;
            }
            root.monitorName = String(d.mon || "");
            root.hasPreview = false;
            root.hasComp = false;
            root.showTopBar = false;
            root.ax = Number(d.box.x) || 0;
            root.ay = Number(d.box.y) || 0;
            root.aw = bw;
            root.ah = bh;
            root.assistGlobalX = Number(d.gbox ? d.gbox.x : d.box.x) || 0;
            root.assistGlobalY = Number(d.gbox ? d.gbox.y : d.box.y) || 0;
            root.assistGlobalW = Number(d.gbox ? d.gbox.w : d.box.w) || 0;
            root.assistGlobalH = Number(d.gbox ? d.gbox.h : d.box.h) || 0;
            root.assistWindows = d.windows;
            root.assistIndex = 0;
            root.mode = "assist";
            assistTimeout.restart();
        } catch (e) {
            hideAll();
        }
    }

    function snapAssistPick(addr) {
        const cleanAddr = String(addr || "").replace(/[^0-9a-fxA-FX]/g, "");
        if (!cleanAddr) {
            hideAll();
            return;
        }
        const gx = Math.round(root.assistGlobalX);
        const gy = Math.round(root.assistGlobalY);
        const gw = Math.round(root.assistGlobalW);
        const gh = Math.round(root.assistGlobalH);
        const lua = "if hypr_floating_layout and hypr_floating_layout.snap_window_box then "
            + "hypr_floating_layout.snap_window_box('" + cleanAddr + "'," + gx + "," + gy + "," + gw + "," + gh + ",true) end";
        hideAll();
        Quickshell.execDetached(["hyprctl", "eval", lua]);
    }

    IpcHandler {
        target: "snap"
        function update(payload: string): void { if (!ShellState.screenLocked) root.applyPreviewPayload(payload); }
        function assist(payload: string): void { if (!ShellState.screenLocked) root.applyAssistPayload(payload); }
        function hide(): void { root.hideAll(); }
    }

    LazyLoader {
        active: root.mode !== "hidden"

        Variants {
            model: {
                const all = Quickshell.screens;
                if (!root.monitorName || root.monitorName.length === 0) return all;
                const matched = [];
                for (let i = 0; i < all.length; i++) {
                    if (all[i] && all[i].name === root.monitorName) matched.push(all[i]);
                }
                return matched.length > 0 ? matched : all;
            }

            PanelWindow {
                id: win
                required property var modelData
                screen: modelData

                readonly property bool onThisMonitor: root.mode !== "hidden"
                    && (root.monitorName === "" || (win.modelData && win.modelData.name === root.monitorName))
                readonly property bool assistInteractive: root.assistBoxValid && onThisMonitor

                visible: onThisMonitor
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "quickshell-snap"
                WlrLayershell.keyboardFocus: assistInteractive ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }

                // Completely click-through while previewing drag zones; interactive only during visible Snap Assist.
                mask: Region {
                    item: win.assistInteractive ? assistFullBackdrop : emptyMask
                }

                Item { id: emptyMask; width: 0; height: 0 }

                // Backdrop for Snap Assist (click outside card, Esc to dismiss, Up/Down/Enter to pick)
                FocusScope {
                    id: assistFullBackdrop
                    anchors.fill: parent
                    visible: win.assistInteractive
                    focus: visible
                    Component.onCompleted: if (visible) Qt.callLater(() => forceActiveFocus())
                    onVisibleChanged: if (visible) Qt.callLater(() => forceActiveFocus())

                    Keys.onPressed: (ev) => {
                        const n = root.assistWindows ? root.assistWindows.length : 0;
                        if (ev.key === Qt.Key_Escape) {
                            root.hideAll();
                            ev.accepted = true;
                        } else if (ev.key === Qt.Key_Up) {
                            if (n > 0) root.assistIndex = (root.assistIndex - 1 + n) % n;
                            ev.accepted = true;
                        } else if (ev.key === Qt.Key_Down) {
                            if (n > 0) root.assistIndex = (root.assistIndex + 1) % n;
                            ev.accepted = true;
                        } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                            if (n > 0) {
                                const idx = Math.max(0, Math.min(n - 1, root.assistIndex));
                                const w = root.assistWindows[idx];
                                if (w && w.addr) root.snapAssistPick(w.addr);
                            }
                            ev.accepted = true;
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.hideAll()
                    }
                }

                // 1-3. Complementary split outline, primary preview ghost & top Snap Layouts bar
                SnapOverlayZones {
                    anchors.fill: parent
                    mode: root.mode
                    hasComp: root.hasComp
                    cx: root.cx
                    cy: root.cy
                    cw: root.cw
                    ch: root.ch
                    hasPreview: root.hasPreview
                    px: root.px
                    py: root.py
                    pw: root.pw
                    ph: root.ph
                    zoneLabel: root.zoneLabel
                    zoneSublabel: root.zoneSublabel
                    zoneIcon: root.zoneIcon
                    autoCommitMs: root.autoCommitMs
                    zoneRevision: root.zoneRevision
                    showTopBar: root.showTopBar
                    topBarX: root.topBarX
                    topBarY: root.topBarY
                    hoverLayout: root.hoverLayout
                    hoverSlot: root.hoverSlot
                    availWidth: (win.screen && win.screen.width > 0) ? win.screen.width : win.width
                    snapLayouts: root.snapLayouts
                }

                // 4. Windows 11-style Snap Assist Companion Picker (fills complementary split pane)
                SnapAssistCard {
                    id: assistCard
                    visible: win.assistInteractive
                    x: root.ax
                    y: root.ay
                    width: root.aw
                    height: root.ah
                    z: 10
                    assistWindows: root.assistWindows
                    assistIndex: root.assistIndex
                    onCloseRequested: root.hideAll()
                    onIndexHovered: (idx) => { root.assistIndex = idx; }
                    onWindowPicked: (addr) => root.snapAssistPick(addr)
                }
        }
        }
    }
}
