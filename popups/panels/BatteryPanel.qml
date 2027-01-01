import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable Battery & Power panel shared by BatteryPopup (bar), SettingsPopup (Control Center),
// and the full Settings window. In popup mode, splits under Battery History into a 2-page
// horizontal carousel with a WidgetFrame-style stack switcher.
ColumnLayout {
    id: root

    property bool showBack: false
    property bool embeddedInSettings: false
    property bool active: true
    property bool carouselMode: !embeddedInSettings
    property int currentPage: 0
    readonly property int pageCount: 2
    readonly property int carouselGap: 16
    readonly property bool useCarousel: root.carouselMode && Battery.hasBattery
    property bool _animArmed: false
    property double _lastWheelMs: 0
    signal backClicked()

    readonly property var dev: Battery.dev
    readonly property int percentage: Battery.percentage
    readonly property bool isCharging: Battery.charging
    readonly property bool isDischarging: !Battery.plugged && Battery.hasBattery
    readonly property real watts: Battery.powerWatts
    readonly property bool limit80Active: Battery.healthModeEnabled && !Battery.topUpOnce
    readonly property bool saverPolicyOn: Battery.healthModeEnabled || Battery.topUpOnce

    property alias hoveredBarIdx: historyChart.hoveredBarIdx

    spacing: root.embeddedInSettings ? 20 : 14

    function setPage(idx) {
        const next = ((Number(idx) % root.pageCount) + root.pageCount) % root.pageCount;
        if (next === root.currentPage) return;
        root.currentPage = next;
        if (next !== 0) root.hoveredBarIdx = -1;
    }

    function stepPage(delta) {
        root.setPage(root.currentPage + (Number(delta) || 1));
    }

    onActiveChanged: {
        if (active) {
            root._animArmed = false;
            root.currentPage = 0;
            root.hoveredBarIdx = -1;
            Battery.refreshPowerProfile();
            if (typeof Battery.refreshHistory === "function") Battery.refreshHistory(false);
            Qt.callLater(() => { root._animArmed = true; });
        }
    }
    Component.onCompleted: {
        if (active) {
            Battery.refreshPowerProfile();
            if (typeof Battery.refreshHistory === "function") Battery.refreshHistory(false);
        }
        Qt.callLater(() => { root._animArmed = true; });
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

    // 1. Header (popup mode, stays pinned above the 2-page carousel)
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

    // 2. Split 2-page horizontal carousel in popup mode (split starts under Battery History),
    // or full vertical stack in embedded Settings mode.
    Item {
        id: contentStage
        Layout.fillWidth: true
        implicitHeight: root.useCarousel
            ? (root.currentPage === 0 ? pageOverview.implicitHeight : pageControls.implicitHeight)
            : (pageOverview.implicitHeight + (pageOverview.implicitHeight > 0 ? root.spacing : 0) + pageControls.implicitHeight)
        clip: root.useCarousel

        WheelHandler {
            enabled: root.useCarousel
            orientation: Qt.Horizontal
            onWheel: (event) => {
                if (Math.abs(event.angleDelta.x) < 15) return;
                const now = Date.now();
                if (now - root._lastWheelMs < 240) return;
                root._lastWheelMs = now;
                if (event.angleDelta.x < 0) root.setPage(Math.min(root.pageCount - 1, root.currentPage + 1));
                else root.setPage(Math.max(0, root.currentPage - 1));
            }
        }

        Item {
            id: carouselTrack
            width: root.useCarousel ? (contentStage.width * 2 + root.carouselGap) : contentStage.width
            height: root.useCarousel ? Math.max(pageOverview.implicitHeight, pageControls.implicitHeight) : contentStage.height
            x: root.useCarousel ? -(root.currentPage * (contentStage.width + root.carouselGap)) : 0

            Behavior on x {
                enabled: root.useCarousel && root._animArmed
                NumberAnimation {
                    duration: Theme.durationNormal
                    easing.type: Theme.easingDecelerate
                }
            }

            // Half 1: Status Hero Card + Calibration Drift Notice + 24-Hour Battery History
            ColumnLayout {
                id: pageOverview
                x: 0
                y: 0
                width: contentStage.width
                spacing: root.spacing
                opacity: (!root.useCarousel || root.currentPage === 0) ? 1.0 : 0.35
                enabled: !root.useCarousel || root.currentPage === 0

                Behavior on opacity {
                    enabled: root.useCarousel && root._animArmed
                    NumberAnimation {
                        duration: Theme.durationNormal
                        easing.type: Theme.easingDecelerate
                    }
                }

                // Base UI Status Hero Card
                BaseCard {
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

                            BaseIcon {
                                anchors.centerIn: parent
                                icon: String(Battery.popupIcon || "battery-full")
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
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.sf(26)
                            font.bold: true
                            color: (Battery.percent <= 20 && !Battery.plugged) ? Theme.error : Theme.foreground
                        }
                    }

                    BaseProgressBar {
                        visible: Battery.hasBattery
                        Layout.fillWidth: true
                        value: Math.max(0, Math.min(1, Battery.percent / 100.0))
                        accentColor: Battery.barColor
                        trackHeight: 6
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
                                font.family: Theme.monoFontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Text { text: root.rightTopLabel; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.on_surface_variant }
                            Item { Layout.fillWidth: true }
                            Text { text: root.rightTopValue; font.family: Theme.monoFontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground }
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
                                font.family: Theme.monoFontFamily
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
                            Text { text: root.rightBotValue; font.family: Theme.monoFontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: root.isCharging ? Theme.primary : Theme.foreground }
                        }
                    }
                }

                // Dismissible calibration drift note when EC may under-report energy_full under charge limiting
                Rectangle {
                    visible: Battery.hasBattery && Battery.detailsLoaded && Battery.calibrationSuspected && !Battery.calibrationNoticeDismissed
                    Layout.fillWidth: true
                    implicitHeight: driftRow.implicitHeight + 12
                    radius: Theme.cardRadius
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

                        BaseIcon {
                            Layout.alignment: Qt.AlignTop
                            icon: "triangle-alert"
                            size: Theme.fontSize
                            color: Theme.warning
                        }

                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: "EC estimate (" + Battery.cycleCount + " cycles) can drift under 80% limiting. A full drain (<15%) to 100% cycle recalibrates it."
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                            color: Theme.fg3
                        }

                        BaseIconButton {
                            icon: "x"
                            variant: "standard"
                            buttonSize: 26
                            iconSize: Theme.sf(13)
                            accessibleName: "Dismiss battery calibration notice"
                            onClicked: Battery.dismissCalibrationNotice()
                        }
                    }
                }

                // 24-Hour Battery History Card
                BatteryHistoryChart {
                    id: historyChart
                }
            }

            // Half 2: Battery Saver + Connected Devices + Power Profile
            BatteryControlsSection {
                id: pageControls
                x: root.useCarousel ? (contentStage.width + root.carouselGap) : 0
                y: root.useCarousel ? 0 : (pageOverview.implicitHeight + (pageOverview.implicitHeight > 0 ? root.spacing : 0))
                width: contentStage.width
                spacing: root.spacing
                opacity: (!root.useCarousel || root.currentPage === 1) ? 1.0 : 0.35
                enabled: !root.useCarousel || root.currentPage === 1

                Behavior on opacity {
                    enabled: root.useCarousel && root._animArmed
                    NumberAnimation {
                        duration: Theme.durationNormal
                        easing.type: Theme.easingDecelerate
                    }
                }
            }
        }
    }

    // 3. Bottom-center stacked-widget carousel switcher (matches WidgetFrame stackDotBar)
    Rectangle {
        id: stackDotBar
        visible: root.useCarousel
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: -2
        implicitWidth: stackDotsRow.implicitWidth + 12
        implicitHeight: 16
        radius: Theme.radiusPill
        color: stackDotHover.hovered ? Theme.surfaceContainerHigh : Theme.alpha(Theme.surface, 0.92)
        border.width: 1
        border.color: (stackDotHover.hovered || activeFocus) ? Theme.primary : Theme.outline_variant
        activeFocusOnTab: visible
        Accessible.role: Accessible.PageTabList
        Accessible.name: "Battery pages, page " + (root.currentPage + 1) + " of " + root.pageCount

        Behavior on border.color { ColorAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 120 } }

        Keys.onLeftPressed: root.stepPage(-1)
        Keys.onRightPressed: root.stepPage(1)
        Keys.onReturnPressed: root.stepPage(1)
        Keys.onSpacePressed: root.stepPage(1)

        HoverHandler {
            id: stackDotHover
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onClicked: root.stepPage(1)
            onWheel: (wheel) => {
                const now = Date.now();
                if (now - root._lastWheelMs < 180) return;
                const delta = wheel.angleDelta.x !== 0 ? wheel.angleDelta.x : wheel.angleDelta.y;
                if (delta !== 0) {
                    root._lastWheelMs = now;
                    root.stepPage(delta < 0 ? 1 : -1);
                }
            }
        }

        Row {
            id: stackDotsRow
            anchors.centerIn: parent
            spacing: 4

            BaseIcon {
                anchors.verticalCenter: parent.verticalCenter
                icon: "chevron-left"
                size: Theme.sf(11)
                color: prevPageMouse.containsMouse ? Theme.primary : Theme.on_surface_variant

                MouseArea {
                    id: prevPageMouse
                    anchors.fill: parent
                    anchors.margins: -3
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.stepPage(-1)
                }
            }

            Repeater {
                model: root.pageCount
                delegate: Rectangle {
                    id: pageDot
                    required property int index
                    readonly property bool isCur: index === root.currentPage
                    anchors.verticalCenter: parent.verticalCenter
                    width: isCur ? 14 : 6
                    height: 4
                    radius: Theme.shapeFull
                    color: isCur
                        ? Theme.primary
                        : (segMouse.containsMouse ? Theme.foreground : Theme.alpha(Theme.on_surface_variant, 0.45))

                    Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 120 } }

                    MouseArea {
                        id: segMouse
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (pageDot.isCur) root.stepPage(1);
                            else root.setPage(pageDot.index);
                        }
                    }
                }
            }

            BaseIcon {
                anchors.verticalCenter: parent.verticalCenter
                icon: "chevron-right"
                size: Theme.sf(11)
                color: nextPageMouse.containsMouse ? Theme.primary : Theme.on_surface_variant

                MouseArea {
                    id: nextPageMouse
                    anchors.fill: parent
                    anchors.margins: -3
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.stepPage(1)
                }
            }
        }
    }
}
