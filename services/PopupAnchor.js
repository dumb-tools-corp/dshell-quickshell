.pragma library

// Pure, framework-free shell geometry & anchoring math shared by ShellGeometry,
// ShellState, PopupBase, OsdOverlay, NotificationToasts, and context menus.

function computeSafeMetrics(cfg) {
    const showDock = !!(cfg && cfg.showDock);
    const rawPos = String((cfg && cfg.dockPosition) || "bottom").toLowerCase();
    const effectiveDockPos = (rawPos === "left" || rawPos === "right") ? rawPos : "bottom";
    const dockVisible = showDock;

    const iconSize = Math.max(28, Math.min(56, Math.round(Number(cfg && cfg.dockIconSize) || 40)));
    const dockBarThickness = iconSize + 20;
    const isFloatingDock = String((cfg && cfg.dockStyle) || "panel").toLowerCase() === "floating" && !!(cfg && cfg.dockOffset);
    const dockWindowOffset = isFloatingDock ? 8 : 0;
    const dockReservedBand = dockVisible ? (dockBarThickness + dockWindowOffset) : 0;

    const barHeight = Math.max(0, Number(cfg && cfg.barHeight) || 0);
    const barMargin = Math.max(0, Number(cfg && cfg.barMargin) || 0);
    const popupGapTop = Math.max(0, Number(cfg && cfg.popupGapTop) || 0);
    const popupGapRight = Math.max(0, Number(cfg && cfg.popupGapRight) || 0);
    const popupGapLeft = Math.max(0, Number(cfg && cfg.popupGapLeft) || 0);
    const windowGapBottom = Math.max(0, Number(cfg && cfg.windowGapBottom) || 0);

    const notificationTopMargin = barHeight + barMargin + popupGapTop;
    const notificationRightMargin = (dockVisible && effectiveDockPos === "right")
        ? (dockReservedBand + popupGapRight)
        : popupGapRight;

    const desktopSafeTop = barHeight + barMargin + popupGapTop;
    const desktopSafeBottom = (dockVisible && effectiveDockPos === "bottom")
        ? (dockReservedBand + popupGapTop)
        : Math.max(8, popupGapLeft);
    const desktopSafeLeft = (dockVisible && effectiveDockPos === "left")
        ? (dockReservedBand + popupGapLeft)
        : Math.max(8, popupGapLeft);
    const desktopSafeRight = (dockVisible && effectiveDockPos === "right")
        ? (dockReservedBand + popupGapRight)
        : Math.max(8, popupGapRight);

    return {
        effectiveDockPos: effectiveDockPos,
        dockVisible: dockVisible,
        dockBarThickness: dockBarThickness,
        dockWindowOffset: dockWindowOffset,
        dockReservedBand: dockReservedBand,
        notificationsAtBottom: false,
        notificationTopMargin: notificationTopMargin,
        notificationBottomMargin: 0,
        notificationRightMargin: notificationRightMargin,
        windowGapBottom: windowGapBottom,
        desktopSafeTop: desktopSafeTop,
        desktopSafeBottom: desktopSafeBottom,
        desktopSafeLeft: desktopSafeLeft,
        desktopSafeRight: desktopSafeRight
    };
}

function computeOsdBottomMargin(metrics, dockInset) {
    const inset = Math.max(0, Math.round(Number(dockInset) || 0));
    return 15 + inset;
}

// Pure popup anchor solver for top/bottom bars and left/right sidebars.
// gravity: "left" (right edges aligned), "right" (left edges aligned), "center"
function computePopupAnchor(params) {
    const edge = String((params && params.barEdge) || "top").toLowerCase();
    const isSide = edge === "left" || edge === "right";
    const gapTop = Math.max(0, Number(params && params.gapTop) || 0);
    const gapLeft = Math.max(0, Number(params && params.gapLeft) || 0);
    const gapRight = Math.max(0, Number(params && params.gapRight) || 0);
    const popupW = Math.max(0, Number(params && params.popupW) || 0);
    const popupH = Math.max(0, Number(params && params.popupH) || 0);
    const screenW = Math.max(1, Number(params && params.screenW) || 1);
    const screenH = Math.max(1, Number(params && params.screenH) || 1);
    const ax = Number(params && params.anchorX) || 0;
    const ay = Number(params && params.anchorY) || 0;
    const aw = Math.max(0, Number(params && params.anchorW) || 0);
    const ah = Math.max(0, Number(params && params.anchorH) || 0);

    if (isSide) {
        const anchorMidY = ay + ah * 0.5;
        const clampedH = Math.min(popupH, Math.max(0, screenH - 24));
        const maxSpan = Math.max(gapTop, screenH - clampedH - gapTop);
        if (anchorMidY > screenH * 0.5) {
            const distFromBottom = Math.round(screenH - (ay + ah));
            return {
                sideBottomAligned: true,
                left: gapLeft,
                top: gapTop,
                bottom: Math.round(Math.max(gapTop, Math.min(maxSpan, distFromBottom)))
            };
        }
        return {
            sideBottomAligned: false,
            left: gapLeft,
            top: Math.round(Math.max(gapTop, Math.min(maxSpan, Math.round(ay)))),
            bottom: 0
        };
    }

    const gravity = String((params && params.gravity) || "left").toLowerCase();
    let x;
    if (gravity === "left") x = ax + aw - popupW;
    else if (gravity === "right") x = ax;
    else x = ax + aw * 0.5 - popupW * 0.5;

    const maxX = Math.max(gapLeft, screenW - popupW - gapRight);
    return {
        sideBottomAligned: false,
        left: Math.round(Math.max(gapLeft, Math.min(maxX, x))),
        top: gapTop,
        bottom: 0
    };
}

function clampContextMenu(x, y, menuW, menuH, screenW, screenH, safe) {
    const sTop = Math.max(0, Number(safe && safe.top) || 0);
    const sBot = Math.max(0, Number(safe && safe.bottom) || 0);
    const sLeft = Math.max(0, Number(safe && safe.left) || 0);
    const sRight = Math.max(0, Number(safe && safe.right) || 0);
    const maxX = Math.max(sLeft, Math.round(screenW - sRight - menuW));
    const maxY = Math.max(sTop, Math.round(screenH - sBot - menuH));
    return {
        x: Math.round(Math.max(sLeft, Math.min(maxX, Number(x) || 0))),
        y: Math.round(Math.max(sTop, Math.min(maxY, Number(y) || 0)))
    };
}
