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
    property int leftSafeMargin: ShellState.desktopSafeLeft
    property int rightSafeMargin: ShellState.desktopSafeRight
    property int topSafeMargin: ShellState.desktopSafeTop
    property int bottomSafeMargin: ShellState.desktopSafeBottom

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
    property int stackSwitchDir: 1
    property bool _stackAnimArmed: false
    property real _stackShiftY: 0
    property real _stackScale: 1.0

    Component.onCompleted: Qt.callLater(() => { frame._stackAnimArmed = true; })

    onIsStackTopChanged: {
        stackEnterAnim.stop();
        stackExitAnim.stop();
        if (!frame._stackAnimArmed || frame.stackCount <= 1) {
            frame._stackShiftY = 0;
            frame._stackScale = 1.0;
            return;
        }
        const dir = frame.stackSwitchDir < 0 ? -1 : 1;
        if (frame.isStackTop) {
            frame._stackShiftY = 16 * dir;
            frame._stackScale = 0.96;
            stackEnterAnim.restart();
        } else {
            stackExitShift.to = -14 * dir;
            stackExitAnim.restart();
        }
    }

    ParallelAnimation {
        id: stackEnterAnim
        NumberAnimation {
            target: frame
            property: "_stackShiftY"
            to: 0
            duration: 210
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: frame
            property: "_stackScale"
            to: 1.0
            duration: 210
            easing.type: Easing.OutCubic
        }
    }

    ParallelAnimation {
        id: stackExitAnim
        NumberAnimation {
            id: stackExitShift
            target: frame
            property: "_stackShiftY"
            to: -14
            duration: 170
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: frame
            property: "_stackScale"
            to: 0.96
            duration: 170
            easing.type: Easing.OutCubic
        }
    }

    transform: [
        Scale {
            origin.x: frame.width * 0.5
            origin.y: frame.height * 0.5
            xScale: frame._stackScale
            yScale: frame._stackScale
        },
        Translate {
            y: frame._stackShiftY
        }
    ]

    function releaseFocus() {}

    // Size-awareness properties exposed to child widgets
    readonly property int contentWidth: bodyContainer.width
    readonly property int contentHeight: bodyContainer.height
    readonly property bool isCompact: width < 268 || height < 152
    readonly property bool isWide: width >= 330
    readonly property bool isTall: height >= 225
    readonly property string sizeClass: (width >= 380 && height >= 260) ? "large" : ((width >= 310 || height >= 210) ? "medium" : "compact")

    default property alias content: bodyContainer.data
    property alias headerActions: hiddenHeaderActions.data

    signal geometryCommitted(real gx, real gy, real gw, real gh, bool gExpanded)
    signal closeRequested()
    signal contextMenuRequested(real gx, real gy)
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

    visible: frame.isStackTop || frame.stackPeeking || frame.opacity > 0.01
    enabled: frame.isStackTop
    opacity: frame.isStackTop ? 1.0 : 0.0
    radius: Theme.popupRadius
    color: Theme.alpha(Theme.surface, hovered || dragging || resizing || selected || stackDropTarget ? 0.94 : 0.88)
    border.width: (selected || stackDropTarget) ? 2 : 1
    border.color: (dragging || resizing || selected || stackDropTarget)
        ? Theme.primary
        : (hovered ? Theme.alpha(Theme.outline, 0.9) : Theme.outline_variant)
    clip: true

    Behavior on opacity { NumberAnimation { duration: 185; easing.type: Easing.OutCubic } }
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
        const cx = Math.max(frame.leftSafeMargin, Math.min(nx, bw - nw - frame.rightSafeMargin));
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

    // Right-click anywhere on the widget opens the dedicated WidgetContextMenu
    TapHandler {
        acceptedButtons: Qt.RightButton
        gesturePolicy: TapHandler.WithinBounds
        onTapped: (eventPoint) => {
            frame.activated();
            const pt = frame.mapToItem(frame.parent, eventPoint.position.x, eventPoint.position.y);
            frame.contextMenuRequested(pt.x, pt.y);
        }
    }

    // Hidden compatibility slot for legacy headerActions bindings
    Item {
        id: hiddenHeaderActions
        visible: false
    }

    // Background drag handler (low z so interactive children receive clicks normally)
    MouseArea {
        id: bgDragArea
        anchors.fill: parent
        z: 0
        acceptedButtons: Qt.LeftButton
        preventStealing: true
        cursorShape: frame.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property real pressX: 0
        property real pressY: 0
        property real startX: 0
        property real startY: 0
        property bool moved: false
        onDoubleClicked: frame.toggleExpanded()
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
            frame.applyDraggedPosition(startX + dx, startY + dy, (mouse.modifiers & Qt.AltModifier));
            if (frame.selected) frame.groupDragMoved(frame.x - startX, frame.y - startY);
            else if (moved) frame.singleDragMoved(frame.x, frame.y, frame.width, frame.height);
        }
        onReleased: {
            if (!frame.dragging) return;
            const wasMoved = moved;
            frame.dragging = false;
            moved = false;
            if (wasMoved) {
                if (frame.selected) {
                    frame.groupDragEnded();
                } else {
                    const c = frame.clampPosition(frame.x, frame.y, frame.width, frame.height);
                    frame.x = c.x;
                    frame.y = c.y;
                    frame.geometryCommitted(c.x, c.y, frame.width, frame.height, frame.expanded);
                }
            }
            frame.dragEnded();
        }
        onCanceled: {
            if (!frame.dragging) return;
            const wasMoved = moved;
            frame.dragging = false;
            moved = false;
            // Clear snap guides and any pending stack drop target before committing so
            // an interrupted drag never accidentally merges into another widget, yet
            // still persists the moved position instead of drifting out of sync with Config.
            frame.dragEnded();
            if (wasMoved) {
                if (frame.selected) {
                    frame.groupDragEnded();
                } else {
                    const c = frame.clampPosition(frame.x, frame.y, frame.width, frame.height);
                    frame.x = c.x;
                    frame.y = c.y;
                    frame.geometryCommitted(c.x, c.y, frame.width, frame.height, frame.expanded);
                }
            } else if (frame.selected) {
                frame.groupDragEnded();
            }
        }
    }

    // Full-bleed child widget content host (header chrome moved to right-click WidgetContextMenu)
    Item {
        id: bodyContainer
        anchors.fill: parent
        anchors.bottomMargin: frame.stackCount > 1 ? 20 : 0
        z: 1
        clip: true
    }

    // Crisp Brutalist bottom-center stack switcher (click/scroll to switch stacked widgets; right-click for menu)
    Rectangle {
        id: stackDotBar
        visible: frame.stackCount > 1
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 5
        width: stackDotsRow.implicitWidth + 12
        height: 16
        radius: Theme.radiusPill
        z: 6
        color: stackDotHover.hovered ? Theme.surfaceContainerHigh : Theme.alpha(Theme.surface, 0.92)
        border.width: 1
        border.color: stackDotHover.hovered ? Theme.primary : Theme.outline_variant

        Behavior on border.color { ColorAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 120 } }

        HoverHandler {
            id: stackDotHover
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onClicked: frame.stackShuffleRequested(1)
            onWheel: (wheel) => frame.stackShuffleRequested(wheel.angleDelta.y < 0 ? 1 : -1)
        }

        Row {
            id: stackDotsRow
            anchors.centerIn: parent
            spacing: 4

            M3Icon {
                anchors.verticalCenter: parent.verticalCenter
                icon: "chevron_left"
                size: Theme.sf(11)
                color: prevStackM.containsMouse ? Theme.primary : Theme.on_surface_variant
                MouseArea {
                    id: prevStackM
                    anchors.fill: parent
                    anchors.margins: -3
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: frame.stackShuffleRequested(-1)
                }
            }

            Repeater {
                model: Math.min(8, Math.max(0, frame.stackCount))
                delegate: Rectangle {
                    required property int index
                    readonly property bool isCur: index === frame.stackIndex
                    anchors.verticalCenter: parent.verticalCenter
                    width: isCur ? 14 : 6
                    height: 4
                    radius: Theme.shapeFull
                    color: isCur ? Theme.primary : (segM.containsMouse ? Theme.foreground : Theme.alpha(Theme.on_surface_variant, 0.45))

                    Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 120 } }

                    MouseArea {
                        id: segM
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (parent.isCur) frame.stackShuffleRequested(1);
                            else frame.stackSelectRequested(parent.index);
                        }
                    }
                }
            }

            M3Icon {
                anchors.verticalCenter: parent.verticalCenter
                icon: "chevron_right"
                size: Theme.sf(11)
                color: nextStackM.containsMouse ? Theme.primary : Theme.on_surface_variant
                MouseArea {
                    id: nextStackM
                    anchors.fill: parent
                    anchors.margins: -3
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: frame.stackShuffleRequested(1)
                }
            }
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
