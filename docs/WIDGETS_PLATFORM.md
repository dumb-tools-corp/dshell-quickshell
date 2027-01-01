# Desktop Widget Platform Guide

This guide covers how dshell's desktop widget platform works: self-contained widget packages, SQLite registration and storage via `dctl`, capability-gated permissions, and the `widgetApi` runtime bridge for authoring external widgets.

**Contents:** [Overview](#overview) · [Package Layout](#widget-package-layout) · [Permissions](#standard-permission-taxonomy) · [SQLite Schema](#sqlite-database-schema) · [CLI Reference](#dctl-widget-cli-reference) · [Authoring Widgets](#authoring-external-widgets-widgetapi-reference)

---

## Overview

1. **Declarative packages:** User widgets live under `~/.local/share/quickshell/widgets/<widget-id>/` with a `manifest.json` (zero code execution during discovery).
2. **SQLite registry:** `~/.local/share/quickshell/widgets.db` (managed by the V-native `dctl widget` helper) tracks installed widgets, permission grants/denials, SHA-256 tamper hashes, and isolated per-widget key-value storage.
3. **Explicit consent:** Registering a new widget or changing its permissions opens `overlays/WidgetPermissionDialog.qml` for per-permission approval.
4. **Unified Widget Launcher:** `WidgetsView.qml` and `WidgetDataView.qml` combine all **7 built-in widgets** with approved external widgets for enabling, configuring, and auditing permissions in one place.
5. **Capability enforcement:** Static QML auditing flags direct privileged imports, while `ExternalWidgetHost.qml` injects a capability-gated `widgetApi` proxy.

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
  "icon": "sparkles",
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
| `network` | `["api.github.com"]` | Outbound HTTP GET/POST via `dctl widget net` restricted to declared hosts. |
| `notifications` | *(none)* | Emit desktop notifications via Quickshell `Notify`. |
| `clipboard` | `["write"]` or `["read", "write"]` | Copy/read clipboard contents via host bridge. |
| `filesystem` | `["~/Notes"]` | Read/write files inside declared directory scopes via `dctl`. |
| `exec` | `["worker.sh"]` | Run declared package helper scripts via `dctl widget exec` (optionally `bwrap`-isolated). |
| `setup` | `["init.sh"]` | One-time execution of `setupHook` strictly **after** user approval. |
| `system.cpu`, `system.battery`, `system.network`, `system.media`, `system.audio` | *(none)* | Read-only access to the corresponding Quickshell service slice via `widgetApi.system`. |
| `unrestricted_qml` | *(auto-detected)* | Auto-flagged by static QML audit when `Widget.qml` or `Settings.qml` directly imports `Quickshell.Io` (`Process`, `FileView`) or invokes `Quickshell.execDetached`. |

---

## SQLite Database Schema

Stored at `~/.local/share/quickshell/widgets.db` and managed exclusively by `dctl widget` (`WAL` journal mode, `foreign_keys = ON`):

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

## `dctl widget` CLI Reference

| Command | Description |
| --- | --- |
| `dctl widget register <dir>` | Validate `manifest.json`, compute SHA-256 hashes, run static QML audit, upsert into SQLite (`pending` if new or if new permissions/audit flags appeared; preserves `approved` if unchanged), and print JSON result. |
| `dctl widget scan [dir]` | Scan `~/.local/share/quickshell/widgets` (or custom dir) for widget packages, register new/updated ones, mark missing ones, and output JSON summary. |
| `dctl widget list [--all]` | Output JSON array of registered widgets with parsed geometry, schema, permissions, audit flags, and status (default: approved + pending; `--all` includes disabled). |
| `dctl widget get <id>` | Output full JSON record for a single widget. |
| `dctl widget approve <id> [--grant p1,p2] [--deny p3] [--all]` | Approve widget, record per-permission `granted`/`denied` states, and optionally run `setupHook` if `setup` was granted. |
| `dctl widget set-perm <id> <perm> <granted\|denied>` | Toggle an individual permission at runtime from the Launcher. |
| `dctl widget set-status <id> <approved\|disabled\|pending>` | Enable/disable or re-queue a widget for review. |
| `dctl widget remove <id>` | Delete widget record, permissions, and `widget_kv` rows from SQLite (keeps source files on disk unless `--purge` is passed). |
| `dctl widget kv-get <id> <settings\|data> [key]` | Read one key or full namespace JSON object from `widget_kv`. |
| `dctl widget kv-set <id> <settings\|data> <key> <value-json>` | Upsert a JSON value in `widget_kv`. |
| `dctl widget kv-clear <id> [settings\|data]` | Clear stored KV entries for a widget. |
| `dctl widget kv-dump` | Output all `widget_kv` entries grouped by widget ID and namespace. |
| `dctl widget net <id> <url> [--method ...] [--body ...] [--header ...]` | Perform an HTTP(S) request strictly gated by granted `network` permission and declared host `scope`. |
| `dctl widget exec <id> <script> [args...]` | Run a package helper script strictly gated by granted `exec` permission and `scope`, sandboxed with `bwrap` (network unshared unless `network` is also granted). |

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
dctl widget register ~/.config/quickshell/widgets/examples/quick-status
```

This hashes `manifest.json` + QML, audits the QML, adds it to `~/.local/share/quickshell/widgets.db`, and immediately opens the **Widget Permission Dialog** overlay so you can pick which permissions to grant.

---

## Implementation Status

All three platform phases are complete and active in the shell:

- **Phase 1 — Registry & Catalog Merge:** SQLite registry, manifest validation, SHA-256 hashing, static QML auditing, `services/WidgetRegistry.qml`, and IPC hooks (`reloadRegistry`, `scan`).
- **Phase 2 — Permission Dialog & Unified Launcher:** `overlays/WidgetPermissionDialog.qml`, Settings + Permissions tabs in `launcher/WidgetsView.qml`, custom `Settings.qml` loading, and SQLite KV inspection in `launcher/WidgetDataView.qml`.
- **Phase 3 — `widgetApi` Bridge & Reference Package:** Domain-scoped `dctl widget net`, `bwrap`-sandboxed `dctl widget exec`, `widgets/ExternalWidgetHost.qml`, and the reference widget in `widgets/examples/quick-status/`.
