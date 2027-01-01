# Repository Guidelines (`dshell`)

- **Top Bar Icons**: Every icon rendered in the top bar (`modules/*.qml`) MUST use **JetBrainsMono Nerd Font Propo** (`Theme.barIcon(...)` + `Theme.barIconFont` / `Theme.nerdIconFontFamily`) — NEVER Lucide (`BaseIcon`, `Theme.icon(...)`, or `Theme.lucideIconFontFamily`). Keep top-bar glyphs mapped in `BAR_NERD_BY_NAME` in `IconMap.js` (and `scripts/build-lucide-iconmap.py`).
- **Shell UI Icons**: Popups, Settings, Launcher, Notifications, Overlays, LockScreen, and SDDM use **Lucide v1.96.0** (`~/.local/share/fonts/lucide.ttf` via `Theme.icon(...)` / `BaseIcon`).
- **Do not edit `overlays/OsdOverlay.qml`**.
- **Verification**: Always run `make check` after changes.
