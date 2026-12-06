import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// General Settings submenu (Bar behaviour, widget visibility, hidden tray restore).
ColumnLayout {
    id: root

    property bool showBack: true
    signal backClicked()

    spacing: 12

    Component.onCompleted: {
        ShellHealth.refreshMemory();
        ShellHealth.refreshServices();
    }

    PanelHeader {
        showBack: root.showBack
        glyph: "󰒓"
        title: "General Settings"
        onBackClicked: root.backClicked()
    }

    Divider {}

    BarLayoutEditor {
        Layout.fillWidth: true
        showHeader: true
    }

    Divider {}

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            SectionLabel { Layout.fillWidth: true; title: "SHELL HEALTH" }
            Text {
                text: ShellHealth.hasIssues
                    ? (ShellHealth.issueCount + (ShellHealth.issueCount === 1 ? " issue" : " issues"))
                    : "Healthy"
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                font.bold: true
                color: ShellHealth.hasIssues ? Theme.warning : Theme.success
            }
            Rectangle {
                width: 54
                height: 20
                radius: Config.cornerRadius
                color: healthRefM.containsMouse ? Theme.primary : Theme.surface_variant
                border.width: 1
                border.color: Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: "Check"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                    font.bold: true
                    color: healthRefM.containsMouse ? Theme.on_primary : Theme.foreground
                }
                MouseArea {
                    id: healthRefM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ShellHealth.runProbe();
                        ShellHealth.refreshMemory();
                        ShellHealth.refreshServices();
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: "Memory footprint"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.on_surface_variant
            }
            Text {
                text: ShellHealth.memorySummary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.foreground
            }
        }

        Repeater {
            model: Array.isArray(ShellHealth.issues) ? ShellHealth.issues : []
            delegate: Rectangle {
                id: issueRow
                required property var modelData
                readonly property bool isUnit: String(modelData.id || "").indexOf("unit:") === 0
                readonly property string unitName: isUnit ? String(modelData.id).slice(5) : ""
                Layout.fillWidth: true
                implicitHeight: issueInner.implicitHeight + 12
                radius: Config.cornerRadius
                color: Theme.alpha(
                    modelData.severity === "error" ? Theme.error : (modelData.severity === "info" ? Theme.primary : Theme.warning),
                    0.12
                )
                border.width: 1
                border.color: Theme.alpha(
                    modelData.severity === "error" ? Theme.error : (modelData.severity === "info" ? Theme.primary : Theme.warning),
                    0.4
                )

                RowLayout {
                    id: issueInner
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 8

                    Rectangle {
                        width: 7
                        height: 7
                        radius: 4
                        color: issueRow.modelData.severity === "error"
                            ? Theme.error
                            : (issueRow.modelData.severity === "info" ? Theme.primary : Theme.warning)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: String(issueRow.modelData.message || "")
                        wrapMode: Text.WordWrap
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        color: Theme.foreground
                    }

                    Rectangle {
                        visible: issueRow.isUnit
                        width: 54
                        height: 22
                        radius: Config.cornerRadius
                        color: rstUnitM.containsMouse ? Theme.primary : Theme.surface_variant
                        border.width: 1
                        border.color: Theme.outline_variant
                        Text {
                            anchors.centerIn: parent
                            text: "Restart"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                            font.bold: true
                            color: rstUnitM.containsMouse ? Theme.on_primary : Theme.foreground
                        }
                        MouseArea {
                            id: rstUnitM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ShellHealth.restartUnit(issueRow.unitName)
                        }
                    }
                }
            }
        }
    }

    ColumnLayout {
        visible: Array.isArray(Config.trayHiddenApps) && Config.trayHiddenApps.length > 0
        Layout.fillWidth: true
        spacing: 6

        Divider {}
        SectionLabel { title: "HIDDEN TRAY APPS" }

        Repeater {
            model: Array.isArray(Config.trayHiddenApps) ? Config.trayHiddenApps : []
            delegate: RowLayout {
                id: hidRow
                required property string modelData
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: hidRow.modelData
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.foreground
                }

                Rectangle {
                    width: 48
                    height: 22
                    radius: Config.cornerRadius
                    Accessible.role: Accessible.Button
                    Accessible.name: "Show " + hidRow.modelData + " in tray"
                    color: unhideM.containsMouse ? Theme.primary : Theme.surface_variant
                    border.width: 1
                    border.color: Theme.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: "Show"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        font.bold: true
                        color: unhideM.containsMouse ? Theme.on_primary : Theme.foreground
                    }
                    MouseArea {
                        id: unhideM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Config.unhideTrayApp(hidRow.modelData)
                    }
                }
            }
        }
    }

}
