import QtQuick
import QtQuick.Controls
import ".."

Item {
    id: sheet

    property bool open: false
    property var actions: []
    property int actionIndex: 0

    // Cascading submenu state (e.g. Wallpapers -> Monitors > Display list)
    property int submenuParentIndex: -1
    property int submenuIndex: 0
    readonly property var submenuActions: (submenuParentIndex >= 0 && sheet.actions && submenuParentIndex < sheet.actions.length
        && sheet.actions[submenuParentIndex] && Array.isArray(sheet.actions[submenuParentIndex].submenu))
        ? sheet.actions[submenuParentIndex].submenu
        : []
    readonly property bool submenuOpen: sheet.open && submenuActions.length > 0

    readonly property int rowHeight: 28
    readonly property int rowSpacing: 1
    readonly property int actionCount: sheet.actions ? sheet.actions.length : 0
    readonly property int contentHeight: actionCount > 0 ? actionCount * rowHeight + (actionCount - 1) * rowSpacing : 0
    readonly property bool anyHasSubmenu: (sheet.actions || []).some(a => a && Array.isArray(a.submenu) && a.submenu.length > 0)
    // Keep long action lists (e.g. Steam's desktop actions) compact: about 10 rows max.
    readonly property int maxPanelHeight: Math.min(320, Math.max(112, sheet.height - 64))
    readonly property int panelHeight: Math.min(contentHeight + 8, maxPanelHeight)
    readonly property var actionLabels: (sheet.actions || []).map(a => String(a && a.label ? a.label : ""))
    readonly property real fittedWidth: Math.ceil(actionMetrics.widest + (anyHasSubmenu ? 48 : 32))
    readonly property real maxPanelWidth: sheet.width > 0 ? Math.max(140, sheet.width - 28) : 340

    readonly property int subCount: sheet.submenuActions.length
    readonly property int subContentHeight: subCount > 0 ? subCount * rowHeight + (subCount - 1) * rowSpacing : 0
    readonly property int subPanelHeight: Math.min(subContentHeight + 8, maxPanelHeight)
    readonly property var subLabels: (sheet.submenuActions || []).map(a => String(a && a.label ? a.label : ""))
    readonly property real subFittedWidth: Math.ceil(subMetrics.widest + 32)

    signal dismissed()
    signal hoveredIndexChanged(int idx)
    signal actionTriggered(var action)

    anchors.fill: parent
    visible: (sheet.open || panel.opacity > 0.01) && sheet.actions && sheet.actions.length > 0
    z: 98

    ContextMenuMetrics {
        id: actionMetrics
        labels: sheet.open ? sheet.actionLabels : []
        pixelSize: Theme.fontSizeSmall
    }

    ContextMenuMetrics {
        id: subMetrics
        labels: sheet.submenuOpen ? sheet.subLabels : []
        pixelSize: Theme.fontSizeSmall
    }

    function openSubmenuForCurrent() {
        const list = sheet.actions || [];
        if (sheet.actionIndex < 0 || sheet.actionIndex >= list.length) return false;
        const a = list[sheet.actionIndex];
        if (a && Array.isArray(a.submenu) && a.submenu.length > 0) {
            sheet.submenuParentIndex = sheet.actionIndex;
            sheet.submenuIndex = 0;
            return true;
        }
        return false;
    }

    function closeSubmenu() {
        if (sheet.submenuParentIndex < 0) return false;
        sheet.submenuParentIndex = -1;
        sheet.submenuIndex = 0;
        return true;
    }

    function moveSubmenu(delta) {
        const n = sheet.submenuActions.length;
        if (n <= 0) return;
        sheet.submenuIndex = (sheet.submenuIndex + delta + n) % n;
        Qt.callLater(sheet.ensureSubmenuVisible);
    }

    function currentSubmenuAction() {
        const list = sheet.submenuActions;
        if (!list || list.length === 0) return null;
        return list[Math.max(0, Math.min(sheet.submenuIndex, list.length - 1))];
    }

    function ensureActionVisible() {
        if (!actionList || actionList.count === 0) return;
        const idx = Math.max(0, Math.min(sheet.actionIndex, actionList.count - 1));
        actionList.positionViewAtIndex(idx, ListView.Contain);
    }

    function ensureSubmenuVisible() {
        if (!subActionList || subActionList.count === 0) return;
        const idx = Math.max(0, Math.min(sheet.submenuIndex, subActionList.count - 1));
        subActionList.positionViewAtIndex(idx, ListView.Contain);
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

    onOpenChanged: {
        if (sheet.open) {
            sheet.submenuParentIndex = -1;
            sheet.submenuIndex = 0;
            Qt.callLater(sheet.ensureActionVisible);
        } else {
            sheet.submenuParentIndex = -1;
            sheet.submenuIndex = 0;
        }
    }
    onActionIndexChanged: if (sheet.open) Qt.callLater(sheet.ensureActionVisible)
    onActionsChanged: {
        sheet.submenuParentIndex = -1;
        sheet.submenuIndex = 0;
        if (sheet.open) Qt.callLater(sheet.ensureActionVisible);
    }

    // Scrim fades in behind the options menu
    Rectangle {
        anchors.fill: parent
        color: Theme.alpha(Theme.background, 0.34)
        opacity: sheet.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
    }

    // Dismiss backdrop when options menu is open
    MouseArea {
        anchors.fill: parent
        enabled: sheet.open
        hoverEnabled: true
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onWheel: (wheel) => { wheel.accepted = true; }
        onClicked: sheet.dismissed()
    }

    // ---- Cascading Submenu (opens to the left of the primary context menu) ----
    Rectangle {
        id: subPanel
        z: 100
        anchors.right: panel.left
        anchors.rightMargin: 6
        anchors.bottom: panel.bottom
        width: Math.min(Math.max(140, sheet.width - panel.width - 34), Math.max(168, sheet.subFittedWidth))
        height: sheet.subPanelHeight
        radius: Theme.launcherCardRadius
        color: Theme.bg1
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor
        clip: true
        visible: sheet.submenuOpen || opacity > 0.01

        opacity: sheet.submenuOpen ? 1 : 0
        scale: sheet.submenuOpen ? 1 : 0.95
        transformOrigin: Item.BottomRight
        Behavior on opacity { NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
        Behavior on scale { NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easingDecelerate } }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            onWheel: (wheel) => { wheel.accepted = true; }
        }

        ListView {
            id: subActionList
            anchors.fill: parent
            anchors.margins: 4
            clip: true
            spacing: sheet.rowSpacing
            boundsBehavior: Flickable.StopAtBounds
            model: sheet.submenuActions
            ScrollBar.vertical: BaseScrollBar {}

            delegate: Rectangle {
                id: subAct
                required property var modelData
                required property int index
                readonly property bool isCur: index === sheet.submenuIndex
                width: subActionList.width
                height: sheet.rowHeight
                radius: Theme.launcherControlRadius
                color: {
                    if (subActM.pressed) return Theme.subtleBgPressed;
                    if (isCur || subActM.containsMouse) return Theme.subtleBgHover;
                    return Theme.subtleBg;
                }
                Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.spaceS
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.spaceS
                    text: subAct.modelData.label || ""
                    elide: Text.ElideRight
                    color: (subAct.isCur || subActM.containsMouse) ? Theme.fg1 : Theme.fg2
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }

                MouseArea {
                    id: subActM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: sheet.submenuIndex = subAct.index
                    onPositionChanged: sheet.submenuIndex = subAct.index
                    onClicked: sheet.actionTriggered(subAct.modelData)
                }
            }
        }
    }

    // ---- Base UI Actions Menu (Ctrl+B / Ctrl+K / right click)
    Rectangle {
        id: panel
        z: 99
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 14
        anchors.bottomMargin: 10
        width: Math.min(sheet.maxPanelWidth, Math.max(176, sheet.fittedWidth))
        height: sheet.panelHeight
        radius: Theme.launcherCardRadius
        color: Theme.bg1
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor
        clip: true

        opacity: sheet.open ? 1 : 0
        scale: sheet.open ? 1 : 0.94
        transformOrigin: Item.BottomRight
        transform: Translate {
            id: panelShift
            y: sheet.open ? 0 : 10
            Behavior on y {
                NumberAnimation {
                    duration: Theme.durationNormal
                    easing.type: Theme.easingDecelerate
                }
            }
        }
        Behavior on opacity { NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.durationNormal
                easing.type: Theme.easingDecelerate
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            onWheel: (wheel) => sheet.handleWheel(wheel)
        }

        ListView {
            id: actionList
            anchors.fill: parent
            anchors.margins: 4
            clip: true
            spacing: sheet.rowSpacing
            boundsBehavior: Flickable.StopAtBounds
            model: sheet.actions || []
            ScrollBar.vertical: BaseScrollBar {}

            delegate: Rectangle {
                id: act
                required property var modelData
                required property int index
                readonly property bool hasSubmenu: Array.isArray(act.modelData && act.modelData.submenu) && act.modelData.submenu.length > 0
                readonly property bool isCur: index === sheet.actionIndex
                readonly property bool isSubOwner: sheet.submenuOpen && sheet.submenuParentIndex === index
                readonly property bool isDanger: !!(act.modelData && act.modelData.confirm)
                width: actionList.width
                height: sheet.rowHeight
                radius: Theme.launcherControlRadius
                color: {
                    if (actM.pressed) return act.isDanger ? Theme.alpha(Theme.error, 0.20) : Theme.subtleBgPressed;
                    if (isCur || isSubOwner || actM.containsMouse) return act.isDanger ? Theme.alpha(Theme.error, 0.14) : Theme.subtleBgHover;
                    return Theme.subtleBg;
                }
                Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.spaceS
                    anchors.right: parent.right
                    anchors.rightMargin: act.hasSubmenu ? 28 : Theme.spaceS
                    text: act.modelData.label || ""
                    elide: Text.ElideRight
                    color: act.isDanger ? Theme.error : ((act.isCur || act.isSubOwner || actM.containsMouse) ? Theme.fg1 : Theme.fg2)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }

                BaseIcon {
                    visible: act.hasSubmenu
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.spaceS
                    anchors.verticalCenter: parent.verticalCenter
                    icon: (act.modelData && act.modelData.icon) ? String(act.modelData.icon) : "chevron-right"
                    size: Theme.sf(13)
                    color: (act.isCur || act.isSubOwner) ? Theme.fg1 : Theme.fg3
                }

                MouseArea {
                    id: actM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: {
                        sheet.hoveredIndexChanged(act.index);
                        if (act.hasSubmenu) {
                            sheet.submenuParentIndex = act.index;
                            sheet.submenuIndex = 0;
                        } else if (sheet.submenuParentIndex >= 0) {
                            sheet.submenuParentIndex = -1;
                        }
                    }
                    onPositionChanged: sheet.hoveredIndexChanged(act.index)
                    onClicked: {
                        if (act.hasSubmenu) {
                            sheet.submenuParentIndex = act.index;
                            sheet.submenuIndex = 0;
                            return;
                        }
                        sheet.actionTriggered(act.modelData);
                    }
                    onWheel: (wheel) => sheet.handleWheel(wheel)
                }
            }
        }
    }
}
