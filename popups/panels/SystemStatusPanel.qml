import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// System Status subview (opened from the User/Session header pill in Control Center):
// displays Shell Health diagnostics + pacman / yay / flatpak update counts and in-shell installer.
ColumnLayout {
    id: root

    property bool showBack: true
    property bool active: false
    signal backClicked()
    signal requestDismiss()

    readonly property string userName: Quickshell.env("USER") || "user"

    onActiveChanged: {
        if (active) {
            ShellHealth.refreshMemory();
            ShellHealth.refreshServices();
            ShellHealth.refreshUpdates(false);
        }
    }

    Component.onCompleted: {
        ShellHealth.refreshMemory();
        ShellHealth.refreshServices();
        ShellHealth.refreshUpdates(false);
    }

    spacing: 12

    PanelHeader {
        showBack: root.showBack
        glyph: "󰀄"
        title: root.userName
        subtitle: ShellHealth.hasAlert
            ? (ShellHealth.alertCount + (ShellHealth.alertCount === 1 ? " health alert" : " health alerts"))
            : "System & Health"
        onBackClicked: root.backClicked()
    }

    Divider {}

    // ---- PACKAGE UPDATES (COUNTS ONLY: PACMAN / YAY / FLATPAK) ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            SectionLabel { Layout.fillWidth: true; title: "SYSTEM UPDATES" }
            Text {
                text: ShellHealth.updatesInstalling
                    ? "Installing…"
                    : (ShellHealth.updatesChecking
                        ? "Checking…"
                        : (ShellHealth.updatesChecked
                            ? (ShellHealth.totalUpdates > 0 ? (ShellHealth.totalUpdates + " available") : "Up to date")
                            : "—"))
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                font.bold: true
                color: (ShellHealth.updatesInstalling || ShellHealth.totalUpdates > 0) ? Theme.primary : Theme.success
            }
            Rectangle {
                width: 54
                height: 20
                radius: Config.cornerRadius
                opacity: ShellHealth.updatesInstalling ? 0.45 : 1.0
                color: (updRefM.containsMouse && !ShellHealth.updatesInstalling) ? Theme.primary : Theme.surface_variant
                border.width: 1
                border.color: Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: ShellHealth.updatesChecking ? "…" : "Check"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                    font.bold: true
                    color: (updRefM.containsMouse && !ShellHealth.updatesInstalling) ? Theme.on_primary : Theme.foreground
                }
                MouseArea {
                    id: updRefM
                    anchors.fill: parent
                    enabled: !ShellHealth.updatesInstalling
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ShellHealth.refreshUpdates(true)
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: {
                    const rows = [];
                    if (ShellHealth.hasPacman || !ShellHealth.updatesChecked) {
                        rows.push({ name: "Pacman", glyph: "󰣇", count: ShellHealth.pacmanUpdates });
                    }
                    if (ShellHealth.hasYay) {
                        rows.push({ name: "AUR (yay)", glyph: "󰏗", count: ShellHealth.yayUpdates });
                    }
                    if (ShellHealth.hasFlatpak) {
                        rows.push({ name: "Flatpak", glyph: "󰏖", count: ShellHealth.flatpakUpdates });
                    }
                    return rows;
                }
                delegate: Rectangle {
                    id: updRow
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: Config.cornerRadius
                    color: Theme.surface_variant
                    border.width: 1
                    border.color: updRow.modelData.count > 0 ? Theme.alpha(Theme.primary, 0.45) : Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Text {
                            text: updRow.modelData.glyph
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            color: updRow.modelData.count > 0 ? Theme.primary : Theme.on_surface_variant
                        }

                        Text {
                            Layout.fillWidth: true
                            text: updRow.modelData.name
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.foreground
                        }

                        Text {
                            text: ShellHealth.updatesChecking && !ShellHealth.updatesChecked
                                ? "…"
                                : (updRow.modelData.count === 0
                                    ? "0"
                                    : (updRow.modelData.count + (updRow.modelData.count === 1 ? " update" : " updates")))
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                            font.bold: updRow.modelData.count > 0
                            color: updRow.modelData.count > 0 ? Theme.primary : Theme.on_surface_variant
                        }
                    }
                }
            }
        }

        // Live in-shell installation progress card
        Rectangle {
            visible: ShellHealth.updatesInstalling
            Layout.fillWidth: true
            implicitHeight: progCol.implicitHeight + 16
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.primary, 0.10)
            border.width: 1
            border.color: Theme.alpha(Theme.primary, 0.45)

            ColumnLayout {
                id: progCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 10
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "󰚰"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        color: Theme.primary
                        SequentialAnimation on opacity {
                            running: ShellHealth.updatesInstalling
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.35; duration: 600 }
                            NumberAnimation { to: 1.0; duration: 600 }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: ShellHealth.updatesStage || "Installing updates…"
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: Theme.foreground
                    }

                    Rectangle {
                        width: 54
                        height: 20
                        radius: Config.cornerRadius
                        color: cancelUpdM.containsMouse ? Theme.error : Theme.surface_variant
                        border.width: 1
                        border.color: cancelUpdM.containsMouse ? Theme.error : Theme.outline_variant
                        Text {
                            anchors.centerIn: parent
                            text: "Cancel"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                            font.bold: true
                            color: cancelUpdM.containsMouse ? Theme.on_error : Theme.foreground
                        }
                        MouseArea {
                            id: cancelUpdM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ShellHealth.cancelInstallUpdates()
                        }
                    }
                }

                Text {
                    visible: ShellHealth.updatesProgressLine.length > 0
                    Layout.fillWidth: true
                    text: ShellHealth.updatesProgressLine
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                    color: Theme.on_surface_variant
                }
            }
        }

        // Last upgrade error notice (dismissible)
        Rectangle {
            visible: !ShellHealth.updatesInstalling && ShellHealth.updatesLastError.length > 0
            Layout.fillWidth: true
            implicitHeight: updErrRow.implicitHeight + 12
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.error, 0.14)
            border.width: 1
            border.color: Theme.alpha(Theme.error, 0.48)

            RowLayout {
                id: updErrRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 8
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: ShellHealth.updatesLastError
                    wrapMode: Text.Wrap
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                    color: Theme.foreground
                }

                Text {
                    text: "󰅖"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: errDismissM.containsMouse ? Theme.foreground : Theme.on_surface_variant
                    MouseArea {
                        id: errDismissM
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellHealth.updatesLastError = ""
                    }
                }
            }
        }

        FooterButton {
            visible: !ShellHealth.updatesInstalling && ShellHealth.totalUpdates > 0
            glyph: "󰚰"
            label: "Install " + ShellHealth.totalUpdates + (ShellHealth.totalUpdates === 1 ? " Update" : " Updates")
            onClicked: {
                root.requestDismiss();
                ShellHealth.requestInstallUpdates();
            }
        }
    }

    Divider {}

    // ---- SHELL HEALTH ----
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
}
