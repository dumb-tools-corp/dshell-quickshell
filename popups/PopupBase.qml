import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

// Shared popup shell: placed under a bar module, takes keyboard focus, animates smoothly
// in/out (supporting both pre-loaded popups via `open` and LazyLoader popups), and dismisses
// itself when clicking anywhere outside it (or the bar).
PanelWindow {
    id: root

    property var parentBar: null
    property var anchorItem: null
    property string popupName: ""
    readonly property string barEdge: parentBar
        ? String(parentBar.barEdge || (parentBar.isBottomBar ? "bottom" : "top"))
        : "top"
    readonly property bool isBottomBar: barEdge === "bottom"
    readonly property bool isSideBar: barEdge === "left" || barEdge === "right"
    // Edges.Left  -> popup grows to the left of the module (right edges aligned)
    // Edges.Right -> popup grows to the right of the module (left edges aligned)
    // neither     -> centred under/above the module
    property int popupGravity: Edges.Bottom | Edges.Left
    // Escape closes the popup. A subclass with its own Escape behaviour (e.g. cancelling a
    // password prompt) binds this to false while that behaviour is active.
    property bool escapeCloses: true

    // For pre-loaded popups (like SettingsPopup), bind `open` to toggle visibility with
    // smooth enter/exit animations and zero lazy-load lag. LazyLoader popups leave `open: true`.
    property bool open: true
    property bool _animShown: false
    property bool _closing: false

    property real animProgress: _animShown ? 1.0 : 0.0
    Behavior on animProgress {
        NumberAnimation {
            duration: root._animShown ? UxTokens.popupOpenAnimMs : UxTokens.popupCloseAnimMs
            easing.type: root._animShown ? Easing.OutCubic : Easing.InCubic
        }
    }

    property int _computedLeft: Theme.popupGapLeft
    property int _computedTop: Theme.barMargin + Theme.barHeight + Theme.popupGapTop
    property int _computedBottom: 0
    property bool _sideBottomAligned: false

    readonly property bool _useBottomAnchor: root.barEdge === "bottom" || (root.isSideBar && root._sideBottomAligned)

    visible: root.open || root._closing
    screen: parentBar ? parentBar.screen : null

    anchors {
        top: !root._useBottomAnchor
        bottom: root._useBottomAnchor
        left: root.barEdge !== "right"
        right: root.barEdge === "right"
    }
    margins.top: root._useBottomAnchor ? 0 : (root.isSideBar
        ? root._computedTop
        : (parentBar
            ? parentBar.margins.top + parentBar.height + Theme.popupGapTop
            : Theme.barMargin + Theme.barHeight + Theme.popupGapTop))
    margins.bottom: root._useBottomAnchor ? (root.isSideBar
        ? root._computedBottom
        : (parentBar && parentBar.bottomPopupOffset !== undefined
            ? parentBar.bottomPopupOffset
            : (56 + Theme.popupGapTop))) : 0
    margins.left: root.barEdge === "right" ? 0 : (root.barEdge === "left"
        ? (parentBar && parentBar.bottomPopupOffset !== undefined ? parentBar.bottomPopupOffset : Theme.popupGapLeft)
        : root._computedLeft)
    margins.right: root.barEdge === "right"
        ? (parentBar && parentBar.bottomPopupOffset !== undefined ? parentBar.bottomPopupOffset : Theme.popupGapRight)
        : 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-popup"
    WlrLayershell.keyboardFocus: (root.open && root.visible) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Timer {
        id: closeAnimTimer
        interval: 115
        repeat: false
        onTriggered: root._closing = false
    }

    function reposition() {
        if (!anchorItem || !parentBar) {
            if (!root.isSideBar) root._computedLeft = Theme.popupGapLeft;
            return;
        }
        const p = parentBar.contentItem
            ? anchorItem.mapToItem(parentBar.contentItem, 0, 0)
            : anchorItem.mapToItem(null, 0, 0);
        const screenW = (parentBar.screen && parentBar.screen.width > 0)
            ? parentBar.screen.width
            : (parentBar.width + parentBar.margins.left + parentBar.margins.right);
        const screenH = (parentBar.screen && parentBar.screen.height > 0)
            ? parentBar.screen.height
            : (parentBar.height + parentBar.margins.top + parentBar.margins.bottom);
        const gravity = (popupGravity & Edges.Left)
            ? "left"
            : ((popupGravity & Edges.Right) ? "right" : "center");
        const solved = ShellGeometry.computePopupAnchor({
            barEdge: root.barEdge,
            anchorX: p.x + parentBar.margins.left,
            anchorY: p.y + parentBar.margins.top,
            anchorW: anchorItem.width,
            anchorH: anchorItem.height,
            popupW: implicitWidth,
            popupH: implicitHeight,
            screenW: screenW,
            screenH: screenH,
            gravity: gravity,
            gapTop: Theme.popupGapTop,
            gapLeft: Theme.popupGapLeft,
            gapRight: Theme.popupGapRight
        });
        root._sideBottomAligned = solved.sideBottomAligned;
        if (root.isSideBar) {
            if (solved.sideBottomAligned) root._computedBottom = solved.bottom;
            else root._computedTop = solved.top;
        } else {
            root._computedLeft = solved.left;
        }
        if (root.open) ShellState.activePopupBottomAnchored = root._useBottomAnchor;
    }

    Connections {
        target: Theme
        function onPopupGapLeftChanged() { if (root.visible) root.reposition(); }
        function onPopupGapRightChanged() { if (root.visible) root.reposition(); }
    }

    onOpenChanged: {
        if (open) {
            closeAnimTimer.stop();
            _closing = false;
            reposition();
            Qt.callLater(() => {
                if (root.open) {
                    root.reposition();
                    root._animShown = true;
                }
            });
        } else {
            _animShown = false;
            _closing = true;
            closeAnimTimer.restart();
        }
    }

    onVisibleChanged: if (visible) reposition()
    onAnchorItemChanged: if (visible) reposition()
    onImplicitWidthChanged: if (visible) reposition()
    onScreenChanged: if (visible) reposition()
    onBarEdgeChanged: if (visible) reposition()
    Component.onCompleted: {
        if (root.open) {
            reposition();
            Qt.callLater(() => {
                if (root.open) {
                    root.reposition();
                    root._animShown = true;
                }
            });
        }
    }

    function dismiss() {
        if (root.parentBar && root.parentBar.activePopup === root.popupName)
            root.parentBar.activePopup = "";
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.open && root.visible && root.escapeCloses
        onActivated: root.dismiss()
    }

    // Clicks inside the popup or on the bar are kept; anything else clears the grab.
    // Suspended while a native file picker is open so selecting a file never dismisses the popup.
    HyprlandFocusGrab {
        windows: root.parentBar ? [root, root.parentBar] : [root]
        active: root.open && root.visible && !ShellState.filePickerOpen
        onCleared: if (!ShellState.filePickerOpen) root.dismiss()
    }
}
