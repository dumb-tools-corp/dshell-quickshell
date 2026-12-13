import QtQuick
import ".."

// Floating right-click options menu overlay for WidgetsView.
Item {
    id: menuRoot

    property bool open: false
    property string title: ""
    property var actions: []
    property int actionIndex: 0

    signal closed()
    signal indexHovered(int idx)
    signal actionTriggered(var action)

    anchors.fill: parent
    visible: menuRoot.open
    z: 98

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: menuRoot.closed()
    }

    Rectangle {
        visible: menuRoot.open && menuRoot.actions && menuRoot.actions.length > 0
        z: 99
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 14
        anchors.bottomMargin: 10
        width: 260
        height: ctxCol.implicitHeight + 12
        radius: Theme.popupRadius
        color: Theme.surface_variant
        border.width: 1
        border.color: Theme.outline

        Column {
            id: ctxCol
            anchors.fill: parent
            anchors.margins: 6
            spacing: 2

            Text {
                visible: menuRoot.title.length > 0
                leftPadding: 10
                topPadding: 3
                bottomPadding: 4
                text: menuRoot.title.toUpperCase()
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
            }

            Repeater {
                model: menuRoot.actions
                delegate: Rectangle {
                    id: ctxAct
                    required property var modelData
                    required property int index
                    readonly property bool hi: index === menuRoot.actionIndex || ctxActM.containsMouse
                    width: ctxCol.width
                    height: 30
                    radius: Theme.controlRadius
                    color: hi ? Theme.primaryContainer : "transparent"
                    border.width: hi ? 1 : 0
                    border.color: Theme.alpha(Theme.primary, 0.5)

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        text: ctxAct.modelData.label
                        color: ctxAct.modelData.danger ? Theme.error : Theme.on_surface
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                    }

                    MouseArea {
                        id: ctxActM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: menuRoot.indexHovered(ctxAct.index)
                        onClicked: menuRoot.actionTriggered(ctxAct.modelData)
                    }
                }
            }
        }
    }
}
