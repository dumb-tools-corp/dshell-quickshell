import QtQuick
import ".."

// Floating right-click options menu overlay for WidgetsView.
Item {
    id: menuRoot

    property bool open: false
    property string title: ""
    property var actions: []
    property int actionIndex: 0

    readonly property var actionLabels: (menuRoot.actions || []).map(a => String(a && a.label ? a.label : ""))
    readonly property real fittedWidth: Math.ceil(Math.max(
        actionMetrics.widest + 20,
        titleMetrics.widest + 20
    ) + 12)
    readonly property real maxPanelWidth: menuRoot.width > 0 ? Math.max(140, menuRoot.width - 28) : 360

    signal closed()
    signal indexHovered(int idx)
    signal actionTriggered(var action)

    anchors.fill: parent
    visible: menuRoot.open
    z: 98

    ContextMenuMetrics {
        id: actionMetrics
        labels: menuRoot.actionLabels
        pixelSize: Theme.fontSize
    }

    ContextMenuMetrics {
        id: titleMetrics
        labels: [String(menuRoot.title || "").toUpperCase()]
        pixelSize: Theme.sf(9)
        bold: true
    }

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
        width: Math.min(menuRoot.maxPanelWidth, Math.max(140, menuRoot.fittedWidth))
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
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        elide: Text.ElideRight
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
