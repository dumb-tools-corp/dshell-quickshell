import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Per-app playback mixer (with per-app sink routing) and recording apps section (extracted from AudioPanel.qml).
ColumnLayout {
    id: streamsRoot

    required property var captureStreams

    visible: Audio.appStreams.length > 0 || streamsRoot.captureStreams.length > 0
    Layout.fillWidth: true
    spacing: 12

    // ---- PER-APP PLAYBACK MIXER + PER-APP SINK ROUTING
    ColumnLayout {
        visible: Audio.appStreams.length > 0
        Layout.fillWidth: true
        spacing: 6

        Divider {}
        SectionLabel { title: "APPLICATIONS" }

        Repeater {
            model: Audio.appStreams
            delegate: ColumnLayout {
                id: appRow
                required property var modelData
                property bool routeOpen: false
                Layout.fillWidth: true
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: Audio.nodeLabel(appRow.modelData, "App")
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        font.bold: true
                        color: Theme.foreground
                    }

                    Rectangle {
                        visible: Audio.outputDevices.length > 1
                        implicitWidth: routeLbl.implicitWidth + 12
                        implicitHeight: 20
                        radius: Config.cornerRadius
                        Accessible.role: Accessible.Button
                        Accessible.name: "Route output for " + Audio.nodeLabel(appRow.modelData, "App")
                        color: appRow.routeOpen
                               ? Theme.alpha(Theme.primary, 0.18)
                               : (routeM.containsMouse ? Theme.surface_variant : "transparent")
                        border.width: 1
                        border.color: appRow.routeOpen ? Theme.primary : Theme.outline_variant

                        Text {
                            id: routeLbl
                            anchors.centerIn: parent
                            text: appRow.routeOpen ? "Output ▴" : "Output ▾"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                            color: appRow.routeOpen ? Theme.primary : Theme.on_surface_variant
                        }

                        MouseArea {
                            id: routeM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: appRow.routeOpen = !appRow.routeOpen
                        }
                    }
                }

                // Compact per-app Output Sink selector
                Flow {
                    visible: appRow.routeOpen && Audio.outputDevices.length > 1
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: Audio.outputDevices
                        delegate: Rectangle {
                            id: sinkPick
                            required property var modelData
                            width: Math.min(appRow.width, sinkPickLbl.implicitWidth + 14)
                            height: 22
                            radius: Config.cornerRadius
                            Accessible.role: Accessible.Button
                            Accessible.name: "Send to " + Audio.nodeLabel(sinkPick.modelData, "Output")
                            color: sinkPickM.containsMouse ? Theme.primary : Theme.surface_variant
                            border.width: 1
                            border.color: sinkPickM.containsMouse ? Theme.primary : Theme.outline_variant

                            Text {
                                id: sinkPickLbl
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, parent.width - 10)
                                elide: Text.ElideRight
                                text: Audio.nodeLabel(sinkPick.modelData, "Output")
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                                color: sinkPickM.containsMouse ? Theme.on_primary : Theme.foreground
                            }

                            MouseArea {
                                id: sinkPickM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (appRow.modelData && sinkPick.modelData && typeof Audio.moveStreamToSink === "function") {
                                        Audio.moveStreamToSink(appRow.modelData.id, String(sinkPick.modelData.name || ""));
                                    }
                                    appRow.routeOpen = false;
                                }
                            }
                        }
                    }
                }

                QsSlider {
                    iconSource: Audio.nodeIcon(appRow.modelData)
                    accessibleName: Audio.nodeLabel(appRow.modelData, "App") + " volume"
                    glyph: (appRow.modelData && appRow.modelData.audio && appRow.modelData.audio.muted) ? "" : "󰝚"
                    value: (appRow.modelData && appRow.modelData.audio) ? appRow.modelData.audio.volume : 1
                    maxValue: Audio.maxVolume
                    muted: !!(appRow.modelData && appRow.modelData.audio && appRow.modelData.audio.muted)
                    onGlyphClicked: Audio.toggleNodeMute(appRow.modelData)
                    onMoved: (v) => Audio.setNodeVolume(appRow.modelData, v)
                }
            }
        }
    }

    // ---- RECORDING / INPUT APPS
    ColumnLayout {
        visible: streamsRoot.captureStreams.length > 0
        Layout.fillWidth: true
        spacing: 6

        Divider {}
        SectionLabel {
            title: "RECORDING APPS"
            detail: String(streamsRoot.captureStreams.length)
        }

        Repeater {
            model: streamsRoot.captureStreams
            delegate: ColumnLayout {
                id: inAppRow
                required property var modelData
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: Audio.nodeLabel(inAppRow.modelData, "Recording App")
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                    font.bold: true
                    color: Theme.foreground
                }

                QsSlider {
                    iconSource: Audio.nodeIcon(inAppRow.modelData)
                    accessibleName: Audio.nodeLabel(inAppRow.modelData, "Recording App") + " input volume"
                    glyph: (inAppRow.modelData && inAppRow.modelData.audio && inAppRow.modelData.audio.muted) ? "󰍭" : "󰍬"
                    value: (inAppRow.modelData && inAppRow.modelData.audio) ? inAppRow.modelData.audio.volume : 1
                    muted: !!(inAppRow.modelData && inAppRow.modelData.audio && inAppRow.modelData.audio.muted)
                    onGlyphClicked: Audio.toggleNodeMute(inAppRow.modelData)
                    onMoved: (v) => Audio.setNodeVolume(inAppRow.modelData, v)
                }
            }
        }
    }
}
