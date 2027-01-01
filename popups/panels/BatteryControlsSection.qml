import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Second half of BatteryPanel: Battery Saver, Connected Peripheral Devices, and Power Profile.
ColumnLayout {
    id: controls

    readonly property bool limit80Active: Battery.healthModeEnabled && !Battery.topUpOnce
    readonly property bool topUpAlreadyFull: !Battery.topUpOnce && (Battery.full || Battery.percentage >= 99)

    readonly property var profiles: [
        { id: "power-saver", label: "Power-saver", icon: "leaf" },
        { id: "balanced",    label: "Balanced",    icon: "scale" },
        { id: "performance", label: "Performance", icon: "bolt" }
    ]
    readonly property var profileOptions: controls.profiles.map(p => ({ v: p.id, l: p.label, icon: p.icon }))
    readonly property var peripheralList: Array.isArray(Battery.peripheralBatteries) ? Battery.peripheralBatteries : []

    // 4. Battery Saver (Hardware Charge Limit + One-Shot Top-Up)
    ColumnLayout {
        visible: Battery.healthModeSupported
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            text: "BATTERY SAVER"
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            font.letterSpacing: 1.0
        }

        BaseCard {
            variant: "filled"
            padding: 0
            spacing: 0

            BaseListItem {
                position: "first"
                showDivider: true
                interactive: !Battery.limitBusy
                leadingIcon: "battery-warning"
                leadingIconBadge: true
                headline: "Charge to only " + Battery.chargeLimitPercent + "%"
                onClicked: if (!Battery.limitBusy) Battery.setHealthMode(!controls.limit80Active)

                BaseSwitch {
                    checked: controls.limit80Active
                    interactive: !Battery.limitBusy
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Charge limit"
                    onToggled: Battery.setHealthMode(!controls.limit80Active)
                }
            }

            BaseListItem {
                position: "last"
                interactive: !Battery.limitBusy && !controls.topUpAlreadyFull
                leadingIcon: "battery-charging"
                leadingIconBadge: true
                headline: controls.topUpAlreadyFull ? "Top up to 100% once (already full)" : "Top up to 100% once"
                onClicked: if (!Battery.limitBusy && !controls.topUpAlreadyFull) Battery.setTopUpOnce(!Battery.topUpOnce)

                BaseSwitch {
                    checked: Battery.topUpOnce
                    interactive: !Battery.limitBusy && !controls.topUpAlreadyFull
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Top up to 100% once"
                    onToggled: Battery.setTopUpOnce(!Battery.topUpOnce)
                }
            }
        }
    }

    // 5. Connected Peripheral Devices (mouse, keyboard, headset, controller)
    ColumnLayout {
        visible: controls.peripheralList.length > 0
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: "CONNECTED DEVICES"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                font.letterSpacing: 1.0
            }

            Text {
                text: String(controls.peripheralList.length)
                color: Theme.outline
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
            }
        }

        ScriptModel {
            id: peripheralModel
            values: controls.peripheralList
            objectProp: "name"
        }

        Repeater {
            model: peripheralModel
            delegate: BaseCard {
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

                    BaseIcon {
                        Layout.alignment: Qt.AlignVCenter
                        icon: String(periphCard.modelData.icon || "monitor-smartphone")
                        size: Theme.fontSizeLarge
                        color: periphCard.isLow ? Theme.error : (periphCard.modelData.charging ? Theme.primary : Theme.fg3)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: String(periphCard.modelData.name || "Device")
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                        color: Theme.fg1
                    }

                    Text {
                        text: periphCard.modelData.charging ? ("Charging · " + periphCard.pct + "%") : (periphCard.pct + "%")
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: periphCard.isLow ? Theme.error : (periphCard.modelData.charging ? Theme.primary : Theme.fg1)
                    }
                }

                BaseProgressBar {
                    Layout.fillWidth: true
                    value: Math.max(0, Math.min(1, periphCard.pct / 100.0))
                    accentColor: periphCard.isLow ? Theme.error : Theme.primary
                    trackHeight: 4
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
            text: "POWER PROFILE"
            color: Theme.fg3
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            font.letterSpacing: 1.0
        }

        BaseConnectedButtonGroup {
            Layout.fillWidth: true
            fillWidth: true
            buttonHeight: 36
            horizontalPadding: 12
            showCheckIcon: false
            enabled: Battery.powerProfileLoaded
            currentValue: Battery.powerProfileLoaded ? Battery.powerProfile : ""
            options: controls.profileOptions
            onSelected: (v) => Battery.setPowerProfile(String(v))
        }
    }
}
