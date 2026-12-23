import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

// Arch & AUR System Updates popup: lists pending packages, highlights core/risky updates,
// and launches an interactive terminal upgrade in one click.
PopupBase {
    id: root

    popupName: "updates"
    readonly property int maxPopupWidth: Math.min(364, screen ? Math.max(290, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 364)
    readonly property int maxPopupHeight: Math.min(500, screen ? Math.max(240, screen.height - Theme.barHeight - 40) : 500)
    implicitWidth: maxPopupWidth
    implicitHeight: maxPopupHeight

    property var packages: []
    property bool loading: false

    readonly property var criticalRegex: /^(linux($|-)|systemd|nvidia|mesa|hyprland|quickshell|qt6-base|glibc|wayland)/i

    mask: Region { item: surfaceCard }

    function refresh() {
        if (listProc.running) return;
        root.loading = true;
        listProc.running = true;
    }

    function launchUpgrade() {
        const term = String(Config.terminalCmd || "").trim() || "ghostty";
        const base = term.split("/").pop().toLowerCase();
        const shellCmd = "if command -v paru >/dev/null 2>&1; then paru -Syu; elif command -v yay >/dev/null 2>&1; then yay -Syu; else sudo pacman -Syu; fi; echo ''; read -rp 'Press Enter to close...' _";
        let cmd;
        if (base === "ghostty") cmd = [term, "--class=floating", "-e", "sh", "-c", shellCmd];
        else if (base === "kitty" || base === "alacritty") cmd = [term, "--class", "floating", "-e", "sh", "-c", shellCmd];
        else if (base === "foot") cmd = [term, "--app-id=floating", "-e", "sh", "-c", shellCmd];
        else cmd = [term, "-e", "sh", "-c", shellCmd];
        Quickshell.execDetached(cmd);
        root.dismiss();
    }

    Process {
        id: listProc
        command: [
            "sh", "-c",
            "if command -v checkupdates >/dev/null 2>&1; then checkupdates 2>/dev/null | sed 's/^/repo\\t/'; fi; " +
            "if command -v paru >/dev/null 2>&1; then paru -Qua 2>/dev/null | sed 's/^/aur\\t/'; " +
            "elif command -v yay >/dev/null 2>&1; then yay -Qua 2>/dev/null | sed 's/^/aur\\t/'; fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                const lines = String(text || "").split(/\r?\n/).filter(l => l.trim().length > 0);
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const tab = lines[i].indexOf("\t");
                    const source = tab > 0 ? lines[i].slice(0, tab) : "repo";
                    const rest = (tab > 0 ? lines[i].slice(tab + 1) : lines[i]).trim();
                    const parts = rest.split(/\s+/);
                    if (parts.length === 0) continue;
                    const name = parts[0];
                    const oldVer = parts[1] || "";
                    const newVer = parts[3] || parts[2] || "";
                    out.push({
                        name: name,
                        source: source,
                        oldVer: oldVer,
                        newVer: newVer,
                        critical: root.criticalRegex.test(name)
                    });
                }
                out.sort((a, b) => (b.critical ? 1 : 0) - (a.critical ? 1 : 0) || a.name.localeCompare(b.name));
                root.packages = out;
            }
        }
    }

    onOpenChanged: if (open) refresh()
    Component.onCompleted: if (open) refresh()

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        surfaceHeight: Math.min(root.maxPopupHeight, Math.max(150, contentCol.implicitHeight + 28))
        animateHeight: root.open && root._animShown
        clip: true

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 10

            PanelHeader {
                glyph: "update"
                title: "System Updates"
                subtitle: root.loading ? "CHECKING…" : (root.packages.length > 0 ? (root.packages.length + " PENDING") : "UP TO DATE")

                M3LoadingIndicator {
                    visible: root.loading
                    running: root.loading
                    indicatorSize: 20
                }

                IconButton {
                    visible: !root.loading
                    glyph: "refresh"
                    accessibleName: "Check for updates"
                    onClicked: root.refresh()
                }
            }

            Divider {}

            ListView {
                id: pkgList
                visible: root.packages.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(280, contentHeight)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                spacing: Theme.listGap
                model: root.packages

                delegate: Rectangle {
                    id: pkgRow
                    required property var modelData
                    required property int index
                    readonly property int topR: index === 0 ? Theme.listOuterRadius : Theme.listInnerRadius
                    readonly property int botR: index === pkgList.count - 1 ? Theme.listOuterRadius : Theme.listInnerRadius
                    width: ListView.view.width
                    height: 34
                    topLeftRadius: topR
                    topRightRadius: topR
                    bottomLeftRadius: botR
                    bottomRightRadius: botR
                    color: pkgRow.modelData.critical ? Theme.alpha(Theme.warning, 0.14) : Theme.surfaceContainerLow
                    border.width: pkgRow.modelData.critical ? 1 : (Theme.expressive ? 0 : 1)
                    border.color: pkgRow.modelData.critical ? Theme.alpha(Theme.warning, 0.45) : Theme.alpha(Theme.outline_variant, 0.6)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: pkgRow.modelData.name
                            elide: Text.ElideRight
                            color: pkgRow.modelData.critical ? Theme.warning : Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: pkgRow.modelData.critical
                        }

                        Text {
                            text: pkgRow.modelData.source.toUpperCase()
                            color: pkgRow.modelData.source === "aur" ? Theme.secondary : Theme.outline
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(8)
                            font.bold: true
                        }

                        Text {
                            text: pkgRow.modelData.newVer
                            elide: Text.ElideRight
                            Layout.maximumWidth: 110
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                        }
                    }
                }
            }

            ColumnLayout {
                visible: root.packages.length === 0 && root.loading
                Layout.fillWidth: true
                Layout.topMargin: 12
                Layout.bottomMargin: 12
                spacing: 10

                M3LoadingIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    running: root.loading
                    contained: true
                    indicatorSize: 28
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Checking Arch & AUR repositories…"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            EmptyState {
                visible: root.packages.length === 0 && !root.loading
                glyph: "check"
                title: "System is up to date"
            }

            M3Button {
                visible: root.packages.length > 0
                fillWidth: true
                variant: "filled"
                size: "sm"
                icon: "download"
                label: "Upgrade All in Terminal"
                onClicked: root.launchUpgrade()
            }
        }
    }
}
