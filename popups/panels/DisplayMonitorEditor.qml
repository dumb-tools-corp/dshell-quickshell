import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Per-monitor configuration card: power toggle, scale, rotation, resolution/Hz,
// VRR, 10-bit/HDR color management, and internal/DDC brightness
// (extracted from DisplayPanel.qml).
Rectangle {
    id: monCard

    required property var panel
    required property var modelData
    readonly property var root: monCard.panel

    readonly property bool isInt: Display.isInternal(modelData)
    readonly property var ddcInfo: Display.ddcMap[modelData.name] || null
    readonly property string curModeStr: modelData.width + "x" + modelData.height + "@" + Number(modelData.refreshRate).toFixed(2) + "Hz"
    readonly property string curCmNorm: {
        const raw = String(modelData.colorManagementPreset || "auto").toLowerCase();
        if (raw === "hdr" || raw === "hdredid") return "hdr";
        if (raw === "wide") return "wide";
        return "auto";
    }
    property bool modesExpanded: false

    Layout.fillWidth: true
    implicitHeight: cardCol.implicitHeight + 20
    radius: Config.cornerRadius
    color: Theme.surface_variant
    border.width: 1
    border.color: modelData.focused ? Theme.alpha(Theme.primary, 0.55) : Theme.outline_variant

    ColumnLayout {
        id: cardCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 10
        spacing: 8

        // Monitor header
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: Theme.icon(monCard.isInt ? "󰌢" : "󰍹")
                font.family: Theme.iconFontFor(monCard.isInt ? "󰌢" : "󰍹"); font.pixelSize: Theme.sf(16)
                color: monCard.modelData.disabled ? Theme.outline : Theme.primary
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    text: monCard.modelData.name + (monCard.isInt ? "  (Built-in)" : "")
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                    color: monCard.modelData.disabled ? Theme.on_surface_variant : Theme.foreground
                }
                Text {
                    Layout.fillWidth: true
                    text: monCard.modelData.disabled
                          ? "Disabled"
                          : (Display.formatMode(monCard.modelData) + "  ·  "
                             + Number(monCard.modelData.scale || 1).toFixed(2).replace(/\.?0+$/, "") + "×"
                             + (Number(monCard.modelData.bitdepth) === 10 ? "  ·  10-bit" : "")
                             + (monCard.curCmNorm === "hdr" ? " HDR" : "")
                             + (monCard.modelData.mirrorOf !== "none" ? ("  ·  Mirror of " + monCard.modelData.mirrorOf) : ""))
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                    color: Theme.on_surface_variant
                }
            }

            ToggleSwitch {
                visible: Display.count >= 2
                checked: !monCard.modelData.disabled
                interactive: monCard.modelData.disabled || Display.enabledCount > 1
                onToggled: Display.applyMonitor(monCard.modelData, { disabled: !monCard.modelData.disabled })
            }
        }

        // Scale selector
        ColumnLayout {
            visible: !monCard.modelData.disabled
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: "SCALE"
                font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true; font.letterSpacing: 0.6
                color: Theme.on_surface_variant
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: monCard.root ? monCard.root.scaleChoices : []
                    delegate: Rectangle {
                        id: scChip
                        required property real modelData
                        readonly property bool active: Math.abs(Number(monCard.modelData.scale || 1) - modelData) < 0.03

                        Layout.fillWidth: true
                        implicitHeight: 24
                        radius: Config.cornerRadius
                        color: active ? Theme.primary : (scM.containsMouse ? Theme.surface : "transparent")
                        border.width: 1
                        border.color: active ? Theme.primary : Theme.outline_variant

                        Text {
                            anchors.centerIn: parent
                            text: scChip.modelData + "×"
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: scChip.active
                            color: scChip.active ? Theme.on_primary : Theme.foreground
                        }

                        MouseArea {
                            id: scM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Display.applyMonitor(monCard.modelData, { scale: scChip.modelData })
                        }
                    }
                }
            }
        }

        // Rotation selector
        ColumnLayout {
            visible: !monCard.modelData.disabled
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: "ROTATION"
                font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true; font.letterSpacing: 0.6
                color: Theme.on_surface_variant
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: monCard.root ? monCard.root.rotationChoices : []
                    delegate: Rectangle {
                        id: rotChip
                        required property var modelData
                        readonly property bool active: Number(monCard.modelData.transform || 0) === modelData.val

                        Layout.fillWidth: true
                        implicitHeight: 24
                        radius: Config.cornerRadius
                        color: active ? Theme.primary : (rM.containsMouse ? Theme.surface : "transparent")
                        border.width: 1
                        border.color: active ? Theme.primary : Theme.outline_variant

                        Text {
                            anchors.centerIn: parent
                            text: rotChip.modelData.label
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: rotChip.active
                            color: rotChip.active ? Theme.on_primary : Theme.foreground
                        }

                        MouseArea {
                            id: rM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Display.applyMonitor(monCard.modelData, { transform: rotChip.modelData.val })
                        }
                    }
                }
            }
        }

        // Resolution & refresh rate selector (collapsible when many modes exist)
        ColumnLayout {
            visible: !monCard.modelData.disabled && monCard.modelData.availableModes.length > 1
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "RESOLUTION & REFRESH"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true; font.letterSpacing: 0.6
                    color: Theme.on_surface_variant
                }
                Text {
                    visible: monCard.modelData.availableModes.length > 4
                    text: monCard.modesExpanded ? "Hide" : ("All (" + monCard.modelData.availableModes.length + ")")
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                    color: Theme.primary
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: monCard.modesExpanded = !monCard.modesExpanded
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: monCard.modesExpanded
                           ? monCard.modelData.availableModes
                           : monCard.modelData.availableModes.slice(0, 4)
                    delegate: Rectangle {
                        id: mChip
                        required property string modelData
                        readonly property bool active: mChip.modelData === monCard.curModeStr
                            || mChip.modelData.indexOf(monCard.modelData.width + "x" + monCard.modelData.height + "@" + Math.round(monCard.modelData.refreshRate)) === 0

                        width: mLbl.implicitWidth + 14
                        height: 24
                        radius: Config.cornerRadius
                        color: active ? Theme.primary : (mM.containsMouse ? Theme.surface : "transparent")
                        border.width: 1
                        border.color: active ? Theme.primary : Theme.outline_variant

                        Text {
                            id: mLbl
                            anchors.centerIn: parent
                            text: mChip.modelData.replace(/\.00Hz$/, "Hz")
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: mChip.active
                            color: mChip.active ? Theme.on_primary : Theme.foreground
                        }

                        MouseArea {
                            id: mM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Display.applyMonitor(monCard.modelData, { mode: mChip.modelData })
                        }
                    }
                }
            }
        }

        // Variable Refresh Rate (Adaptive Sync / VRR) selector
        ColumnLayout {
            visible: !monCard.modelData.disabled
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "ADAPTIVE SYNC (VRR)"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true; font.letterSpacing: 0.6
                    color: Theme.on_surface_variant
                }

                Item { Layout.fillWidth: true }

                Text {
                    readonly property int curVrr: typeof monCard.modelData.vrr === "number"
                        ? monCard.modelData.vrr
                        : (monCard.modelData.vrr ? 1 : 0)
                    readonly property bool live: !!monCard.modelData.vrrLive
                    readonly property bool cap: !!monCard.modelData.vrrCapable
                    text: {
                        if (!cap) return "Not supported";
                        if (live) return "Active";
                        if (curVrr === 2) return "Armed (fullscreen)";
                        if (curVrr === 1) return "Pending";
                        return "Off";
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    font.bold: cap && (live || curVrr > 0)
                    color: {
                        if (!cap) return Theme.outline;
                        if (live) return Theme.success;
                        if (curVrr === 2) return Theme.primary;
                        return Theme.on_surface_variant;
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: monCard.root ? monCard.root.vrrChoices : []
                    delegate: Rectangle {
                        id: vrrChip
                        required property var modelData
                        readonly property bool cap: !!monCard.modelData.vrrCapable
                        readonly property bool allowed: cap || modelData.val === 0
                        readonly property int curVrr: typeof monCard.modelData.vrr === "number"
                            ? monCard.modelData.vrr
                            : (monCard.modelData.vrr ? 1 : 0)
                        readonly property bool active: curVrr === modelData.val

                        Layout.fillWidth: true
                        implicitHeight: 24
                        radius: Config.cornerRadius
                        opacity: allowed ? 1.0 : 0.42
                        color: active ? Theme.primary : (vrrM.containsMouse && allowed ? Theme.surface : "transparent")
                        border.width: 1
                        border.color: active ? Theme.primary : Theme.outline_variant

                        Text {
                            anchors.centerIn: parent
                            text: vrrChip.modelData.label
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: vrrChip.active
                            color: vrrChip.active ? Theme.on_primary : Theme.foreground
                        }

                        MouseArea {
                            id: vrrM
                            anchors.fill: parent
                            enabled: vrrChip.allowed
                            hoverEnabled: vrrChip.allowed
                            cursorShape: vrrChip.allowed ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                            onClicked: Display.setVrr(monCard.modelData.name, vrrChip.modelData.val)
                        }
                    }
                }
            }
        }

        // HDR & Color Depth (10-bit / HDR) selector alongside VRR
        ColumnLayout {
            visible: !monCard.modelData.disabled
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "COLOR & HDR"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true; font.letterSpacing: 0.6
                    color: Theme.on_surface_variant
                }
                Text {
                    visible: !!monCard.modelData.hdrCapable
                    text: "HDR capable"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9)
                    color: Theme.primary
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: monCard.root ? monCard.root.bitdepthChoices : []
                    delegate: Rectangle {
                        id: bdChip
                        required property var modelData
                        readonly property bool active: Number(monCard.modelData.bitdepth || 8) === modelData.val

                        Layout.fillWidth: true
                        implicitHeight: 24
                        radius: Config.cornerRadius
                        color: active ? Theme.primary : (bdM.containsMouse ? Theme.surface : "transparent")
                        border.width: 1
                        border.color: active ? Theme.primary : Theme.outline_variant

                        Text {
                            anchors.centerIn: parent
                            text: bdChip.modelData.label
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: bdChip.active
                            color: bdChip.active ? Theme.on_primary : Theme.foreground
                        }

                        MouseArea {
                            id: bdM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Display.setBitdepth(monCard.modelData.name, bdChip.modelData.val)
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 16
                    color: Theme.outline_variant
                }

                Repeater {
                    model: monCard.root ? monCard.root.cmChoices : []
                    delegate: Rectangle {
                        id: cmChip
                        required property var modelData
                        readonly property bool active: monCard.curCmNorm === modelData.val

                        Layout.fillWidth: true
                        implicitHeight: 24
                        radius: Config.cornerRadius
                        color: active ? Theme.primary : (cmM.containsMouse ? Theme.surface : "transparent")
                        border.width: 1
                        border.color: active ? Theme.primary : Theme.outline_variant

                        Text {
                            anchors.centerIn: parent
                            text: cmChip.modelData.label
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: cmChip.active
                            color: cmChip.active ? Theme.on_primary : Theme.foreground
                        }

                        MouseArea {
                            id: cmM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Display.setColorManagement(monCard.modelData.name, cmChip.modelData.val)
                        }
                    }
                }
            }
        }

        // Internal backlight brightness slider
        QsSlider {
            visible: !monCard.modelData.disabled && monCard.isInt && Brightness.available
            glyph: Brightness.percent <= 30 ? "󰃞" : (Brightness.percent <= 70 ? "󰃟" : "󰃠")
            value: Brightness.percent / 100.0
            onGlyphClicked: Brightness.set(Brightness.percent <= 25 ? 80 : 25)
            onMoved: (v) => Brightness.set(Math.max(1, Math.round(v * 100)))
        }

        // External monitor DDC/CI brightness slider (when ddcutil detects this display)
        QsSlider {
            visible: !monCard.modelData.disabled && !monCard.isInt && Display.ddcAvailable && monCard.ddcInfo !== null
            glyph: "󰃠"
            value: monCard.ddcInfo ? (monCard.ddcInfo.percent / 100.0) : 0.5
            onGlyphClicked: { if (monCard.ddcInfo) Display.setExternalBrightness(monCard.ddcInfo.bus, monCard.ddcInfo.percent <= 25 ? 80 : 25); }
            onMoved: (v) => { if (monCard.ddcInfo) Display.setExternalBrightness(monCard.ddcInfo.bus, Math.round(v * 100)); }
        }
    }
}
