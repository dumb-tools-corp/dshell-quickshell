import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "SettingsCatalog.js" as Cat
import "../popups/panels"
import ".."

// Right content pane for Settings:
// - Frameless, non-CSD layout (no window headerbar or drag region)
// - Contextual in-content navigation bar (only shown when sub-tabs, sub-page, history, undo, search, or narrow sidebar toggle are active)
// - Clean centered preferences page hosting native preferences panes without nested popup headers
Rectangle {
    id: contentPane

    property string activeCat: "appearance"
    property string searchQuery: ""
    property bool narrowMode: false
    property bool sidebarVisible: true
    property bool showAdvanced: false
    property int historyCount: 0
    property bool canGoBackHistory: false
    property bool canGoForwardHistory: false
    property int navDirection: 1
    property bool navSlideActive: false
    property var groupedSections: []
    property var valueForFn: null
    property var isOverriddenFn: null
    property string pointerSubTab: "mouse"    // "mouse" | "touchpad" | "gestures"
    property string layoutSubTab: "layout"    // "layout" | "rules"
    property string privacySubTab: "privacy"  // "privacy" | "security" | "users"
    property string appsSubTab: "installed"   // "installed" | "startup" | "services"
    property string highlightedItemId: ""
    property string _targetItemId: ""
    property int _focusAttempts: 0

    // Browser-style horizontal two-finger trackpad swipe navigation state
    property real swipeDeltaX: 0
    property bool swipeActive: false
    property bool swipeCooldown: false
    readonly property real swipeThreshold: 72
    readonly property bool canGoBackAny: canGoBackSubPage || canGoBackHistory
    readonly property real swipeProgress: Math.min(1.0, Math.abs(swipeDeltaX) / swipeThreshold)
    readonly property bool swipeArmed: Math.abs(swipeDeltaX) >= swipeThreshold

    signal sidebarToggleRequested()
    signal navigateBackRequested()
    signal navigateForwardRequested()
    signal pointerSubTabSelected(string tab)
    signal layoutSubTabSelected(string tab)
    signal privacySubTabSelected(string tab)
    signal appsSubTabSelected(string tab)
    signal undoRequested()
    signal showAdvancedToggled()
    signal itemValueChanged(var item, var newValue)
    signal itemStepped(var item, int delta)
    signal itemResetRequested(string path)

    readonly property bool isSearching: searchQuery.trim().length > 0
    readonly property bool isLayoutView: !isSearching && activeCat === "layout"
    readonly property bool isRulesView: isLayoutView && layoutSubTab === "rules"
    readonly property bool isMouseView: !isSearching && activeCat === "mouse"
    readonly property bool isGesturesView: isMouseView && pointerSubTab === "gestures"
    readonly property bool isCornersView: isMouseView && pointerSubTab === "corners"
    readonly property bool isShellSplitView: !isSearching && (activeCat === "bar" || activeCat === "dock")
    readonly property bool isKeyboardView: !isSearching && activeCat === "keyboard"
    readonly property bool isDictationView: !isSearching && activeCat === "dictation"
    readonly property bool isShortcutsView: !isSearching && activeCat === "shortcuts"
    readonly property bool isAppearanceView: !isSearching && activeCat === "appearance"
    readonly property bool isBackupView: !isSearching && activeCat === "backup"
    readonly property bool isPrivacyView: !isSearching && activeCat === "privacy"
    readonly property bool isAccessibilityView: !isSearching && activeCat === "accessibility"
    readonly property bool isAppsView: !isSearching && activeCat === "apps"
    readonly property bool isStorageView: !isSearching && activeCat === "storage"
    readonly property bool isPrintersView: !isSearching && activeCat === "printers"
    readonly property bool isCalendarView: !isSearching && activeCat === "calendar"
    readonly property bool isDateTimeView: !isSearching && activeCat === "datetime"
    readonly property bool hasHeaderTabs: isMouseView
        || isLayoutView
        || isPrivacyView
        || isAppsView
    readonly property bool showContentToolbar: true
    readonly property bool hasAdv: {
        if (isSearching || isRulesView || isGesturesView || isCornersView || isShortcutsView || isDictationView) return false;
        return Cat.hasAdvancedItems(activeCat);
    }
    readonly property var activeMeta: Cat.CAT_META[activeCat] || { label: "Settings", desc: "" }

    // Active sub-page title & back navigation across drill-in sections (Audio, Bar & Dock, Launcher, Wi-Fi forms)
    readonly property string activeSubPageTitle: {
        if (isSearching) return "";
        if (activeCat === "audio" && audioLoader.item && audioLoader.item.page !== "")
            return String(audioLoader.item.subPageTitle || "");
        if (contentPane.isShellSplitView && bardockLoader.item && bardockLoader.item.page !== "")
            return String(bardockLoader.item.subPageTitle || "");
        if (activeCat === "launcher" && launcherLoader.item && launcherLoader.item.page !== "")
            return String(launcherLoader.item.subPageTitle || "");
        return "";
    }

    readonly property bool canGoBackSubPage: {
        if (isSearching) return false;
        if (activeSubPageTitle.length > 0) return true;
        if (activeCat === "wifi" && wifiLoader.item && wifiLoader.item.wifiPanelItem && wifiLoader.item.wifiPanelItem.hasPrompt)
            return true;
        return false;
    }

    readonly property bool isRecordingKeybind: (isShortcutsView && shortcutsLoader.item && !!shortcutsLoader.item.recording)
        || (isGesturesView && gesturesLoader.item && !!gesturesLoader.item.recording)

    function cancelKeybindRecording() {
        if (gesturesLoader.item && gesturesLoader.item.recording) {
            gesturesLoader.item.stopRecording();
            return true;
        }
        if (shortcutsLoader.item && shortcutsLoader.item.recording) {
            if (typeof shortcutsLoader.item.cancelRecording === "function") shortcutsLoader.item.cancelRecording();
            else shortcutsLoader.item.recording = false;
            return true;
        }
        return false;
    }

    function goBackSubPage() {
        if (activeCat === "wifi" && wifiLoader.item && wifiLoader.item.wifiPanelItem) {
            if (typeof wifiLoader.item.wifiPanelItem.cancelActiveForm === "function"
                    && wifiLoader.item.wifiPanelItem.cancelActiveForm()) {
                return true;
            }
        }
        if (activeCat === "audio" && audioLoader.item && audioLoader.item.page !== "") {
            audioLoader.item.goBack();
            scrollToTop();
            return true;
        }
        if (contentPane.isShellSplitView && bardockLoader.item && bardockLoader.item.page !== "") {
            bardockLoader.item.goBack();
            scrollToTop();
            return true;
        }
        if (activeCat === "launcher" && launcherLoader.item && launcherLoader.item.page !== "") {
            launcherLoader.item.goBack();
            scrollToTop();
            return true;
        }
        return false;
    }

    readonly property var displaySections: {
        if (isSearching) return groupedSections;
        if (isMouseView) {
            if (isGesturesView || isCornersView) return [];
            // Cursor advanced section only when showAdvanced is enabled on Mouse & Touchpad
            const out = [];
            for (let i = 0; i < groupedSections.length; i++) {
                if (groupedSections[i].title === "Cursor") out.push(groupedSections[i]);
            }
            return out;
        }
        // Bar, Dock & Desktop items are rendered by bespoke visual cards in GeneralSettingsPanel
        if (isShellSplitView) return [];
        // Display Night Light is rendered directly inside DisplayPanel (avoid duplicate controls)
        if (activeCat === "display") return [];
        // Windows -> Layout visual & per-layout items (including advanced tuning) are rendered
        // directly inside WindowSnapVisualCard + SettingsWorkspaceLayouts.
        if (isLayoutView) return [];
        return groupedSections;
    }

    function scrollToTop() {
        pageFlick.contentY = 0;
    }

    function _findVisualByObjectName(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        const loaded = item.item;
        if (loaded && loaded !== item) {
            const found = _findVisualByObjectName(loaded, name);
            if (found) return found;
        }
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i++) {
            const found = _findVisualByObjectName(kids[i], name);
            if (found) return found;
        }
        return null;
    }

    function _revealTargetItem() {
        if (_targetItemId.length === 0) return true;
        const row = _findVisualByObjectName(pageCol, "setting-item:" + _targetItemId);
        if (!row) return false;
        const maxY = Math.max(0, pageFlick.contentHeight - pageFlick.height);
        const rowY = row.mapToItem(pageFlick.contentItem, 0, 0).y;
        pageFlick.contentY = Math.max(0, Math.min(maxY, rowY - 72));
        return true;
    }

    function focusItem(itemId) {
        const id = String(itemId || "").trim();
        _targetItemId = id;
        highlightedItemId = id;
        highlightClearTimer.stop();
        itemFocusTimer.stop();
        _focusAttempts = 0;
        if (id.length === 0) return;
        highlightClearTimer.restart();
        itemFocusTimer.restart();
    }

    function clearItemTarget() {
        _targetItemId = "";
        highlightedItemId = "";
        _focusAttempts = 0;
        itemFocusTimer.stop();
        highlightClearTimer.stop();
    }

    Timer {
        id: itemFocusTimer
        interval: 70
        repeat: true
        onTriggered: {
            contentPane._focusAttempts += 1;
            if (contentPane._revealTargetItem() || contentPane._focusAttempts > 40) {
                itemFocusTimer.stop();
                contentPane._focusAttempts = 0;
            }
        }
    }

    Timer {
        id: highlightClearTimer
        interval: 2800
        repeat: false
        onTriggered: {
            contentPane.highlightedItemId = "";
            contentPane._targetItemId = "";
        }
    }

    function _commitOrCancelSwipe() {
        swipeSettleTimer.stop();
        const dx = contentPane.swipeDeltaX;
        contentPane.swipeActive = false;
        contentPane.swipeDeltaX = 0;
        if (contentPane.swipeCooldown) return;
        if (dx >= contentPane.swipeThreshold && contentPane.canGoBackAny) {
            contentPane.swipeCooldown = true;
            swipeCooldownTimer.restart();
            contentPane.navigateBackRequested();
        } else if (dx <= -contentPane.swipeThreshold && contentPane.canGoForwardHistory) {
            contentPane.swipeCooldown = true;
            swipeCooldownTimer.restart();
            contentPane.navigateForwardRequested();
        }
    }

    Timer {
        id: swipeSettleTimer
        interval: 140
        repeat: false
        onTriggered: contentPane._commitOrCancelSwipe()
    }

    Timer {
        id: swipeCooldownTimer
        interval: 320
        repeat: false
        onTriggered: contentPane.swipeCooldown = false
    }

    Behavior on swipeDeltaX {
        enabled: !contentPane.swipeActive && !Config.reducedMotion
        NumberAnimation {
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    color: Theme.background

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- CONTEXTUAL IN-CONTENT NAVIGATION BAR (no CSD headerbar / no drag region) ----
        Item {
            visible: contentPane.showContentToolbar
            Layout.fillWidth: true
            Layout.preferredHeight: contentPane.showContentToolbar ? 44 : 0

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                BaseIconButton {
                    visible: contentPane.narrowMode
                    icon: contentPane.sidebarVisible ? "chevron-left" : "list"
                    variant: "standard"
                    buttonSize: 32
                    iconSize: Theme.sf(16)
                    accessibleName: "Toggle sidebar"
                    onClicked: contentPane.sidebarToggleRequested()
                }

                // Browser-style Back & Forward navigation buttons
                Row {
                    visible: contentPane.canGoBackAny || contentPane.canGoForwardHistory
                    spacing: 4

                    BaseIconButton {
                        icon: "arrow-left"
                        variant: contentPane.canGoBackSubPage ? "tonal" : "standard"
                        buttonSize: 30
                        iconSize: Theme.sf(15)
                        enabled: contentPane.canGoBackAny
                        opacity: enabled ? 1.0 : 0.34
                        accessibleName: "Navigate back"
                        onClicked: contentPane.navigateBackRequested()
                    }

                    BaseIconButton {
                        icon: "arrow-right"
                        variant: "standard"
                        buttonSize: 30
                        iconSize: Theme.sf(15)
                        enabled: contentPane.canGoForwardHistory
                        opacity: enabled ? 1.0 : 0.34
                        accessibleName: "Navigate forward"
                        onClicked: contentPane.navigateForwardRequested()
                    }
                }

                BaseButton {
                    visible: contentPane.historyCount > 0
                    variant: "tonal"
                    size: "xs"
                    icon: "undo"
                    label: "Undo (" + contentPane.historyCount + ")"
                    onClicked: contentPane.undoRequested()
                }

                // Left-aligned page title when centered header tabs occupy the middle
                Text {
                    visible: contentPane.hasHeaderTabs && !contentPane.narrowMode
                    text: String(contentPane.activeMeta.label || "Settings")
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold: true
                    elide: Text.ElideRight
                }

                Item { Layout.fillWidth: true }
            }

            // Centered Base UI Connected Button Group for Pointer (Mouse | Touchpad | Gestures | Corners)
            BaseConnectedButtonGroup {
                visible: contentPane.isMouseView
                anchors.centerIn: parent
                buttonHeight: 32
                horizontalPadding: 11
                showCheckIcon: false
                currentValue: contentPane.pointerSubTab
                options: [
                    { id: "mouse",    icon: "mouse",          label: "Mouse" },
                    { id: "touchpad", icon: "touchpad", label: "Touchpad" },
                    { id: "gestures", icon: "hand",      label: "Gestures" },
                    { id: "corners",  icon: "fullscreen",     label: "Corners" }
                ]
                onSelected: (v) => contentPane.pointerSubTabSelected(String(v))
            }

            // Centered Base UI Connected Button Group for Windows (Layout | Rules)
            BaseConnectedButtonGroup {
                visible: contentPane.isLayoutView
                anchors.centerIn: parent
                buttonHeight: 32
                horizontalPadding: 14
                showCheckIcon: false
                currentValue: contentPane.layoutSubTab
                options: [
                    { id: "layout", icon: "layout-dashboard", label: "Layout" },
                    { id: "rules",  icon: "app-window",     label: "Rules" }
                ]
                onSelected: (v) => contentPane.layoutSubTabSelected(String(v))
            }

            // Centered Base UI Connected Button Group for Privacy & Security (Privacy | Security | Users)
            BaseConnectedButtonGroup {
                visible: contentPane.isPrivacyView
                anchors.centerIn: parent
                buttonHeight: 32
                horizontalPadding: 12
                showCheckIcon: false
                currentValue: contentPane.privacySubTab
                options: [
                    { id: "privacy",  icon: "eye", label: "Privacy" },
                    { id: "security", icon: "shield",     label: "Security" },
                    { id: "users",    icon: "user",     label: "Users" }
                ]
                onSelected: (v) => contentPane.privacySubTabSelected(String(v))
            }

            // Centered Base UI Connected Button Group for Apps & Startup (Installed | Startup | Services)
            BaseConnectedButtonGroup {
                visible: contentPane.isAppsView
                anchors.centerIn: parent
                buttonHeight: 32
                horizontalPadding: 12
                showCheckIcon: false
                currentValue: contentPane.appsSubTab
                options: [
                    { id: "installed", icon: "layout-grid",   label: "Installed" },
                    { id: "startup",   icon: "zap",   label: "Startup" },
                    { id: "services",  icon: "cpu", label: "Services" }
                ]
                onSelected: (v) => contentPane.appsSubTabSelected(String(v))
            }

            // Centered Page Title / Breadcrumb (e.g. "Display" or "Launcher › Bangs (!)")
            Row {
                visible: !contentPane.hasHeaderTabs
                anchors.centerIn: parent
                spacing: 6

                Text {
                    visible: !contentPane.isSearching && contentPane.activeSubPageTitle.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(contentPane.activeMeta.label || "Settings")
                    color: crumbMouse.containsMouse ? Theme.primary : Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.weight: Font.Medium

                    MouseArea {
                        id: crumbMouse
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: contentPane.goBackSubPage()
                    }
                }

                Text {
                    visible: !contentPane.isSearching && contentPane.activeSubPageTitle.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: "›"
                    color: Theme.outline
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: contentPane.isSearching
                        ? ("Search: \"" + contentPane.searchQuery.trim() + "\"")
                        : (contentPane.activeSubPageTitle.length > 0
                            ? contentPane.activeSubPageTitle
                            : String(contentPane.activeMeta.label || "Settings"))
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold: true
                }
            }
        }

        Rectangle {
            visible: contentPane.showContentToolbar
            Layout.fillWidth: true
            Layout.preferredHeight: contentPane.showContentToolbar ? 1 : 0
            color: Theme.outline_variant
        }

        // ---- SCROLLABLE CENTERED PREFERENCES PAGE + BROWSER SWIPE GESTURE HOST ----
        Item {
            id: viewportHost
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            // Browser-style two-finger horizontal trackpad / horizontal wheel swipe handler
            WheelHandler {
                id: navSwipeHandler
                acceptedDevices: PointerDevice.TouchPad | PointerDevice.Mouse
                onWheel: (event) => {
                    const rawDx = event.pixelDelta.x !== 0 ? event.pixelDelta.x : (event.angleDelta.x * 0.5);
                    const rawDy = event.pixelDelta.y !== 0 ? event.pixelDelta.y : (event.angleDelta.y * 0.5);

                    // Let vertical scrolling pass straight through to pageFlick untouched
                    if (rawDx === 0 || Math.abs(rawDx) <= Math.abs(rawDy) * 1.15) {
                        event.accepted = false;
                        return;
                    }

                    // Ignore momentum coasting so one swipe never triggers multiple hops
                    if (event.phase === Qt.ScrollMomentum) {
                        event.accepted = true;
                        return;
                    }

                    if (event.phase === Qt.ScrollEnd) {
                        contentPane._commitOrCancelSwipe();
                        event.accepted = true;
                        return;
                    }

                    if (contentPane.swipeCooldown || contentPane.isRecordingKeybind) {
                        event.accepted = true;
                        return;
                    }

                    // Positive horizontal swipe (swiping right) => Back; negative (swiping left) => Forward
                    const nextDx = contentPane.swipeDeltaX + rawDx;
                    if (nextDx > 0 && !contentPane.canGoBackAny) {
                        // Gentle edge resistance when no back history exists
                        contentPane.swipeActive = true;
                        contentPane.swipeDeltaX = Math.min(24, nextDx * 0.25);
                        swipeSettleTimer.restart();
                        event.accepted = true;
                        return;
                    }
                    if (nextDx < 0 && !contentPane.canGoForwardHistory) {
                        contentPane.swipeActive = true;
                        contentPane.swipeDeltaX = Math.max(-24, nextDx * 0.25);
                        swipeSettleTimer.restart();
                        event.accepted = true;
                        return;
                    }

                    contentPane.swipeActive = true;
                    contentPane.swipeDeltaX = Math.max(-132, Math.min(132, nextDx));
                    swipeSettleTimer.restart();
                    event.accepted = true;
                }
            }

            Flickable {
                id: pageFlick
                anchors.fill: parent
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: width
                contentHeight: clampWrap.implicitHeight + 48
                ScrollBar.vertical: BaseScrollBar {}

                BasePageTransition {
                    id: clampWrap
                    width: Math.min(680, Math.max(280, pageFlick.width - 48))
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.horizontalCenterOffset: Math.round(contentPane.swipeDeltaX * 0.14)
                    y: 22
                    implicitHeight: pageCol.implicitHeight
                    transitionKey: contentPane.isSearching
                        ? "search"
                        : (contentPane.activeCat + "|" + contentPane.activeSubPageTitle + "|" + (contentPane.isMouseView
                            ? contentPane.pointerSubTab
                            : (contentPane.isLayoutView
                                ? contentPane.layoutSubTab
                                : (contentPane.isPrivacyView
                                    ? contentPane.privacySubTab
                                    : (contentPane.isAppsView ? contentPane.appsSubTab : "")))))
                    pattern: (contentPane.activeSubPageTitle.length > 0 || contentPane.hasHeaderTabs || contentPane.navSlideActive)
                        ? "sharedAxisX"
                        : "fadeThrough"
                    direction: contentPane.navDirection

                ColumnLayout {
                    id: pageCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 20

                    // ---- NATIVE SYSTEM PREFERENCE PANES (no redundant popup cards or headers) ----
                    Loader {
                        id: wifiLoader
                        Layout.fillWidth: true
                        active: !contentPane.isSearching && contentPane.activeCat === "wifi"
                        visible: active
                        sourceComponent: ColumnLayout {
                            property alias wifiPanelItem: wifiP
                            width: parent ? parent.width : 640
                            spacing: 20
                            WifiPanel {
                                id: wifiP
                                Layout.fillWidth: true
                                embeddedInSettings: true
                                showBack: false
                                active: true
                            }
                            SettingsWifiExtraPane {
                                Layout.fillWidth: true
                            }
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: !contentPane.isSearching && contentPane.activeCat === "bluetooth"
                        visible: active
                        sourceComponent: BluetoothPanel {
                            width: parent ? parent.width : 640
                            embeddedInSettings: true
                            showBack: false
                            active: true
                        }
                    }

                    Loader {
                        id: audioLoader
                        Layout.fillWidth: true
                        active: !contentPane.isSearching && contentPane.activeCat === "audio"
                        visible: active
                        sourceComponent: AudioPanel {
                            width: parent ? parent.width : 640
                            embeddedInSettings: true
                            showBack: false
                            active: true
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: !contentPane.isSearching && contentPane.activeCat === "display"
                        visible: active
                        sourceComponent: DisplayPanel {
                            width: parent ? parent.width : 640
                            embeddedInSettings: true
                            showBack: false
                            active: true
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: !contentPane.isSearching && contentPane.activeCat === "power"
                        visible: active
                        sourceComponent: BatteryPanel {
                            width: parent ? parent.width : 640
                            embeddedInSettings: true
                            showBack: false
                            active: true
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: contentPane.isAppearanceView
                        visible: active
                        sourceComponent: SettingsAppearancePane {
                            width: parent ? parent.width : 640
                        }
                    }

                    Loader {
                        id: bardockLoader
                        Layout.fillWidth: true
                        active: contentPane.isShellSplitView
                        visible: active
                        sourceComponent: GeneralSettingsPanel {
                            width: parent ? parent.width : 640
                            embeddedInSettings: true
                            showBack: false
                            active: true
                            activeTab: contentPane.activeCat
                            showAdvanced: contentPane.showAdvanced
                        }
                    }

                    Loader {
                        id: launcherLoader
                        Layout.fillWidth: true
                        active: !contentPane.isSearching && contentPane.activeCat === "launcher"
                        visible: active
                        sourceComponent: LauncherSettingsPanel {
                            width: parent ? parent.width : 640
                            embeddedInSettings: true
                            showBack: false
                            active: true
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: contentPane.isMouseView && !contentPane.isGesturesView && !contentPane.isCornersView
                        visible: active
                        sourceComponent: SettingsMouseTouchpadPane {
                            width: parent ? parent.width : 640
                            subTab: contentPane.pointerSubTab
                            showAdvanced: contentPane.showAdvanced
                            highlightedItemId: contentPane.highlightedItemId
                        }
                    }

                    Loader {
                        id: gesturesLoader
                        Layout.fillWidth: true
                        active: contentPane.isGesturesView
                        visible: active
                        sourceComponent: SettingsGesturesPane {
                            width: parent ? parent.width : 640
                        }
                    }

                    Loader {
                        id: cornersLoader
                        Layout.fillWidth: true
                        active: contentPane.isCornersView
                        visible: active
                        sourceComponent: SettingsCornersPane {
                            width: parent ? parent.width : 640
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: contentPane.isKeyboardView
                        visible: active
                        sourceComponent: SettingsKeyboardPane {
                            width: parent ? parent.width : 640
                            highlightedItemId: contentPane.highlightedItemId
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: contentPane.isDictationView
                        visible: active
                        sourceComponent: SettingsDictationPane {
                            width: parent ? parent.width : 640
                            highlightedItemId: contentPane.highlightedItemId
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: contentPane.isLayoutView && !contentPane.isRulesView
                        visible: active
                        sourceComponent: ColumnLayout {
                            width: parent ? parent.width : 640
                            spacing: 16
                            WindowSnapVisualCard {
                                Layout.fillWidth: true
                                showAdvanced: contentPane.showAdvanced
                                highlightedItemId: contentPane.highlightedItemId
                            }
                            SettingsWorkspaceLayouts {
                                Layout.fillWidth: true
                            }
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: contentPane.isRulesView
                        visible: active
                        sourceComponent: SettingsWindowRulesPane {
                            width: parent ? parent.width : 640
                        }
                    }

                    Loader {
                        id: shortcutsLoader
                        Layout.fillWidth: true
                        active: contentPane.isShortcutsView
                        visible: active
                        sourceComponent: SettingsKeymapsPane {
                            width: parent ? parent.width : 640
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: contentPane.isBackupView
                        visible: active
                        sourceComponent: SettingsBackupPane {
                            width: parent ? parent.width : 640
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: contentPane.isPrivacyView
                        visible: active
                        sourceComponent: SettingsPrivacySecurityPane {
                            width: parent ? parent.width : 640
                            subTab: contentPane.privacySubTab
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: contentPane.isAccessibilityView
                        visible: active
                        sourceComponent: SettingsAccessibilityPane {
                            width: parent ? parent.width : 640
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: contentPane.isAppsView
                        visible: active
                        sourceComponent: SettingsAppsPane {
                            width: parent ? parent.width : 640
                            subTab: contentPane.appsSubTab
                            highlightedItemId: contentPane.highlightedItemId
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: contentPane.isStorageView
                        visible: active
                        sourceComponent: SettingsStoragePane {
                            width: parent ? parent.width : 640
                            highlightedItemId: contentPane.highlightedItemId
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: contentPane.isPrintersView
                        visible: active
                        sourceComponent: SettingsPrintersPane {
                            width: parent ? parent.width : 640
                            highlightedItemId: contentPane.highlightedItemId
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: contentPane.isCalendarView
                        visible: active
                        sourceComponent: SettingsCalendarPane {
                            width: parent ? parent.width : 640
                            highlightedItemId: contentPane.highlightedItemId
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: contentPane.isDateTimeView
                        visible: active
                        sourceComponent: SettingsDateTimePane {
                            width: parent ? parent.width : 640
                            highlightedItemId: contentPane.highlightedItemId
                        }
                    }

                    // ---- MATERIAL 3 EXPRESSIVE SEGMENTED PREFERENCE LISTS ----
                    Repeater {
                        model: (contentPane.isRulesView || contentPane.isShortcutsView || contentPane.isDictationView || contentPane.isBackupView || contentPane.isKeyboardView || contentPane.isGesturesView || contentPane.isPrivacyView || contentPane.isAccessibilityView || contentPane.isAppsView || contentPane.isStorageView || contentPane.isPrintersView || contentPane.isCalendarView || contentPane.isDateTimeView) ? [] : contentPane.displaySections

                        delegate: ColumnLayout {
                            id: grpCol
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                Layout.leftMargin: 4
                                text: String(grpCol.modelData.title || "").toUpperCase()
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.bold: true
                                font.letterSpacing: 1.0
                            }

                            ColumnLayout {
                                id: rowsCol
                                Layout.fillWidth: true
                                spacing: Theme.appListGap

                                Repeater {
                                    model: grpCol.modelData.items
                                    delegate: SettingsRowControl {
                                        id: prefRow
                                        required property var modelData
                                        required property int index
                                        readonly property int itemCount: grpCol.modelData.items.length
                                        Layout.fillWidth: true
                                        itemData: prefRow.modelData
                                        currentValue: contentPane.valueForFn ? contentPane.valueForFn(prefRow.modelData) : null
                                        modified: prefRow.modelData.domain === "hypr"
                                            && (contentPane.isOverriddenFn ? contentPane.isOverriddenFn(prefRow.modelData.path) : false)
                                        highlighted: contentPane.highlightedItemId === String(prefRow.modelData.id || "")
                                        listPosition: itemCount <= 1 ? "single"
                                            : (prefRow.index === 0 ? "first"
                                            : (prefRow.index === itemCount - 1 ? "last" : "middle"))
                                        showDivider: prefRow.index < itemCount - 1
                                        onValueChanged: (v) => contentPane.itemValueChanged(prefRow.modelData, v)
                                        onStepped: (d) => contentPane.itemStepped(prefRow.modelData, d)
                                        onResetRequested: contentPane.itemResetRequested(prefRow.modelData.path)
                                    }
                                }
                            }
                        }
                    }

                    // ---- SMART DEFAULTS: ADVANCED TOGGLE ----
                    BaseButton {
                        visible: contentPane.hasAdv
                        Layout.alignment: Qt.AlignHCenter
                        variant: contentPane.showAdvanced ? "tonal" : "outlined"
                        size: "sm"
                        icon: contentPane.showAdvanced ? "chevron-up" : "chevron-down"
                        label: contentPane.showAdvanced ? "Hide Advanced Options" : "Show Advanced Options"
                        onClicked: contentPane.showAdvancedToggled()
                    }

                    // ---- DISTRIBUTED HYPRLAND COMPOSITOR SETTINGS (shown on Search or when Advanced is toggled on) ----
                    Loader {
                        id: hyprDistributedLoader
                        Layout.fillWidth: true
                        readonly property bool catHasHypr: contentPane.isSearching
                            || ["appearance", "display", "power", "audio", "layout", "mouse", "keyboard", "backup"].indexOf(contentPane.activeCat) >= 0
                        active: catHasHypr && contentPane.activeSubPageTitle.length === 0 && (contentPane.isSearching || contentPane.showAdvanced)
                        visible: active && !!item && item.visible
                        sourceComponent: SettingsHyprAllPane {
                            width: parent ? parent.width : 640
                            categoryFilter: contentPane.isSearching ? "" : contentPane.activeCat
                            externalQuery: contentPane.isSearching ? contentPane.searchQuery : ""
                        }
                    }

                    // ---- EMPTY SEARCH STATE ----
                    ColumnLayout {
                        visible: contentPane.isSearching
                            && contentPane.displaySections.length === 0
                            && (!hyprDistributedLoader.item || hyprDistributedLoader.item.filteredOptions.length === 0)
                        Layout.fillWidth: true
                        Layout.topMargin: 48
                        spacing: 8

                        BaseIcon {
                            Layout.alignment: Qt.AlignHCenter
                            icon: "search"
                            size: Theme.sf(32)
                            color: Theme.outline
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "No Settings Found"
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLarge
                            font.bold: true
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "Try a different search term or browse categories in the sidebar."
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }
                }
            }
            }

            // Browser-style Left Edge Back Swipe Indicator Pill
            Rectangle {
                id: backSwipePill
                readonly property bool showBack: contentPane.swipeDeltaX > 4 && contentPane.canGoBackAny
                readonly property bool armed: contentPane.swipeDeltaX >= contentPane.swipeThreshold && contentPane.canGoBackAny
                visible: showBack || opacity > 0.01
                z: 20
                width: 42
                height: 42
                radius: Theme.radiusPill
                anchors.verticalCenter: parent.verticalCenter
                x: showBack ? Math.round(-42 + Math.min(62, contentPane.swipeDeltaX * 0.72)) : -46
                opacity: showBack ? Math.min(1.0, contentPane.swipeDeltaX / 36) : 0.0
                scale: armed ? 1.08 : (0.86 + 0.14 * contentPane.swipeProgress)
                color: armed ? Theme.primary : Theme.surfaceContainerHighest
                border.width: 1
                border.color: armed ? Theme.primary : Theme.outline_variant

                Behavior on color { ColorAnimation { duration: 110 } }
                Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 120 } }

                BaseIcon {
                    anchors.centerIn: parent
                    icon: "arrow-left"
                    size: Theme.sf(20)
                    color: backSwipePill.armed ? Theme.on_primary : Theme.foreground
                }
            }

            // Browser-style Right Edge Forward Swipe Indicator Pill
            Rectangle {
                id: fwdSwipePill
                readonly property bool showFwd: contentPane.swipeDeltaX < -4 && contentPane.canGoForwardHistory
                readonly property bool armed: contentPane.swipeDeltaX <= -contentPane.swipeThreshold && contentPane.canGoForwardHistory
                visible: showFwd || opacity > 0.01
                z: 20
                width: 42
                height: 42
                radius: Theme.radiusPill
                anchors.verticalCenter: parent.verticalCenter
                x: showFwd
                    ? Math.round(viewportHost.width - Math.min(62, Math.abs(contentPane.swipeDeltaX) * 0.72))
                    : (viewportHost.width + 4)
                opacity: showFwd ? Math.min(1.0, Math.abs(contentPane.swipeDeltaX) / 36) : 0.0
                scale: armed ? 1.08 : (0.86 + 0.14 * contentPane.swipeProgress)
                color: armed ? Theme.primary : Theme.surfaceContainerHighest
                border.width: 1
                border.color: armed ? Theme.primary : Theme.outline_variant

                Behavior on color { ColorAnimation { duration: 110 } }
                Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 120 } }

                BaseIcon {
                    anchors.centerIn: parent
                    icon: "arrow-right"
                    size: Theme.sf(20)
                    color: fwdSwipePill.armed ? Theme.on_primary : Theme.foreground
                }
            }
        }
    }
}
