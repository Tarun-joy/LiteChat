# LiteChat requirements

Status: ideation. No app code exists. Last updated 2026-11-30 (CST).

LiteChat is a small native macOS chat app. It talks to models through the Pi
installation on the same Mac and uses the Pi login for model access.

## Decided

### App

- Native macOS app, opened from the Dock.
- A global hotkey shows the normal chat window. The hotkey works only while the app runs.
- When the window closes, the app stays in the Dock with no engine process.
- Cmd-Q stops everything. No daemon, no login item, no menu bar helper.

### Chat

- Chat only. The model has no tools.
- One text box for input.
- Attachments: images, and text and code files. No PDF or Office files in version 1.
- Thinking level control for models that support it.
- Edit and resend a message. Regenerate an answer.
- System prompt: a short plain default, editable in settings.
- Export a chat.

### Output

- Answers show in blocks. Code shows in code blocks.
- One simple copy button on every code block and on every full answer.

### Models

- Model access comes from Pi auth (`~/.pi/agent/auth.json`). LiteChat has no login of its own.
- The model switcher lists all authenticated models, with a search field.
- The user can switch models inside a chat.

### Icons

- Each model shows the icon of its maker, for example OpenAI, Anthropic or Google.
- The icon follows the maker, not the route. `anthropic/...` through OpenRouter and the
  direct `anthropic` provider show the same icon. LiteChat does not depend on OpenRouter
  for icons.
- The icons ship inside the app as SVG files. LiteChat loads no icon from the network.
- Source: `@lobehub/icons-static-svg` (MIT licence for the package). The logos stay
  trademarks of their owners, which matters only if LiteChat is ever published.
- Coverage on 2026-11-30: 37 of 47 names have an icon, which covers 447 of 463 models.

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

1. Makers without an icon: what they show. Proposed: a neutral monogram. The 10 names
   are `thinkingmachines`, `xiaomi`, `prism-ml`, `elorian`, `particle-ai`, `recursive`,
   `ricursiveai`, `typesafe`, `kt` and `motif-technologies` (16 models).
2. Extension providers: whether the switcher must list models that only a Pi extension
   provides. Proposed: not in version 1.
3. Export format. Proposed: one Markdown file, plus "copy whole chat".
4. Hotkey key combination. Proposed: a setting, with Option+Space as the default.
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

Names come from the Pi provider list and from the maker prefix of each OpenRouter
model id. Icon names are file names in `@lobehub/icons-static-svg` 1.107.0.

| Name in Pi | Models | Icon |
|---|---|---|
| `openai`, `openai-codex` | 143 | `openai` |
| `anthropic` | 44 | `anthropic` |
| `google` | 40 | `google` or `gemini` |
| `qwen` | 40 | `qwen` |
| `deepseek` | 22 | `deepseek` |
| `z-ai`, `zai-coding-cn` | 25 | `zai` |
| `mistralai` | 18 | `mistral` |
| `moonshotai`, `kimi-coding` | 20 | `moonshot` or `kimi` |
| `x-ai`, `xai`, `grok-subscription` | 24 | `xai` or `grok` |
| `meta`, `meta-llama` | 13 | `meta` |
| `openrouter` | 6 | `openrouter` |
| `aion-labs` | 5 | `aionlabs` |
| `amazon` | 5 | `aws` or `nova` |
| `cohere` | 5 | `cohere` |
| `minimax` | 5 | `minimax` |
| `nvidia` | 5 | `nvidia` |
| `tencent` | 4 | `tencent` |
| `bytedance-seed` | 3 | `bytedance` or `doubao` |
| `inclusionai` | 3 | `antgroup` (to confirm) |
| `sakana` | 3 | `sakana` |
| `liquid` | 2 | `liquid` |
| `stepfun` | 2 | `stepfun` |
| `upstage` | 2 | `upstage` |
| `baidu` | 2 | `baidu` |
| `fireworks` | 1 | `fireworks` |
| `ibm-granite` | 1 | `ibm` |
| `perceptron` | 1 | `perceptron` |
| `reflection` | 1 | `reflection` |
| `rekaai` | 1 | `reka` |
| `relace` | 1 | `relace` |
| `cursor` | 0 | `cursor` |

The model counts include 11 `grok-subscription` models that only the full Pi config
lists. An OpenRouter id that starts with `~` counts under the same maker.
