import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Per-app playback mixer (with per-app sink routing) and recording apps section (extracted from AudioPanel.qml).
ColumnLayout {
    id: streamsRoot

    required property var captureStreams
    readonly property int fontSizeMicro: Math.max(9, Math.round(10 * Config.fontScale))

    visible: Audio.appStreams.length > 1 || streamsRoot.captureStreams.length > 0
    Layout.fillWidth: true
    spacing: 10

    // ---- PER-APP PLAYBACK MIXER + PER-APP SINK ROUTING
    ColumnLayout {
        visible: Audio.appStreams.length > 1
        Layout.fillWidth: true
        spacing: 6

        SectionLabel {
            title: "APPLICATIONS"
            detail: String(Audio.appStreams.length)
        }

        Repeater {
            model: Audio.appStreams
            delegate: Rectangle {
                id: appCard
                required property var modelData
                property bool routeOpen: false
                readonly property var currentSink: Audio.streamTargetSink(appCard.modelData)
                readonly property string currentSinkName: Audio.nodeLabel(currentSink, "Default")

                Layout.fillWidth: true
                implicitHeight: appRow.implicitHeight + 16
                radius: Config.cornerRadius
                color: Theme.surface_variant
                border.width: 1
                border.color: appCard.routeOpen ? Theme.alpha(Theme.primary, 0.55) : Theme.outline_variant

                ColumnLayout {
                    id: appRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: Audio.nodeLabel(appCard.modelData, "App")
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: streamsRoot.fontSizeMicro
                            font.bold: true
                            color: Theme.foreground
                        }

                        // Explicit output route chip showing the active target sink
                        Rectangle {
                            visible: Audio.outputDevices.length > 1
                            Layout.maximumWidth: 148
                            implicitWidth: Math.min(148, routeRow.implicitWidth + 10)
                            implicitHeight: 20
                            radius: Config.cornerRadius
                            Accessible.role: Accessible.Button
                            Accessible.name: "Route output for " + Audio.nodeLabel(appCard.modelData, "App")
                            color: appCard.routeOpen
                                   ? Theme.alpha(Theme.primary, 0.18)
                                   : (routeM.containsMouse ? Theme.surface : "transparent")
                            border.width: 1
                            border.color: appCard.routeOpen ? Theme.primary : Theme.outline_variant

                            RowLayout {
                                id: routeRow
                                anchors.fill: parent
                                anchors.leftMargin: 5
                                anchors.rightMargin: 4
                                spacing: 3

                                M3Icon {
                                    icon: "speaker"
                                    size: Theme.sf(10)
                                    color: appCard.routeOpen ? Theme.primary : Theme.outline
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: appCard.currentSinkName
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.max(8, streamsRoot.fontSizeMicro - 1)
                                    color: appCard.routeOpen ? Theme.primary : Theme.on_surface_variant
                                }
                                M3Icon {
                                    icon: appCard.routeOpen ? "expand_less" : "expand_more"
                                    size: Theme.sf(11)
                                    color: appCard.routeOpen ? Theme.primary : Theme.outline
                                }
                            }

                            MouseArea {
                                id: routeM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: appCard.routeOpen = !appCard.routeOpen
                            }
                        }
                    }

                    // Compact per-app Output Sink selector
                    Flow {
                        visible: appCard.routeOpen && Audio.outputDevices.length > 1
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: Audio.outputDevices
                            delegate: Rectangle {
                                id: sinkPick
                                required property var modelData
                                readonly property bool isCurSink: appCard.currentSink && modelData && appCard.currentSink.id === modelData.id
                                width: Math.min(appRow.width, sinkPickRow.implicitWidth + 12)
                                height: 22
                                radius: Config.cornerRadius
                                Accessible.role: Accessible.Button
                                Accessible.name: "Send to " + Audio.nodeLabel(sinkPick.modelData, "Output")
                                color: sinkPickM.containsMouse
                                    ? Theme.primary
                                    : (isCurSink ? Theme.alpha(Theme.primary, 0.18) : Theme.surface)
                                border.width: 1
                                border.color: (sinkPickM.containsMouse || isCurSink) ? Theme.primary : Theme.outline_variant

                                RowLayout {
                                    id: sinkPickRow
                                    anchors.centerIn: parent
                                    width: Math.min(implicitWidth, parent.width - 8)
                                    spacing: 4

                                    M3Icon {
                                        visible: sinkPick.isCurSink
                                        icon: "check"
                                        size: Theme.sf(10)
                                        color: sinkPickM.containsMouse ? Theme.on_primary : Theme.primary
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: Audio.nodeLabel(sinkPick.modelData, "Output")
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                                        font.bold: sinkPick.isCurSink
                                        color: sinkPickM.containsMouse ? Theme.on_primary : Theme.foreground
                                    }
                                }

                                MouseArea {
                                    id: sinkPickM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (appCard.modelData && sinkPick.modelData && typeof Audio.moveStreamToSink === "function") {
                                            Audio.moveStreamToSink(appCard.modelData.id, String(sinkPick.modelData.name || ""));
                                        }
                                        appCard.routeOpen = false;
                                    }
                                }
                            }
                        }
                    }

                    QsSlider {
                        iconSource: Audio.nodeIcon(appCard.modelData)
                        accessibleName: Audio.nodeLabel(appCard.modelData, "App") + " volume"
                        glyph: (appCard.modelData && appCard.modelData.audio && appCard.modelData.audio.muted) ? "volume_off" : "music_note"
                        value: (appCard.modelData && appCard.modelData.audio) ? appCard.modelData.audio.volume : 1
                        maxValue: Audio.maxVolume
                        muted: !!(appCard.modelData && appCard.modelData.audio && appCard.modelData.audio.muted)
                        onGlyphClicked: Audio.toggleNodeMute(appCard.modelData)
                        onMoved: (v) => Audio.setNodeVolume(appCard.modelData, v)
                    }
                }
            }
        }
    }

    // ---- RECORDING / INPUT APPS
    ColumnLayout {
        visible: streamsRoot.captureStreams.length > 0
        Layout.fillWidth: true
        spacing: 6

        SectionLabel {
            title: "RECORDING APPS"
            detail: String(streamsRoot.captureStreams.length)
        }

        Repeater {
            model: streamsRoot.captureStreams
            delegate: Rectangle {
                id: inAppCard
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: inAppRow.implicitHeight + 16
                radius: Config.cornerRadius
                color: Theme.surface_variant
                border.width: 1
                border.color: Theme.outline_variant

                ColumnLayout {
                    id: inAppRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: Audio.nodeLabel(inAppCard.modelData, "Recording App")
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: streamsRoot.fontSizeMicro
                        font.bold: true
                        color: Theme.foreground
                    }

                    QsSlider {
                        iconSource: Audio.nodeIcon(inAppCard.modelData)
                        accessibleName: Audio.nodeLabel(inAppCard.modelData, "Recording App") + " input volume"
                        glyph: (inAppCard.modelData && inAppCard.modelData.audio && inAppCard.modelData.audio.muted) ? "mic_off" : "mic"
                        value: (inAppCard.modelData && inAppCard.modelData.audio) ? inAppCard.modelData.audio.volume : 1
                        muted: !!(inAppCard.modelData && inAppCard.modelData.audio && inAppCard.modelData.audio.muted)
                        onGlyphClicked: Audio.toggleNodeMute(inAppCard.modelData)
                        onMoved: (v) => Audio.setNodeVolume(inAppCard.modelData, v)
                    }
                }
            }
        }
    }
}
