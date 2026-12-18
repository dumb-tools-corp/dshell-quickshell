import QtQuick
import QtQuick.Layouts
import "WidgetDataHelpers.js" as DataHelpers
import ".."

// Single widget stored-data group card (header, action pills, formatted entries, raw JSON).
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
    radius: Config.cornerRadius
    color: isSel ? Theme.alpha(Theme.primary, 0.10) : Theme.alpha(Theme.surface_variant, 0.55)
    border.width: 1
    border.color: confirming ? Theme.error : (isSel ? Theme.primary : Theme.outline_variant)
    Accessible.role: Accessible.ListItem
    Accessible.name: dCard.modelData.name + " stored data"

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
        anchors.margins: 10
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.primary, 0.16)
                Text {
                    anchors.centerIn: parent
                    text: Theme.icon(dCard.modelData.icon)
                    color: Theme.primary
                    font.family: Theme.iconFontFor(dCard.modelData.icon); font.pixelSize: Theme.iconPx(dCard.modelData.icon, Math.max(12, Math.round(14 * Config.fontScale)))
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    text: dCard.modelData.name
                    color: Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: dCard.modelData.category + " · " + dCard.modelData.entries.length + " key" + (dCard.modelData.entries.length === 1 ? "" : "s")
                    color: Theme.outline
                    font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                }
            }

            Rectangle {
                width: jsonLbl.implicitWidth + 10; height: 22; radius: Config.cornerRadius
                color: dCard.showJson ? Theme.alpha(Theme.primary, 0.22) : (jsonM.containsMouse ? Theme.surface : "transparent")
                border.width: 1; border.color: dCard.showJson ? Theme.primary : Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: dCard.showJson ? "Show formatted view" : "Show raw JSON"
                Text {
                    id: jsonLbl; anchors.centerIn: parent; text: "{ }"
                    color: dCard.showJson ? Theme.primary : Theme.on_surface_variant
                    font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale)); font.bold: true
                }
                MouseArea {
                    id: jsonM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: dCard.toggleJsonRequested(dCard.modelData.id)
                }
            }

            Rectangle {
                width: cpLbl.implicitWidth + 10; height: 22; radius: Config.cornerRadius
                color: cpM.containsMouse ? Theme.surface : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Copy " + dCard.modelData.name + " JSON"
                Text {
                    id: cpLbl; anchors.centerIn: parent; textFormat: Text.StyledText; text: Theme.iconLabel("󰆏", "Copy")
                    color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                }
                MouseArea {
                    id: cpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: dCard.copyJsonRequested(dCard.modelData)
                }
            }

            Rectangle {
                width: clrLbl.implicitWidth + 10; height: 22; radius: Config.cornerRadius
                color: dCard.confirming ? Theme.error : (clrM.containsMouse ? Theme.alpha(Theme.error, 0.20) : "transparent")
                border.width: 1; border.color: dCard.confirming ? Theme.error : Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: dCard.confirming ? ("Confirm clear " + dCard.modelData.name + " data") : ("Clear " + dCard.modelData.name + " data")
                Text {
                    id: clrLbl; anchors.centerIn: parent
                    textFormat: Text.StyledText
                    text: dCard.confirming ? "Confirm Clear" : Theme.iconLabel("󰆴", "Clear")
                    color: dCard.confirming ? Theme.on_error : (clrM.containsMouse ? Theme.error : Theme.on_surface_variant)
                    font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale)); font.bold: dCard.confirming
                }
                MouseArea {
                    id: clrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: dCard.clearRequested(dCard.modelData)
                }
            }
        }

        // Formatted key-value entries
        ColumnLayout {
            visible: !dCard.showJson
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: dCard.modelData.entries
                delegate: Rectangle {
                    id: eRow
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: eCol.implicitHeight + 12
                    radius: Config.cornerRadius
                    color: Theme.alpha(Theme.surface, 0.72)
                    border.width: 1
                    border.color: Theme.outline_variant

                    ColumnLayout {
                        id: eCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 6
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: eRow.modelData.label.toUpperCase()
                                color: Theme.primary
                                font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale)); font.bold: true
                            }
                            Text {
                                text: "(" + eRow.modelData.key + (eRow.modelData.store === "runtime" ? " · live" : "") + ")"
                                color: Theme.outline
                                font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: eRow.modelData.summary
                            wrapMode: Text.Wrap
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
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
            radius: Config.cornerRadius
            color: Theme.background
            border.width: 1; border.color: Theme.outline_variant

            Text {
                id: rawJsonTxt
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 7
                wrapMode: Text.WrapAnywhere
                color: Theme.on_surface
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                text: dCard.showJson ? DataHelpers.formatGroupRawJson(dCard.modelData) : ""
            }
        }
    }
}
