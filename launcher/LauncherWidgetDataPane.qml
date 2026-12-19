import QtQuick
import ".."

// Integrated Agnostic Widget Data Inspector Pane with floating context menu (extracted from Launcher.qml).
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
        actionMetrics.widest + 20,
        titleMetrics.widest + 20
    ) + 12)
    readonly property real maxPanelWidth: pane.width > 0 ? Math.max(140, pane.width - 28) : 360

    signal contextRequested(string title, var actions)
    signal contextClosed()
    signal contextIndexHovered(int idx)
    signal contextActionTriggered(var action)

    ContextMenuMetrics {
        id: actionMetrics
        labels: pane.actionLabels
        pixelSize: Theme.fontSize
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
        anchors.margins: 12
        contentWidth: width
        contentHeight: widgetDataLoader.item ? widgetDataLoader.item.implicitHeight : 0
        boundsBehavior: Flickable.StopAtBounds
        clip: true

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
        width: Math.min(pane.maxPanelWidth, Math.max(140, pane.fittedWidth))
        height: wdCtxCol.implicitHeight + 12
        radius: Theme.popupRadius
        color: Theme.surface_variant
        border.width: 1
        border.color: Theme.outline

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
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
            }

            Repeater {
                model: pane.ctxActions
                delegate: Rectangle {
                    id: wdAct
                    required property var modelData
                    required property int index
                    readonly property bool hi: index === pane.ctxIndex || wdActM.containsMouse
                    width: wdCtxCol.width
                    height: 30
                    radius: Config.cornerRadius
                    color: hi ? Theme.alpha(Theme.primary, 0.22) : "transparent"
                    border.width: hi ? 1 : 0
                    border.color: Theme.alpha(Theme.primary, 0.5)
                    Accessible.role: Accessible.MenuItem
                    Accessible.name: String(wdAct.modelData.label || "")
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        elide: Text.ElideRight
                        text: wdAct.modelData.label
                        color: wdAct.modelData.danger ? Theme.error : Theme.on_surface
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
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
