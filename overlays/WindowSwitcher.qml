import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "WindowSwitcherHelpers.js" as Helpers

// Minimal Alt+Tab / Super+Tab window switcher driven directly by Hyprland MRU
// window history (focusHistoryID) and reliable hyprctl address focusing.
//
// IPC:
//   qs ipc call switcher toggle | open | close | next | prev
Scope {
    id: root

    property bool open: false
    property bool windowLoaded: false
    property bool cycleMode: false
    property int selectedIndex: 0
    property var windows: []
    property string filterQuery: ""
    property int pendingStep: 0
    property bool pendingOpen: false
    property bool pendingCommit: false

    function monitorNameForId(monId) {
        if (monId === undefined || monId === null) return "";
        const idNum = Number(monId);
        if (Hyprland.monitors && Hyprland.monitors.values) {
            const vals = Hyprland.monitors.values;
            for (let i = 0; i < vals.length; i++) {
                if (vals[i] && Number(vals[i].id) === idNum) return String(vals[i].name || "");
            }
        }
        return idNum >= 0 ? ("M" + idNum) : "";
    }

    readonly property var romanNumerals: Helpers.ROMAN_NUMERALS

    function romanWs(wsId, wsName) {
        return Helpers.romanWs(wsId, wsName);
    }

    readonly property var filteredWindows: Helpers.filterWindows(root.windows, root.filterQuery)

    onFilterQueryChanged: {
        root.selectedIndex = 0;
    }

    // Keep PanelWindow alive briefly after unmounting ScreencopyView thumbnails so Qt's
    // render loop runs a frame with a current OpenGL context and frees WlDmaBufferQSGTexture
    // cleanly, and so repeat Alt+Tab taps acquire focus immediately without LazyLoader delay.
    Timer {
        id: teardownTimer
        interval: 4000
        repeat: false
        onTriggered: {
            if (!root.open && !root.pendingOpen) root.windowLoaded = false;
        }
    }

    onOpenChanged: {
        if (root.open) {
            teardownTimer.stop();
            root.windowLoaded = true;
        } else {
            root.filterQuery = "";
            if (root.windowLoaded) teardownTimer.restart();
        }
    }

    readonly property var targetScreen: ShellState.focusedScreen

    function iconFor(appClass, initialClass) {
        const candidates = Helpers.iconCandidates(appClass, initialClass);
        for (let i = 0; i < candidates.length; i++) {
            const p = Quickshell.iconPath(candidates[i], true);
            if (p && p.length > 0) return p;
        }
        return "";
    }

    function shortAppName(win) { return Helpers.shortAppName(win); }
    function normAddr(a) { return Helpers.normAddr(a); }

    function findWaylandToplevel(addr) {
        const key = Helpers.normAddr(addr);
        if (!key || !Hyprland.toplevels || !Hyprland.toplevels.values) return null;
        const vals = Hyprland.toplevels.values;
        for (let i = 0; i < vals.length; i++) {
            const tl = vals[i];
            if (tl && Helpers.normAddr(tl.address) === key) return tl.wayland;
        }
        return null;
    }

    function refreshClients() {
        Hyprland.refreshToplevels();
        if (clientsProc.running) return;
        clientsProc.running = true;
    }

    Process {
        id: clientsProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (ShellState.screenLocked) {
                    root.pendingOpen = false;
                    root.pendingStep = 0;
                    root.pendingCommit = false;
                    root.open = false;
                    if (root.windowLoaded) teardownTimer.restart();
                    return;
                }
                try {
                    const raw = String(text || "").trim();
                    const out = Helpers.parseClients(
                        raw.length > 0 ? raw : "[]",
                        (monId) => root.monitorNameForId(monId),
                        (cls, initCls) => root.iconFor(cls, initCls)
                    );
                    root.windows = out;

                    if (root.pendingOpen) {
                        const step = root.pendingStep;
                        const commitNow = root.pendingCommit;
                        root.pendingOpen = false;
                        root.pendingStep = 0;
                        root.pendingCommit = false;
                        if (out.length === 0) {
                            Notify.status("No open windows");
                            root.open = false;
                            if (root.windowLoaded) teardownTimer.restart();
                        } else {
                            root.selectedIndex = ((step % out.length) + out.length) % out.length;
                            if (commitNow) {
                                root.activateIndex(root.selectedIndex);
                            } else {
                                root.open = true;
                            }
                        }
                    } else if (root.open) {
                        if (out.length === 0) {
                            root.open = false;
                        } else if (root.selectedIndex >= out.length) {
                            root.selectedIndex = out.length - 1;
                        }
                    }
                } catch (e) {
                    root.pendingOpen = false;
                    root.pendingStep = 0;
                    root.pendingCommit = false;
                    if (!root.open && root.windowLoaded) teardownTimer.restart();
                }
            }
        }
    }

    Timer {
        id: eventDebounce
        interval: 120
        repeat: false
        onTriggered: root.refreshClients()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!root.open) return;
            const name = event ? String(event.name || "") : "";
            // Only refresh on structural window changes while open; ignore focus events
            // so focusHistoryID re-sorting never shifts selectedIndex under the user.
            if (name === "openwindow" || name === "closewindow" || name === "windowtitle") {
                eventDebounce.restart();
            }
        }
    }

    property bool _hoverArmed: false
    property string _pendingFocusAddr: ""
    property bool _pendingFocusMinimized: false

    Timer {
        id: focusCommitTimer
        interval: 32
        repeat: false
        onTriggered: {
            const addr = root._pendingFocusAddr;
            const isMin = root._pendingFocusMinimized;
            root._pendingFocusAddr = "";
            root._pendingFocusMinimized = false;
            if (!addr) return;
            if (isMin) {
                Quickshell.execDetached([
                    "hyprctl", "eval",
                    "if hypr_floating_layout and hypr_floating_layout.restore_minimized then hypr_floating_layout.restore_minimized('" + addr + "') end"
                ]);
            } else {
                // Focus using Hyprland's native Lua dispatcher and raise stacked floating windows
                // after the exclusive layer surface has released keyboard focus.
                Quickshell.execDetached([
                    "hyprctl", "eval",
                    "hl.dispatch(hl.dsp.focus({ window = 'address:" + addr + "' })); hl.dispatch(hl.dsp.window.bring_to_top())"
                ]);
            }
        }
    }

    function openWithStep(step, isCycle) {
        root.cycleMode = !!isCycle;
        if (!root.open) {
            root._hoverArmed = false;
            root.filterQuery = "";
            teardownTimer.stop();
            focusCommitTimer.stop();
            root.windowLoaded = true;
            if (root.pendingOpen) {
                root.pendingStep += step;
            } else {
                root.pendingOpen = true;
                root.pendingCommit = false;
                root.pendingStep = step;
                root.refreshClients();
            }
        } else {
            const n = root.filteredWindows.length;
            if (n > 0) {
                root.selectedIndex = (root.selectedIndex + step + n) % n;
            }
        }
    }

    function activateIndex(idx) {
        const list = root.filteredWindows;
        if (!list || list.length === 0) {
            root.open = false;
            return;
        }
        const safeIdx = Math.max(0, Math.min(list.length - 1, idx));
        const win = list[safeIdx];
        root.open = false;
        root.cycleMode = false;
        if (win && win.address) {
            const addr = String(win.address).replace(/[^0-9a-fxA-FX]/g, "");
            if (addr) {
                root._pendingFocusAddr = addr;
                root._pendingFocusMinimized = !!win.minimized;
                focusCommitTimer.restart();
            }
        }
    }

    function activateSelected() {
        activateIndex(root.selectedIndex);
    }

    function closeByAddress(address) {
        if (!address) return;
        const key = root.normAddr(address);
        const addr = String(address).replace(/[^0-9a-fxA-FX]/g, "");
        if (!addr) return;
        Hyprland.dispatch("hl.dsp.window.close({ window = 'address:" + addr + "' })");
        const next = [];
        for (let i = 0; i < root.windows.length; i++) {
            if (root.normAddr(root.windows[i].address) !== key) next.push(root.windows[i]);
        }
        root.windows = next;
        if (next.length === 0) {
            root.open = false;
        } else {
            const rem = root.filteredWindows.length;
            if (rem === 0) {
                root.filterQuery = "";
                root.selectedIndex = Math.min(root.selectedIndex, next.length - 1);
            } else {
                root.selectedIndex = Math.min(root.selectedIndex, rem - 1);
            }
        }
    }

    function closeSelected() {
        const list = root.filteredWindows;
        if (!list || list.length === 0) return;
        const idx = Math.max(0, Math.min(list.length - 1, root.selectedIndex));
        const win = list[idx];
        if (win && win.address) root.closeByAddress(win.address);
    }


    function doToggle() {
        if (root.open || root.pendingOpen) root.doClose();
        else root.openWithStep(0, false);
    }
    function doOpen() { root.openWithStep(0, false); }
    function doClose() {
        focusCommitTimer.stop();
        root._pendingFocusAddr = "";
        root._pendingFocusMinimized = false;
        root.pendingOpen = false;
        root.pendingCommit = false;
        root.pendingStep = 0;
        root.open = false;
        root.cycleMode = false;
        if (root.windowLoaded) teardownTimer.restart();
    }
    function doNext() { root.openWithStep(1, true); }
    function doPrev() { root.openWithStep(-1, true); }

    LazyLoader {
        active: root.windowLoaded
        onActiveChanged: if (!active) Qt.callLater(gc)

        PanelWindow {
            id: swWin
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-switcher"
            WlrLayershell.keyboardFocus: (root.open || root.pendingOpen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            mask: Region {
                item: root.open ? keyArea : null
            }

            FocusScope {
                id: keyArea
                anchors.fill: parent
                focus: root.open || root.pendingOpen
                Component.onCompleted: if (root.open || root.pendingOpen) Qt.callLater(() => forceActiveFocus())

                Connections {
                    target: root
                    function onOpenChanged() {
                        if (root.open) {
                            Qt.callLater(() => keyArea.forceActiveFocus());
                            capsule.entered = true;
                        } else {
                            capsule.entered = false;
                        }
                    }
                }

                Keys.onPressed: (ev) => {
                    const n = root.filteredWindows.length;
                    const hasFilter = root.filterQuery.length > 0;
                    const ctrl = (ev.modifiers & Qt.ControlModifier) !== 0;
                    const altOrMeta = (ev.modifiers & (Qt.AltModifier | Qt.MetaModifier)) !== 0;

                    if (ev.key === Qt.Key_Escape) {
                        if (hasFilter) {
                            root.filterQuery = "";
                        } else {
                            root.doClose();
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                        root.activateSelected();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Space && !hasFilter) {
                        root.activateSelected();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Tab || ev.key === Qt.Key_Right || ev.key === Qt.Key_Down) {
                        if (ev.key === Qt.Key_Right || ev.key === Qt.Key_Down) {
                            if (!altOrMeta) root.cycleMode = false;
                        }
                        if (n > 0) root.selectedIndex = (root.selectedIndex + 1) % n;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Backtab || ev.key === Qt.Key_Left || ev.key === Qt.Key_Up) {
                        if (ev.key === Qt.Key_Left || ev.key === Qt.Key_Up) {
                            if (!altOrMeta) root.cycleMode = false;
                        }
                        if (n > 0) root.selectedIndex = (root.selectedIndex - 1 + n) % n;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Home) {
                        if (!altOrMeta) root.cycleMode = false;
                        if (n > 0) root.selectedIndex = 0;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_End) {
                        if (!altOrMeta) root.cycleMode = false;
                        if (n > 0) root.selectedIndex = n - 1;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Delete || (ctrl && ev.key === Qt.Key_W)) {
                        root.closeSelected();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Backspace) {
                        if (hasFilter) {
                            root.filterQuery = ctrl ? "" : root.filterQuery.slice(0, -1);
                        }
                        ev.accepted = true;
                    } else if (!hasFilter && !ctrl && !altOrMeta && ev.key >= Qt.Key_1 && ev.key <= Qt.Key_9) {
                        const target = ev.key - Qt.Key_1;
                        if (target < n) root.activateIndex(target);
                        ev.accepted = true;
                    } else if (!ctrl && !altOrMeta && ev.text && ev.text.length === 1 && ev.text.charCodeAt(0) >= 32) {
                        root.cycleMode = false;
                        root.filterQuery = root.filterQuery + ev.text;
                        ev.accepted = true;
                    }
                }

                Keys.onReleased: (ev) => {
                    if (!root.cycleMode) return;
                    const isModRelease = (ev.key === Qt.Key_Super_L || ev.key === Qt.Key_Super_R
                            || ev.key === Qt.Key_Meta || ev.key === Qt.Key_Alt || ev.key === Qt.Key_AltGr);
                    const modStillHeld = (ev.modifiers & (Qt.AltModifier | Qt.MetaModifier)) !== 0;
                    // Commit on Alt/Super release OR if Tab/Shift releases after Alt/Super was
                    // already released before this window acquired Wayland keyboard focus.
                    if (isModRelease || (!modStillHeld && (ev.key === Qt.Key_Tab || ev.key === Qt.Key_Backtab || ev.key === Qt.Key_Shift))) {
                        if (root.pendingOpen) {
                            root.pendingCommit = true;
                        } else if (root.open) {
                            root.activateSelected();
                        }
                        ev.accepted = true;
                    }
                }

                // Transparent click-outside backdrop (minimal — no heavy dim wall)
                MouseArea {
                    anchors.fill: parent
                    onClicked: { root.open = false; root.cycleMode = false; }
                }

                // Live thumbnail floating switcher capsule with spring-damped glide & scale
                Item {
                    id: capsuleHost
                    anchors.centerIn: parent
                    width: capsule.width
                    height: capsule.height
                    property int _lastSelectedIndex: -1
                    property real glideImpulseX: 0

                    scale: (root.open && capsule.entered) ? 1.0 : 0.94
                    Behavior on scale {
                        enabled: !Config.reducedMotion
                        SpringAnimation {
                            spring: 4.8
                            damping: 0.38
                            epsilon: 0.002
                        }
                    }

                    transform: Translate {
                        x: Config.reducedMotion ? 0 : capsuleHost.glideImpulseX
                        y: (root.open && capsule.entered) ? 0 : (Config.reducedMotion ? 0 : 12)

                        Behavior on x {
                            enabled: !Config.reducedMotion
                            SpringAnimation {
                                spring: 5.0
                                damping: 0.36
                                epsilon: 0.1
                            }
                        }
                        Behavior on y {
                            enabled: !Config.reducedMotion
                            SpringAnimation {
                                spring: 4.8
                                damping: 0.40
                                epsilon: 0.2
                            }
                        }
                    }

                    Timer {
                        id: glideResetTimer
                        interval: 40
                        repeat: false
                        onTriggered: capsuleHost.glideImpulseX = 0
                    }

                    Connections {
                        target: root
                        function onSelectedIndexChanged() {
                            if (Config.reducedMotion || !root.open) {
                                capsuleHost._lastSelectedIndex = root.selectedIndex;
                                return;
                            }
                            if (capsuleHost._lastSelectedIndex >= 0 && capsuleHost._lastSelectedIndex !== root.selectedIndex) {
                                const delta = root.selectedIndex - capsuleHost._lastSelectedIndex;
                                capsuleHost.glideImpulseX = delta > 0 ? 7 : -7;
                                glideResetTimer.restart();
                            }
                            capsuleHost._lastSelectedIndex = root.selectedIndex;
                        }
                        function onOpenChanged() {
                            if (!root.open) {
                                glideResetTimer.stop();
                                capsuleHost.glideImpulseX = 0;
                                capsuleHost._lastSelectedIndex = -1;
                            }
                        }
                    }

                    WindowSwitcherCapsule {
                        id: capsule
                        anchors.centerIn: parent
                        open: root.open
                        entered: false
                        filterQuery: root.filterQuery
                        windows: root.windows
                        filteredWindows: root.filteredWindows
                        selectedIndex: root.selectedIndex
                        hoverArmed: root._hoverArmed
                        containerWidth: keyArea.width
                        Component.onCompleted: Qt.callLater(() => capsule.entered = true)
                        onClearFilterRequested: root.filterQuery = ""
                        onCardHovered: (idx, armHover) => {
                            if (armHover) root._hoverArmed = true;
                            root.selectedIndex = idx;
                        }
                        onCardActivated: (idx) => root.activateIndex(idx)
                        onCardCloseRequested: (addr) => root.closeByAddress(addr)
                    }
                }
            }
        }
    }
}
