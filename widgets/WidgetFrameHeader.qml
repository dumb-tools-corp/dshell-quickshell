import QtQuick
import QtQuick.Layouts
import ".."

// Compact draggable header bar for desktop WidgetFrame (icon, title, extra actions,
// stack switcher dot pill, expand/collapse toggle, and hide button).
Rectangle {
    id: headerBar

    required property var frame
    property alias headerActions: extraHeaderSlot.data
    readonly property bool stackPillHovered: stackPillHover.hovered

    Layout.fillWidth: true
    Layout.preferredHeight: 28
    color: frame.hovered || frame.dragging ? Theme.alpha(Theme.surface_variant, 0.72) : "transparent"

    Behavior on color { ColorAnimation { duration: 120 } }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        cursorShape: headerBar.frame.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property real pressX: 0
        property real pressY: 0
        property real startX: 0
        property real startY: 0
        property bool moved: false
        onPressed: (mouse) => {
            const f = headerBar.frame;
            f.activated();
            if ((mouse.modifiers & Qt.ShiftModifier) || (mouse.modifiers & Qt.ControlModifier)) {
                f.selectionToggled(true);
                return;
            }
            f.dragging = true;
            moved = false;
            const pt = mapToItem(f.parent, mouse.x, mouse.y);
            pressX = pt.x;
            pressY = pt.y;
            startX = f.x;
            startY = f.y;
            if (f.selected) f.groupDragStarted();
        }
        onPositionChanged: (mouse) => {
            const f = headerBar.frame;
            if (!f.dragging || !(mouse.buttons & Qt.LeftButton)) return;
            const pt = mapToItem(f.parent, mouse.x, mouse.y);
            const dx = pt.x - pressX;
            const dy = pt.y - pressY;
            if (Math.abs(dx) > 2 || Math.abs(dy) > 2) moved = true;
            f.applyDraggedPosition(startX + dx, startY + dy, (mouse.modifiers & Qt.AltModifier));
            if (f.selected) f.groupDragMoved(f.x - startX, f.y - startY);
            else if (moved) f.singleDragMoved(f.x, f.y, f.width, f.height);
        }
        onDoubleClicked: headerBar.frame.toggleExpanded()
        onReleased: {
            const f = headerBar.frame;
            if (!f.dragging) return;
            f.dragging = false;
            f.dragEnded();
            if (!moved) return;
            if (f.selected) {
                f.groupDragEnded();
            } else {
                const c = f.clampPosition(f.x, f.y, f.width, f.height);
                f.x = c.x;
                f.y = c.y;
                f.geometryCommitted(c.x, c.y, f.width, f.height, f.expanded);
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 6
        spacing: 6

        M3Icon {
            icon: headerBar.frame.icon
            color: Theme.primary
            size: Theme.fontSize
        }

        Text {
            Layout.fillWidth: true
            text: headerBar.frame.title
            elide: Text.ElideRight
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
            font.bold: true
            font.letterSpacing: 0.7
        }

        Row {
            id: extraHeaderSlot
            spacing: 2
            visible: children.length > 0
        }

        // Stack indicator dot pill (click dot to jump, click pill / scroll to shuffle, right-click to unstack)
        Rectangle {
            id: stackPill
            visible: headerBar.frame.stackCount > 1
            Layout.preferredWidth: stackDotsRow.implicitWidth + 10
            Layout.preferredHeight: 18
            radius: 9
            color: stackPillHover.hovered ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.surface_variant, 0.72)
            border.width: 1
            border.color: stackPillHover.hovered ? Theme.primary : Theme.alpha(Theme.outline, 0.45)

            HoverHandler {
                id: stackPillHover
                cursorShape: Qt.PointingHandCursor
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton) headerBar.frame.stackUnstackRequested();
                    else headerBar.frame.stackShuffleRequested(1);
                }
                onWheel: (wheel) => {
                    headerBar.frame.stackShuffleRequested(wheel.angleDelta.y < 0 ? 1 : -1);
                }
            }

            Row {
                id: stackDotsRow
                anchors.centerIn: parent
                spacing: 3
                z: 2

                Repeater {
                    model: Math.min(8, Math.max(0, headerBar.frame.stackCount))
                    delegate: Item {
                        id: dotSlot
                        required property int index
                        readonly property bool isCur: index === headerBar.frame.stackIndex
                        width: isCur ? 11 : 7
                        height: 14
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            anchors.centerIn: parent
                            width: dotSlot.isCur ? 9 : 5
                            height: 5
                            radius: 2.5
                            color: dotSlot.isCur ? Theme.primary : Theme.alpha(Theme.on_surface_variant, 0.55)
                            Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: 140 } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) headerBar.frame.stackUnstackRequested();
                                else if (dotSlot.isCur) headerBar.frame.stackShuffleRequested(1);
                                else headerBar.frame.stackSelectRequested(dotSlot.index);
                            }
                            onWheel: (wheel) => {
                                headerBar.frame.stackShuffleRequested(wheel.angleDelta.y < 0 ? 1 : -1);
                            }
                        }
                    }
                }
            }
        }

        // Expand / collapse toggle
        Rectangle {
            width: 20
            height: 20
            radius: Theme.controlRadius
            opacity: headerBar.frame.hovered || headerBar.frame.expanded ? 1.0 : 0.45
            color: expandMouse.containsMouse ? Theme.alpha(Theme.primary, 0.22) : "transparent"
            Accessible.role: Accessible.Button
            Accessible.name: (headerBar.frame.expanded ? "Collapse " : "Expand ") + headerBar.frame.title

            Behavior on opacity { NumberAnimation { duration: 120 } }

            M3Icon {
                anchors.centerIn: parent
                icon: headerBar.frame.expanded ? "fullscreen_exit" : "fullscreen"
                color: expandMouse.containsMouse ? Theme.primary : Theme.on_surface_variant
                size: Theme.fontSizeSmall
            }

            MouseArea {
                id: expandMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: headerBar.frame.toggleExpanded()
            }
        }

        // Hide widget button
        Rectangle {
            width: 20
            height: 20
            radius: Theme.controlRadius
            opacity: headerBar.frame.hovered ? 0.95 : 0.0
            visible: opacity > 0.02
            color: closeMouse.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"
            Accessible.role: Accessible.Button
            Accessible.name: "Hide " + headerBar.frame.title

            Behavior on opacity { NumberAnimation { duration: 120 } }

            M3Icon {
                anchors.centerIn: parent
                icon: "close"
                color: closeMouse.containsMouse ? Theme.error : Theme.on_surface_variant
                size: Theme.fontSizeSmall
            }

            MouseArea {
                id: closeMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: headerBar.frame.closeRequested()
            }
        }
    }
}
