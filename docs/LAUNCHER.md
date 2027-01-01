# Quickshell Launcher Guide

The launcher is the keyboard-driven hub for apps, files, clipboard history, emoji, snippets, wallpapers, and desktop widgets. File indexing, lexical/semantic search, visual image retrieval, and Rust-native OCR are delegated to `dsearch`.

**Contents:** [Modes & Shortcuts](#modes-and-shortcuts) · [IPC](#ipc) · [dsearch Integration](#dsearch-integration) · [OCR](#ocr) · [Previews & Open at Match](#open-at-match-and-previews) · [Configuration](#user-configuration) · [Local RAG](#unified-dsearch-knowledge-and-local-rag)

---

## Modes and shortcuts

| Mode | Shortcut | Sigil in All mode | Purpose |
| --- | --- | --- | --- |
| All | `Alt+1` | Default | Search apps, open windows, commands, files, snippets, calculator/base conversions, and configured bangs |
| Files | `Alt+2` | `/` | Search filenames and indexed document/image content (with rendered HTML preview) |
| Clipboard | `Alt+3` | `;` | Browse, preview, pin, copy, and paste `cliphist` history |
| Emoji | `Alt+4` | `'` | Enlarged emoji grid; pastes silently without adding to `cliphist` history (with deduplicated recents) |
| Snippets | `Alt+5` | `,` | Search, expand (with `{clipboard}`), create, and delete text templates |
| Wallpapers | `Alt+6` | — | Browse, search, randomize, and apply wallpapers (globally or per-monitor) |
| Widgets | `Alt+7` | — | Browse, enable/disable, and manage desktop widgets and stored widget data |
| Hidden apps | Launcher action | — | View and unhide hidden desktop entries |

Use `Tab` and `Shift+Tab` to cycle modes, or click the mode tab/hint strip. The first-character sigils switch modes only when typed at the beginning of an All-mode query.

### Navigation & action shortcuts

- `Ctrl+N` / `Ctrl+P` (or `Down` / `Up`): next / previous result.
- `Alt+P`: pin/unpin the selected app or command in `All` mode (or pin/unpin entries in `Clipboard` mode).
- `Ctrl+K` / `Ctrl+B`: open the action menu for the selected item.
- `Ctrl+C` / `Ctrl+Y`: copy path or snippet text (with status toast confirmation).
- `Ctrl+O`: run printed-text OCR on the selected image file.
- `Del` / `Ctrl+D` (in Clipboard mode): delete entry / clear clipboard history (with confirmation). Clipboard paste refocuses the prior window and uses terminal-aware `Ctrl+Shift+V` when pasting into terminals.
- **Silent Emoji Paste**: Selecting an emoji in Emoji mode inserts it cleanly without recording an entry into `cliphist` history (emojis copied from outside the launcher are still stored in clipboard history as usual).

Other All-mode prefixes:

- `>` runs a shell command. `Enter` runs it detached; `Ctrl+Enter` opens it in Ghostty.
- `=` forces calculator evaluation (supports arithmetic, units, natural percentages such as `20% of 150`, and hex/binary/base conversions).
- `!` invokes a configured bang (see [Bangs guide](BANGS.md)).

## IPC

```sh
qs ipc call launcher toggle all
qs ipc call launcher open files
qs ipc call launcher close
qs ipc call launcher reindex
qs ipc call launcher reloadConfig
```

*(You can use either `qs` or `quickshell` for all IPC calls.)*

## dsearch integration

The launcher uses dsearch as the single source of truth for roots, indexing policy, search limits and local RAG model settings. It does not pass model names, RAG limits or semantic-indexing environment overrides.

- `dsearch index sync` to synchronise files and start eligible image indexing.
- `dsearch query QUERY` (uses the configured default result limit) for file-content and visual search.
- `dsearch search QUERY` for unified file, saved-article, conversation and previous-answer search. Saved knowledge opens in the dsearch frontend.
- `dsearch query QUERY` also uses semantic retrieval automatically when `indexing.embeddings_enabled` is true. This combines lexical, MiniLM document-vector and CLIP cross-modal retrieval.
- `dsearch query --image PATH` (uses the configured default result limit) for image-to-image retrieval. The launcher exposes this as **Find Visually Similar Images** on image-file results.
- `dsearch index sync-images` for explicit Rust OCR/image indexing.
- `dsearch ocr file PATH` for printed text and `dsearch ocr file PATH --math` for formula-to-LaTeX recognition.

If the `dsearch` backend is offline or a subprocess fails, `DsearchProvider` surfaces a clear UI error state instead of failing silently.

### Enable semantic and visual indexing

Semantic indexing is opt-in. Choose **Build Semantic & Visual Index** from the launcher command list. It runs:

```sh
dsearch config set indexing.embeddings_enabled true
dsearch index sync
dsearch index embed
```

The first run downloads MiniLM and CLIP model files and backfills vectors for already indexed documents and images. This initial step can use additional CPU and RAM. dsearch stores the enabled state in `~/.config/dsearch/config.toml`; future syncs automatically maintain vectors without launcher-managed environment variables. Text queries automatically use semantic retrieval while it is enabled; image actions use the CLIP image encoder.

To disable semantic queries and future embedding updates, choose **Disable Semantic & Visual Search** in the launcher. This changes dsearch configuration. Existing vector rows and downloaded model files are not deleted.

### Index and cache refresh

The launcher caches the filename list in `~/.local/state/dsearch/file-index.txt`. It watches dsearch's `index.rev` revision marker while the launcher is open, so a completed index sync invalidates the local cache and refreshes active file searches. This is a cache refresh mechanism, not a replacement for dsearch's filesystem watcher.

## OCR

- In Files mode, choose **Extract Printed Text (Rust OCR)** for printed content.
- Choose **Recognise Formula as LaTeX** for mathematical formula crops.
- `Ctrl+O` runs the printed-text action on the selected image file.
- dsearch copies and pastes the result into the previously focused window.
- Clipboard images can still be previewed, copied and pasted, but OCR is intentionally not offered in Clipboard mode.

dsearch uses Rust-native PP-OCRv6 Tiny for printed text and Texo for formula recognition. Dedicated handwritten-prose OCR is not yet wired. Model setup and support boundaries are documented in [dsearch model setup](https://github.com/oarabilekoore/dsearch/blob/main/docs/MODELS.md).

## Open at match and previews

Content hits from dsearch carry the matching `page` (PDFs) or `line` (plain-text and code files). Enter opens the file at that spot, Ctrl+Enter still shows it in the folder. The preview pane shows the matching PDF page, or the lines around the matching line (marked with `▶`).

### Clipboard link previews & local asset caching

When highlighting a public URL in Clipboard mode, `ClipboardProvider` resolves metadata, favicons, and Open Graph preview images via `scripts/cache-asset.py link-preview`, caching both JSON metadata and downloaded images locally in `~/.cache/quickshell/link-previews/` (24-hour TTL, LRU-evicted, public-host SSRF-checked). Known search engine domains use bundled local SVG icons from `assets/search-engines/` with no third-party favicon proxy requests.

### HTML file preview (`Preview | Source`)

Selecting `.html`, `.htm`, or `.xhtml` files in `Files` or `All` mode invokes `dctl doc-preview` to render a cached offline screenshot (via headless Chromium/Helium in an isolated temporary profile with `--host-resolver-rules` blocking external network requests), extract `<title>` and a readable text excerpt, and load raw HTML source. Use the **`Preview | Source`** toggle in the preview header to switch between the rendered webpage view and raw HTML source.

Override the commands at the top of `Launcher.qml` if needed. Placeholders are `{file}`, `{page}`, `{line}` and `{find}`:

```qml
property var pdfViewerCmd: ["zathura", "-P", "{page}", "-f", "{find}", "{file}"]
property var editorCmd: ["nvim", "+{line}", "{file}"]
property bool editorInTerminal: true
```

With `pdfViewerCmd` empty the launcher tries zathura, okular, evince and mupdf, then falls back to `xdg-open`.

## User configuration

The launcher reads:

- `~/.config/quickshell/data/bangs.json` (bundled bang defaults, tracked in the repository)
- `~/.config/quickshell/bangs.json` (optional user bang overrides/additions, git-ignored)
- `~/.config/quickshell/snippets.json` (personal snippets, git-ignored; editable in-UI)
- `~/.local/state/quickshell-launcher/state.json` (frecency, pinned apps/commands, clipboard pins)

Keep personal snippets and machine-specific settings out of version control.

### Unified dsearch knowledge and local RAG

In Files mode and All mode, the launcher calls `dsearch search QUERY`. dsearch combines indexed files and PDF passages with saved answers, conversations and captured web articles. Selecting a saved answer or conversation opens its persistent conversation in the dsearch frontend; selecting a saved article opens its offline reading view. File results retain their existing page/line-aware open and preview behaviour.

AI generation is strictly on demand. The launcher adds an **Ask AI about this search** action, but does not run inference while you type. Selecting it opens the persistent dsearch frontend, creates a conversation and starts source-grounded generation there. The answer and citations are saved and become searchable in subsequent launcher searches.

Requirements: the configured local Ollama service and `[answer].model` must be available for generation. Search and previously saved knowledge remain usable without loading an AI model. Retrieval limits, endpoint, context size and generation parameters come from dsearch configuration. See [dsearch configuration](https://github.com/oarabilekoore/dsearch/blob/main/docs/CONFIGURATION.md) and [dsearch RAG documentation](https://github.com/oarabilekoore/dsearch/blob/main/docs/RAG.md).
