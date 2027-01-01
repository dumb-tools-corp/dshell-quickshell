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
        listTimeoutTimer.restart();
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

    Timer {
        id: listTimeoutTimer
        interval: 25000
        repeat: false
        onTriggered: {
            if (listProc.running) {
                listProc.running = false;
                root.loading = false;
            }
        }
    }

    Process {
        id: listProc
        command: [
            "sh", "-c",
            "if command -v checkupdates >/dev/null 2>&1; then timeout 15 checkupdates 2>/dev/null | sed 's/^/repo\\t/'; fi; " +
            "if command -v paru >/dev/null 2>&1; then timeout 15 paru -Qua 2>/dev/null | sed 's/^/aur\\t/'; " +
            "elif command -v yay >/dev/null 2>&1; then timeout 15 yay -Qua 2>/dev/null | sed 's/^/aur\\t/'; fi"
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
        onExited: {
            listTimeoutTimer.stop();
            root.loading = false;
        }
    }

    onOpenChanged: if (open) refresh()
    Component.onCompleted: if (open) refresh()

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        contentHeight: contentCol.implicitHeight
        contentPadding: 14
        maxSurfaceHeight: root.maxPopupHeight
        animateHeight: root.open && root._animShown
        clip: true

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: Theme.spaceMNudge

            PanelHeader {
                glyph: "refresh-cw"
                title: "System Updates"
                subtitle: root.loading ? "CHECKING…" : (root.packages.length > 0 ? (root.packages.length + " PENDING") : "UP TO DATE")

                BaseLoadingIndicator {
                    visible: root.loading
                    running: root.loading
                    indicatorSize: 20
                }

                BaseIconButton {
                    visible: !root.loading
                    variant: "outlined"
                    iconSize: Math.max(12, Theme.sf(14))
                    icon: "refresh-cw"
                    accessibleName: "Check for updates"
                    onClicked: root.refresh()
                }
            }

            BaseDivider {}

            ListView {
                id: pkgList
                visible: root.packages.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(280, contentHeight)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                spacing: Theme.listGap
                model: root.packages

                delegate: BaseCard {
                    id: pkgRow
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    padding: 0
                    spacing: 0
                    radius: Theme.controlRadius
                    color: pkgRow.modelData.critical ? Theme.alpha(Theme.warning, 0.14) : Theme.bg2
                    border.color: pkgRow.modelData.critical ? Theme.alpha(Theme.warning, 0.45) : Theme.stroke2

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: Theme.spaceM
                        Layout.rightMargin: Theme.spaceM
                        spacing: Theme.spaceSNudge

                        Text {
                            Layout.fillWidth: true
                            text: pkgRow.modelData.name
                            elide: Text.ElideRight
                            color: pkgRow.modelData.critical ? Theme.warning : Theme.fg1
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: pkgRow.modelData.critical
                        }

                        Text {
                            text: pkgRow.modelData.source.toUpperCase()
                            color: pkgRow.modelData.source === "aur" ? Theme.compoundBrandFg : Theme.fg3
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.sf(8)
                            font.bold: true
                        }

                        Text {
                            text: pkgRow.modelData.newVer
                            elide: Text.ElideRight
                            Layout.maximumWidth: 110
                            color: Theme.fg3
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.sf(9)
                        }
                    }
                }
            }

            ColumnLayout {
                visible: root.packages.length === 0 && root.loading
                Layout.fillWidth: true
                Layout.topMargin: Theme.spaceM
                Layout.bottomMargin: Theme.spaceM
                spacing: Theme.spaceMNudge

                BaseLoadingIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    running: root.loading
                    contained: true
                    indicatorSize: 28
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Checking Arch & AUR repositories…"
                    color: Theme.fg3
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            EmptyState {
                visible: root.packages.length === 0 && !root.loading
                glyph: "check"
                title: "System is up to date"
            }

            BaseButton {
                visible: root.packages.length > 0
                fillWidth: true
                variant: "primary"
                size: "sm"
                icon: "download"
                label: "Upgrade All in Terminal"
                onClicked: root.launchUpgrade()
            }
        }
    }
}
