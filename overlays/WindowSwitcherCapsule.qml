import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import ".."
import "WindowSwitcherHelpers.js" as Helpers

// Floating window switcher capsule (type-to-filter header, horizontal strip of
// WindowSwitcherCard items, and selected-window caption).
Rectangle {
    id: capsule

    property bool open: false
    property bool entered: false
    property string filterQuery: ""
    property var windows: []
    property var filteredWindows: []
    property int selectedIndex: 0
    property bool hoverArmed: false
    property int containerWidth: 1280

    signal clearFilterRequested()
    signal cardHovered(int idx, bool armHover)
    signal cardActivated(int idx)
    signal cardCloseRequested(string address)

    function findWaylandToplevel(addr) {
        const key = Helpers.normAddr(addr);
        if (!key || !Hyprland.toplevels || !Hyprland.toplevels.values) return null;
        const vals = Hyprland.toplevels.values;
        for (let i = 0; i < vals.length; i++) {
            const tl = vals[i];
            if (tl && Helpers.normAddr(tl.address) === key) return tl.wayland;
        }
        return null;
    }

    readonly property int shownCount: filteredWindows ? filteredWindows.length : 0
    readonly property int maxVisible: Math.max(1, Math.min(Math.max(1, shownCount), 6))
    readonly property int tileW: 184
    readonly property int tileH: 124
    readonly property int tileGap: 10
    readonly property int stripWidth: maxVisible * tileW + (maxVisible - 1) * tileGap

    visible: open
    width: Math.min(containerWidth - 64, Math.max(280, stripWidth + 28))
    height: capsuleCol.implicitHeight + 24
    radius: Theme.windowRounding
    color: Theme.alpha(Theme.surface, 0.95)
    border.width: 1
    border.color: Theme.alpha(Theme.outline_variant, 0.95)

    opacity: entered ? 1.0 : 0.0
    scale: entered ? 1.0 : 0.96
    Behavior on opacity { NumberAnimation { duration: 145; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 165; easing.type: Easing.OutCubic } }

    MouseArea { anchors.fill: parent }

    ColumnLayout {
        id: capsuleCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 10

        // Type-to-filter header bar (appears automatically as soon as you type)
        Rectangle {
            visible: capsule.filterQuery.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            radius: Theme.windowRounding
            color: Theme.alpha(Theme.surface_variant, 0.78)
            border.width: 1
            border.color: Theme.alpha(Theme.primary, 0.55)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 8

                Text {
                    text: Theme.icon("search")
                    color: Theme.primary
                    font.family: Theme.iconFontFor("search")
                    font.pixelSize: Theme.fontSize
                }
                Text {
                    Layout.fillWidth: true
                    text: capsule.filterQuery
                    elide: Text.ElideLeft
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
                Text {
                    text: capsule.filteredWindows.length + "/" + capsule.windows.length
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                }
                Rectangle {
                    width: 18
                    height: 18
                    radius: Theme.windowRounding
                    color: clrFilterM.containsMouse ? Theme.surface : "transparent"
                    Accessible.role: Accessible.Button
                    Accessible.name: "Clear window filter"
                    Text {
                        anchors.centerIn: parent
                        text: Theme.icon("x")
                        color: Theme.on_surface_variant
                        font.family: Theme.iconFontFor("x")
                        font.pixelSize: Theme.fontSizeSmall
                    }
                    MouseArea {
                        id: clrFilterM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: capsule.clearFilterRequested()
                    }
                }
            }
        }

        // Empty filter match message
        Text {
            visible: capsule.filteredWindows.length === 0
            Layout.fillWidth: true
            Layout.topMargin: 10
            Layout.bottomMargin: 10
            horizontalAlignment: Text.AlignHCenter
            text: "No windows match \"" + capsule.filterQuery + "\""
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }

        // Horizontal strip of live ScreencopyView window previews
        ListView {
            id: strip
            visible: capsule.filteredWindows.length > 0
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Math.min(capsule.width - 24, Math.max(capsule.tileW, capsule.filteredWindows.length * (capsule.tileW + capsule.tileGap) - capsule.tileGap))
            Layout.preferredHeight: capsule.tileH
            orientation: ListView.Horizontal
            spacing: capsule.tileGap
            clip: true
            model: capsule.open ? capsule.filteredWindows : []
            currentIndex: capsule.selectedIndex
            highlightFollowsCurrentItem: true
            boundsBehavior: Flickable.StopAtBounds

            onCurrentIndexChanged: {
                if (currentIndex >= 0 && currentIndex < count) {
                    positionViewAtIndex(currentIndex, ListView.Contain);
                }
            }

            delegate: WindowSwitcherCard {
                required property var modelData
                required property int index
                width: capsule.tileW
                height: capsule.tileH
                winData: modelData
                itemIndex: index
                selected: capsule.selectedIndex === index
                wlHandle: capsule.findWaylandToplevel(modelData.address)
                liveOpen: capsule.open
                hoverArmed: capsule.hoverArmed
                onHovered: (idx, arm) => capsule.cardHovered(idx, arm)
                onActivated: (idx) => capsule.cardActivated(idx)
                onCloseRequested: (addr) => capsule.cardCloseRequested(addr)
            }
        }

        // Selected window footer + crisp Brutalist keycap hints
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            readonly property var curWin: (capsule.selectedIndex >= 0 && capsule.selectedIndex < capsule.filteredWindows.length)
                ? capsule.filteredWindows[capsule.selectedIndex] : null

            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: parent.curWin
                      ? (parent.curWin.title + "  ·  " + (parent.curWin.minimized ? "Minimized (restore)" : ("WS " + Helpers.romanWs(parent.curWin.wsId, parent.curWin.wsName))))
                      : (capsule.filterQuery.length > 0 ? "Esc to clear filter" : "")
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Row {
                spacing: 6
                visible: capsule.filteredWindows.length > 0

                Rectangle {
                    width: cntLbl.implicitWidth + 10
                    height: 18
                    color: Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: Theme.outline_variant
                    Text {
                        id: cntLbl
                        anchors.centerIn: parent
                        text: (capsule.selectedIndex + 1) + "/" + capsule.filteredWindows.length
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                    }
                }

                Rectangle {
                    width: hintLbl.implicitWidth + 10
                    height: 18
                    color: Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: Theme.outline_variant
                    Text {
                        id: hintLbl
                        anchors.centerIn: parent
                        text: "TYPE FILTER · ESC"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(8)
                        font.bold: true
                        font.letterSpacing: 0.5
                    }
                }
            }
        }
    }
}
