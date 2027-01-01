import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

// Windows 11-style Snap Assist companion window picker card for SnapOverlay.
Rectangle {
    id: assistCard

    property var assistWindows: []
    property int assistIndex: 0

    signal closeRequested()
    signal indexHovered(int idx)
    signal windowPicked(string addr)

    function iconForClass(appClass) {
        const raw = String(appClass || "").trim();
        if (!raw) return "";
        try {
            if (typeof DesktopEntries !== "undefined" && DesktopEntries && typeof DesktopEntries.heuristicLookup === "function") {
                const entry = DesktopEntries.heuristicLookup(raw);
                if (entry && entry.icon) {
                    const ep = Quickshell.iconPath(entry.icon, true);
                    if (ep && ep.length > 0) return ep;
                }
            }
        } catch (e) {}
        const candidates = [raw, raw.toLowerCase()];
        const parts = raw.split(".");
        if (parts.length > 1) {
            const last = parts[parts.length - 1];
            candidates.push(last, last.toLowerCase());
        }
        for (let i = 0; i < candidates.length; i++) {
            const p = Quickshell.iconPath(candidates[i], true);
            if (p && p.length > 0) return p;
        }
        return "";
    }

    radius: Theme.windowRounding
    color: Theme.alpha(Theme.surface, 0.94)
    border.width: 2
    border.color: Theme.primary
    clip: true

    MouseArea {
        // Absorb clicks inside the assist card so backdrop doesn't dismiss prematurely
        anchors.fill: parent
        onClicked: {}
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: Theme.icon("grid-2x2")
                color: Theme.primary
                font.family: Theme.iconFontFor("grid-2x2")
                font.pixelSize: Theme.fontSizeLarge
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    text: "Snap Assist"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold: true
                }
                Text {
                    text: "Pick a window to tile into this split · Esc to cancel"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
            Rectangle {
                implicitWidth: 24
                implicitHeight: 24
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: Theme.windowRounding
                color: closeAssistM.containsMouse ? Theme.error : Theme.surface_variant
                border.width: 1
                border.color: Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("x")
                    color: closeAssistM.containsMouse ? Theme.on_error : Theme.foreground
                    font.family: Theme.iconFontFor("x")
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
                MouseArea {
                    id: closeAssistM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: assistCard.closeRequested()
                }
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.outline_variant }

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            model: assistCard.assistWindows
            currentIndex: assistCard.assistIndex
            onCurrentIndexChanged: {
                if (currentIndex >= 0 && currentIndex < count)
                    positionViewAtIndex(currentIndex, ListView.Contain);
            }

            delegate: Rectangle {
                id: winRow
                required property var modelData
                required property int index
                readonly property bool isSel: winRowM.containsMouse || assistCard.assistIndex === index
                width: ListView.view ? ListView.view.width : 200
                height: 46
                radius: Theme.windowRounding
                color: isSel ? Theme.alpha(Theme.primary, 0.20) : Theme.alpha(Theme.surface_variant, 0.65)
                border.width: 1
                border.color: isSel ? Theme.primary : Theme.outline_variant

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Rectangle {
                        implicitWidth: 26
                        implicitHeight: 26
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        radius: Theme.windowRounding
                        color: assistAppIcon.visible ? "transparent" : Theme.alpha(Theme.primary, 0.16)
                        border.width: assistAppIcon.visible ? 0 : 1
                        border.color: Theme.alpha(Theme.primary, 0.4)

                        Image {
                            id: assistAppIcon
                            anchors.centerIn: parent
                            width: 22
                            height: 22
                            source: winRow.modelData ? assistCard.iconForClass(winRow.modelData.cls) : ""
                            sourceSize: Qt.size(32, 32)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            visible: status === Image.Ready && source.toString().length > 0
                        }

                        Text {
                            visible: !assistAppIcon.visible
                            anchors.centerIn: parent
                            text: String((winRow.modelData && winRow.modelData.cls) || "?").slice(0, 2).toUpperCase()
                            color: Theme.primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                            font.bold: true
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: String((winRow.modelData && (winRow.modelData.title || winRow.modelData.cls)) || "Window")
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall + 1
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: String((winRow.modelData && winRow.modelData.cls) || "")
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                            elide: Text.ElideRight
                        }
                    }

                    Text {
                        text: "Snap →"
                        color: winRow.isSel ? Theme.primary : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                        font.bold: true
                    }
                }

                MouseArea {
                    id: winRowM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: assistCard.indexHovered(winRow.index)
                    onClicked: if (winRow.modelData) assistCard.windowPicked(String(winRow.modelData.addr || ""))
                }
            }
        }
    }
}
