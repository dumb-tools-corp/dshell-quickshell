import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import ".."
import "../../launcher/BangStoreHelper.js" as BangStore

// Launcher !bang editor sub-page (inside LauncherSettingsPanel).
// Loads bundled data/bangs.json + user overrides/tombstones in ~/.config/quickshell/bangs.json,
// allowing users to search, create, edit, rename, delete (including bundled bangs), and restore defaults.
ColumnLayout {
    id: editor

    required property var panel

    readonly property string bundledBangsPath: Quickshell.shellPath("data/bangs.json")
    readonly property string userBangsPath: Quickshell.env("HOME") + "/.config/quickshell/bangs.json"

    property var _bundledBangs: []
    property var _userBangs: []
    property string searchQuery: ""
    property bool editorOpen: false
    property string editingOriginalKey: ""
    property string draftType: "url"
    property bool draftConfirm: false
    property string editorError: ""
    property string confirmDeleteKey: ""
    property bool confirmRestore: false

    readonly property var activeBangs: BangStore.annotateBangs(editor._bundledBangs, editor._userBangs)
    readonly property int activeCount: activeBangs.length
    readonly property bool hasOverrides: Array.isArray(editor._userBangs) && editor._userBangs.length > 0

    readonly property var filteredBangs: {
        const q = editor.searchQuery.trim().toLowerCase().replace(/^!+/, "");
        const list = editor.activeBangs;
        if (q.length === 0) return list;
        return list.filter(b => {
            const aliases = Array.isArray(b.aliases) ? b.aliases.join(" ") : "";
            const hay = [
                b.bang || "",
                b.label || "",
                b.type || "",
                b.description || "",
                b.template || "",
                b.cmd || "",
                b.filter || "",
                aliases
            ].join(" ").toLowerCase();
            return hay.indexOf(q) >= 0;
        });
    }

    visible: editor.panel.page === "bangs"
    Layout.fillWidth: true
    spacing: 12

    function _typeLabel(t) {
        const s = String(t || "").toLowerCase();
        if (s === "url") return "URL";
        if (s === "cmd" || s === "command") return "CMD";
        if (s === "sh" || s === "shell") return "SH";
        if (s === "dsearch-filter") return "DSEARCH";
        return s.toUpperCase();
    }

    function _targetSummary(b) {
        const s = String(b.type || "").toLowerCase();
        if (s === "url") return String(b.template || "");
        if (s === "cmd" || s === "command") return "$ " + String(b.cmd || "");
        if (s === "dsearch-filter") return "Filter: " + String(b.filter || "");
        if (s === "sh" || s === "shell") return "Runs shell command typed after !" + String(b.bang || "");
        return String(b.description || "");
    }

    function _persistUserList(nextList, statusMsg) {
        editor._userBangs = BangStore.sanitizeUserEntries(nextList);
        bangsWriter.write(JSON.stringify(editor._userBangs, null, 2) + "\n");
        Quickshell.execDetached(["quickshell", "ipc", "call", "launcher", "reloadConfig"]);
        if (statusMsg && statusMsg.length > 0) Notify.status(statusMsg);
    }

    function openNew() {
        editor.editingOriginalKey = "";
        editor.draftType = "url";
        editor.draftConfirm = false;
        editor.editorError = "";
        editor.confirmDeleteKey = "";
        editor.confirmRestore = false;
        bangKeyField.text = "";
        bangLabelField.text = "";
        bangTemplateField.text = "";
        bangEmptyUrlField.text = "";
        bangCmdField.text = "";
        bangFilterField.text = "";
        bangAliasesField.text = "";
        bangDescField.text = "";
        editor.editorOpen = true;
        editor.panel.setEditing(editor, true);
    }

    function openEdit(b) {
        if (!b) return;
        const t = String(b.type || "url").toLowerCase();
        editor.editingOriginalKey = BangStore.normalizeKey(b.bang);
        editor.draftType = (t === "command") ? "cmd" : ((t === "shell") ? "sh" : t);
        editor.draftConfirm = !!b.confirm;
        editor.editorError = "";
        editor.confirmDeleteKey = "";
        editor.confirmRestore = false;
        bangKeyField.text = String(b.bang || "");
        bangLabelField.text = String(b.label || "");
        bangTemplateField.text = String(b.template || "");
        bangEmptyUrlField.text = String(b.emptyUrl || "");
        bangCmdField.text = String(b.cmd || "");
        bangFilterField.text = String(b.filter || "");
        bangAliasesField.text = Array.isArray(b.aliases) ? b.aliases.join(", ") : "";
        bangDescField.text = String(b.description || "");
        editor.editorOpen = true;
        editor.panel.setEditing(editor, true);
    }

    function closeEditor() {
        editor.editorOpen = false;
        editor.editorError = "";
        editor.editingOriginalKey = "";
        editor.panel.setEditing(editor, false);
    }

    function saveDraft() {
        const payload = {
            bang: bangKeyField.text,
            label: bangLabelField.text,
            type: editor.draftType,
            template: bangTemplateField.text,
            emptyUrl: bangEmptyUrlField.text,
            cmd: bangCmdField.text,
            confirm: editor.draftConfirm,
            filter: bangFilterField.text,
            aliases: bangAliasesField.text,
            description: bangDescField.text
        };
        const res = BangStore.upsertBangInUserList(
            editor._bundledBangs,
            editor._userBangs,
            editor.editingOriginalKey,
            payload
        );
        if (!res.ok) {
            editor.editorError = String(res.error || "Invalid bang");
            return;
        }
        const savedKey = BangStore.normalizeKey(payload.bang);
        editor._persistUserList(res.userList, "Saved !" + savedKey);
        editor.closeEditor();
    }

    function deleteBang(key) {
        const k = BangStore.normalizeKey(key);
        if (editor.confirmDeleteKey !== k) {
            editor.confirmDeleteKey = k;
            editor.confirmRestore = false;
            return;
        }
        editor.confirmDeleteKey = "";
        if (editor.editorOpen && editor.editingOriginalKey === k) editor.closeEditor();
        const nextList = BangStore.deleteBangInUserList(editor._bundledBangs, editor._userBangs, k);
        editor._persistUserList(nextList, "Deleted !" + k);
    }

    function restoreDefaults() {
        if (!editor.confirmRestore) {
            editor.confirmRestore = true;
            editor.confirmDeleteKey = "";
            return;
        }
        editor.confirmRestore = false;
        editor.closeEditor();
        editor._persistUserList([], "Restored default bangs");
    }

    onVisibleChanged: {
        if (!visible) {
            editor.confirmDeleteKey = "";
            editor.confirmRestore = false;
            if (editor.editorOpen) editor.closeEditor();
        }
    }

    Component.onDestruction: editor.panel.setEditing(editor, false)

    FileView {
        id: bundledFile
        path: editor.bundledBangsPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(String(text() || "[]"));
                editor._bundledBangs = Array.isArray(parsed) ? parsed.filter(BangStore.isValidBang) : [];
            } catch (e) {
                editor._bundledBangs = [];
            }
        }
        onLoadFailed: editor._bundledBangs = []
    }

    FileView {
        id: userFile
        path: editor.userBangsPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(String(text() || "[]"));
                editor._userBangs = BangStore.sanitizeUserEntries(parsed);
            } catch (e) {
                editor._userBangs = [];
            }
        }
        onLoadFailed: editor._userBangs = []
    }

    AtomicFileWriter {
        id: bangsWriter
        helperBin: Config.helperBin
        targetPath: editor.userBangsPath
        label: "Bangs"
    }

    // ---- Top toolbar: Search + New Bang + Restore Defaults ----
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        BaseTextField {
            id: bangSearchField
            Layout.fillWidth: true
            fieldHeight: 32
            placeholder: "Filter bangs (!yt, github, cmd…)"
            leadingIcon: "search"
            text: editor.searchQuery
            onEdited: (v) => editor.searchQuery = v

            BaseIconButton {
                visible: editor.searchQuery.length > 0
                icon: "x"
                buttonSize: 22
                iconSize: Theme.sf(12)
                accessibleName: "Clear bang filter"
                onClicked: editor.searchQuery = ""
            }
        }

        BaseButton {
            visible: editor.hasOverrides
            variant: editor.confirmRestore ? "danger" : "outlined"
            size: "xs"
            icon: "rotate-ccw"
            label: editor.confirmRestore ? "Confirm Reset" : "Restore Defaults"
            onClicked: editor.restoreDefaults()
        }

        BaseButton {
            variant: "filled"
            size: "xs"
            icon: "plus"
            label: "New Bang"
            onClicked: editor.openNew()
        }
    }

    // ---- Inline Add / Edit Form Card ----
    BaseCard {
        visible: editor.editorOpen
        variant: "elevated"
        padding: 14
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            BaseIcon {
                icon: "zap"
                size: Theme.sf(15)
                color: Theme.primary
            }

            Text {
                Layout.fillWidth: true
                text: editor.editingOriginalKey.length > 0
                    ? ("Edit !" + editor.editingOriginalKey)
                    : "Add New Bang"
                color: Theme.fg1
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            BaseIconButton {
                icon: "x"
                variant: "standard"
                buttonSize: 26
                iconSize: Theme.sf(13)
                accessibleName: "Close bang editor"
                onClicked: editor.closeEditor()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            ColumnLayout {
                Layout.preferredWidth: 160
                spacing: 4

                Text {
                    text: "TRIGGER"
                    color: Theme.fg3
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    font.bold: true
                    font.letterSpacing: 0.8
                }

                BaseTextField {
                    id: bangKeyField
                    Layout.fillWidth: true
                    fieldHeight: 32
                    placeholder: "e.g. gh"
                    leadingIcon: "zap"
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: "LABEL"
                    color: Theme.fg3
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                    font.bold: true
                    font.letterSpacing: 0.8
                }

                BaseTextField {
                    id: bangLabelField
                    Layout.fillWidth: true
                    fieldHeight: 32
                    placeholder: "e.g. GitHub"
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: "ACTION TYPE"
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
                font.letterSpacing: 0.8
            }

            BaseConnectedButtonGroup {
                Layout.fillWidth: true
                fillWidth: true
                buttonHeight: 28
                showCheckIcon: false
                currentValue: editor.draftType
                options: [
                    { id: "url",            label: "Web URL" },
                    { id: "cmd",            label: "Command" },
                    { id: "sh",             label: "Shell" },
                    { id: "dsearch-filter", label: "dsearch" }
                ]
                onSelected: (v) => {
                    editor.draftType = String(v);
                    editor.editorError = "";
                }
            }
        }

        ColumnLayout {
            visible: editor.draftType === "url"
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: "URL TEMPLATE"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
                font.letterSpacing: 0.8
            }

            BaseTextField {
                id: bangTemplateField
                Layout.fillWidth: true
                fieldHeight: 32
                placeholder: "e.g. https://github.com/search?q={query}"
                leadingIcon: "globe"
            }
        }

        ColumnLayout {
            visible: editor.draftType === "url"
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: "EMPTY QUERY URL (OPTIONAL)"
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
                font.letterSpacing: 0.8
            }

            BaseTextField {
                id: bangEmptyUrlField
                Layout.fillWidth: true
                fieldHeight: 32
                placeholder: "Opened when no search text is entered"
            }
        }

        ColumnLayout {
            visible: editor.draftType === "cmd"
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: "COMMAND"
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
                font.letterSpacing: 0.8
            }

            BaseTextField {
                id: bangCmdField
                Layout.fillWidth: true
                fieldHeight: 32
                placeholder: "e.g. systemctl suspend or app {query}"
                leadingIcon: "terminal"
            }
        }

        RowLayout {
            visible: editor.draftType === "cmd"
            Layout.fillWidth: true
            spacing: 10

            Text {
                Layout.fillWidth: true
                text: "Require confirmation before running"
                color: Theme.fg1
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }

            BaseSwitch {
                checked: editor.draftConfirm
                onToggled: editor.draftConfirm = !editor.draftConfirm
            }
        }

        ColumnLayout {
            visible: editor.draftType === "dsearch-filter"
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: "DSEARCH FILTER"
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
                font.letterSpacing: 0.8
            }

            BaseTextField {
                id: bangFilterField
                Layout.fillWidth: true
                fieldHeight: 32
                placeholder: "e.g. type:doc or source:web"
                leadingIcon: "search"
            }
        }

        Text {
            visible: editor.draftType === "sh"
            Layout.fillWidth: true
            text: "Runs whatever shell command is typed after the bang trigger."
            color: Theme.fg3
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            wrapMode: Text.WordWrap
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: "ALIASES (OPTIONAL)"
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
                font.letterSpacing: 0.8
            }

            BaseTextField {
                id: bangAliasesField
                Layout.fillWidth: true
                fieldHeight: 32
                placeholder: "Comma-separated triggers (e.g. doc, pdf)"
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: "DESCRIPTION (OPTIONAL)"
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
                font.letterSpacing: 0.8
            }

            BaseTextField {
                id: bangDescField
                Layout.fillWidth: true
                fieldHeight: 32
                placeholder: "Short hint shown in the launcher"
            }
        }

        Text {
            visible: editor.editorError.length > 0
            Layout.fillWidth: true
            text: editor.editorError
            color: Theme.error
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            wrapMode: Text.WordWrap
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Item { Layout.fillWidth: true }

            BaseButton {
                variant: "outlined"
                size: "xs"
                label: "Cancel"
                onClicked: editor.closeEditor()
            }

            BaseButton {
                variant: "filled"
                size: "xs"
                icon: "save"
                label: "Save Bang"
                onClicked: editor.saveDraft()
            }
        }
    }

    // ---- Active Bangs List ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        BaseSectionLabel {
            title: "AVAILABLE BANGS"
            detail: editor.filteredBangs.length + " of " + editor.activeCount
        }

        Text {
            visible: editor.filteredBangs.length === 0
            Layout.fillWidth: true
            Layout.leftMargin: 4
            text: editor.activeCount === 0
                ? "No bangs configured. Click New Bang to add one or Restore Defaults."
                : "No bangs match your filter."
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.WordWrap
        }

        Repeater {
            model: editor.filteredBangs
            delegate: Rectangle {
                id: bangRow
                required property var modelData
                readonly property string bangKey: BangStore.normalizeKey(modelData.bang)
                readonly property string origin: String(modelData._origin || "bundled")
                readonly property string aliasText: Array.isArray(modelData.aliases) && modelData.aliases.length > 0
                    ? ("aka: " + modelData.aliases.map(a => "!" + a).join(", "))
                    : ""
                readonly property bool confirmingDelete: editor.confirmDeleteKey === bangKey

                Layout.fillWidth: true
                implicitHeight: rowLayout.implicitHeight + 16
                radius: Theme.windowRounding
                color: Theme.surface_variant
                border.width: 1
                border.color: confirmingDelete ? Theme.alpha(Theme.error, 0.7) : Theme.outline_variant

                RowLayout {
                    id: rowLayout
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    spacing: 8

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        Flow {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: "!" + bangRow.bangKey
                                color: Theme.primary
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                            }

                            Text {
                                visible: String(bangRow.modelData.label || "").length > 0
                                text: String(bangRow.modelData.label || "")
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                            }

                            Rectangle {
                                implicitWidth: typeLbl.implicitWidth + 10
                                implicitHeight: 16
                                radius: Theme.windowRounding
                                color: Theme.primaryContainer
                                border.width: 1
                                border.color: Theme.alpha(Theme.primary, 0.35)

                                Text {
                                    id: typeLbl
                                    anchors.centerIn: parent
                                    text: editor._typeLabel(bangRow.modelData.type)
                                    color: Theme.primary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(8)
                                    font.bold: true
                                }
                            }

                            Rectangle {
                                visible: bangRow.origin !== "bundled"
                                implicitWidth: origLbl.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.windowRounding
                                color: Theme.surface
                                border.width: 1
                                border.color: Theme.outline_variant

                                Text {
                                    id: origLbl
                                    anchors.centerIn: parent
                                    text: bangRow.origin === "edited" ? "EDITED" : "CUSTOM"
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(8)
                                    font.bold: true
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                const tgt = editor._targetSummary(bangRow.modelData);
                                return bangRow.aliasText.length > 0
                                    ? (tgt + "  ·  " + bangRow.aliasText)
                                    : tgt;
                            }
                            elide: Text.ElideRight
                            color: Theme.on_surface_variant
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.sf(10)
                        }
                    }

                    BaseIconButton {
                        icon: "pencil"
                        variant: "standard"
                        buttonSize: 28
                        iconSize: Theme.sf(13)
                        accessibleName: "Edit !" + bangRow.bangKey
                        onClicked: editor.openEdit(bangRow.modelData)
                    }

                    BaseButton {
                        visible: bangRow.confirmingDelete
                        variant: "danger"
                        size: "xs"
                        label: "Delete"
                        onClicked: editor.deleteBang(bangRow.bangKey)
                    }

                    BaseIconButton {
                        visible: bangRow.confirmingDelete
                        icon: "x"
                        variant: "standard"
                        buttonSize: 26
                        iconSize: Theme.sf(12)
                        accessibleName: "Cancel delete !" + bangRow.bangKey
                        onClicked: editor.confirmDeleteKey = ""
                    }

                    BaseIconButton {
                        visible: !bangRow.confirmingDelete
                        icon: "trash-2"
                        variant: "standard"
                        buttonSize: 28
                        iconSize: Theme.sf(13)
                        accessibleName: "Delete !" + bangRow.bangKey
                        onClicked: editor.deleteBang(bangRow.bangKey)
                    }
                }
            }
        }
    }
}
