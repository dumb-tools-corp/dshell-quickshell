import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable Battery & Power panel shared by BatteryPopup (bar) and SettingsPopup (Control Center).
ColumnLayout {
    id: root

    property bool showBack: false
    property bool embeddedInSettings: false
    property bool active: true
    signal backClicked()

    readonly property var dev: Battery.dev
    readonly property int percentage: Battery.percentage
    readonly property bool isCharging: Battery.charging
    readonly property bool isDischarging: !Battery.plugged && Battery.hasBattery
    readonly property real watts: Battery.powerWatts
    readonly property bool limit80Active: Battery.healthModeEnabled && !Battery.topUpOnce
    readonly property bool saverPolicyOn: Battery.healthModeEnabled || Battery.topUpOnce
    readonly property bool topUpAlreadyFull: !Battery.topUpOnce && (Battery.full || Battery.percentage >= 99)

    property alias hoveredBarIdx: historyChart.hoveredBarIdx

    readonly property var profiles: [
        { id: "power-saver", label: "Power-saver", icon: "eco" },
        { id: "balanced",    label: "Balanced",    icon: "balance" },
        { id: "performance", label: "Performance", icon: "bolt" }
    ]
    readonly property var profileOptions: root.profiles.map(p => ({ v: p.id, l: p.label, icon: p.icon }))

    readonly property var peripheralList: Array.isArray(Battery.peripheralBatteries) ? Battery.peripheralBatteries : []

    spacing: root.embeddedInSettings ? 20 : 14

    onActiveChanged: {
        if (active) {
            root.hoveredBarIdx = -1;
            Battery.refreshPowerProfile();
            if (typeof Battery.refreshHistory === "function") Battery.refreshHistory(false);
        }
    }
    Component.onCompleted: {
        if (active) {
            Battery.refreshPowerProfile();
            if (typeof Battery.refreshHistory === "function") Battery.refreshHistory(false);
        }
    }

    function formatTime(seconds) {
        if (!seconds || seconds <= 0 || seconds > 86400 * 2) return "—";
        const hrs = Math.floor(seconds / 3600);
        const mins = Math.floor((seconds % 3600) / 60);
        if (hrs > 0 && mins > 0) return hrs + "h " + mins + "m";
        if (hrs > 0) return hrs + "h";
        return Math.max(1, mins) + "m";
    }

    readonly property string rightTopLabel: {
        if (isCharging && dev && dev.timeToFull > 0 && dev.timeToFull <= 86400 * 2)
            return "Time to full";
        if (isDischarging && dev && dev.timeToEmpty > 0 && dev.timeToEmpty <= 86400 * 2)
            return "Time left";
        return "Cycle count";
    }

    readonly property string rightTopValue: {
        if (isCharging && dev && dev.timeToFull > 0 && dev.timeToFull <= 86400 * 2)
            return formatTime(dev.timeToFull);
        if (isDischarging && dev && dev.timeToEmpty > 0 && dev.timeToEmpty <= 86400 * 2)
            return formatTime(dev.timeToEmpty);
        return Battery.cycleCount > 0 ? String(Battery.cycleCount) : "—";
    }

    readonly property string rightBotLabel: {
        if (isCharging) return "Charging";
        if (isDischarging) return "Discharging";
        if (Battery.chargeLimitedActive) return "Charge limit";
        return "Power";
    }

    readonly property string rightBotValue: {
        if (watts >= 0.1) return watts.toFixed(1) + "W";
        if (Battery.chargeLimitedActive) return Battery.chargeLimitPercent + "% cap";
        if (Battery.full) return "Full";
        return "0.0W";
    }

    readonly property string historyHoverText: historyChart.historyHoverText

    // 1. Header (popup mode)
    PanelHeader {
        visible: !root.embeddedInSettings
        showBack: root.showBack
        glyph: Battery.popupIcon
        glyphColor: Battery.barColor
        glyphSize: 24
        title: "Battery"
        titleSize: Theme.fontSizeLarge
        subtitle: Battery.statusSubtitle
        onBackClicked: root.backClicked()

        Text {
            text: Battery.hasBattery ? (root.percentage + "%") : "AC"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(26)
            font.bold: true
            color: (Battery.percent <= 20 && !Battery.plugged) ? Theme.error : Theme.foreground
        }
    }

    // 2. Material 3 Expressive Status Hero Card
    M3Card {
        visible: Battery.hasBattery || root.embeddedInSettings
        variant: "elevated"
        padding: 14
        spacing: 10

        RowLayout {
            visible: root.embeddedInSettings
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                radius: Theme.radiusPill
                color: Theme.primaryContainer

                M3Icon {
                    anchors.centerIn: parent
                    icon: String(Battery.popupIcon || "battery_full")
                    size: Theme.sf(18)
                    filled: true
                    color: (Battery.percent <= 20 && !Battery.plugged) ? Theme.error : Theme.on_primary_container
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: Battery.hasBattery ? "Battery Status" : "AC Power"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: Battery.statusSubtitle
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    elide: Text.ElideRight
                }
            }

            Text {
                text: Battery.hasBattery ? (root.percentage + "%") : "AC"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(26)
                font.bold: true
                color: (Battery.percent <= 20 && !Battery.plugged) ? Theme.error : Theme.foreground
            }
        }

        M3ProgressBar {
            visible: Battery.hasBattery
            Layout.fillWidth: true
            value: Math.max(0, Math.min(1, Battery.percent / 100.0))
            accentColor: Battery.barColor
            trackHeight: Theme.expressive ? 8 : 6
            markerRatio: Battery.healthModeSupported ? (Battery.chargeLimitPercent / 100.0) : -1.0
        }

        GridLayout {
            visible: Battery.hasBattery
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 24
            rowSpacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text { text: "Battery size"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
                Item { Layout.fillWidth: true }
                Text {
                    text: {
                        if (!Battery.detailsLoaded && Battery.energyFullWh <= 0) return "—";
                        const fullR = Math.round(Battery.energyFullWh);
                        const designR = Math.round(Battery.energyDesignWh);
                        if (designR > 0 && fullR > 0 && Math.abs(designR - fullR) >= 1) {
                            return fullR + "/" + designR + "Wh";
                        }
                        return fullR > 0 ? (fullR + "Wh") : (designR > 0 ? (designR + "Wh") : "—");
                    }
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text { text: root.rightTopLabel; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
                Item { Layout.fillWidth: true }
                Text { text: root.rightTopValue; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text { text: "Battery health"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
                Item { Layout.fillWidth: true }
                Text {
                    text: {
                        if (!Battery.detailsLoaded) return "—";
                        return Battery.calibrationSuspected
                            ? ("~" + Battery.healthPercent + "% (est.)")
                            : (Battery.healthPercent + "%");
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: (Battery.detailsLoaded && Battery.calibrationSuspected && !Battery.calibrationNoticeDismissed)
                        ? Theme.warning : Theme.foreground
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text { text: root.rightBotLabel; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
                Item { Layout.fillWidth: true }
                Text { text: root.rightBotValue; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: root.isCharging ? Theme.primary : Theme.foreground }
            }
        }
    }

    // Dismissible calibration drift note when EC may under-report energy_full under charge limiting
    Rectangle {
        visible: Battery.hasBattery && Battery.detailsLoaded && Battery.calibrationSuspected && !Battery.calibrationNoticeDismissed
        Layout.fillWidth: true
        implicitHeight: driftRow.implicitHeight + 12
        radius: Theme.shapeMedium
        color: Theme.alpha(Theme.warning, 0.10)
        border.width: 1
        border.color: Theme.alpha(Theme.warning, 0.35)

        RowLayout {
            id: driftRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 10
            anchors.rightMargin: 8
            spacing: 8

            M3Icon {
                Layout.alignment: Qt.AlignTop
                icon: "warning"
                size: Theme.fontSize
                color: Theme.warning
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: "EC estimate (" + Battery.cycleCount + " cycles) can drift under 80% limiting. A full drain (<15%) to 100% cycle recalibrates it."
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                color: Theme.on_surface_variant
            }

            M3IconButton {
                icon: "close"
                variant: "standard"
                buttonSize: 26
                iconSize: Theme.sf(13)
                accessibleName: "Dismiss battery calibration notice"
                onClicked: Battery.dismissCalibrationNotice()
            }
        }
    }

    // 3. 24-Hour Battery History Card
    BatteryHistoryChart {
        id: historyChart
    }

    // 4. Battery Saver (Hardware Charge Limit + One-Shot Top-Up)
    ColumnLayout {
        visible: Battery.healthModeSupported
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            text: "Battery Saver"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.listGap

            M3ListItem {
                position: "first"
                showDivider: true
                interactive: !Battery.limitBusy
                leadingIcon: "battery_alert"
                leadingIconBadge: true
                selected: root.limit80Active
                headline: "Charge to only " + Battery.chargeLimitPercent + "%"
                onClicked: if (!Battery.limitBusy) Battery.setHealthMode(!root.limit80Active)

                ToggleSwitch {
                    checked: root.limit80Active
                    interactive: !Battery.limitBusy
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Charge limit"
                    onToggled: Battery.setHealthMode(!root.limit80Active)
                }
            }

            M3ListItem {
                position: "last"
                interactive: !Battery.limitBusy && !root.topUpAlreadyFull
                leadingIcon: "battery_charging_full"
                leadingIconBadge: true
                selected: Battery.topUpOnce
                headline: root.topUpAlreadyFull ? "Top up to 100% once (already full)" : "Top up to 100% once"
                onClicked: if (!Battery.limitBusy && !root.topUpAlreadyFull) Battery.setTopUpOnce(!Battery.topUpOnce)

                ToggleSwitch {
                    checked: Battery.topUpOnce
                    interactive: !Battery.limitBusy && !root.topUpAlreadyFull
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Top up to 100% once"
                    onToggled: Battery.setTopUpOnce(!Battery.topUpOnce)
                }
            }
        }
    }

    // 5. Connected Peripheral Devices (mouse, keyboard, headset, controller)
    ColumnLayout {
        visible: root.peripheralList.length > 0
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: "Connected Devices"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Text {
                text: String(root.peripheralList.length)
                color: Theme.outline
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
            }
        }

        ScriptModel {
            id: peripheralModel
            values: root.peripheralList
            objectProp: "name"
        }

        Repeater {
            model: peripheralModel
            delegate: M3Card {
                id: periphCard
                required property var modelData
                readonly property int pct: Math.max(0, Math.min(100, Math.round(Number(modelData.percent !== undefined ? modelData.percent : modelData.percentage) || 0)))
                readonly property bool isLow: pct <= 20 && !modelData.charging
                variant: "filled"
                padding: 12
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    M3Icon {
                        Layout.alignment: Qt.AlignVCenter
                        icon: String(periphCard.modelData.icon || "devices")
                        size: Theme.fontSizeLarge
                        color: periphCard.isLow ? Theme.error : (periphCard.modelData.charging ? Theme.primary : Theme.on_surface_variant)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: String(periphCard.modelData.name || "Device")
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                        color: Theme.foreground
                    }

                    Text {
                        text: periphCard.modelData.charging ? ("Charging · " + periphCard.pct + "%") : (periphCard.pct + "%")
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: periphCard.isLow ? Theme.error : (periphCard.modelData.charging ? Theme.primary : Theme.foreground)
                    }
                }

                M3ProgressBar {
                    Layout.fillWidth: true
                    value: Math.max(0, Math.min(1, periphCard.pct / 100.0))
                    accentColor: periphCard.isLow ? Theme.error : Theme.primary
                    trackHeight: Theme.expressive ? 6 : 4
                }
            }
        }
    }

    // 6. Power Profile Selector
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            text: "Power Profile"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        M3ConnectedButtonGroup {
            Layout.fillWidth: true
            fillWidth: true
            buttonHeight: 36
            horizontalPadding: 12
            showCheckIcon: false
            enabled: Battery.powerProfileLoaded
            currentValue: Battery.powerProfileLoaded ? Battery.powerProfile : ""
            options: root.profileOptions
            onSelected: (v) => Battery.setPowerProfile(String(v))
        }
    }
}
