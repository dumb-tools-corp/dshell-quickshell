import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

// Floating post-capture preview & quick-actions toast (screenshots, scroll captures, videos, GIFs).
PanelWindow {
    id: toastWin
    required property var targetScreen
    property string toastKind: "image"
    property string toastPath: ""
    property string toastThumbPath: ""
    property string toastSubtitle: ""
    property int toastSeq: 0
    property bool gifConverting: false
    property bool deleteConfirmArmed: false
    property bool pathCopied: false

    signal hoverChanged(bool hovered)
    signal dismissed()
    signal actionRequested(string actionId)
    signal previewClicked()

    Timer {
        id: pathCopyResetTimer
        interval: 1500
        repeat: false
        onTriggered: toastWin.pathCopied = false
    }

    onToastSeqChanged: pathCopied = false

    screen: targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    readonly property string screenName: screen ? String(screen.name || "") : ""
    readonly property string fileName: {
        const p = String(toastWin.toastPath || "");
        const idx = p.lastIndexOf("/");
        return idx >= 0 ? p.slice(idx + 1) : p;
    }
    readonly property string previewSource: {
        if (toastWin.toastKind === "video") {
            return toastWin.toastThumbPath.length > 0 ? ("file://" + toastWin.toastThumbPath + "?s=" + toastWin.toastSeq) : "";
        }
        return toastWin.toastPath.length > 0 ? ("file://" + toastWin.toastPath + "?s=" + toastWin.toastSeq) : "";
    }

    anchors { top: true; right: true }
    margins.top: Theme.barHeight + Theme.barMargin + Theme.popupGapTop
    margins.right: Theme.popupGapRight
    implicitWidth: 348
    implicitHeight: toastCol.implicitHeight + 24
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
        y: entered ? 0 : -12
        opacity: entered ? 1.0 : 0.0
        scale: entered ? 1.0 : 0.96
        Behavior on y { NumberAnimation { duration: Theme.durationNormal; easing.type: Theme.easingDecelerate } }
        Behavior on scale { NumberAnimation { duration: Theme.durationNormal; easing.type: Theme.easingDecelerate } }
        Behavior on opacity { NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easingDecelerate } }
        Component.onCompleted: Qt.callLater(() => toastCard.entered = true)
        radius: Theme.popupRadius
        color: Theme.alpha(Theme.surfaceContainer, 0.97)
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor
        clip: true

        MouseArea {
            anchors.fill: parent
            onClicked: toastWin.dismissed()
        }

        ColumnLayout {
            id: toastCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 10

            // Header row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.controlRadius
                    color: Theme.alpha(toastWin.toastKind === "video" ? Theme.error : Theme.primary, Theme.isDark ? 0.16 : 0.12)

                    BaseIcon {
                        anchors.centerIn: parent
                        icon: toastWin.toastKind === "video" ? "video"
                            : (toastWin.toastKind === "gif" ? "film"
                            : (toastWin.toastKind === "scroll" ? "scan" : "camera"))
                        size: Theme.sf(13)
                        color: toastWin.toastKind === "video" ? Theme.error : Theme.primary
                    }
                }

                Text {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: toastWin.toastKind === "video" ? "Recording Saved"
                        : (toastWin.toastKind === "gif" ? "GIF Exported"
                        : (toastWin.toastKind === "scroll" ? "Scrolling Capture" : "Screenshot Saved"))
                    color: Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.DemiBold
                }

                Text {
                    visible: toastWin.toastSubtitle.length > 0
                    Layout.alignment: Qt.AlignVCenter
                    text: toastWin.toastSubtitle
                    color: Theme.fg3
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.sf(10)
                }

                BaseIconButton {
                    Layout.alignment: Qt.AlignVCenter
                    icon: "x"
                    variant: "standard"
                    buttonSize: 24
                    iconSize: Theme.sf(13)
                    accessibleName: "Dismiss capture preview"
                    onClicked: toastWin.dismissed()
                }
            }

            // Preview surface (Screenshots, Scroll captures, GIFs, AND Video recordings)
            Rectangle {
                id: previewBox
                visible: toastWin.previewSource.length > 0 || toastWin.toastKind === "video"
                Layout.fillWidth: true
                Layout.preferredHeight: 152
                radius: Theme.controlRadius
                color: Theme.bg3
                border.width: 1
                border.color: previewMouse.containsMouse ? Theme.stroke1Hover : Theme.stroke2
                clip: true

                Behavior on border.color { ColorAnimation { duration: Theme.durationFaster } }

                Image {
                    id: previewImg
                    anchors.fill: parent
                    anchors.margins: 2
                    source: toastWin.previewSource
                    cache: false
                    asynchronous: true
                    sourceSize: Qt.size(480, 360)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }

                // Fallback placeholder if video thumbnail extraction failed
                BaseIcon {
                    visible: toastWin.toastKind === "video" && previewImg.status !== Image.Ready
                    anchors.centerIn: parent
                    icon: "video"
                    size: Theme.sf(28)
                    color: Theme.fg4
                }

                // Video play overlay badge
                Rectangle {
                    visible: toastWin.toastKind === "video"
                    anchors.centerIn: parent
                    width: 40
                    height: 40
                    radius: Theme.controlRadius
                    color: previewMouse.containsMouse ? Theme.brandBg : Theme.alpha(Theme.background, 0.72)
                    border.width: 1
                    border.color: previewMouse.containsMouse ? Theme.brandBg : Theme.alpha(Theme.fg1, 0.22)
                    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }

                    BaseIcon {
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: 1
                        icon: "play"
                        size: Theme.sf(18)
                        color: previewMouse.containsMouse ? Theme.fgOnBrand : Theme.fg1
                    }
                }

                MouseArea {
                    id: previewMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: toastWin.previewClicked()
                }
            }

            // Click-to-copy filename strip (replaces duplicate Copy Path / Open boxed buttons)
            Rectangle {
                visible: toastWin.fileName.length > 0
                Layout.fillWidth: true
                implicitHeight: 24
                radius: Theme.controlRadius
                color: fileRowM.containsMouse ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.06 : 0.04) : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 4
                    anchors.rightMargin: 4
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: toastWin.pathCopied ? "Copied file path" : toastWin.fileName
                        elide: Text.ElideMiddle
                        color: toastWin.pathCopied ? Theme.success : (fileRowM.containsMouse ? Theme.fg1 : Theme.fg3)
                        font.family: toastWin.pathCopied ? Theme.fontFamily : Theme.monoFontFamily
                        font.pixelSize: Theme.sf(10)
                        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                    }

                    BaseIcon {
                        Layout.alignment: Qt.AlignVCenter
                        icon: toastWin.pathCopied ? "check" : "copy"
                        size: Theme.sf(12)
                        color: toastWin.pathCopied ? Theme.success : (fileRowM.containsMouse ? Theme.fg1 : Theme.fg4)
                    }
                }

                MouseArea {
                    id: fileRowM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        toastWin.actionRequested("copy_path");
                        toastWin.pathCopied = true;
                        pathCopyResetTimer.restart();
                    }
                }
            }

            // Deduplicated, borderless action strip with optically aligned icons & labels
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: (toastWin.toastKind === "image" || toastWin.toastKind === "scroll")
                        ? [
                            { id: "edit",   glyph: "pencil",    label: "Edit" },
                            { id: "pin",    glyph: "pin",       label: "Pin" },
                            { id: "ocr",    glyph: "scan-text", label: "OCR" },
                            { id: "folder", glyph: "folder",    label: "Folder" },
                            { id: "delete", glyph: "trash-2",   label: "" }
                          ]
                        : (toastWin.toastKind === "gif"
                        ? [
                            { id: "open",   glyph: "play",    label: "View" },
                            { id: "copy",   glyph: "copy",    label: "Copy" },
                            { id: "folder", glyph: "folder",  label: "Folder" },
                            { id: "delete", glyph: "trash-2", label: "" }
                          ]
                        : [
                            { id: "open",   glyph: "play",    label: "Play" },
                            { id: "gif",    glyph: "film",    label: toastWin.gifConverting ? "GIF…" : "GIF" },
                            { id: "folder", glyph: "folder",  label: "Folder" },
                            { id: "delete", glyph: "trash-2", label: "" }
                          ])
                    delegate: Rectangle {
                        id: actBtn
                        required property var modelData
                        readonly property bool isDelete: modelData.id === "delete"
                        readonly property bool deleteArmed: isDelete && toastWin.deleteConfirmArmed
                        readonly property bool hasLabel: modelData.label.length > 0 || deleteArmed
                        Layout.fillWidth: modelData.label.length > 0
                        Layout.preferredWidth: modelData.label.length > 0 ? 0 : (deleteArmed ? 64 : 30)
                        implicitHeight: 30
                        radius: Theme.controlRadius
                        color: {
                            if (deleteArmed) return Theme.error;
                            if (actM.pressed) {
                                return isDelete
                                    ? Theme.error
                                    : Theme.alpha(Theme.fg1, Theme.isDark ? 0.16 : 0.12);
                            }
                            if (actM.containsMouse) {
                                return isDelete
                                    ? Theme.alpha(Theme.error, 0.18)
                                    : Theme.alpha(Theme.fg1, Theme.isDark ? 0.12 : 0.08);
                            }
                            return Theme.alpha(Theme.fg1, Theme.isDark ? 0.06 : 0.04);
                        }
                        Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }
                        Accessible.role: Accessible.Button
                        Accessible.name: deleteArmed ? "Confirm permanent delete" : (modelData.label.length > 0 ? modelData.label : modelData.id)

                        Row {
                            anchors.centerIn: parent
                            spacing: 5

                            BaseIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                icon: actBtn.modelData.glyph
                                size: Theme.sf(13)
                                color: actBtn.deleteArmed || (actBtn.isDelete && actM.pressed)
                                    ? Theme.on_error
                                    : (actBtn.isDelete
                                        ? Theme.error
                                        : (actM.containsMouse ? Theme.fg1 : Theme.fg2))
                            }

                            Text {
                                visible: actBtn.hasLabel
                                anchors.verticalCenter: parent.verticalCenter
                                text: actBtn.deleteArmed ? "Sure?" : actBtn.modelData.label
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(11)
                                font.weight: actBtn.deleteArmed ? Font.DemiBold : Font.Medium
                                color: actBtn.deleteArmed
                                    ? Theme.on_error
                                    : (actM.containsMouse ? Theme.fg1 : Theme.fg2)
                            }
                        }

                        MouseArea {
                            id: actM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: toastWin.actionRequested(actBtn.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
