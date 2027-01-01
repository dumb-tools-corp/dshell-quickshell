import QtQuick
import QtQuick.Layouts

// Reference external widget using ONLY QtQuick + host-injected `widgetApi`.
// Passes static QML audit with zero privileged imports (`Quickshell.Io` not needed).
ColumnLayout {
    id: root

    // Injected by ExternalWidgetHost.qml
    property var widgetApi: null
    property var widgetMeta: null

    readonly property var th: (widgetApi && widgetApi.theme) ? widgetApi.theme : ({
        foreground: "#eaeaea",
        surface: "#18181b",
        surface_variant: "#27272a",
        on_surface_variant: "#a1a1aa",
        primary: "#60a5fa",
        on_primary: "#09090b",
        warning: "#f59e0b",
        on_warning: "#09090b",
        error: "#ef4444",
        success: "#22c55e",
        outline: "#71717a",
        outline_variant: "#3f3f46",
        fontFamily: "monospace",
        fontSize: 12,
        fontSizeSmall: 11,
        fontSizeLarge: 14,
        cornerRadius: 0
    })

    readonly property int _rev: widgetApi ? widgetApi.revision : 0
    readonly property string targetUrl: {
        const _r = _rev;
        return widgetApi ? String(widgetApi.getSetting("url", "https://api.github.com/zen")) : "https://api.github.com/zen";
    }
    readonly property string labelText: {
        const _r = _rev;
        return widgetApi ? String(widgetApi.getSetting("label", "GitHub Zen")) : "GitHub Zen";
    }
    readonly property bool hasNet: { const _r = _rev; return widgetApi ? widgetApi.hasPermission("network") : false; }
    readonly property bool hasExec: { const _r = _rev; return widgetApi ? widgetApi.hasPermission("exec") : false; }
    readonly property bool hasClip: { const _r = _rev; return widgetApi ? widgetApi.hasPermission("clipboard") : false; }

    property bool loading: false
    property string statusLine: "Ready — click Check or Worker"
    property bool statusError: false
    property bool statusDenied: false

    spacing: 8

    function loadCached() {
        if (!widgetApi || !widgetApi.hasPermission("storage")) return;
        const last = widgetApi.getData("lastResult", "");
        if (last && String(last).length > 0) {
            root.statusLine = String(last);
        }
    }

    function runHttpCheck() {
        if (!widgetApi || root.loading) return;
        root.loading = true;
        root.statusError = false;
        root.statusDenied = false;
        root.statusLine = "Checking " + root.labelText + "…";
        widgetApi.httpGet(root.targetUrl, function (res) {
            root.loading = false;
            if (res && res.ok) {
                const snippet = String(res.body || "").trim().replace(/\s+/g, " ").slice(0, 120);
                root.statusLine = "[" + (res.status || 200) + "] " + (snippet || "OK");
                root.statusError = false;
                widgetApi.setData("lastResult", root.statusLine);
                widgetApi.notify(root.labelText + " OK (" + (res.status || 200) + ")");
            } else {
                root.statusError = true;
                root.statusDenied = !!(res && res.denied);
                root.statusLine = (res && res.error) ? String(res.error) : "Request failed";
            }
        });
    }

    function runLocalWorker() {
        if (!widgetApi || root.loading) return;
        root.loading = true;
        root.statusError = false;
        root.statusDenied = false;
        root.statusLine = "Running sandboxed worker…";
        widgetApi.runWorker("worker.sh", [root.labelText], function (res) {
            root.loading = false;
            if (res && res.ok) {
                const out = String(res.output || "").trim();
                root.statusLine = (res.sandboxed ? "[bwrap] " : "") + (out || "Done");
                root.statusError = false;
                widgetApi.setData("lastResult", root.statusLine);
            } else {
                root.statusError = true;
                root.statusDenied = !!(res && res.denied);
                root.statusLine = (res && res.error) ? String(res.error) : "Worker failed";
            }
        });
    }

    onWidgetApiChanged: loadCached()

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            Layout.fillWidth: true
            text: root.labelText
            elide: Text.ElideRight
            color: root.th.foreground
            font.family: root.th.fontFamily
            font.pixelSize: root.th.fontSize
            font.bold: true
        }

        Text {
            visible: root.loading
            text: "…"
            color: root.th.primary
            font.family: root.th.fontFamily
            font.pixelSize: root.th.fontSizeSmall
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.fillHeight: true
        wrapMode: Text.WordWrap
        elide: Text.ElideRight
        text: root.statusLine
        color: root.statusError ? (root.statusDenied ? root.th.warning : root.th.error) : root.th.on_surface_variant
        font.family: root.th.fontFamily
        font.pixelSize: root.th.fontSizeSmall
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Rectangle {
            implicitWidth: chkLbl.implicitWidth + 14
            implicitHeight: 24
            radius: root.th.cornerRadius
            color: root.hasNet ? root.th.primary : root.th.surface_variant
            opacity: root.loading ? 0.55 : 1.0

            Text {
                id: chkLbl
                anchors.centerIn: parent
                text: "Check URL"
                color: root.hasNet ? root.th.on_primary : root.th.on_surface_variant
                font.family: root.th.fontFamily
                font.pixelSize: 10
                font.bold: true
            }
            MouseArea {
                anchors.fill: parent
                enabled: !root.loading
                cursorShape: Qt.PointingHandCursor
                onClicked: root.runHttpCheck()
            }
        }

        Rectangle {
            implicitWidth: wrkLbl.implicitWidth + 14
            implicitHeight: 24
            radius: root.th.cornerRadius
            color: root.th.surface_variant
            border.width: 1
            border.color: root.hasExec ? root.th.primary : root.th.outline_variant
            opacity: root.loading ? 0.55 : 1.0

            Text {
                id: wrkLbl
                anchors.centerIn: parent
                text: "Worker"
                color: root.th.foreground
                font.family: root.th.fontFamily
                font.pixelSize: 10
            }
            MouseArea {
                anchors.fill: parent
                enabled: !root.loading
                cursorShape: Qt.PointingHandCursor
                onClicked: root.runLocalWorker()
            }
        }

        Item { Layout.fillWidth: true }

        Rectangle {
            visible: root.statusDenied
            implicitWidth: pmLbl.implicitWidth + 12
            implicitHeight: 24
            radius: root.th.cornerRadius
            color: root.th.warning

            Text {
                id: pmLbl
                anchors.centerIn: parent
                text: "Permissions"
                color: root.th.on_warning
                font.family: root.th.fontFamily
                font.pixelSize: 10
                font.bold: true
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.widgetApi) root.widgetApi.openPermissions()
            }
        }

        Rectangle {
            visible: !root.statusDenied && root.hasClip && root.statusLine.length > 0
            implicitWidth: 26
            implicitHeight: 24
            radius: root.th.cornerRadius
            color: root.th.surface_variant
            border.width: 1
            border.color: root.th.outline_variant

            Text {
                anchors.centerIn: parent
                text: root.widgetApi ? root.widgetApi.icon("copy") : ""
                color: root.th.foreground
                font.family: root.widgetApi ? root.widgetApi.iconFontFor("copy") : root.th.fontFamily
                font.pixelSize: 11
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.widgetApi && root.widgetApi.copy(root.statusLine)) {
                        root.widgetApi.notify("Copied status");
                    }
                }
            }
        }
    }
}
