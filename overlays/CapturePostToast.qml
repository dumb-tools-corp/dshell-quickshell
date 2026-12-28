import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

// Floating post-capture preview & quick-actions toast (extracted from CaptureStudio.qml).
PanelWindow {
    id: toastWin
    required property var targetScreen
    property string toastKind: "image"
    property string toastPath: ""
    property string toastSubtitle: ""
    property int toastSeq: 0
    property bool gifConverting: false
    property bool deleteConfirmArmed: false

    signal hoverChanged(bool hovered)
    signal dismissed()
    signal actionRequested(string actionId)
    signal previewClicked()

    screen: targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    readonly property string screenName: screen ? String(screen.name || "") : ""
    readonly property string fileName: {
        const p = String(toastWin.toastPath || "");
        const idx = p.lastIndexOf("/");
        return idx >= 0 ? p.slice(idx + 1) : p;
    }
    anchors { top: true; right: true }
    margins.top: Theme.barHeight + Theme.barMargin + Theme.popupGapTop
    margins.right: Theme.popupGapRight
    implicitWidth: 348
    implicitHeight: toastCol.implicitHeight + 20
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-capture-toast"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    HoverHandler {
        onHoveredChanged: toastWin.hoverChanged(hovered)
    }

    Rectangle {
        id: toastCard
        width: parent.width
        height: parent.height
        property bool entered: false
        y: entered ? 0 : -14
        opacity: entered ? 1.0 : 0.0
        scale: entered ? 1.0 : 0.96
        Behavior on y { NumberAnimation { duration: Theme.motionDefaultSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionDefaultOvershoot * 0.5 } }
        Behavior on scale { NumberAnimation { duration: Theme.motionDefaultSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionDefaultOvershoot * 0.5 } }
        Behavior on opacity { NumberAnimation { duration: Theme.motionDefaultEffectsDuration; easing.type: Easing.OutCubic } }
        Component.onCompleted: Qt.callLater(() => toastCard.entered = true)
        radius: Theme.popupRadius
        color: Theme.alpha(Theme.surfaceContainer, 0.96)
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor

        // Clicking anywhere on the toast card outside its dedicated buttons closes it.
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: toastWin.dismissed()
        }

        ColumnLayout {
            id: toastCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: 10
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    textFormat: Text.StyledText
                    text: (toastWin.toastKind === "video") ? Theme.iconLabel("video", "Recording")
                        : (toastWin.toastKind === "gif" ? Theme.iconLabel("film", "GIF Exported")
                        : (toastWin.toastKind === "scroll" ? Theme.iconLabel("scan", "Scrolling Capture") : Theme.iconLabel("camera", "Screenshot Saved")))
                    color: Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                    Layout.fillWidth: true
                }
                Text {
                    visible: toastWin.toastSubtitle.length > 0
                    text: toastWin.toastSubtitle
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                }
                M3IconButton {
                    icon: "close"
                    variant: "standard"
                    buttonSize: 24
                    iconSize: Theme.sf(13)
                    accessibleName: "Dismiss capture preview"
                    onClicked: toastWin.dismissed()
                }
            }

            // Preview image (for PNG / Scroll)
            Rectangle {
                visible: toastWin.toastKind !== "video"
                Layout.fillWidth: true
                Layout.preferredHeight: 152
                radius: Theme.shapeMedium
                color: Theme.alpha(Theme.background, 0.7)
                border.width: 1; border.color: Theme.outline_variant
                clip: true

                Image {
                    anchors.fill: parent
                    anchors.margins: 4
                    source: (toastWin.toastKind !== "video" && toastWin.toastPath) ? ("file://" + toastWin.toastPath + "?s=" + toastWin.toastSeq) : ""
                    cache: false
                    asynchronous: true
                    sourceSize: Qt.size(480, 360)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: toastWin.dismissed()
                }
            }

            // Saved filename + quick copy path & open row
            RowLayout {
                visible: toastWin.fileName.length > 0
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: toastWin.fileName
                    elide: Text.ElideMiddle
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                }

                Rectangle {
                    implicitWidth: cpPathLbl.implicitWidth + 10
                    implicitHeight: 20
                    radius: Config.cornerRadius
                    color: cpPathM.containsMouse ? Theme.surface_variant : "transparent"
                    border.width: 1
                    border.color: cpPathM.containsMouse ? Theme.primary : Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: "Copy saved file path"

                    Text {
                        id: cpPathLbl
                        anchors.centerIn: parent
                        text: "Copy Path"
                        color: cpPathM.containsMouse ? Theme.primary : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                    }

                    MouseArea {
                        id: cpPathM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: toastWin.actionRequested("copy_path")
                    }
                }

                Rectangle {
                    visible: toastWin.toastKind === "image" || toastWin.toastKind === "scroll"
                    implicitWidth: openLbl.implicitWidth + 10
                    implicitHeight: 20
                    radius: Config.cornerRadius
                    color: openM.containsMouse ? Theme.surface_variant : "transparent"
                    border.width: 1
                    border.color: openM.containsMouse ? Theme.primary : Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: "Open in default viewer"

                    Text {
                        id: openLbl
                        anchors.centerIn: parent
                        text: "Open"
                        color: openM.containsMouse ? Theme.primary : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                    }

                    MouseArea {
                        id: openM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: toastWin.actionRequested("open")
                    }
                }
            }

            // Action row
            RowLayout {
                Layout.fillWidth: true
                spacing: 5

                Repeater {
                    model: (toastWin.toastKind === "image" || toastWin.toastKind === "scroll")
                        ? [
                            { id: "edit",   glyph: "󰏫", label: "Edit" },
                            { id: "pin",    glyph: "󰐃", label: "Pin" },
                            { id: "ocr",    glyph: "󰊄", label: "OCR" },
                            { id: "copy",   glyph: "󰆏", label: "Copy" },
                            { id: "folder", glyph: "󰉋", label: "" },
                            { id: "delete", glyph: "󰆴", label: "" }
                          ]
                        : (toastWin.toastKind === "gif"
                        ? [
                            { id: "open",   glyph: "󰐊", label: "View" },
                            { id: "copy",   glyph: "󰆏", label: "Copy" },
                            { id: "folder", glyph: "󰉋", label: "Folder" },
                            { id: "delete", glyph: "󰆴", label: "" }
                          ]
                        : [
                            { id: "open",   glyph: "󰐊", label: "Play" },
                            { id: "gif",    glyph: "󰵸", label: toastWin.gifConverting ? "GIF…" : "GIF" },
                            { id: "folder", glyph: "󰉋", label: "Folder" },
                            { id: "delete", glyph: "󰆴", label: "" }
                          ])
                    delegate: Rectangle {
                        id: actBtn
                        required property var modelData
                        readonly property bool isDelete: modelData.id === "delete"
                        readonly property bool deleteArmed: isDelete && toastWin.deleteConfirmArmed
                        Layout.fillWidth: modelData.label.length > 0
                        Layout.preferredWidth: modelData.label.length > 0 ? -1 : (deleteArmed ? 62 : 28)
                        height: 26
                        radius: Config.cornerRadius
                        color: deleteArmed
                            ? Theme.error
                            : (actM.containsMouse
                                ? (isDelete ? Theme.alpha(Theme.error, 0.25) : Theme.primary)
                                : Theme.alpha(Theme.surface_variant, 0.72))
                        border.width: 1
                        border.color: deleteArmed ? Theme.error : Theme.outline_variant
                        Accessible.role: Accessible.Button
                        Accessible.name: deleteArmed ? "Confirm permanent delete" : (modelData.label.length > 0 ? modelData.label : modelData.id)

                        Row {
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                text: actBtn.modelData.glyph
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                color: actBtn.deleteArmed
                                    ? Theme.on_error
                                    : (actM.containsMouse && !actBtn.isDelete
                                        ? Theme.on_primary
                                        : (actBtn.isDelete ? Theme.error : Theme.foreground))
                            }
                            Text {
                                visible: actBtn.modelData.label.length > 0 || actBtn.deleteArmed
                                text: actBtn.deleteArmed ? "Sure?" : actBtn.modelData.label
                                font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1); font.bold: true
                                color: actBtn.deleteArmed
                                    ? Theme.on_error
                                    : (actM.containsMouse && !actBtn.isDelete ? Theme.on_primary : Theme.foreground)
                            }
                        }
                        MouseArea {
                            id: actM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: toastWin.actionRequested(actBtn.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
