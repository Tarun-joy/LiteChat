# LiteChat requirements

Status: ideation. No app code exists. Last updated 2026-11-30 (CST).

LiteChat is a small native macOS chat app. It talks to models through the Pi
installation on the same Mac and uses the Pi login for model access.

## Decided

### App

- Native macOS app, opened from the Dock.
- A global hotkey shows the normal chat window. The hotkey works only while the app runs.
- The hotkey is a setting. The default is Option+Space.
- When the window closes, the app stays in the Dock with no engine process.
- Cmd-Q stops everything. No daemon, no login item, no menu bar helper.

### Chat

- Chat only. The model has no tools.
- One text box for input.
- Attachments: images, and text and code files. No PDF or Office files in version 1.
- Thinking level control for models that support it.
- Edit and resend a message. Regenerate an answer.
- System prompt: a short plain default, editable in settings.
- Copy link: one action copies a link to the stored file of the current chat, so that
  other tools can read the chat content directly from that file.
- No export to a separate file.

### Output

- Answers show in blocks. Code shows in code blocks.
- One simple copy button on every code block and on every full answer.

### Models

- Model access comes from Pi auth (`~/.pi/agent/auth.json`). LiteChat has no login of its own.
- The model switcher lists all authenticated models, with a search field.
- The user can switch models inside a chat.
- Version 1 does not list models that only a Pi extension provides, such as
  `grok-subscription`.

### Icons

- Each model shows the icon of its Pi provider, for example OpenAI or Anthropic.
- Every model that comes through OpenRouter shows the OpenRouter icon.
- The icons ship inside the app as SVG files. LiteChat loads no icon from the network.
- Source: `@lobehub/icons-static-svg` (MIT licence for the package). The logos stay
  trademarks of their owners, which matters only if LiteChat is ever published.
- Coverage on 2026-11-30: all 11 provider names have an icon.
- LiteChat uses the colour icon where one exists, and the one-colour icon otherwise.
  Today 3 of the 10 icon files have a colour version: `openrouter`, `kimi` and
  `deepseek`.

### Appearance

- Custom themes that the user can configure.
- An accent colour setting.

### Engine

- LiteChat starts `pi --mode rpc` as a child process with lean flags.
- Pi writes each chat as a JSONL file in an app-only session folder.
- A SQLite file holds the history list and the FTS5 search index.

### History

- LiteChat keeps its own chat store, separate from Pi terminal sessions.
- LiteChat chats do not appear in `pi --resume`.
- The history shows only chats that started in LiteChat.
- Full-text search across message text, with SQLite FTS5.
- History stays on each Mac. No sync.

### Speed and resources

- The window opens at once.
- An engine process may stay alive while the window is open.
- Nothing runs after Cmd-Q.

### Packaging

- Source folder: `~/ClaudCode/LiteChat`.
- Delivery: one DMG, for the owner's own Macs.
- Apple Silicon only.
- Not notarized. On each other Mac, the user allows the first open in System Settings.
- Prerequisite on each Mac: Node, Pi installed, Pi logged in.
- LiteChat ships no credentials.

### Error cases that LiteChat must handle

- `pi` is missing: show the install step.
- No provider is logged in: show a clear message, not an empty model list.
- A provider rejects a request (no balance, no plan, rate limit): show the provider
  error in the chat.

## Open

1. A future provider without an icon: what it shows. None exists today. Proposed: a
   neutral placeholder.
2. Copy link format: a plain file path, a `file://` URL, or a `litechat://` link that
   opens the chat in LiteChat. The stored file is Pi session JSONL, not plain prose.
3. Theme format. Proposed: read Pi theme JSON files from `~/.pi/agent/themes/`, so
   LiteChat adds no theme format of its own. Not yet checked: how well the Pi terminal
   colour names fit a macOS window.
4. Whether LiteChat follows the macOS light and dark setting.
5. Not yet tested with `pi --mode rpc`: image attachments, edit and resend (`fork`),
   and thinking level (`set_thinking_level`).

## Engine test, 2026-11-30

Setup: this Mac (arm64, macOS 27.2), Pi 1.5.2, Pi Durable 1.5.2, Node 24.22.2.
Each number comes from one to four runs of a throwaway script. Treat the numbers as
rough, not as a benchmark.

| Measure | `pi --mode rpc` (lean flags) | Pi Durable (Node script, SQLite) |
|---|---|---|
| Start to ready | 0.24 to 0.42 s | 0.17 to 0.28 s |
| Memory at ready | 140 to 146 MB | 81 to 83 MB |
| Memory after a short chat | 173 to 176 MB | 124 to 136 MB |
| Idle CPU over 10 s | 0.0 s | 0.0 s |
| Reopen a saved chat | 0.21 to 0.73 s | 0.28 s |
| API-key provider | works | works |
| OAuth provider, fresh token | works | works |
| OAuth token refresh | Pi does it | not tested; needs a bridge that writes `auth.json` |
| Switch model inside a chat | works | works |
| Chat context after reopen | kept | kept |
| Chat storage | JSONL files in an app-only folder | one SQLite file |

Lean flags: `--no-extensions --no-mcp --no-skills --no-prompt-templates --no-themes
--no-context-files --no-tools --offline`.

Time to the first token was 1.2 to 2.2 s on both engines. The network and the
provider set that time, not the engine.

### Findings

- Pi Durable used about 60 MB less memory than `pi --mode rpc`.
- Pi Durable has no RPC mode. LiteChat would need its own Node sidecar and its own
  protocol between Swift and Node.
- Pi Durable is not part of a Pi install. The DMG would have to ship it. The test
  install was 120 MB on disk before any bundling.
- Pi Durable marks its API as experimental.
- The Pi Durable test read `auth.json` through a read-only bridge. Two OAuth tokens
  on this Mac were due to expire within the hour, so a real app needs refresh.
  Pi 1.5.2 does not export its `AuthStorage` class from the package entry.
- The Pi Durable test loaded built-in providers only. It did not apply
  `~/.pi/agent/models.json`.
- With lean flags, `pi --mode rpc` listed 452 models. One provider
  (`grok-subscription`, 11 models) comes from a Pi extension and appears only without
  `--no-extensions`. Without lean flags, start took 1.98 s and memory was about 345 MB.
- Three API-key providers failed for account reasons, not auth reasons: no balance,
  no plan, and a rate limit. An authenticated model is not always a usable model.

### Decision

`pi --mode rpc`, chosen on 2026-11-30. It needs no engine code, Pi keeps the tokens
fresh, and every target Mac already has it. The cost is about 60 MB more memory while
the window is open, and chats stored as JSONL with SQLite as the search index.

## Icon map, 2026-11-30

Names are the Pi provider names in `~/.pi/agent/auth.json`. Icon names are file names
in `@lobehub/icons-static-svg` 1.107.0.

| Pi provider | Models | Icon |
|---|---|---|
| `openrouter` | 355 | `openrouter` |
| `openai` | 47 | `openai` |
| `anthropic` | 18 | `anthropic` |
| `grok-subscription` | 11 | `grok` |
| `openai-codex` | 10 | `openai` |
| `moonshotai` | 6 | `moonshot` |
| `kimi-coding` | 6 | `kimi` |
| `xai` | 4 | `xai` |
| `zai-coding-cn` | 4 | `zai` |
| `deepseek` | 2 | `deepseek` |
| `cursor` | 0 | `cursor` |

The `grok-subscription` models appear only with the full Pi config. The `cursor`
provider is logged in but lists no models.
