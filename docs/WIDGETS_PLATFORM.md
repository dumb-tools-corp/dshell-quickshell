# Quickshell Widget Platform & Phased Rollout Plan

Architecture and phased implementation roadmap for self-contained, manifest-driven desktop widgets managed by `dshell-ctl` (SQLite), with explicit user permission approval, static QML auditing, capability-gated runtime APIs, and unified settings inside the Widget Launcher.

---

## Goals

1. **Self-contained widget packages** under `~/.local/share/quickshell/widgets/<widget-id>/` using a declarative `manifest.json` (zero code execution during discovery).
2. **SQLite registry** at `~/.local/share/quickshell/widgets.db` managed by `dshell-ctl widget ...` for widgets, per-permission grants/denials, SHA-256 tamper detection, and isolated per-widget KV storage.
3. **Explicit permission approval UI** when a widget registers or requests new permissions after an update.
4. **Unified Widget Launcher experience** (`WidgetsView.qml` + `WidgetDataView.qml`) merging all 81 built-in widgets with approved external widgets, providing both settings and permission management in one place.
5. **Meaningful permission enforcement** via static QML auditing + a host-injected `widgetApi` capability proxy (and optional post-approval setup hook).

---

## Widget Package Layout

```text
~/.local/share/quickshell/widgets/<widget-id>/
├── manifest.json     # Required: metadata, entry QML, geometry, permissions, settingsSchema
├── Widget.qml        # Required: root Item / WidgetFrame component
├── Settings.qml      # Optional: custom QML settings panel (overrides/extends settingsSchema)
├── worker.sh         # Optional: helper script (only executable when `exec` permission granted)
└── init.sh           # Optional: post-approval setup hook (declared via `setupHook`, runs only after approval)
```

### `manifest.json` Specification

```json
{
  "id": "example-widget",
  "name": "Example Widget",
  "version": "1.0.0",
  "category": "Utilities",
  "icon": "󰕮",
  "description": "Short description shown in the Widget Launcher and permission dialog.",
  "entry": "Widget.qml",
  "settingsView": "Settings.qml",
  "setupHook": "init.sh",
  "geometry": { "cw": 280, "ch": 160, "ew": 380, "eh": 280 },
  "permissions": [
    { "id": "network", "scope": ["api.example.com"], "reason": "Fetch live data" },
    { "id": "storage", "reason": "Persist widget settings and cache" },
    { "id": "notifications", "reason": "Show desktop alerts" }
  ],
  "settingsSchema": [
    { "key": "endpoint", "label": "Endpoint", "type": "text", "fallback": "" },
    { "key": "refreshMin", "label": "Refresh (min)", "type": "number", "min": 1, "max": 60, "fallback": 10 },
    { "key": "notify", "label": "Enable alerts", "type": "toggle", "fallback": true }
  ]
}
```

### Standard Permission Taxonomy

| Permission ID | Scope Example | Meaning |
| --- | --- | --- |
| `storage` | *(none)* | Read/write isolated per-widget `settings` and `data` in SQLite `widget_kv`. |
| `network` | `["api.github.com"]` | Outbound HTTP GET/POST via `dshell-ctl widget net` restricted to declared hosts. |
| `notifications` | *(none)* | Emit desktop notifications via Quickshell `Notify`. |
| `clipboard` | `["write"]` or `["read", "write"]` | Copy/read clipboard contents via host bridge. |
| `filesystem` | `["~/Notes"]` | Read/write files inside declared directory scopes via `dshell-ctl`. |
| `exec` | `["worker.sh"]` | Run declared package helper scripts via `dshell-ctl widget exec` (optionally `bwrap`-isolated). |
| `setup` | `["init.sh"]` | One-time execution of `setupHook` strictly **after** user approval. |
| `system.cpu`, `system.battery`, `system.network`, `system.media`, `system.audio` | *(none)* | Read-only access to the corresponding Quickshell service slice via `widgetApi.system`. |
| `unrestricted_qml` | *(auto-detected)* | Auto-flagged by static QML audit when `Widget.qml` or `Settings.qml` directly imports `Quickshell.Io` (`Process`, `FileView`) or invokes `Quickshell.execDetached`. |

---

## SQLite Database Schema (`~/.local/share/quickshell/widgets.db`)

Managed exclusively by `tools/dshell-ctl/cmd_widgets.cpp` using `WAL` journal mode and `foreign_keys = ON`:

- **`widgets`**:
  - `id TEXT PRIMARY KEY`
  - `name TEXT NOT NULL`
  - `description TEXT NOT NULL`
  - `category TEXT NOT NULL`
  - `icon TEXT NOT NULL`
  - `version TEXT NOT NULL`
  - `source TEXT NOT NULL` (`'user'` | `'builtin'`)
  - `path TEXT NOT NULL` (absolute package directory)
  - `entry_qml TEXT NOT NULL`
  - `settings_qml TEXT NOT NULL`
  - `setup_hook TEXT NOT NULL`
  - `geometry_json TEXT NOT NULL`
  - `schema_json TEXT NOT NULL`
  - `manifest_sha256 TEXT NOT NULL`
  - `qml_sha256 TEXT NOT NULL`
  - `audit_flags_json TEXT NOT NULL` (detected direct privileged imports/calls)
  - `status TEXT NOT NULL` (`'pending'` | `'approved'` | `'disabled'` | `'needs_review'`)
  - `installed_at INTEGER NOT NULL`, `updated_at INTEGER NOT NULL`
- **`widget_permissions`**:
  - `widget_id TEXT NOT NULL REFERENCES widgets(id) ON DELETE CASCADE`
  - `permission TEXT NOT NULL`
  - `scope TEXT NOT NULL` (JSON array or empty)
  - `reason TEXT NOT NULL`
  - `state TEXT NOT NULL` (`'pending'` | `'granted'` | `'denied'`)
  - `updated_at INTEGER NOT NULL`
  - `PRIMARY KEY (widget_id, permission)`
- **`widget_kv`**:
  - `widget_id TEXT NOT NULL REFERENCES widgets(id) ON DELETE CASCADE`
  - `namespace TEXT NOT NULL` (`'settings'` | `'data'`)
  - `key TEXT NOT NULL`
  - `value_json TEXT NOT NULL`
  - `updated_at INTEGER NOT NULL`
  - `PRIMARY KEY (widget_id, namespace, key)`

---

## `dshell-ctl widget` CLI Contract

| Command | Description |
| --- | --- |
| `dshell-ctl widget register <dir>` | Validate `manifest.json`, compute SHA-256 hashes, run static QML audit, upsert into SQLite (`pending` if new or if new permissions/audit flags appeared; preserves `approved` if unchanged), and print JSON result. |
| `dshell-ctl widget scan [dir]` | Scan `~/.local/share/quickshell/widgets` (or custom dir) for widget packages, register new/updated ones, mark missing ones, and output JSON summary. |
| `dshell-ctl widget list [--all]` | Output JSON array of registered widgets with parsed geometry, schema, permissions, audit flags, and status (default: approved + pending; `--all` includes disabled). |
| `dshell-ctl widget get <id>` | Output full JSON record for a single widget. |
| `dshell-ctl widget approve <id> [--grant p1,p2] [--deny p3] [--all]` | Approve widget, record per-permission `granted`/`denied` states, and optionally run `setupHook` if `setup` was granted. |
| `dshell-ctl widget set-perm <id> <perm> <granted\|denied>` | Toggle an individual permission at runtime from the Launcher. |
| `dshell-ctl widget set-status <id> <approved\|disabled\|pending>` | Enable/disable or re-queue a widget for review. |
| `dshell-ctl widget remove <id>` | Delete widget record, permissions, and `widget_kv` rows from SQLite (keeps source files on disk unless `--purge` is passed). |
| `dshell-ctl widget kv-get <id> <settings\|data> [key]` | Read one key or full namespace JSON object from `widget_kv`. |
| `dshell-ctl widget kv-set <id> <settings\|data> <key> <value-json>` | Upsert a JSON value in `widget_kv`. |
| `dshell-ctl widget kv-clear <id> [settings\|data]` | Clear stored KV entries for a widget. |
| `dshell-ctl widget kv-dump` | Output all `widget_kv` entries grouped by widget ID and namespace. |
| `dshell-ctl widget net <id> <url> [--method ...] [--body ...] [--header ...]` | Perform an HTTP(S) request strictly gated by granted `network` permission and declared host `scope`. |
| `dshell-ctl widget exec <id> <script> [args...]` | Run a package helper script strictly gated by granted `exec` permission and `scope`, sandboxed with `bwrap` (network unshared unless `network` is also granted). |

---

## Authoring External Widgets (`widgetApi` Reference)

External widgets are automatically wrapped inside `widgets/ExternalWidgetHost.qml` (a full `WidgetFrame` with drag, snap, resize, expand, stack, close, and a permissions gear button) and receive a `property var widgetApi` + `property var widgetMeta`.

### `widgetApi` Members
- **Layout & Lifecycle**: `widgetApi.widgetId`, `widgetApi.revision`, `widgetApi.expanded`, `widgetApi.isCompact`, `widgetApi.isWide`, `widgetApi.isTall`, `widgetApi.liveActive`, `widgetApi.sizeClass`.
- **Theme Snapshot** (`widgetApi.theme`): Reactive theme colors & fonts (`foreground`, `surface`, `surface_variant`, `on_surface_variant`, `primary`, `on_primary`, `warning`, `on_warning`, `error`, `on_error`, `success`, `outline`, `outline_variant`, `fontFamily`, `fontSize`, `fontSizeSmall`, `fontSizeLarge`, `cornerRadius`, `isDark`)—no relative `Theme.qml` imports required.
- **Permissions**: `widgetApi.hasPermission(permId)`, `widgetApi.openPermissions()`.
- **Settings & Storage (SQLite `widget_kv`)**:
  - `widgetApi.getSetting(key, fallback)` / `widgetApi.setSetting(key, val)`
  - `widgetApi.getData(key, fallback)` / `widgetApi.setData(key, val)` *(requires `storage`)*
- **Network & Worker Bridge**:
  - `widgetApi.httpGet(url, cb)` *(requires `network` + matching host scope; invokes `cb({ ok, status, body, denied, error })`)*
  - `widgetApi.runWorker(script, args, cb)` *(requires `exec` + matching script scope; sandboxed via `bwrap`; invokes `cb({ ok, exitCode, sandboxed, output, denied, error })`)*
- **Shell Utilities**:
  - `widgetApi.notify(message)` *(requires `notifications`)*
  - `widgetApi.copy(text)` *(requires `clipboard`)*
- **System Service Slices (`widgetApi.system`)**:
  - `widgetApi.system.battery` *(requires `system.battery`)*
  - `widgetApi.system.network` *(requires `system.network`)*
  - `widgetApi.system.media` *(requires `system.media`)*
  - `widgetApi.system.audio` *(requires `system.audio`)*

### Quick Start: Try the Reference Widget

```bash
# Copy or register the bundled reference package directly:
dshell-ctl widget register ~/.config/quickshell/widgets/examples/quick-status
```

This hashes `manifest.json` + QML, audits the QML, adds it to `~/.local/share/quickshell/widgets.db`, and immediately opens the **Widget Permission Dialog** overlay so you can pick which permissions to grant.

---

## Phased Rollout Plan

### Phase 1 — Registry, SQLite Backend & Live Catalog Merge *(Completed)*
**Objective**: Establish the persistent SQLite widget registry, declarative `manifest.json` loader, static QML security scanner, and live Quickshell `WidgetRegistry` singleton without breaking any of the 81 built-in widgets.

- [x] Link `dshell-ctl` with `-lsqlite3` in `Makefile`.
- [x] Implement `tools/dshell-ctl/cmd_widgets.cpp` with SQLite schema initialization, `manifest.json` validation, SHA-256 file hashing, static QML audit (`Quickshell.Io`, `Process`, `FileView`, `execDetached`, etc.), and full CLI (`register`, `scan`, `list`, `get`, `approve`, `set-perm`, `set-status`, `remove`, `kv-get`, `kv-set`, `kv-clear`, `kv-dump`).
- [x] Register `widget` subcommand in `tools/dshell-ctl/main.cpp` and `commands.hpp`.
- [x] Add `services/WidgetRegistry.qml` singleton (registered in `qmldir`) that merges built-in `WidgetCatalog.js` entries with `dshell-ctl widget list` output, exposing `allWidgets`, `approvedWidgets`, `pendingWidgets`, `byId(id)`, `refresh()`, `scan()`, `approve(...)`, `setPermission(...)`, and `remove(...)`.
- [x] Wire `widgets/Desktop.qml`, `launcher/WidgetsView.qml`, and `launcher/WidgetDataView.qml` to read from `WidgetRegistry` (supporting `file://` `sourceUrl` for external packages while preserving built-in relative QML resolution).
- [x] Add `quickshell ipc call widgets reloadRegistry` / `scan` hooks in `shell.qml` so CLI registrations notify Quickshell immediately.

### Phase 2 — Permission Approval Overlay & Launcher Settings/Permissions UI *(Completed)*
**Objective**: Surface interactive user consent when a widget registers/changes, and provide full Settings + Permissions management inside the Widget Launcher.

- [x] Build `overlays/WidgetPermissionDialog.qml` (matching `PolkitDialog.qml` / `BluetoothPairingDialog.qml`) triggered automatically by `quickshell ipc call widgets review <id>` when `dshell-ctl widget register` discovers a `pending` / `needs_review` widget.
- [x] Show trust badge (`Built-in` / `External` / `Privileged QML`), audit warnings, per-permission toggle switches with scope + reason, and **Allow Selected & Add** / **Decline** / **Later** actions.
- [x] Upgrade `launcher/WidgetsView.qml`:
  - Show pending-review banner & one-click `Scan` button when unreviewed widgets exist.
  - Upgrade the widget editor into **Settings** + **Permissions** tabs.
  - Support dynamic `Loader` mounting of custom `Settings.qml` alongside declarative `settingsSchema` (including `toggle`, `choice`/`select`, `color`, `path` field types, persisted to SQLite `widget_kv` for external widgets).
  - Allow live per-permission toggling, SHA-256 verification status display, **Review Prompt**, **Clear Data**, and 2-click **Unregister** directly from the launcher.
- [x] Extend `launcher/WidgetDataView.qml` to inspect and clear SQLite `widget_kv` entries (`dshell-ctl widget kv-dump`) alongside legacy `Config.desktopWidgetData`.

### Phase 3 — Capability-Gated `widgetApi` Runtime Bridge & Reference Packages *(Completed)*
**Objective**: Enforce granted permissions at runtime and provide polished external widget templates.

- [x] Add `dshell-ctl widget net <id> <url>` (domain-scoped HTTP fetch enforcing `network` permission) and `dshell-ctl widget exec <id> <script> [args...]` (enforcing `exec` permission + script scope, sandboxed with `bwrap`).
- [x] Create `widgets/ExternalWidgetHost.qml` wrapping external packages in `WidgetFrame`, blocking unapproved `unrestricted_qml` at load time, and injecting `widgetApi` (`settings`, `data`, `httpGet`, `runWorker`, `notify`, `copy`, `system.*`, `theme`, `openPermissions`).
- [x] Inject `widgetApi` into custom `Settings.qml` inside `launcher/WidgetsView.qml`.
- [x] Ship reference external widget package at `widgets/examples/quick-status/` (`manifest.json`, `Widget.qml`, `Settings.qml`, `worker.sh`) with authoring documentation.
