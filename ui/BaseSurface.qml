import QtQuick
import ".."

// Base UI animated popup surface shared across bar popups and overlay panels.
// Supports smooth GPU-only height transitions inside a fixed-size transparent PanelWindow
// so content changes never trigger Wayland layer-surface resize jitter.
Rectangle {
    id: root

    property real animProgress: 1.0
    property int slideOffset: -8
    property real minScale: 0.96
    property int origin: Item.Top
    // Explicit override (>= 0). Prefer contentHeight/contentPadding so the surface always
    // hugs its content with no arbitrary minimum-height floors.
    property int surfaceHeight: -1
    // Content-driven sizing: surface height = contentHeight + 2 * contentPadding, capped by
    // maxSurfaceHeight when > 0. Callers bind their layout/panel implicitHeight here.
    property real contentHeight: -1
    property int contentPadding: 0
    property int maxSurfaceHeight: -1
    property bool animateHeight: false
    property bool bottomAnchored: false
    property int surfaceRadius: Theme.barPopupRadius
    property color surfaceColor: Theme.surfaceContainer

    readonly property int effectiveSlideOffset: bottomAnchored ? Math.abs(slideOffset) : slideOffset
    readonly property int effectiveOrigin: {
        if (!bottomAnchored) return origin;
        if (origin === Item.TopRight) return Item.BottomRight;
        if (origin === Item.TopLeft) return Item.BottomLeft;
        return Item.Bottom;
    }

    readonly property int resolvedSurfaceHeight: {
        if (surfaceHeight >= 0) return surfaceHeight;
        const measured = Number(contentHeight);
        if (!(measured >= 0)) return parent ? Math.round(parent.height) : 0;
        const raw = Math.ceil(measured) + contentPadding * 2;
        return maxSurfaceHeight > 0 ? Math.min(maxSurfaceHeight, raw) : raw;
    }

    width: parent ? parent.width : 0
    height: resolvedSurfaceHeight
    Behavior on height {
        enabled: root.animateHeight
        NumberAnimation {
            duration: Theme.durationNormal
            easing.type: Theme.easingDecelerate
        }
    }

    y: (bottomAnchored && parent ? (parent.height - height) : 0) + Math.round((1.0 - animProgress) * effectiveSlideOffset)
    opacity: Math.min(1.0, animProgress * 1.35)
    scale: minScale + (1.0 - minScale) * animProgress
    transformOrigin: effectiveOrigin
    color: root.surfaceColor
    border.color: Theme.popupBorderColor
    border.width: Theme.popupBorderWidth
    radius: root.surfaceRadius

    Behavior on radius {
        NumberAnimation {
            duration: Theme.durationFast
            easing.type: Theme.easingDecelerate
        }
    }
}
