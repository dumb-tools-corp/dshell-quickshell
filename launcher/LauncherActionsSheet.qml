import QtQuick
import ".."

Item {
    id: sheet

    property bool open: false
    property var actions: []
    property int actionIndex: 0

    readonly property int rowHeight: 30
    readonly property int rowSpacing: 2
    readonly property int actionCount: sheet.actions ? sheet.actions.length : 0
    readonly property int contentHeight: actionCount > 0 ? actionCount * rowHeight + (actionCount - 1) * rowSpacing : 0
    // Keep long action lists (e.g. Steam's desktop actions) compact: about 10 rows max.
    readonly property int maxPanelHeight: Math.min(330, Math.max(120, sheet.height - 88))
    readonly property int panelHeight: Math.min(contentHeight + 12, maxPanelHeight)
    readonly property var actionLabels: (sheet.actions || []).map(a => String(a && a.label ? a.label : ""))
    readonly property real fittedWidth: Math.ceil(actionMetrics.widest + 38)
    readonly property real maxPanelWidth: sheet.width > 0 ? Math.max(140, sheet.width - 28) : 360

    signal dismissed()
    signal hoveredIndexChanged(int idx)
    signal actionTriggered(var action)

    anchors.fill: parent
    visible: sheet.open && sheet.actions && sheet.actions.length > 0
    z: 98

    ContextMenuMetrics {
        id: actionMetrics
        labels: sheet.open ? sheet.actionLabels : []
        pixelSize: Theme.fontSize
    }

    function ensureActionVisible() {
        if (!actionList || actionList.count === 0) return;
        const idx = Math.max(0, Math.min(sheet.actionIndex, actionList.count - 1));
        actionList.positionViewAtIndex(idx, ListView.Contain);
    }

    function handleWheel(wheel) {
        if (!actionList) return;
        const dy = (wheel.angleDelta && wheel.angleDelta.y !== 0)
            ? wheel.angleDelta.y
            : (wheel.pixelDelta ? wheel.pixelDelta.y : 0);
        if (dy !== 0) {
            const maxY = Math.max(0, actionList.contentHeight - actionList.height);
            actionList.contentY = Math.max(0, Math.min(maxY, actionList.contentY - dy * 0.5));
        }
        wheel.accepted = true;
    }

    onOpenChanged: if (sheet.open) Qt.callLater(sheet.ensureActionVisible)
    onActionIndexChanged: if (sheet.open) Qt.callLater(sheet.ensureActionVisible)
    onActionsChanged: if (sheet.open) Qt.callLater(sheet.ensureActionVisible)

    // Dismiss backdrop when options menu is open
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onWheel: (wheel) => { wheel.accepted = true; }
        onClicked: sheet.dismissed()
    }

    // ---- actions panel (Ctrl+B / Ctrl+K / right click)
    Rectangle {
        z: 99
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 14
        anchors.bottomMargin: 44
        width: Math.min(sheet.maxPanelWidth, Math.max(140, sheet.fittedWidth))
        height: sheet.panelHeight
        radius: Theme.popupRadius
        color: Theme.surface_variant
        border.width: 1
        border.color: Theme.outline

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            onWheel: (wheel) => sheet.handleWheel(wheel)
        }

        ListView {
            id: actionList
            anchors.fill: parent
            anchors.margins: 6
            clip: true
            spacing: sheet.rowSpacing
            boundsBehavior: Flickable.StopAtBounds
            model: sheet.actions || []

            delegate: Rectangle {
                id: act
                required property var modelData
                required property int index
                width: actionList.width
                height: sheet.rowHeight
                radius: Theme.controlRadius
                color: index === sheet.actionIndex ? Theme.primaryContainer : "transparent"
                border.width: index === sheet.actionIndex ? 1 : 0
                border.color: Theme.alpha(Theme.primary, 0.5)
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    text: act.modelData.label || ""
                    elide: Text.ElideRight
                    color: act.modelData.confirm ? Theme.warning : Theme.on_surface
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: sheet.hoveredIndexChanged(act.index)
                    onPositionChanged: sheet.hoveredIndexChanged(act.index)
                    onClicked: sheet.actionTriggered(act.modelData)
                    onWheel: (wheel) => sheet.handleWheel(wheel)
                }
            }
        }

        // Slim scroll indicator when the action list is capped
        Rectangle {
            visible: actionList.contentHeight > actionList.height + 0.5
            anchors.right: parent.right
            anchors.rightMargin: 3
            anchors.top: actionList.top
            anchors.bottom: actionList.bottom
            width: 3
            radius: 1.5
            color: Theme.alpha(Theme.on_surface_variant, 0.12)

            Rectangle {
                width: parent.width
                radius: parent.radius
                color: Theme.alpha(Theme.on_surface_variant, 0.55)
                height: Math.max(16, actionList.height * actionList.visibleArea.heightRatio)
                y: actionList.visibleArea.yPosition * actionList.height
            }
        }
    }
}
