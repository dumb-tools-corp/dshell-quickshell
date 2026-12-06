import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../popups"
import ".."

// Native themed permission approval modal for external Quickshell widgets.
// Triggered by `quickshell ipc call widgets review <id>` or from the Widget Launcher.
Scope {
    id: root

    readonly property var targetScreen: {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) return Quickshell.screens[i];
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    readonly property var reviewWidget: {
        const _r = WidgetRegistry.revision;
        return WidgetRegistry.activeReviewId.length > 0
            ? WidgetRegistry.byId(WidgetRegistry.activeReviewId)
            : null;
    }

    LazyLoader {
        active: !ShellState.screenLocked && root.reviewWidget !== null

        PanelWindow {
            id: win
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-widget-perm"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            readonly property var meta: root.reviewWidget
            readonly property var perms: (meta && Array.isArray(meta.permissions)) ? meta.permissions : []
            readonly property var auditFlags: (meta && Array.isArray(meta.auditFlags)) ? meta.auditFlags : []
            readonly property bool hasPrivileged: auditFlags.indexOf("quickshell_io") >= 0
                || auditFlags.indexOf("direct_process") >= 0
                || auditFlags.indexOf("direct_fileview") >= 0
                || auditFlags.indexOf("exec_detached") >= 0

            // Draft map: { [permId]: bool (true = grant, false = deny) }
            property var grantDraft: ({})
            property bool placeOnDesktop: true

            function initDraft() {
                const d = {};
                const list = win.perms;
                for (let i = 0; i < list.length; i++) {
                    const p = list[i];
                    if (p.state === "granted") d[p.id] = true;
                    else if (p.state === "denied") d[p.id] = false;
                    else d[p.id] = !WidgetRegistry.isHighRiskPermission(p.id);
                }
                win.grantDraft = d;
                win.placeOnDesktop = !win.meta || win.meta.status === "pending";
            }

            function togglePerm(permId) {
                const next = Object.assign({}, win.grantDraft || ({}));
                next[permId] = !next[permId];
                win.grantDraft = next;
            }

            function submitApprove() {
                if (!win.meta) return;
                const granted = [];
                const denied = [];
                for (let i = 0; i < win.perms.length; i++) {
                    const pid = win.perms[i].id;
                    if (win.grantDraft && win.grantDraft[pid]) granted.push(pid);
                    else denied.push(pid);
                }
                const wid = win.meta.id;
                const shouldPlace = win.placeOnDesktop;
                WidgetRegistry.approve(wid, granted, denied);
                if (shouldPlace) {
                    const cur = Config.getWidgetConfig(wid);
                    if (!cur || !cur.enabled) {
                        Config.toggleWidget(wid);
                    }
                }
                WidgetRegistry.dismissReview();
            }

            function declineWidget() {
                if (!win.meta) {
                    WidgetRegistry.dismissReview();
                    return;
                }
                if (win.meta.status === "pending") {
                    WidgetRegistry.setStatus(win.meta.id, "disabled");
                    Notify.status("Declined widget: " + win.meta.name);
                }
                WidgetRegistry.dismissReview();
            }

            Component.onCompleted: initDraft()
            onMetaChanged: initDraft()

            FocusScope {
                id: keyRoot
                anchors.fill: parent
                focus: true
                opacity: 0

                ParallelAnimation {
                    id: enterAnim
                    NumberAnimation { target: keyRoot; property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
                    NumberAnimation { target: card; property: "scale"; from: 0.96; to: 1.0; duration: 170; easing.type: Easing.OutCubic }
                }

                Component.onCompleted: enterAnim.start()

                Keys.onEscapePressed: (ev) => {
                    WidgetRegistry.dismissReview();
                    ev.accepted = true;
                }

                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, 0.56)

                    MouseArea {
                        anchors.fill: parent
                        onClicked: WidgetRegistry.dismissReview()
                    }

                    Rectangle {
                        id: card
                        anchors.centerIn: parent
                        scale: 0.96
                        width: Math.min(460, (win.screen ? win.screen.width - 32 : 460))
                        implicitHeight: Math.min(
                            (win.screen ? win.screen.height - 80 : 620),
                            cardCol.implicitHeight + 36
                        )
                        height: implicitHeight
                        radius: Config.cornerRadius
                        color: Theme.surface
                        border.width: 1
                        border.color: win.hasPrivileged ? Theme.warning : Theme.popupBorderColor

                        // Absorb clicks inside the dialog card so they don't dismiss the scrim
                        MouseArea { anchors.fill: parent }

                        ColumnLayout {
                            id: cardCol
                            anchors.fill: parent
                            anchors.margins: 18
                            spacing: 12

                            // Header: Icon + Name + Version + Trust Badge
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                Rectangle {
                                    Layout.preferredWidth: 42
                                    Layout.preferredHeight: 42
                                    radius: Config.cornerRadius
                                    color: Theme.alpha(win.hasPrivileged ? Theme.warning : Theme.primary, 0.16)
                                    border.width: 1
                                    border.color: Theme.alpha(win.hasPrivileged ? Theme.warning : Theme.primary, 0.45)

                                    Text {
                                        anchors.centerIn: parent
                                        text: win.meta ? win.meta.icon : "󰕮"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 20
                                        color: win.hasPrivileged ? Theme.warning : Theme.primary
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            Layout.fillWidth: true
                                            text: win.meta ? win.meta.name : "Widget"
                                            elide: Text.ElideRight
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeLarge
                                            font.bold: true
                                            color: Theme.foreground
                                        }

                                        Rectangle {
                                            implicitWidth: trustLbl.implicitWidth + 10
                                            implicitHeight: 18
                                            radius: Math.min(4, Config.cornerRadius)
                                            color: Theme.alpha(win.hasPrivileged ? Theme.warning : Theme.primary, 0.18)
                                            border.width: 1
                                            border.color: Theme.alpha(win.hasPrivileged ? Theme.warning : Theme.primary, 0.55)

                                            Text {
                                                id: trustLbl
                                                anchors.centerIn: parent
                                                text: win.hasPrivileged ? "Privileged QML" : "External Widget"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 9
                                                font.bold: true
                                                color: win.hasPrivileged ? Theme.warning : Theme.primary
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: {
                                            if (!win.meta) return "";
                                            const parts = [];
                                            if (win.meta.status === "needs_review") parts.push("Permissions changed");
                                            else parts.push("New widget request");
                                            if (win.meta.version) parts.push("v" + win.meta.version);
                                            if (win.meta.category) parts.push(win.meta.category);
                                            return parts.join(" · ");
                                        }
                                        elide: Text.ElideRight
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.on_surface_variant
                                    }
                                }
                            }

                            // Description + Source path
                            Text {
                                visible: text.length > 0
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: win.meta ? win.meta.desc : ""
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.foreground
                            }

                            Text {
                                visible: win.meta && win.meta.path.length > 0
                                Layout.fillWidth: true
                                elide: Text.ElideMiddle
                                text: win.meta ? Config.tildePath(win.meta.path) : ""
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                color: Theme.outline
                            }

                            // Audit Warning Banner (if privileged QML APIs detected)
                            Rectangle {
                                visible: win.hasPrivileged
                                Layout.fillWidth: true
                                implicitHeight: warnRow.implicitHeight + 14
                                radius: Config.cornerRadius
                                color: Theme.alpha(Theme.warning, 0.14)
                                border.width: 1
                                border.color: Theme.alpha(Theme.warning, 0.55)

                                RowLayout {
                                    id: warnRow
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Text {
                                        text: "󰀪"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 16
                                        color: Theme.warning
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                        text: "Static QML audit detected direct Quickshell I/O or process APIs ("
                                            + win.auditFlags.join(", ")
                                            + "). Only approve if you trust this widget's source code."
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        color: Theme.foreground
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 1
                                color: Theme.outline_variant
                            }

                            // Permissions Header
                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    Layout.fillWidth: true
                                    text: "REQUESTED PERMISSIONS"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                    color: Theme.on_surface_variant
                                }
                                Text {
                                    text: win.perms.length === 0 ? "None" : (win.perms.length + " requested")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    color: Theme.outline
                                }
                            }

                            // Empty permissions notice
                            Rectangle {
                                visible: win.perms.length === 0
                                Layout.fillWidth: true
                                implicitHeight: 36
                                radius: Config.cornerRadius
                                color: Theme.surface_variant
                                border.width: 1
                                border.color: Theme.outline_variant

                                Text {
                                    anchors.centerIn: parent
                                    text: "This widget requests no special permissions."
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.on_surface_variant
                                }
                            }

                            // Scrollable Permissions List
                            Flickable {
                                visible: win.perms.length > 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(240, permListCol.implicitHeight)
                                contentWidth: width
                                contentHeight: permListCol.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                interactive: contentHeight > height

                                ColumnLayout {
                                    id: permListCol
                                    width: parent.width
                                    spacing: 6

                                    Repeater {
                                        model: win.perms
                                        delegate: Rectangle {
                                            id: pRow
                                            required property var modelData
                                            readonly property bool isRisky: WidgetRegistry.isHighRiskPermission(modelData.id)
                                            readonly property bool isGranted: !!(win.grantDraft && win.grantDraft[modelData.id])

                                            Layout.fillWidth: true
                                            implicitHeight: pRowInner.implicitHeight + 14
                                            radius: Config.cornerRadius
                                            color: isGranted
                                                ? Theme.alpha(isRisky ? Theme.warning : Theme.primary, 0.10)
                                                : Theme.surface_variant
                                            border.width: 1
                                            border.color: isGranted
                                                ? Theme.alpha(isRisky ? Theme.warning : Theme.primary, 0.45)
                                                : Theme.outline_variant

                                            RowLayout {
                                                id: pRowInner
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 10
                                                spacing: 8

                                                Text {
                                                    text: WidgetRegistry.permissionGlyph(pRow.modelData.id)
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 15
                                                    color: pRow.isRisky ? Theme.warning : (pRow.isGranted ? Theme.primary : Theme.on_surface_variant)
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2

                                                    RowLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 6

                                                        Text {
                                                            text: WidgetRegistry.permissionLabel(pRow.modelData.id)
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: Theme.fontSizeSmall
                                                            font.bold: true
                                                            color: Theme.foreground
                                                        }

                                                        Rectangle {
                                                            visible: pRow.modelData.state === "pending" && win.meta && win.meta.status === "needs_review"
                                                            implicitWidth: newTagLbl.implicitWidth + 8
                                                            implicitHeight: 15
                                                            radius: Math.min(3, Config.cornerRadius)
                                                            color: Theme.warning

                                                            Text {
                                                                id: newTagLbl
                                                                anchors.centerIn: parent
                                                                text: "NEW"
                                                                font.family: Theme.fontFamily
                                                                font.pixelSize: 8
                                                                font.bold: true
                                                                color: Theme.on_warning
                                                            }
                                                        }
                                                    }

                                                    Text {
                                                        visible: (pRow.modelData.reason || "").length > 0
                                                        Layout.fillWidth: true
                                                        wrapMode: Text.WordWrap
                                                        text: pRow.modelData.reason || ""
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 10
                                                        color: Theme.on_surface_variant
                                                    }

                                                    Text {
                                                        visible: Array.isArray(pRow.modelData.scope) && pRow.modelData.scope.length > 0
                                                        Layout.fillWidth: true
                                                        elide: Text.ElideRight
                                                        text: "Scope: " + (Array.isArray(pRow.modelData.scope) ? pRow.modelData.scope.join(", ") : "")
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 9
                                                        color: Theme.outline
                                                    }
                                                }

                                                ToggleSwitch {
                                                    checked: pRow.isGranted
                                                    Accessible.role: Accessible.CheckBox
                                                    Accessible.name: "Allow " + WidgetRegistry.permissionLabel(pRow.modelData.id)
                                                    onToggled: win.togglePerm(pRow.modelData.id)
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Place on desktop toggle
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    Layout.fillWidth: true
                                    text: "Enable on desktop immediately after approval"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.on_surface_variant
                                }

                                ToggleSwitch {
                                    checked: win.placeOnDesktop
                                    Accessible.role: Accessible.CheckBox
                                    Accessible.name: "Enable widget on desktop immediately"
                                    onToggled: win.placeOnDesktop = !win.placeOnDesktop
                                }
                            }

                            // Action Footer
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    implicitWidth: 74
                                    implicitHeight: 30
                                    radius: Config.cornerRadius
                                    color: decM.containsMouse ? Theme.alpha(Theme.error, 0.16) : "transparent"
                                    border.width: 1
                                    border.color: decM.containsMouse ? Theme.error : Theme.outline_variant
                                    Accessible.role: Accessible.Button
                                    Accessible.name: "Decline widget"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "Decline"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: decM.containsMouse ? Theme.error : Theme.foreground
                                    }

                                    MouseArea {
                                        id: decM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.declineWidget()
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    implicitWidth: 68
                                    implicitHeight: 30
                                    radius: Config.cornerRadius
                                    color: laterM.containsMouse ? Theme.surface_variant : "transparent"
                                    border.width: 1
                                    border.color: Theme.outline_variant
                                    Accessible.role: Accessible.Button
                                    Accessible.name: "Review later"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "Later"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.on_surface_variant
                                    }

                                    MouseArea {
                                        id: laterM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: WidgetRegistry.dismissReview()
                                    }
                                }

                                Rectangle {
                                    implicitWidth: approveLbl.implicitWidth + 24
                                    implicitHeight: 30
                                    radius: Config.cornerRadius
                                    color: appM.containsMouse ? Qt.lighter(Theme.primary, 1.08) : Theme.primary
                                    Accessible.role: Accessible.Button
                                    Accessible.name: "Allow selected permissions and approve widget"

                                    Text {
                                        id: approveLbl
                                        anchors.centerIn: parent
                                        text: win.perms.length > 0 ? "Allow Selected & Add" : "Approve & Add"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.bold: true
                                        color: Theme.on_primary
                                    }

                                    MouseArea {
                                        id: appM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.submitApprove()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
