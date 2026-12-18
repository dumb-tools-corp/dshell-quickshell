import QtQuick
import ".."

Item {
    id: sheet

    property bool open: false
    property var actions: []
    property int actionIndex: 0

    signal dismissed()
    signal hoveredIndexChanged(int idx)
    signal actionTriggered(var action)

    anchors.fill: parent
    visible: sheet.open && sheet.actions && sheet.actions.length > 0
    z: 98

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
        width: 280
        height: actionCol.implicitHeight + 12
        radius: Theme.popupRadius
        color: Theme.surface_variant
        border.width: 1
        border.color: Theme.outline

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            onWheel: (wheel) => { wheel.accepted = true; }
        }

        Column {
            id: actionCol
            anchors.fill: parent
            anchors.margins: 6
            spacing: 2

            Repeater {
                model: sheet.actions || []
                delegate: Rectangle {
                    id: act
                    required property var modelData
                    required property int index
                    width: actionCol.width
                    height: 30
                    radius: Theme.controlRadius
                    color: index === sheet.actionIndex ? Theme.primaryContainer : "transparent"
                    border.width: index === sheet.actionIndex ? 1 : 0
                    border.color: Theme.alpha(Theme.primary, 0.5)
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        text: act.modelData.label
                        color: act.modelData.confirm ? Theme.warning : Theme.on_surface
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onPositionChanged: sheet.hoveredIndexChanged(act.index)
                        onClicked: sheet.actionTriggered(act.modelData)
                    }
                }
            }
        }
    }
}
