import QtQuick
import QtQuick.Controls
import ".."

// Integrated Agnostic Widget Data Inspector Pane with Base UI floating context menu.
Item {
    id: pane
    property bool active: false
    property string searchQuery: ""
    property bool ctxOpen: false
    property string ctxTitle: ""
    property var ctxActions: []
    property int ctxIndex: 0
    readonly property alias viewItem: widgetDataLoader.item

    readonly property var actionLabels: (pane.ctxActions || []).map(a => String(a && a.label ? a.label : ""))
    readonly property real fittedWidth: Math.ceil(Math.max(
        actionMetrics.widest + 24,
        titleMetrics.widest + 24
    ) + 12)
    readonly property real maxPanelWidth: pane.width > 0 ? Math.max(140, pane.width - 28) : 360

    signal contextRequested(string title, var actions)
    signal contextClosed()
    signal contextIndexHovered(int idx)
    signal contextActionTriggered(var action)

    ContextMenuMetrics {
        id: actionMetrics
        labels: pane.actionLabels
        pixelSize: Theme.fontSizeBody1
    }

    ContextMenuMetrics {
        id: titleMetrics
        labels: [String(pane.ctxTitle || "").toUpperCase()]
        pixelSize: Theme.sf(9)
        bold: true
    }

    Flickable {
        id: widgetDataFlick
        anchors.fill: parent
        anchors.margins: Theme.spaceM
        contentWidth: width
        contentHeight: widgetDataLoader.item ? widgetDataLoader.item.implicitHeight : 0
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: BaseScrollBar {}

        Loader {
            id: widgetDataLoader
            width: parent.width
            active: pane.active
            sourceComponent: WidgetDataView {
                width: parent ? parent.width : 0
                searchQuery: pane.active ? pane.searchQuery : ""
                onContextRequested: (title, actions) => pane.contextRequested(title, actions)
                onEnsureVisibleY: (yPos, hVal) => {
                    if (yPos < widgetDataFlick.contentY) {
                        widgetDataFlick.contentY = Math.max(0, yPos - 6);
                    } else if (yPos + hVal > widgetDataFlick.contentY + widgetDataFlick.height) {
                        widgetDataFlick.contentY = Math.max(0, yPos + hVal - widgetDataFlick.height + 6);
                    }
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        visible: pane.ctxOpen
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        z: 98
        onClicked: pane.contextClosed()
    }

    Rectangle {
        visible: pane.ctxOpen && pane.ctxActions.length > 0
        z: 99
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 14
        anchors.bottomMargin: 10
        width: Math.min(pane.maxPanelWidth, Math.max(168, pane.fittedWidth))
        height: wdCtxCol.implicitHeight + 12
        radius: Theme.launcherCardRadius
        color: Theme.bg1
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor

        Column {
            id: wdCtxCol
            anchors.fill: parent
            anchors.margins: 6
            spacing: 2

            Text {
                visible: pane.ctxTitle.length > 0
                width: wdCtxCol.width
                leftPadding: 10
                rightPadding: 10
                topPadding: 3
                bottomPadding: 4
                elide: Text.ElideRight
                text: pane.ctxTitle.toUpperCase()
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption2
                font.weight: Font.DemiBold
            }

            Repeater {
                model: pane.ctxActions
                delegate: Rectangle {
                    id: wdAct
                    required property var modelData
                    required property int index
                    readonly property bool isCur: index === pane.ctxIndex
                    width: wdCtxCol.width
                    height: 32
                    radius: Theme.launcherControlRadius
                    color: {
                        if (wdActM.pressed) return wdAct.modelData.danger ? Theme.alpha(Theme.error, 0.18) : Theme.subtleBgPressed;
                        if (isCur) return wdAct.modelData.danger ? Theme.alpha(Theme.error, 0.14) : Theme.subtleBgSelected;
                        if (wdActM.containsMouse) return wdAct.modelData.danger ? Theme.alpha(Theme.error, 0.10) : Theme.subtleBgHover;
                        return Theme.subtleBg;
                    }
                    Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
                    Accessible.role: Accessible.MenuItem
                    Accessible.name: String(wdAct.modelData.label || "")

                    Rectangle {
                        visible: wdAct.isCur
                        anchors.left: parent.left
                        anchors.leftMargin: Theme.spaceXXS
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.strokeThicker
                        height: 16
                        radius: Theme.radiusCircular
                        color: wdAct.modelData.danger ? Theme.error : Theme.compoundBrandBg
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: Theme.spaceM
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.spaceM
                        elide: Text.ElideRight
                        text: wdAct.modelData.label
                        color: wdAct.modelData.danger ? Theme.error : (wdAct.isCur ? Theme.fg1 : Theme.fg2)
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeBody1
                        font.weight: wdAct.isCur ? Font.DemiBold : Font.Normal
                    }
                    MouseArea {
                        id: wdActM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: pane.contextIndexHovered(wdAct.index)
                        onClicked: pane.contextActionTriggered(wdAct.modelData)
                    }
                }
            }
        }
    }
}
