pragma Singleton
import QtQuick
import Quickshell
import ".."
import "PopupAnchor.js" as Anchor

// Single source of truth for per-monitor work-area insets, window-start offsets,
// notification placement, OSD height, popup anchoring, and context-menu clamping.
Singleton {
    id: root

    readonly property var metrics: Anchor.computeSafeMetrics({
        showDock: Config.showDock,
        dockPosition: Config.dockPosition,
        dockIconSize: Config.dockIconSize,
        dockStyle: Config.dockStyle,
        dockOffset: Config.dockOffset,
        barHeight: Theme.barHeight,
        barMargin: Theme.barMargin,
        popupGapTop: Theme.popupGapTop,
        popupGapRight: Theme.popupGapRight,
        popupGapLeft: Theme.popupGapLeft,
        windowGapBottom: Theme.windowGapBottom
    })

    readonly property string effectiveDockPos: metrics.effectiveDockPos
    readonly property bool dockVisibleOnScreen: metrics.dockVisible
    readonly property int dockBarThickness: metrics.dockBarThickness
    readonly property int dockWindowOffset: metrics.dockWindowOffset
    readonly property int dockReservedBand: metrics.dockReservedBand

    readonly property bool notificationsAtBottom: false
    readonly property int notificationTopMargin: metrics.notificationTopMargin
    readonly property int notificationBottomMargin: metrics.notificationBottomMargin
    readonly property int notificationRightMargin: metrics.notificationRightMargin

    readonly property int desktopSafeTop: metrics.desktopSafeTop
    readonly property int desktopSafeBottom: metrics.desktopSafeBottom
    readonly property int desktopSafeLeft: metrics.desktopSafeLeft
    readonly property int desktopSafeRight: metrics.desktopSafeRight

    function osdBottomMarginFor(screenName) {
        return Anchor.computeOsdBottomMargin(
            root.metrics,
            ShellState.dockInsetFor(screenName)
        );
    }

    function computePopupAnchor(params) {
        return Anchor.computePopupAnchor(params);
    }

    function clampContextMenu(x, y, menuW, menuH, screenW, screenH) {
        return Anchor.clampContextMenu(x, y, menuW, menuH, screenW, screenH, {
            top: root.desktopSafeTop,
            bottom: root.desktopSafeBottom,
            left: root.desktopSafeLeft,
            right: root.desktopSafeRight
        });
    }
}
