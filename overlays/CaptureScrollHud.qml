import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

// Non-blocking floating HUD for scrolling screenshot capture (extracted from CaptureStudio.qml).
PanelWindow {
    id: scrollHud
    required property var targetScreen
    property bool hudRight: true
    property string warnMsg: ""
    property int frames: 0
    property int stitchHeight: 0
    property string previewPath: ""
    property int previewSeq: 0

    signal finishRequested()
    signal snapRequested()
    signal cancelRequested()

    screen: targetScreen
    anchors {
        top: true
        right: scrollHud.hudRight
        left: !scrollHud.hudRight
    }
    margins.top: Theme.barHeight + Theme.barMargin + 16
    margins.right: 16
    margins.left: 16
    implicitWidth: 232
    implicitHeight: scrollCol.implicitHeight + 22
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-capture-hud"
    // None so user can freely scroll the underlying window
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
        anchors.fill: parent
        radius: Theme.windowRounding
        color: Theme.alpha(Theme.surface, 0.96)
        border.width: 1
        border.color: scrollHud.warnMsg.length > 0 ? Theme.warning : Theme.primary

        ColumnLayout {
            id: scrollCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 11
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Rectangle {
                    width: 8; height: 8; radius: Theme.windowRounding; color: Theme.primary
                    SequentialAnimation on opacity {
                        running: GraphicsInfo.api !== GraphicsInfo.Software
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.25; duration: 600 }
                        NumberAnimation { to: 1.0; duration: 600 }
                    }
                }
                Text {
                    text: "SCROLL CAPTURE"
                    color: Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true
                    Layout.fillWidth: true
                }
                Text {
                    text: scrollHud.frames + "f · " + scrollHud.stitchHeight + "px"
                    color: Theme.primary
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true
                }
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: scrollHud.warnMsg.length > 0
                    ? ("⚠ " + scrollHud.warnMsg)
                    : "Scroll smoothly downward inside the target window…"
                color: scrollHud.warnMsg.length > 0 ? Theme.warning : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
            }

            // Live stitched strip preview
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 160
                radius: Theme.windowRounding
                color: Theme.alpha(Theme.background, 0.7)
                border.width: 1; border.color: Theme.outline_variant
                clip: true

                Image {
                    anchors.fill: parent
                    anchors.margins: 4
                    source: scrollHud.previewSeq > 0 ? ("file://" + scrollHud.previewPath + "?s=" + scrollHud.previewSeq) : ""
                    cache: false
                    asynchronous: true
                    sourceSize: Qt.size(480, 360)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true; height: 28; radius: Theme.windowRounding
                    color: Theme.primary
                    Accessible.role: Accessible.Button
                    Accessible.name: "Finish scrolling capture"
                    Row {
                        anchors.centerIn: parent
                        spacing: Theme.spaceXS
                        BaseIcon { anchors.verticalCenter: parent.verticalCenter; icon: "check"; size: Theme.sf(12); color: Theme.on_primary }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Finish"; color: Theme.on_primary; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: scrollHud.finishRequested() }
                }

                Rectangle {
                    width: 52; height: 28; radius: Theme.windowRounding
                    color: snapM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.6)
                    border.width: 1; border.color: Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: "Snap scrolling frame"
                    Text { anchors.centerIn: parent; text: "Snap"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10) }
                    MouseArea { id: snapM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: scrollHud.snapRequested() }
                }

                Rectangle {
                    width: 28; height: 28; radius: Theme.windowRounding
                    color: cnlM.containsMouse ? Theme.alpha(Theme.error, 0.22) : Theme.alpha(Theme.surface_variant, 0.6)
                    border.width: 1; border.color: Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: "Cancel scrolling capture"
                    Text { anchors.centerIn: parent; text: Theme.icon("x"); color: Theme.error; font.family: Theme.iconFontFor("x"); font.pixelSize: Theme.fontSizeSmall }
                    MouseArea { id: cnlM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: scrollHud.cancelRequested() }
                }
            }
        }
    }
}
