# Launcher Bangs

Bangs are `!`-prefixed quick commands handled by the Quickshell launcher (`launcher/BangCalcProvider.qml`). Open the launcher, type a bang (such as `!yt`), add a query, and press **Enter**.

**Contents:** [Built-in Bangs](#built-in-bangs) · [Configuration Files](#configuration-files) · [Adding a URL Bang](#add-a-url-bang) · [Supported Types](#supported-bang-types)

> **Tip:** Type just `!` in the launcher to browse all available bangs.

---

## Built-in bangs

Bundled defaults in `~/.config/quickshell/data/bangs.json`:

| Bang | Aliases | Type | What it does | Example |
| --- | --- | --- | --- | --- |
| `!ask` | `!ai`, `!rag` | `dsearch-rag` | Stream a source-grounded dsearch RAG answer with clickable citations | `!ask thermal efficiency` |
| `!ocr` | `!img`, `!pdf` | `dsearch-filter` | Search indexed image OCR text, captions, and PDF passages | `!ocr diagram` |
| `!web` | `!pages`, `!articles` | `dsearch-filter` | Search locally saved web pages captured by the browser extension | `!web hyprland` |
| `!cal` | `!calendar`, `!events` | `dsearch-filter` | Search local ICS and Evolution calendar events | `!cal standup` |
| `!sh` | `!exec` | `sh` | Run a raw shell command | `!sh ls -la` |
| `!sl` | `!sleep` | `cmd` | Suspend the system | `!sl` |
| `!lock` | — | `cmd` | Lock the screen | `!lock` |
| `!reboot` | — | `cmd` | Reboot the system (asks for confirmation) | `!reboot` |
| `!off` | `!poweroff`, `!shutdown` | `cmd` | Power off the system (asks for confirmation) | `!off` |
| `!yt` | — | `url` | Searches YouTube | `!yt mechanical linkage simulation` |
| `!r` | `!reddit` | `url` | Searches Reddit | `!r archlinux` |

Typing only `!` displays the available bang list.

## Configuration files

`BangCalcProvider.qml` loads bangs from two JSON files and merges them by lowercase `bang` key:

1. **Bundled defaults** (tracked in the repository):
   ```text
   ~/.config/quickshell/data/bangs.json
   ```
2. **User overrides & custom bangs** (git-ignored, merged on top of `data/bangs.json`):
   ```text
   ~/.config/quickshell/bangs.json
   ```

Each file is a JSON array. Each object needs a unique `bang`, a `type`, and the fields required by that type. Do not include the leading `!` in the JSON value. Any entry in `~/.config/quickshell/bangs.json` with the same `bang` key overrides the bundled default.

## Add a URL bang

Add an object to `~/.config/quickshell/bangs.json` whose `template` contains `{query}` where the URL-encoded search term belongs:

```json
[
  {
    "bang": "g",
    "aliases": ["google"],
    "label": "Google",
    "type": "url",
    "template": "https://www.google.com/search?q={query}"
  }
]
```

Then use `!g steam tables`.

## Supported bang types

- `url`: opens a URL created from `template` and the URL-encoded query.
- `cmd` / `command`: runs `cmd`. A bare `{query}` in the command is replaced by the query, which is handed to the shell as a positional argument (`"$1"`) rather than pasted into the command text, so a query such as `foo; rm -rf ~` is just an argument and cannot run extra commands. Do not wrap `{query}` in your own quotes. Without `{query}`, any text after the bang is appended as one extra argument. Set `"confirm": true` to require confirmation before execution.
- `sh` / `shell`: runs whatever you type after the bang as a shell command. This is deliberately a raw shell, like the `>` prefix.
- `dsearch-rag`: streams a source-grounded local RAG answer via `dsearch`.
- `dsearch-filter`: runs a filtered `dsearch` query using the object's `filter` expression (e.g., `"type:image,pdf"`, `"source:web"`, `"in:calendar"`).

A bang name may contain letters, numbers, `_` and `-`. Optional `aliases` use the same character set. Both files are watched automatically via `FileView`, and you can also force a reload with:

```sh
qs ipc call launcher reloadConfig
```
