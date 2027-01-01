import QtQuick
import ".."

// Floating Base UI right-click options menu overlay for WidgetsView.
Item {
    id: menuRoot

    property bool open: false
    property string title: ""
    property var actions: []
    property int actionIndex: 0

    readonly property var actionLabels: (menuRoot.actions || []).map(a => String(a && a.label ? a.label : ""))
    readonly property real fittedWidth: Math.ceil(Math.max(
        actionMetrics.widest + 24,
        titleMetrics.widest + 24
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
        pixelSize: Theme.fontSizeBody1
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
        width: Math.min(menuRoot.maxPanelWidth, Math.max(160, menuRoot.fittedWidth))
        height: ctxCol.implicitHeight + 8
        radius: Theme.launcherCardRadius
        color: Theme.bg1
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor

        Column {
            id: ctxCol
            anchors.fill: parent
            anchors.margins: 4
            spacing: 1

            Text {
                visible: menuRoot.title.length > 0
                leftPadding: 8
                topPadding: 3
                bottomPadding: 4
                text: menuRoot.title.toUpperCase()
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption2
                font.weight: Font.DemiBold
            }

            Repeater {
                model: menuRoot.actions
                delegate: Rectangle {
                    id: ctxAct
                    required property var modelData
                    required property int index
                    readonly property bool isCur: index === menuRoot.actionIndex
                    width: ctxCol.width
                    height: 28
                    radius: Theme.launcherControlRadius
                    color: {
                        if (ctxActM.pressed) return ctxAct.modelData.danger ? Theme.alpha(Theme.error, 0.20) : Theme.subtleBgPressed;
                        if (isCur || ctxActM.containsMouse) return ctxAct.modelData.danger ? Theme.alpha(Theme.error, 0.14) : Theme.subtleBgHover;
                        return Theme.subtleBg;
                    }
                    Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: Theme.spaceS
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.spaceS
                        elide: Text.ElideRight
                        text: ctxAct.modelData.label
                        color: ctxAct.modelData.danger ? Theme.error : ((ctxAct.isCur || ctxActM.containsMouse) ? Theme.fg1 : Theme.fg2)
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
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
