import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../widgets/WidgetUtils.js" as WidgetUtils
import "../.."
import ".."

// System Status subview (opened from the User/Session header pill in Control Center):
// displays Shell Health diagnostics + pacman / yay / flatpak update counts.
ColumnLayout {
    id: root

    property bool showBack: true
    property bool active: false
    signal backClicked()
    signal requestDismiss()

    readonly property string userName: Quickshell.env("USER") || "user"

    function launchSystemUpgrade() {
        const parts = [];
        if (ShellHealth.pacmanUpdates > 0 || ShellHealth.yayUpdates > 0) {
            if (ShellHealth.hasYay) parts.push("yay -Syu");
            else parts.push("sudo pacman -Syu");
        }
        if (ShellHealth.flatpakUpdates > 0 && ShellHealth.hasFlatpak) {
            parts.push("flatpak update");
        }
        if (parts.length === 0) return;
        const script = parts.join(" && ") + "; echo; printf 'Done. Press Enter to close…'; read _";
        const termCmd = WidgetUtils.terminalExecArgs(Config.terminalCmd, ["sh", "-c", script]);
        const scoped = ["systemd-run", "--user", "--scope", "--slice=app.slice", "--collect", "--"].concat(termCmd);
        root.requestDismiss();
        Quickshell.execDetached(scoped);
    }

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
                text: ShellHealth.updatesChecking
                    ? "Checking…"
                    : (ShellHealth.updatesChecked
                        ? (ShellHealth.totalUpdates > 0 ? (ShellHealth.totalUpdates + " available") : "Up to date")
                        : "—")
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                font.bold: true
                color: ShellHealth.totalUpdates > 0 ? Theme.primary : Theme.success
            }
            Rectangle {
                width: 54
                height: 20
                radius: Config.cornerRadius
                color: updRefM.containsMouse ? Theme.primary : Theme.surface_variant
                border.width: 1
                border.color: Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: ShellHealth.updatesChecking ? "…" : "Check"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                    font.bold: true
                    color: updRefM.containsMouse ? Theme.on_primary : Theme.foreground
                }
                MouseArea {
                    id: updRefM
                    anchors.fill: parent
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

        FooterButton {
            visible: ShellHealth.totalUpdates > 0
            glyph: "󰚰"
            label: "Install " + ShellHealth.totalUpdates + (ShellHealth.totalUpdates === 1 ? " Update" : " Updates") + " in Terminal"
            onClicked: root.launchSystemUpgrade()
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
