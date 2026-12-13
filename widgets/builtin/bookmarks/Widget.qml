import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0
    readonly property bool expanded: api ? !!api.expanded : false
    readonly property bool isWide: api ? !!api.isWide : false
    readonly property bool isTall: api ? !!api.isTall : false

    readonly property var pal: (api && api.theme) ? api.theme : ({
        foreground: "#eaeaea",
        surface: "#18181b",
        surface_variant: "#27272a",
        on_surface_variant: "#a1a1aa",
        primary: "#60a5fa",
        on_primary: "#09090b",
        secondary: "#818cf8",
        warning: "#f59e0b",
        error: "#ef4444",
        success: "#22c55e",
        outline: "#71717a",
        outline_variant: "#3f3f46",
        fontFamily: "monospace",
        fontSize: 12,
        fontSizeSmall: 11,
        fontScale: 1.0,
        cornerRadius: 4
    })

    function alpha(c, a) {
        return api ? api.alpha(c, a) : c;
    }

    readonly property var defaultLinks: [
        { label: "dsearch Web UI",  sub: "127.0.0.1:17891",  icon: "󰍉", url: "http://127.0.0.1:17891" },
        { label: "GitHub",          sub: "github.com",       icon: "󰊤", url: "https://github.com" },
        { label: "Arch Wiki",       sub: "wiki.archlinux",   icon: "󰣇", url: "https://wiki.archlinux.org" },
        { label: "YouTube",         sub: "youtube.com",      icon: "󰗃", url: "https://youtube.com" },
        { label: "Hacker News",     sub: "news.ycombinator", icon: "󰎕", url: "https://news.ycombinator.com" },
        { label: "Hyprland Wiki",   sub: "wiki.hyprland",    icon: "󰖲", url: "https://wiki.hyprland.org" }
    ]

    readonly property var links: {
        const _r = _rev;
        const raw = api ? String(api.getSetting("links", "") || "").trim() : "";
        if (!raw) return defaultLinks;
        const parsed = [];
        const parts = raw.split(",");
        for (let i = 0; i < parts.length; i++) {
            const p = parts[i].trim();
            if (!p) continue;
            const sep = p.indexOf("|");
            const label = sep >= 0 ? p.slice(0, sep).trim() : p.replace(/^https?:\/\//i, "").split("/")[0];
            let url = sep >= 0 ? p.slice(sep + 1).trim() : p;
            if (url && !/^[a-z]+:\/\//i.test(url)) url = "https://" + url;
            const host = url.replace(/^https?:\/\//i, "").split("/")[0];
            let icon = "󰌷";
            if (host.indexOf("github") >= 0) icon = "󰊤";
            else if (host.indexOf("youtube") >= 0) icon = "󰗃";
            else if (host.indexOf("archlinux") >= 0) icon = "󰣇";
            else if (host.indexOf("hypr") >= 0) icon = "󰖲";
            else if (host.indexOf("127.0.0.1") >= 0 || host.indexOf("localhost") >= 0) icon = "󰍉";
            parsed.push({ label: label || host, sub: host, icon: icon, url: url });
        }
        return parsed.length > 0 ? parsed : defaultLinks;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 5

        Repeater {
            model: root.links.slice(0, (root.expanded || root.isTall) ? 6 : 4)
            delegate: Rectangle {
                id: lRow
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                color: lM.containsMouse ? root.alpha(root.pal.primary, 0.16) : root.alpha(root.pal.surface_variant, 0.56)
                border.width: 1
                border.color: lM.containsMouse ? root.pal.primary : root.pal.outline_variant

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 9
                    spacing: 8
                    Text {
                        text: String(lRow.modelData.icon || "󰌷")
                        color: root.pal.primary
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(14) : 14)
                    }
                    Text {
                        Layout.fillWidth: true
                        text: String(lRow.modelData.label || "")
                        elide: Text.ElideRight
                        color: root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: root.pal.fontSizeSmall
                    }
                    Text {
                        visible: root.isWide
                        text: String(lRow.modelData.sub || "")
                        color: root.pal.outline
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                    }
                }

                MouseArea {
                    id: lM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.api) root.api.openUrl(lRow.modelData.url)
                }
            }
        }
    }
}
