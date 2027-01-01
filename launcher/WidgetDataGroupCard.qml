import QtQuick
import QtQuick.Layouts
import "WidgetDataHelpers.js" as DataHelpers
import ".."

// Single Base UI widget stored-data group card (header, action buttons, formatted entries, raw JSON).
Rectangle {
    id: dCard

    required property var modelData
    required property int index
    property bool showJson: false
    property bool confirming: false
    property bool isSel: false

    signal hovered(int rowIndex)
    signal selected(int rowIndex)
    signal contextMenuRequested(var group)
    signal toggleJsonRequested(string groupId)
    signal copyJsonRequested(var group)
    signal clearRequested(var group)

    Layout.fillWidth: true
    implicitHeight: cardCol.implicitHeight + 20
    radius: Theme.launcherCardRadius
    color: isSel ? Theme.cardBgSelected : Theme.cardBg
    border.width: Theme.strokeThin
    border.color: confirming ? Theme.error : (isSel ? Theme.compoundBrandStroke : Theme.stroke2)
    Accessible.role: Accessible.ListItem
    Accessible.name: dCard.modelData.name + " stored data"

    Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onEntered: dCard.hovered(dCard.index)
        onClicked: (ev) => {
            dCard.selected(dCard.index);
            if (ev.button === Qt.RightButton) {
                dCard.contextMenuRequested(dCard.modelData);
            }
        }
    }

    ColumnLayout {
        id: cardCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.spaceMNudge
        spacing: Theme.spaceS

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spaceS

            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: Theme.launcherControlRadius
                color: Theme.brandBg2
                border.width: Theme.strokeThin
                border.color: Theme.alpha(Theme.compoundBrandStroke, 0.30)
                BaseIcon {
                    anchors.centerIn: parent
                    icon: dCard.modelData.icon || "database"
                    color: Theme.compoundBrandFg
                    size: Theme.sf(14)
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    text: dCard.modelData.name
                    color: Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption1
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: dCard.modelData.category + " · " + dCard.modelData.entries.length + " key" + (dCard.modelData.entries.length === 1 ? "" : "s")
                    color: Theme.fg3
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption2
                }
            }

            BaseButton {
                variant: dCard.showJson ? "primary" : "secondary"
                size: "xs"
                icon: "braces"
                label: "JSON"
                accessibleName: dCard.showJson ? "Show formatted view" : "Show raw JSON"
                onClicked: dCard.toggleJsonRequested(dCard.modelData.id)
            }

            BaseButton {
                variant: "secondary"
                size: "xs"
                icon: "copy"
                label: "Copy"
                accessibleName: "Copy " + dCard.modelData.name + " JSON"
                onClicked: dCard.copyJsonRequested(dCard.modelData)
            }

            BaseButton {
                variant: dCard.confirming ? "danger" : "secondary"
                size: "xs"
                icon: dCard.confirming ? "" : "trash-2"
                label: dCard.confirming ? "Confirm Clear" : "Clear"
                accessibleName: dCard.confirming ? ("Confirm clear " + dCard.modelData.name + " data") : ("Clear " + dCard.modelData.name + " data")
                onClicked: dCard.clearRequested(dCard.modelData)
            }
        }

        // Formatted key-value entries
        ColumnLayout {
            visible: !dCard.showJson
            Layout.fillWidth: true
            spacing: Theme.spaceSNudge

            Repeater {
                model: dCard.modelData.entries
                delegate: Rectangle {
                    id: eRow
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: eCol.implicitHeight + 12
                    radius: Theme.launcherControlRadius
                    color: Theme.bg2
                    border.width: Theme.strokeThin
                    border.color: Theme.stroke2

                    ColumnLayout {
                        id: eCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: Theme.spaceSNudge
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: eRow.modelData.label.toUpperCase()
                                color: Theme.compoundBrandFg
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeCaption2
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: "(" + eRow.modelData.key + (eRow.modelData.store === "runtime" ? " · live" : "") + ")"
                                color: Theme.fg3
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.fontSizeCaption2
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: eRow.modelData.summary
                            wrapMode: Text.Wrap
                            color: Theme.fg1
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeCaption1
                        }
                    }
                }
            }
        }

        // Raw JSON view
        Rectangle {
            visible: dCard.showJson
            Layout.fillWidth: true
            implicitHeight: rawJsonTxt.implicitHeight + 14
            radius: Theme.launcherControlRadius
            color: Theme.bg3
            border.width: Theme.strokeThin
            border.color: Theme.stroke2

            Text {
                id: rawJsonTxt
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Theme.spaceS
                wrapMode: Text.WrapAnywhere
                color: Theme.fg1
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.fontSizeCaption2
                text: dCard.showJson ? DataHelpers.formatGroupRawJson(dCard.modelData) : ""
            }
        }
    }
}
