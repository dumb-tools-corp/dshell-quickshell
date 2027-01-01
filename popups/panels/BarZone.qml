import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Editable bar zone drop container for BarLayoutEditor.
// Drag state is owned by the controller (BarLayoutEditor), so the inline
// delegate can be rebuilt on drop without losing the active mouse grab.
Rectangle {
    id: zoneDrop

    property var controller: null
    property string zoneId: "left"
    property var items: []

    readonly property alias flow: zoneFlow
    readonly property bool dragging: !!zoneDrop.controller && !!zoneDrop.controller.dragging
    readonly property bool hover: zoneDrop.dragging && zoneDrop.controller.dragHoverZone === zoneDrop.zoneId
    readonly property bool selected: !!zoneDrop.controller && zoneDrop.controller.activeZone === zoneDrop.zoneId
    readonly property var entries: {
        const src = Array.isArray(zoneDrop.items) ? zoneDrop.items : [];
        const out = [];
        for (let i = 0; i < src.length; i++) {
            out.push({ id: String(src[i] || ""), index: i, zone: zoneDrop.zoneId });
        }
        return out;
    }

    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.minimumWidth: 58
    Layout.preferredWidth: Math.max(64, zoneDrop.items.length * 48 + 12)
    implicitHeight: Math.max(50, zoneFlow.implicitHeight + 26)
    radius: Theme.controlRadius
    color: hover
        ? Theme.alpha(Theme.primary, 0.18)
        : (selected ? Theme.alpha(Theme.primary, 0.06) : "transparent")
    border.width: hover ? 2 : (selected ? 1 : 1)
    border.color: hover
        ? Theme.primary
        : (selected ? Theme.alpha(Theme.primary, 0.55) : Theme.alpha(Theme.outline_variant, 0.45))

    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFaster } }

    function beginDrag(chip) {
        if (!zoneDrop.controller) return;
        zoneDrop.controller.dragging = true;
        zoneDrop.controller.dragId = chip.chipId;
        zoneDrop.controller.dragFromZone = chip.chipZone;
        zoneDrop.controller.dragFromIndex = chip.chipIndex;
        zoneDrop.controller.dragOverPool = false;
        zoneDrop.controller.dragHoverZone = "";
        zoneDrop.controller.dragInsertIndex = -1;
    }

    Text {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 6
        text: (zoneDrop.controller ? zoneDrop.controller.zoneLabel(zoneDrop.zoneId) : zoneDrop.zoneId).toUpperCase()
        font.family: Theme.fontFamily
        font.pixelSize: Theme.sf(8)
        font.bold: true
        font.letterSpacing: 0.8
        color: zoneDrop.hover || zoneDrop.selected ? Theme.primary : Theme.outline
    }

    Rectangle {
        visible: zoneDrop.hover || zoneDrop.selected
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 5
        implicitWidth: zoneTagLbl.implicitWidth + 8
        implicitHeight: 14
        radius: Theme.radiusSm
        color: zoneDrop.hover ? Theme.primary : Theme.alpha(Theme.primary, 0.16)

        Text {
            id: zoneTagLbl
            anchors.centerIn: parent
            text: zoneDrop.hover ? "DROP HERE" : "ACTIVE"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(7)
            font.bold: true
            font.letterSpacing: 0.6
            color: zoneDrop.hover ? Theme.on_primary : Theme.primary
        }
    }

    Text {
        visible: zoneDrop.items.length === 0
        anchors.centerIn: parent
        text: zoneDrop.hover ? "Drop here" : "Empty"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.sf(9)
        color: zoneDrop.hover ? Theme.primary : Theme.outline
    }

    Flow {
        id: zoneFlow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        anchors.topMargin: 20
        spacing: 4

        Repeater {
            model: zoneDrop.entries
            delegate: Rectangle {
                id: chip
                required property var modelData
                readonly property string chipId: String(chip.modelData && chip.modelData.id !== undefined ? chip.modelData.id : "")
                readonly property string chipZone: String(chip.modelData && chip.modelData.zone !== undefined ? chip.modelData.zone : "")
                readonly property int chipIndex: (chip.modelData && chip.modelData.index !== undefined) ? chip.modelData.index : -1
                readonly property int itemIndex: chip.chipIndex
                readonly property var meta: Config.barMeta(chip.chipId)
                readonly property bool isBeingDragged: zoneDrop.dragging
                    && zoneDrop.controller.dragFromZone === chip.chipZone
                    && zoneDrop.controller.dragFromIndex === chip.chipIndex
                readonly property bool showBeforeIndicator: zoneDrop.dragging
                    && zoneDrop.controller.dragHoverZone === chip.chipZone
                    && zoneDrop.controller.dragInsertIndex === chip.chipIndex
                    && !(zoneDrop.controller.dragFromZone === chip.chipZone
                        && (zoneDrop.controller.dragFromIndex === chip.chipIndex
                            || zoneDrop.controller.dragFromIndex === chip.chipIndex - 1))
                readonly property bool showAfterIndicator: zoneDrop.dragging
                    && zoneDrop.controller.dragHoverZone === chip.chipZone
                    && chip.chipIndex === zoneDrop.items.length - 1
                    && zoneDrop.controller.dragInsertIndex === zoneDrop.items.length
                    && !(zoneDrop.controller.dragFromZone === chip.chipZone
                        && zoneDrop.controller.dragFromIndex === chip.chipIndex)

                implicitWidth: chipRow.implicitWidth + 12
                implicitHeight: 24
                radius: Theme.controlRadius
                color: isBeingDragged
                    ? Theme.alpha(Theme.primary, 0.10)
                    : (chipMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surface)
                border.width: 1
                border.color: isBeingDragged ? Theme.primary : (chipMouse.containsMouse ? Theme.primary : Theme.outline_variant)
                opacity: isBeingDragged ? 0.45 : 1.0

                Rectangle {
                    visible: chip.showBeforeIndicator
                    x: -4; y: 3; width: 2; height: parent.height - 6
                    color: Theme.primary
                }
                Rectangle {
                    visible: chip.showAfterIndicator
                    x: parent.width + 2; y: 3; width: 2; height: parent.height - 6
                    color: Theme.primary
                }

                Row {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: 4

                    BaseIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: chip.chipId !== "sep"
                        icon: chip.meta.icon
                        size: Theme.sf(11)
                        color: Theme.primary
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: chip.chipId === "sep" ? "│" : chip.meta.shortLabel
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                        color: chip.chipId === "sep" ? Theme.fg3 : Theme.fg1
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14
                        height: 14
                        radius: Theme.radiusSm
                        color: rmM.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"

                        BaseIcon {
                            anchors.centerIn: parent
                            icon: "x"
                            size: Theme.sf(9)
                            color: rmM.containsMouse ? Theme.error : Theme.fg3
                        }

                        MouseArea {
                            id: rmM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Config.barRemoveAt(chip.chipZone, chip.chipIndex)
                        }
                    }
                }

                MouseArea {
                    id: chipMouse
                    anchors.fill: parent
                    anchors.rightMargin: 16
                    hoverEnabled: true
                    preventStealing: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: zoneDrop.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property real pressX: 0
                    property real pressY: 0
                    property bool moved: false

                    onPressed: (mouse) => {
                        if (mouse.button === Qt.LeftButton) {
                            const p = chipMouse.mapToItem(null, mouse.x, mouse.y);
                            pressX = p.x;
                            pressY = p.y;
                            moved = false;
                        }
                    }
                    onPositionChanged: (mouse) => {
                        if (!(mouse.buttons & Qt.LeftButton)) return;
                        const p = chipMouse.mapToItem(null, mouse.x, mouse.y);
                        if (!moved && Math.hypot(p.x - pressX, p.y - pressY) > 6) {
                            moved = true;
                            zoneDrop.beginDrag(chip);
                        }
                        if (moved && zoneDrop.controller) zoneDrop.controller.updateDragTarget(p.x, p.y);
                    }
                    onReleased: {
                        if (moved && zoneDrop.controller) zoneDrop.controller.commitDrag();
                    }
                    onCanceled: {
                        moved = false;
                        if (zoneDrop.controller) zoneDrop.controller.clearDrag();
                    }
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton) {
                            Config.barRemoveAt(chip.chipZone, chip.chipIndex);
                        }
                    }
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: {
            if (zoneDrop.controller) zoneDrop.controller.activeZone = zoneDrop.zoneId;
        }
    }
}
