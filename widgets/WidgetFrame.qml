import QtQuick
import QtQuick.Layouts
import ".."

// Reusable size-aware, draggable, expandable, and resizable desktop widget frame.
Rectangle {
    id: frame

    property string widgetId: ""
    property string title: "WIDGET"
    property string icon: "󰕮"
    property bool expanded: false

    property int minWidth: 215
    property int minHeight: 112
    property int maxWidth: 820
    property int maxHeight: 720
    property int compactWidth: 215
    property int compactHeight: 112
    property int expandedWidth: 380
    property int expandedHeight: 280
    // Universal minimal & expanded dimensions shared by all widgets for a consistent grid & stacking
    // (minimal matches Time & Schedule / ClockWidget: 215x112)
    readonly property int generalMinWidth: 215
    readonly property int generalMinHeight: 112
    readonly property int generalExpandedWidth: 380
    readonly property int generalExpandedHeight: 280

    property real boundsWidth: parent ? parent.width : 1920
    property real boundsHeight: parent ? parent.height : 1080
    property int edgeMargin: 12
    property int topSafeMargin: Config.barPosition === "bottom" ? edgeMargin : (Config.barHeight + Config.barMargin + Theme.popupGapTop)
    property int bottomSafeMargin: Config.barPosition === "bottom" ? (Config.barHeight + Config.barMargin + Theme.popupGapBottom) : edgeMargin

    property bool dragging: false
    property bool resizing: false
    property bool selected: false
    property bool hovered: hoverTracker.hovered
    property bool wantsKeyboardFocus: false
    property var snapCallback: null

    // Lock & occlusion gating (bound by Desktop.qml; widgets pause timers/pollers/animations when true)
    property bool widgetPaused: false
    readonly property bool liveActive: visible && isStackTop && !ShellState.screenLocked && !widgetPaused

    // Hydration state for smart stack auto-ordering
    property bool isAsyncWidget: false
    property bool hasData: true

    // Stack state (managed by Desktop.qml)
    property string stackId: ""
    property int stackCount: 0
    property int stackIndex: 0
    property var stackMemberNames: []
    property bool isStackTop: true
    property bool stackPeeking: false
    property bool stackDropTarget: false

    function releaseFocus() {}

    // Size-awareness properties exposed to child widgets
    readonly property int contentWidth: bodyContainer.width
    readonly property int contentHeight: bodyContainer.height
    readonly property bool isCompact: width < 268 || height < 152
    readonly property bool isWide: width >= 330
    readonly property bool isTall: height >= 225
    readonly property string sizeClass: (width >= 380 && height >= 260) ? "large" : ((width >= 310 || height >= 210) ? "medium" : "compact")

    default property alias content: bodyContainer.data
    property alias headerActions: headerBar.headerActions

    signal geometryCommitted(real gx, real gy, real gw, real gh, bool gExpanded)
    signal closeRequested()
    signal activated()
    signal selectionToggled(bool additive)
    signal groupDragStarted()
    signal groupDragMoved(real dx, real dy)
    signal groupDragEnded()
    signal singleDragMoved(real gx, real gy, real gw, real gh)
    signal stackShuffleRequested(int delta)
    signal stackSelectRequested(int index)
    signal stackUnstackRequested()
    signal dragEnded()

    visible: frame.isStackTop || frame.stackPeeking
    enabled: frame.isStackTop
    opacity: frame.isStackTop ? 1.0 : 0.0
    radius: Theme.popupRadius
    color: Theme.alpha(Theme.isExpressive ? Theme.surfaceContainer : Theme.surface, hovered || dragging || resizing || selected || stackDropTarget ? 0.94 : 0.88)
    border.width: (selected || stackDropTarget) ? 2 : 1
    border.color: (dragging || resizing || selected || stackDropTarget)
        ? Theme.primary
        : (hovered ? Theme.alpha(Theme.outline, 0.9) : Theme.outline_variant)
    clip: true

    Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    Behavior on width {
        enabled: !frame.resizing
        NumberAnimation { duration: Theme.motionDefaultSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionDefaultOvershoot * 0.45 }
    }
    Behavior on height {
        enabled: !frame.resizing
        NumberAnimation { duration: Theme.motionDefaultSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionDefaultOvershoot * 0.45 }
    }

    function clampPosition(nx, ny, nw, nh) {
        const bw = Math.max(400, frame.boundsWidth || 1920);
        const bh = Math.max(300, frame.boundsHeight || 1080);
        const cx = Math.max(frame.edgeMargin, Math.min(nx, bw - nw - frame.edgeMargin));
        const cy = Math.max(frame.topSafeMargin, Math.min(ny, bh - nh - frame.bottomSafeMargin));
        return { x: Math.round(cx), y: Math.round(cy) };
    }

    function toggleExpanded() {
        frame.activated();
        const nextExpanded = !frame.expanded;
        const targetW = nextExpanded ? Math.max(frame.expandedWidth, frame.minWidth) : Math.max(frame.compactWidth, frame.minWidth);
        const targetH = nextExpanded ? Math.max(frame.expandedHeight, frame.minHeight) : Math.max(frame.compactHeight, frame.minHeight);
        const clamped = clampPosition(frame.x, frame.y, targetW, targetH);
        frame.expanded = nextExpanded;
        frame.x = clamped.x;
        frame.y = clamped.y;
        frame.width = targetW;
        frame.height = targetH;
        frame.geometryCommitted(clamped.x, clamped.y, targetW, targetH, nextExpanded);
    }

    HoverHandler {
        id: hoverTracker
    }

    function applyDraggedPosition(nx, ny, disableSnap) {
        let tx = nx;
        let ty = ny;
        if (!disableSnap && Config.desktopGridSnap && typeof frame.snapCallback === "function") {
            const snapped = frame.snapCallback(frame, tx, ty, frame.width, frame.height);
            if (snapped) {
                tx = snapped.x;
                ty = snapped.y;
            }
        }
        const c = frame.clampPosition(tx, ty, frame.width, frame.height);
        frame.x = c.x;
        frame.y = c.y;
    }

    // Background drag handler (low z so interactive children receive clicks normally)
    MouseArea {
        id: bgDragArea
        anchors.fill: parent
        z: 0
        acceptedButtons: Qt.LeftButton
        cursorShape: frame.dragging ? Qt.ClosedHandCursor : Qt.ArrowCursor
        property real pressX: 0
        property real pressY: 0
        property real startX: 0
        property real startY: 0
        property bool moved: false
        onPressed: (mouse) => {
            frame.activated();
            if ((mouse.modifiers & Qt.ShiftModifier) || (mouse.modifiers & Qt.ControlModifier)) {
                frame.selectionToggled(true);
                return;
            }
            frame.dragging = true;
            moved = false;
            const pt = mapToItem(frame.parent, mouse.x, mouse.y);
            pressX = pt.x;
            pressY = pt.y;
            startX = frame.x;
            startY = frame.y;
            if (frame.selected) frame.groupDragStarted();
        }
        onPositionChanged: (mouse) => {
            if (!frame.dragging || !(mouse.buttons & Qt.LeftButton)) return;
            const pt = mapToItem(frame.parent, mouse.x, mouse.y);
            const dx = pt.x - pressX;
            const dy = pt.y - pressY;
            if (Math.abs(dx) > 2 || Math.abs(dy) > 2) moved = true;
            const prevX = frame.x;
            const prevY = frame.y;
            frame.applyDraggedPosition(startX + dx, startY + dy, (mouse.modifiers & Qt.AltModifier));
            if (frame.selected) frame.groupDragMoved(frame.x - startX, frame.y - startY);
            else if (moved) frame.singleDragMoved(frame.x, frame.y, frame.width, frame.height);
        }
        onReleased: {
            if (!frame.dragging) return;
            frame.dragging = false;
            frame.dragEnded();
            if (!moved) return;
            if (frame.selected) {
                frame.groupDragEnded();
            } else {
                const c = frame.clampPosition(frame.x, frame.y, frame.width, frame.height);
                frame.x = c.x;
                frame.y = c.y;
                frame.geometryCommitted(c.x, c.y, frame.width, frame.height, frame.expanded);
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        z: 1

        // Compact draggable header bar
        WidgetFrameHeader {
            id: headerBar
            frame: frame
        }

        // Subtle separator line
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.alpha(Theme.outline_variant, 0.7)
        }

        // Child widget content host
        Item {
            id: bodyContainer
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
        }
    }

    // Bottom-right interactive resize handle
    WidgetFrameResizeHandle {
        id: resizeHandle
        frame: frame
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        z: 5
    }

    // Hover tooltip banner showing stacked member names when hovering the stack dot pill
    Rectangle {
        visible: frame.stackCount > 1 && headerBar.stackPillHovered && frame.stackMemberNames.length > 0
        z: 25
        anchors.top: parent.top
        anchors.topMargin: 30
        anchors.right: parent.right
        anchors.rightMargin: 8
        width: Math.min(parent.width - 16, stackTipLbl.implicitWidth + 14)
        height: stackTipLbl.implicitHeight + 8
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.surface, 0.97)
        border.width: 1
        border.color: Theme.alpha(Theme.primary, 0.55)

        Text {
            id: stackTipLbl
            anchors.centerIn: parent
            width: Math.min(frame.width - 30, implicitWidth)
            elide: Text.ElideRight
            text: {
                const parts = [];
                for (let i = 0; i < frame.stackMemberNames.length; i++) {
                    parts.push((i === frame.stackIndex ? "● " : "") + frame.stackMemberNames[i]);
                }
                return parts.join(" · ") + "  (R-click unstack)";
            }
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(9)
        }
    }

    // Visual overlay shown while another widget is dragged over this one to stack
    Rectangle {
        visible: frame.stackDropTarget
        anchors.fill: parent
        z: 30
        radius: frame.radius
        color: Theme.alpha(Theme.primary, 0.18)

        Rectangle {
            anchors.centerIn: parent
            width: dropStackRow.implicitWidth + 18
            height: 28
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.surface, 0.96)
            border.width: 1
            border.color: Theme.primary

            Row {
                id: dropStackRow
                anchors.centerIn: parent
                spacing: 6
                Text { text: Theme.icon("󰓩"); color: Theme.primary; font.family: Theme.iconFontFor("󰓩"); font.pixelSize: Theme.fontSize }
                Text { text: "Drop to stack"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true }
            }
        }
    }
}
