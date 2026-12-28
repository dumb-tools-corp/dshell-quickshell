import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "DesktopStackHelpers.js" as Helpers
import "WidgetUtils.js" as WidgetUtils
import ".."

PanelWindow {
    id: root

    required property var modelData
    signal pickerRequested()
    signal wallpaperRequested()

    screen: modelData
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-desktop"
    // Keep keyboardFocus None by default so clicking/dragging widgets never steals
    // Hyprland keyboard focus from newly launched apps. Switch to OnDemand while the
    // pointer is over the desktop surface, the context menu is open, a selection is
    // active (so Delete/Backspace/Escape work right after marquee drag-select), or a
    // text-input widget is actively being edited.
    WlrLayershell.keyboardFocus: (!root.suppressKeyboardFocus && (root.menuOpen || root.widgetMenuOpen || root.anyWidgetWantsKeyboard || root.selectedKeys.length > 0 || desktopHover.hovered))
                                 ? WlrKeyboardFocus.OnDemand
                                 : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    property bool menuOpen: false
    property real lastContextX: 200
    property real lastContextY: 160
    property bool widgetMenuOpen: false
    property var widgetMenuTarget: null
    property real widgetMenuX: 200
    property real widgetMenuY: 160
    property bool anyWidgetWantsKeyboard: false

    function openWidgetContextMenu(frameItem, gx, gy) {
        if (!frameItem) return;
        root.menuOpen = false;
        root.widgetMenuTarget = frameItem;
        root.widgetMenuX = gx;
        root.widgetMenuY = gy;
        root.widgetMenuOpen = true;
    }
    property bool suppressKeyboardFocus: false
    property int topZ: 10
    property real lastPointerX: 260
    property real lastPointerY: 180

    readonly property string screenName: root.screen ? String(root.screen.name || "") : ""
    readonly property bool isPrimaryScreen: Quickshell.screens.length === 0
        || (root.screen && root.screen.name === Quickshell.screens[0].name)
    readonly property bool screenLocked: ShellState.screenLocked
    readonly property bool widgetsPaused: ShellState.screenLocked
        || !Config.desktopWidgetsEnabled
        || (typeof ShellState.isMonitorOccluded === "function" ? ShellState.isMonitorOccluded(root.screenName) : false)

    // Stackable widget drop target & hydration tracking
    property string stackDropTargetId: ""
    property var stackSwitchDirs: ({})
    property var _prevHasData: ({})

    // Forwarded aliases for selection / undo / contrast state
    property alias selectedKeys: selCtrl.selectedKeys
    readonly property alias groupDragging: selCtrl.groupDragging
    readonly property var folderContrast: folderContrastSampler.folderContrast

    function folderContrastEntry(fid) { return folderContrastSampler.entryFor(fid); }
    function scheduleFolderContrast(force) { folderContrastSampler.schedule(force); }
    function pushDesktopUndo(label) { selCtrl.pushDesktopUndo(label); }
    function undoDesktopLayout() { selCtrl.undoDesktopLayout(); }
    function redoDesktopLayout() { selCtrl.redoDesktopLayout(); }
    function clearSelection() { selCtrl.clearSelection(); }
    function toggleKeySelection(key) { selCtrl.toggleKeySelection(key); }
    function beginGroupDrag() { selCtrl.beginGroupDrag(); }
    function moveGroupDrag(anchorKey, dx, dy) { selCtrl.moveGroupDrag(anchorKey, dx, dy); }
    function finishGroupDrag() { selCtrl.finishGroupDrag(); }
    function clearSnapGuides() { selCtrl.clearSnapGuides(); }
    function computeSnap(activeItem, rx, ry, w, h) { return selCtrl.computeSnap(activeItem, rx, ry, w, h); }
    function resolveItemPosition(activeItem, rx, ry, w, h, avoidWidgets, avoidFolders) {
        return selCtrl.resolveItemPosition(activeItem, rx, ry, w, h, avoidWidgets, avoidFolders);
    }
    function openFolderPortal(xPos, yPos) { dropHandler.openFolderPortal(xPos, yPos); }
    function pasteFolderFromClipboard(xPos, yPos) { dropHandler.pasteFolderFromClipboard(xPos, yPos); }

    function _layoutCtx() {
        return {
            config: Config,
            widgetRegistry: WidgetRegistry,
            widgetRepeater: widgetRepeater,
            folderRepeater: folderRepeater,
            focusCooldownTimer: focusReleaseCooldown
        };
    }

    function screenStacks() { return Helpers.screenStacks(root, _layoutCtx()); }
    function findStackForWidgetOnScreen(wid) { return Helpers.findStackForWidgetOnScreen(root, _layoutCtx(), wid); }
    function getScreenWidgetConfig(widgetId) { return Helpers.getScreenWidgetConfig(root, _layoutCtx(), widgetId); }

    onWidthChanged: scheduleFolderContrast(true)
    onHeightChanged: scheduleFolderContrast(true)

    DesktopFolderContrast {
        id: folderContrastSampler
        desktop: root
        folderRepeater: folderRepeater
        screenName: root.screenName
    }

    DesktopSelectionController {
        id: selCtrl
        desktop: root
        widgetRepeater: widgetRepeater
        folderRepeater: folderRepeater
    }

    // Optional automatic stack rotation (off when stackAutoRotateSeconds <= 0)
    Timer {
        id: stackAutoRotateTimer
        interval: Math.max(10, Number(Config.stackAutoRotateSeconds) || 30) * 1000
        repeat: true
        running: !root.widgetsPaused
                 && Config.desktopWidgetsEnabled && (Number(Config.stackAutoRotateSeconds) || 0) > 0
                 && root.screenStacks().length > 0
        onTriggered: {
            const stacks = root.screenStacks();
            for (let i = 0; i < stacks.length; i++) {
                const st = stacks[i];
                if (!st || !Array.isArray(st.members) || st.members.length < 2) continue;
                const curIdx = Math.max(0, Math.min(st.members.length - 1, Number(st.activeIndex) || 0));
                const curLdr = root.findWidgetLoader(st.members[curIdx]);
                if (curLdr && curLdr.item && (curLdr.item.hovered || curLdr.item.dragging || curLdr.item.resizing || curLdr.item.wantsKeyboardFocus)) {
                    continue;
                }
                for (let step = 1; step < st.members.length; step++) {
                    const candIdx = (curIdx + step) % st.members.length;
                    if (root.widgetHasData(st.members[candIdx])) {
                        Config.setStackActiveIndex(st.id, candIdx, false);
                        break;
                    }
                }
            }
        }
    }

    function findWidgetLoader(wid) { return Helpers.findWidgetLoader(root, _layoutCtx(), wid); }
    function widgetHasData(wid) { return Helpers.widgetHasData(root, _layoutCtx(), wid); }

    function syncStackVisuals() { Helpers.syncStackVisuals(root, _layoutCtx()); }

    function reconcileStackHydration(targetStackId) { Helpers.reconcileStackHydration(root, _layoutCtx(), targetStackId); }

    function handleWidgetHydrationChange(wid, nowHasData) { Helpers.handleWidgetHydrationChange(root, _layoutCtx(), wid, nowHasData); }

    function updateStackDropTarget(draggedWid, gx, gy, gw, gh) { Helpers.updateStackDropTarget(root, _layoutCtx(), draggedWid, gx, gy, gw, gh); }

    Connections {
        target: Config
        function onDesktopWidgetStacksChanged() { root.syncStackVisuals(); }
    }

    function refreshWidgetKeyboardFocus() { Helpers.refreshWidgetKeyboardFocus(root, _layoutCtx()); }

    function releaseDesktopFocus() { Helpers.releaseDesktopFocus(root, _layoutCtx()); }

    Timer {
        id: focusReleaseCooldown
        interval: 300
        repeat: false
        onTriggered: {
            root.suppressKeyboardFocus = false;
            root.refreshWidgetKeyboardFocus();
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event ? String(event.name || "") : "";
            const data = event ? String(event.data || "").trim() : "";
            const active = root.menuOpen || root.widgetMenuOpen || root.anyWidgetWantsKeyboard || root.selectedKeys.length > 0;
            if (!active) return;
            if (name === "workspace" || (name === "activewindow" && data.length > 1 && data !== ",") || (name === "activewindowv2" && data.length > 0)) {
                root.widgetMenuOpen = false;
                root.releaseDesktopFocus();
            }
        }
    }

    function renormalizeZOrder() { Helpers.renormalizeZOrder(root, _layoutCtx()); }

    function bringToFront(item) { Helpers.bringToFront(root, _layoutCtx(), item); }

    function applyWidgetConfig(item, cfg) { Helpers.applyWidgetConfig(root, _layoutCtx(), item, cfg); }

    // Drag-and-drop overlay, drop hint, portal folder picker, and clipboard paste
    DesktopDropHandler {
        id: dropHandler
        desktop: root
    }

    // Tracks pointer over desktop so OnDemand keyboard focus is armed before a marquee drag or Ctrl+V paste.
    Item {
        anchors.fill: parent
        z: -1
        HoverHandler {
            id: desktopHover
            onPointChanged: {
                if (hovered) {
                    root.lastPointerX = point.position.x;
                    root.lastPointerY = point.position.y;
                }
            }
        }
    }

    // Desktop background interaction: marquee drag-select, clear selection, right-click context menu
    MouseArea {
        id: desktopBgMouse
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        z: 0
        property bool dragged: false

        onPressed: (mouse) => {
            root.lastPointerX = mouse.x;
            root.lastPointerY = mouse.y;
            if (mouse.button === Qt.RightButton) {
                root.lastContextX = mouse.x;
                root.lastContextY = mouse.y;
                root.widgetMenuOpen = false;
                root.menuOpen = true;
                return;
            }
            root.menuOpen = false;
            root.widgetMenuOpen = false;
            dragged = false;
            selCtrl.marqueeStartX = mouse.x;
            selCtrl.marqueeStartY = mouse.y;
            selCtrl.marqueeCurX = mouse.x;
            selCtrl.marqueeCurY = mouse.y;
            const additive = !!(mouse.modifiers & (Qt.ShiftModifier | Qt.ControlModifier));
            selCtrl.marqueeBaseKeys = additive ? selCtrl.selectedKeys.slice() : [];
        }

        onPositionChanged: (mouse) => {
            if (!(mouse.buttons & Qt.LeftButton)) return;
            selCtrl.marqueeCurX = mouse.x;
            selCtrl.marqueeCurY = mouse.y;
            if (!dragged && (Math.abs(mouse.x - selCtrl.marqueeStartX) > 6 || Math.abs(mouse.y - selCtrl.marqueeStartY) > 6)) {
                dragged = true;
                selCtrl.marqueeActive = true;
            }
            if (selCtrl.marqueeActive) selCtrl.updateMarqueeSelection();
        }

        onReleased: (mouse) => {
            if (mouse.button !== Qt.LeftButton) return;
            if (selCtrl.marqueeActive) {
                selCtrl.marqueeActive = false;
                selCtrl.syncSelectionVisuals();
            } else if (!dragged) {
                selCtrl.clearSelection();
            }
        }
        onCanceled: {
            dragged = false;
            if (selCtrl.marqueeActive) {
                selCtrl.marqueeActive = false;
                selCtrl.syncSelectionVisuals();
            }
        }
    }

    // Left-click or right-click outside dismisses open desktop or widget context menus.
    MouseArea {
        anchors.fill: parent
        visible: root.menuOpen || root.widgetMenuOpen
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        z: 100100
        onClicked: {
            root.menuOpen = false;
            root.widgetMenuOpen = false;
        }
    }

    Item {
        id: widgetsLayer
        anchors.fill: parent
        visible: Config.desktopWidgetsEnabled && !ShellState.screenLocked
        z: 1

        DesktopWidgetLayer {
            id: widgetRepeater
            desktop: root
        }

        DesktopFolderLayer {
            id: folderRepeater
            desktop: root
        }
    }

    DesktopMarquee {
        marqueeActive: selCtrl.marqueeActive
        marqueeStartX: selCtrl.marqueeStartX
        marqueeStartY: selCtrl.marqueeStartY
        marqueeCurX: selCtrl.marqueeCurX
        marqueeCurY: selCtrl.marqueeCurY
        snapGuideX: selCtrl.snapGuideX
        snapGuideY: selCtrl.snapGuideY
        snapBadgeText: selCtrl.snapBadgeText
        snapBadgeX: selCtrl.snapBadgeX
        snapBadgeY: selCtrl.snapBadgeY
        selectedCount: selCtrl.selectedKeys.length
        selectedWidgetCount: selCtrl.selectedWidgetIds().length
        selectionBounds: selCtrl.selectionBounds
        spacingDragging: selCtrl.spacingDragging
        activeSpacingAxis: selCtrl.activeSpacingAxis
        activeSpacingPx: selCtrl.activeSpacingPx

        onStackRequested: selCtrl.stackSelectedWidgets()
        onDistributeRequested: (axis) => selCtrl.distributeEqually(axis)
        onBeginSpacingRequested: (axis) => selCtrl.beginLiveSpacing(axis)
        onUpdateSpacingRequested: (px) => selCtrl.updateLiveSpacing(px)
        onEndSpacingRequested: selCtrl.endLiveSpacing()
        onAlignRequested: (mode) => selCtrl.alignSelection(mode)
        onRemoveSelectedRequested: selCtrl.removeSelectedItems()
        onClearSelectionRequested: selCtrl.clearSelection()
    }

    DesktopCustomizePill {
        id: customizePill
        onPickerRequested: root.pickerRequested()
    }

    DesktopContextMenu {
        id: contextMenu
        targetScreen: root.screen
        open: root.menuOpen
        anchorX: root.lastContextX
        anchorY: root.lastContextY
        undoCount: selCtrl.undoMenuVisible ? selCtrl.desktopUndoStack.length : 0
        hasStacks: root.screenStacks().length > 0

        onDismissed: root.menuOpen = false
        onRepositionRequested: (gx, gy) => {
            root.lastContextX = gx;
            root.lastContextY = gy;
        }
        onAddFolderRequested: {
            const px = Math.round(root.lastContextX - 48);
            const py = Math.round(root.lastContextY - 51);
            root.releaseDesktopFocus();
            dropHandler.openFolderPortal(px, py);
        }
        onUndoRequested: { root.menuOpen = false; selCtrl.undoDesktopLayout(); }
        onEqualizeStacksRequested: {
            root.menuOpen = false;
            selCtrl.pushDesktopUndo("Equalize stacks");
            Config.equalizeAllStacks(root.screenName);
            Notify.status("Equalized stacked widget sizes");
        }
        onUnstackAllRequested: {
            root.menuOpen = false;
            selCtrl.pushDesktopUndo("Unstack all");
            Config.unstackAll(root.screenName);
            Notify.status("Unstacked all widgets");
        }
        onPickerRequested: { root.releaseDesktopFocus(); root.pickerRequested(); }
        onWallpaperRequested: { root.releaseDesktopFocus(); root.wallpaperRequested(); }
        onOpenConfigRequested: {
            root.releaseDesktopFocus();
            Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "open", ""]);
        }
        onEditConfigFilesRequested: {
            root.releaseDesktopFocus();
            Quickshell.execDetached(WidgetUtils.terminalExecArgs(
                Config.terminalCmd,
                ["sh", "-lc", "exec \"${VISUAL:-${EDITOR:-nvim}}\" \"$1\"", "_", Config.configDir]
            ));
        }
    }

    WidgetContextMenu {
        id: widgetContextMenu
        open: root.widgetMenuOpen && !!root.widgetMenuTarget
        anchorX: root.widgetMenuX
        anchorY: root.widgetMenuY
        targetFrame: root.widgetMenuTarget
        readonly property var _clampedPos: ShellGeometry.clampContextMenu(root.widgetMenuX, root.widgetMenuY, width, height, root.width, root.height)
        x: _clampedPos.x
        y: _clampedPos.y
        onDismissed: root.widgetMenuOpen = false
        onToggleExpandRequested: if (root.widgetMenuTarget) root.widgetMenuTarget.toggleExpanded()
        onPermissionsRequested: (wid) => { root.releaseDesktopFocus(); WidgetRegistry.requestReview(wid); }
        onCustomActionRequested: if (root.widgetMenuTarget && typeof root.widgetMenuTarget.triggerCustomAction === "function") root.widgetMenuTarget.triggerCustomAction()
        onCustomAction2Requested: if (root.widgetMenuTarget && typeof root.widgetMenuTarget.triggerCustomAction2 === "function") root.widgetMenuTarget.triggerCustomAction2()
        onStackShuffleRequested: (delta) => { if (root.widgetMenuTarget) root.widgetMenuTarget.stackShuffleRequested(delta); }
        onStackSelectRequested: (idx) => { if (root.widgetMenuTarget) root.widgetMenuTarget.stackSelectRequested(idx); }
        onStackUnstackRequested: if (root.widgetMenuTarget) root.widgetMenuTarget.stackUnstackRequested()
        onCloseWidgetRequested: if (root.widgetMenuTarget) root.widgetMenuTarget.closeRequested()
    }

    Shortcut { sequence: "Ctrl+Z"; enabled: !root.anyWidgetWantsKeyboard && selCtrl.desktopUndoStack.length > 0; onActivated: selCtrl.undoDesktopLayout() }
    Shortcut { sequence: "Ctrl+Shift+Z"; enabled: !root.anyWidgetWantsKeyboard && selCtrl.desktopRedoStack.length > 0; onActivated: selCtrl.redoDesktopLayout() }
    Shortcut { sequence: "Delete"; enabled: selCtrl.selectedKeys.length > 0 && !root.anyWidgetWantsKeyboard && !root.menuOpen && !root.widgetMenuOpen; onActivated: selCtrl.removeSelectedItems() }
    Shortcut { sequence: "Backspace"; enabled: selCtrl.selectedKeys.length > 0 && !root.anyWidgetWantsKeyboard && !root.menuOpen && !root.widgetMenuOpen; onActivated: selCtrl.removeSelectedItems() }
    Shortcut { sequence: "Escape"; enabled: selCtrl.selectedKeys.length > 0 && !root.anyWidgetWantsKeyboard && !root.menuOpen && !root.widgetMenuOpen; onActivated: selCtrl.clearSelection() }
    Shortcut { sequence: "Escape"; enabled: root.menuOpen || root.widgetMenuOpen; onActivated: { root.menuOpen = false; root.widgetMenuOpen = false; } }
    Shortcut {
        sequence: "Ctrl+V"
        enabled: !root.anyWidgetWantsKeyboard
        onActivated: {
            const bx = root.menuOpen ? root.lastContextX : (desktopHover.hovered ? desktopHover.point.position.x : root.lastPointerX);
            const by = root.menuOpen ? root.lastContextY : (desktopHover.hovered ? desktopHover.point.position.y : root.lastPointerY);
            const px = Math.round(bx - 48);
            const py = Math.round(by - 51);
            if (root.menuOpen) root.releaseDesktopFocus();
            dropHandler.pasteFolderFromClipboard(px, py);
        }
    }
}
