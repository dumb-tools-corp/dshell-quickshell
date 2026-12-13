import QtQuick
import QtQuick.Layouts
import ".."

// Host container for SQLite-registered widget packages (both migrated built-ins and external packages).
// Wraps Widget.qml inside the standard WidgetFrame, enforces `unrestricted_qml` at load time,
// and injects the capability-gated `widgetApi` + reactive `theme` palette.
WidgetFrame {
    id: host

    property var widgetMeta: null

    readonly property var liveMeta: {
        const _r = WidgetRegistry.revision;
        const wid = widgetMeta ? String(widgetMeta.id || "") : "";
        return wid.length > 0 ? (WidgetRegistry.byId(wid) || widgetMeta) : widgetMeta;
    }

    widgetId: liveMeta ? String(liveMeta.id || "") : ""
    title: liveMeta ? String(liveMeta.name || "WIDGET").toUpperCase() : "WIDGET"
    icon: liveMeta ? String(liveMeta.icon || "󰕮") : "󰕮"
    compactWidth: liveMeta ? Math.max(generalMinWidth, Number(liveMeta.cw || 280)) : 280
    compactHeight: liveMeta ? Math.max(generalMinHeight, Number(liveMeta.ch || 160)) : 160
    expandedWidth: liveMeta ? Math.max(generalExpandedWidth, Number(liveMeta.ew || 380)) : 380
    expandedHeight: liveMeta ? Math.max(generalExpandedHeight, Number(liveMeta.eh || 280)) : 280

    readonly property bool requiresUnrestricted: {
        if (!liveMeta || !Array.isArray(liveMeta.auditFlags)) return false;
        const f = liveMeta.auditFlags;
        return f.indexOf("quickshell_io") >= 0 || f.indexOf("direct_process") >= 0
            || f.indexOf("direct_fileview") >= 0 || f.indexOf("exec_detached") >= 0;
    }
    readonly property bool blockedByAudit: requiresUnrestricted && !WidgetRegistry.hasPermission(host.widgetId, "unrestricted_qml")
    readonly property bool blockedByStatus: !liveMeta || liveMeta.status !== "approved"
    readonly property bool canMountQml: !blockedByAudit && !blockedByStatus && !!liveMeta && String(liveMeta.sourceUrl || "").length > 0

    // Forward focus release into hosted widget (for TextInput/TextEdit widgets)
    function releaseFocus() {
        if (extLoader.item && typeof extLoader.item.releaseFocus === "function") {
            extLoader.item.releaseFocus();
        }
        host.wantsKeyboardFocus = false;
    }

    // Optional widget-supplied header badge & up to two header action buttons
    readonly property string _hdrBadge: (extLoader.item && extLoader.item.headerBadgeText !== undefined) ? String(extLoader.item.headerBadgeText || "") : ""
    readonly property color _hdrBadgeColor: (extLoader.item && extLoader.item.headerBadgeColor !== undefined) ? extLoader.item.headerBadgeColor : Theme.on_surface_variant
    readonly property string _hdrAction: (extLoader.item && extLoader.item.headerActionText !== undefined) ? String(extLoader.item.headerActionText || "") : ""
    readonly property string _hdrAction2: (extLoader.item && extLoader.item.headerAction2Text !== undefined) ? String(extLoader.item.headerAction2Text || "") : ""

    headerActions: [
        Rectangle {
            visible: host._hdrAction2.length > 0
            width: Math.max(20, hdrAct2Lbl.implicitWidth + 10)
            height: 20
            radius: Math.min(3, Config.cornerRadius)
            anchors.verticalCenter: parent.verticalCenter
            color: hdrAct2M.containsMouse ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.surface_variant, 0.65)
            Accessible.role: Accessible.Button
            Accessible.name: host.title + " secondary action"

            Text {
                id: hdrAct2Lbl
                anchors.centerIn: parent
                text: host._hdrAction2
                color: hdrAct2M.containsMouse ? Theme.primary : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: host._hdrAction2.length > 2 ? 9 : 12
            }

            MouseArea {
                id: hdrAct2M
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (extLoader.item && typeof extLoader.item.onHeaderAction2 === "function") {
                        extLoader.item.onHeaderAction2();
                    }
                }
            }
        },
        Rectangle {
            visible: host._hdrAction.length > 0
            width: Math.max(20, hdrActLbl.implicitWidth + 10)
            height: 20
            radius: Math.min(3, Config.cornerRadius)
            anchors.verticalCenter: parent.verticalCenter
            color: hdrActM.containsMouse ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.surface_variant, 0.65)
            Accessible.role: Accessible.Button
            Accessible.name: host.title + " action"

            Text {
                id: hdrActLbl
                anchors.centerIn: parent
                text: host._hdrAction
                color: hdrActM.containsMouse ? Theme.primary : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: host._hdrAction.length > 2 ? 9 : 12
            }

            MouseArea {
                id: hdrActM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (extLoader.item && typeof extLoader.item.onHeaderAction === "function") {
                        extLoader.item.onHeaderAction();
                    }
                }
            }
        },
        Text {
            visible: host._hdrBadge.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: host._hdrBadge
            color: host._hdrBadgeColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            leftPadding: 2
            rightPadding: 4
        },
        Rectangle {
            width: 20
            height: 20
            radius: Config.cornerRadius
            anchors.verticalCenter: parent.verticalCenter
            color: permGearM.containsMouse ? Theme.alpha(Theme.primary, 0.20) : "transparent"
            Accessible.role: Accessible.Button
            Accessible.name: "Manage permissions for " + host.title

            Text {
                anchors.centerIn: parent
                text: Theme.icon("󰌾")
                color: permGearM.containsMouse ? Theme.primary : Theme.outline
                font.family: Theme.iconFontFor("󰌾")
                font.pixelSize: Theme.fontSizeSmall
            }

            MouseArea {
                id: permGearM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: WidgetRegistry.requestReview(host.widgetId)
            }
        }
    ]

    // Per-widget KV revision: only bumps when THIS widget's KV changes (avoids cross-widget invalidation).
    property int _widgetKvRevision: 0

    Connections {
        target: WidgetRegistry
        function onWidgetKvChanged(wid) {
            if (wid === host.widgetId) host._widgetKvRevision += 1;
        }
    }

    // Forward top-bar focus timer click to active timer widget (Pomodoro / QuickTimer / FocusScore)
    Connections {
        target: ShellState
        function onToggleTimerRequested() {
            if (extLoader.item && typeof extLoader.item.onBarTimerToggle === "function") {
                extLoader.item.onBarTimerToggle(String(ShellState.timerSource || ""));
            }
        }
    }

    ExternalWidgetProcesses {
        id: processes
    }

    ExternalWidgetSystemApis {
        id: sysApis
        host: host
    }

    ExternalWidgetApi {
        id: api
        host: host
        processes: processes
        sysApis: sysApis
    }

    // ---- Body: Widget QML Loader OR Graceful Blocked/Error State ----
    Loader {
        id: extLoader
        anchors.fill: parent
        active: host.canMountQml
        source: active ? (String(host.liveMeta.sourceUrl) + "?v=" + String(host.liveMeta.qmlSha256 || "1")) : ""

        onLoaded: {
            if (!item) return;
            if (item.widgetApi !== undefined) item.widgetApi = api;
            if (item.widgetMeta !== undefined) item.widgetMeta = host.liveMeta;
        }
    }

    // Blocked (Privileged QML denied or widget needs re-review)
    ColumnLayout {
        visible: host.blockedByAudit || host.blockedByStatus
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: Theme.icon("󰀪")
                color: Theme.warning
                font.family: Theme.iconFontFor("󰀪")
                font.pixelSize: Theme.sf(16)
            }

            Text {
                Layout.fillWidth: true
                text: host.blockedByAudit ? "Privileged QML blocked" : "Widget requires review"
                color: Theme.warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: host.blockedByAudit
                ? "This widget uses direct Quickshell I/O APIs and cannot load until 'Privileged Direct QML I/O' is granted."
                : "Permissions changed or approval is pending."
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
        }

        Item { Layout.fillHeight: true }

        Rectangle {
            implicitWidth: mgLbl.implicitWidth + 18
            implicitHeight: 26
            radius: Config.cornerRadius
            color: mgM.containsMouse ? Qt.lighter(Theme.warning, 1.08) : Theme.warning
            Accessible.role: Accessible.Button
            Accessible.name: "Manage widget permissions"

            Text {
                id: mgLbl
                anchors.centerIn: parent
                text: "Manage Permissions"
                color: Theme.on_warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
            }

            MouseArea {
                id: mgM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: WidgetRegistry.requestReview(host.widgetId)
            }
        }
    }

    // Load error fallback
    ColumnLayout {
        visible: host.canMountQml && extLoader.status === Loader.Error
        anchors.fill: parent
        anchors.margins: 12
        spacing: 6

        Text {
            text: "Failed to load widget QML"
            color: Theme.error
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: host.liveMeta ? Config.tildePath(host.liveMeta.path + "/" + host.liveMeta.file) : ""
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
        }
    }
}
