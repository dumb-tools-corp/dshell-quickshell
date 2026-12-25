import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "SettingsCatalog.js" as Cat
import "../popups/panels"
import ".."

// GNOME Settings-inspired right content pane:
// - Top headerbar with narrow sidebar toggle, `<` Back button for sub-pages, centered title
//   (or Mouse/Touchpad segmented switcher), and Undo pill — zero maximize/close window buttons
// - Clean centered AdwPreferencesPage hosting native preferences panes without nested popup headers
Rectangle {
    id: contentPane

    property string activeCat: "appearance"
    property string searchQuery: ""
    property bool narrowMode: false
    property bool sidebarVisible: true
    property bool showAdvanced: false
    property int historyCount: 0
    property var groupedSections: []
    property var valueForFn: null
    property var isOverriddenFn: null
    property string pointerSubTab: "mouse" // "mouse" | "touchpad"
    property string highlightedItemId: ""
    property string _targetItemId: ""
    property int _focusAttempts: 0

    signal sidebarToggleRequested()
    signal undoRequested()
    signal showAdvancedToggled()
    signal dragWindowRequested()
    signal itemValueChanged(var item, var newValue)
    signal itemStepped(var item, int delta)
    signal itemResetRequested(string path)

    readonly property bool isSearching: searchQuery.trim().length > 0
    readonly property bool isRulesView: !isSearching && activeCat === "rules"
    readonly property bool isShortcutsView: !isSearching && activeCat === "shortcuts"
    readonly property bool isMouseView: !isSearching && activeCat === "mouse"
    readonly property bool isKeyboardView: !isSearching && activeCat === "keyboard"
    readonly property bool isAppearanceView: !isSearching && activeCat === "appearance"
    readonly property bool isBackupView: !isSearching && activeCat === "backup"
    readonly property bool hasAdv: !isSearching && Cat.hasAdvancedItems(activeCat)
    readonly property var activeMeta: Cat.CAT_META[activeCat] || { label: "Settings", desc: "" }

    // Active sub-page title & back navigation across drill-in sections (Audio, Bar & Dock, Launcher, Wi-Fi forms)
    readonly property string activeSubPageTitle: {
        if (isSearching) return "";
        if (activeCat === "audio" && audioLoader.item && audioLoader.item.page !== "")
            return String(audioLoader.item.subPageTitle || "");
        if (activeCat === "bardock" && bardockLoader.item && bardockLoader.item.page !== "")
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

    readonly property bool isRecordingKeybind: isShortcutsView && shortcutsLoader.item && !!shortcutsLoader.item.recording

    function cancelKeybindRecording() {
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
        if (activeCat === "bardock" && bardockLoader.item && bardockLoader.item.page !== "") {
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
        if (isMouseView) {
            // Cursor advanced section only when showAdvanced is enabled on Mouse & Touchpad
            const out = [];
            for (let i = 0; i < groupedSections.length; i++) {
                if (groupedSections[i].title === "Cursor") out.push(groupedSections[i]);
            }
            return out;
        }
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
                contentPane.itemFocusTimer.stop();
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

    color: Theme.background

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- CONTENT HEADERBAR (46px, GNOME AdwHeaderBar style, no maximize/close buttons) ----
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 46

            MouseArea {
                anchors.fill: parent
                onPressed: contentPane.dragWindowRequested()
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                M3IconButton {
                    visible: contentPane.narrowMode
                    icon: contentPane.sidebarVisible ? "chevron_left" : "list"
                    variant: "standard"
                    buttonSize: 32
                    iconSize: Theme.sf(16)
                    accessibleName: "Toggle sidebar"
                    onClicked: contentPane.sidebarToggleRequested()
                }

                // Back button in headerbar when viewing a sub-page
                M3IconButton {
                    visible: contentPane.canGoBackSubPage
                    icon: "arrow_back"
                    variant: "tonal"
                    buttonSize: 32
                    iconSize: Theme.sf(15)
                    accessibleName: "Back"
                    onClicked: contentPane.goBackSubPage()
                }

                M3Button {
                    visible: contentPane.historyCount > 0
                    variant: "tonal"
                    size: "xs"
                    icon: "undo"
                    label: "Undo (" + contentPane.historyCount + ")"
                    onClicked: contentPane.undoRequested()
                }

                Item { Layout.fillWidth: true }
            }

            // Centered M3 Expressive Connected Button Group for Mouse / Touchpad
            M3ConnectedButtonGroup {
                visible: contentPane.isMouseView
                anchors.centerIn: parent
                buttonHeight: 32
                horizontalPadding: 14
                showCheckIcon: false
                currentValue: contentPane.pointerSubTab
                options: [
                    { id: "mouse",    icon: "mouse",     label: "Mouse" },
                    { id: "touchpad", icon: "touch_app", label: "Touchpad" }
                ]
                onSelected: (v) => contentPane.pointerSubTab = String(v)
            }

            Text {
                visible: !contentPane.isMouseView
                anchors.centerIn: parent
                width: Math.max(120, parent.width - 220)
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: contentPane.isSearching
                    ? ("Search: \"" + contentPane.searchQuery.trim() + "\"")
                    : (contentPane.activeSubPageTitle.length > 0 ? contentPane.activeSubPageTitle : contentPane.activeMeta.label)
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.bold: true
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.outline_variant }

        // ---- SCROLLABLE CENTERED PREFERENCES PAGE ----
        Flickable {
            id: pageFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: clampWrap.implicitHeight + 48
            ScrollBar.vertical: M3ScrollBar {}

            M3PageTransition {
                id: clampWrap
                width: Math.min(680, Math.max(280, pageFlick.width - 48))
                anchors.horizontalCenter: parent.horizontalCenter
                y: 22
                implicitHeight: pageCol.implicitHeight
                transitionKey: contentPane.isSearching
                    ? "search"
                    : (contentPane.activeCat + "|" + contentPane.activeSubPageTitle + "|" + (contentPane.isMouseView ? contentPane.pointerSubTab : ""))
                pattern: contentPane.activeSubPageTitle.length > 0
                    ? "sharedAxisX"
                    : (contentPane.isMouseView ? "sharedAxisX" : "fadeThrough")
                direction: contentPane.isMouseView
                    ? (contentPane.pointerSubTab === "touchpad" ? 1 : -1)
                    : 1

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
                        active: !contentPane.isSearching && contentPane.activeCat === "bardock"
                        visible: active
                        sourceComponent: GeneralSettingsPanel {
                            width: parent ? parent.width : 640
                            embeddedInSettings: true
                            showBack: false
                            active: true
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
                        active: contentPane.isMouseView
                        visible: active
                        sourceComponent: SettingsMouseTouchpadPane {
                            width: parent ? parent.width : 640
                            subTab: contentPane.pointerSubTab
                            showAdvanced: contentPane.showAdvanced
                            highlightedItemId: contentPane.highlightedItemId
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

                    // ---- MATERIAL 3 EXPRESSIVE SEGMENTED PREFERENCE LISTS ----
                    Repeater {
                        model: (contentPane.isRulesView || contentPane.isShortcutsView || contentPane.isBackupView || contentPane.isKeyboardView) ? [] : contentPane.displaySections

                        delegate: ColumnLayout {
                            id: grpCol
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                Layout.leftMargin: 4
                                text: grpCol.modelData.title
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                            }

                            ColumnLayout {
                                id: rowsCol
                                Layout.fillWidth: true
                                spacing: Theme.listGap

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

                                WindowBorderPicker {
                                    visible: !contentPane.isSearching
                                        && contentPane.activeCat === "layout"
                                        && String(grpCol.modelData.title || "") === "Workspace Layout"
                                    Layout.fillWidth: true
                                    Layout.topMargin: 6
                                }

                                SettingsWorkspaceLayouts {
                                    visible: !contentPane.isSearching
                                        && contentPane.activeCat === "layout"
                                        && String(grpCol.modelData.title || "") === "Workspace Layout"
                                    Layout.fillWidth: true
                                    Layout.topMargin: 6
                                }
                            }
                        }
                    }

                    // ---- SMART DEFAULTS: ADVANCED TOGGLE ----
                    M3Button {
                        visible: contentPane.hasAdv
                        Layout.alignment: Qt.AlignHCenter
                        variant: contentPane.showAdvanced ? "tonal" : "outlined"
                        size: "sm"
                        icon: contentPane.showAdvanced ? "expand_less" : "expand_more"
                        label: contentPane.showAdvanced ? "Hide Advanced Options" : "Show Advanced Options"
                        onClicked: contentPane.showAdvancedToggled()
                    }

                    // ---- EMPTY SEARCH STATE ----
                    ColumnLayout {
                        visible: contentPane.isSearching && contentPane.displaySections.length === 0
                        Layout.fillWidth: true
                        Layout.topMargin: 48
                        spacing: 8

                        M3Icon {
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
    }
}
