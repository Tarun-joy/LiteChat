# LiteChat requirements

Status: version 1 built. Redesign (version 1.1) decided on 2026-11-30 (CST); see
"Redesign" below and `DESIGN.md`.

LiteChat is a small native macOS chat app. It talks to models through the Pi
installation on the same Mac and uses the Pi login for model access.

## Decided

### App

- Native macOS app, opened from the Dock.
- A global hotkey shows the quick bar (see "Quick bar" below). The hotkey works only
  while the app runs. (Version 1.0 showed the main window.)
- The hotkey is a setting. The default is Option+Space.
- When the window closes, the app stays in the Dock with no engine process.
- Cmd-Q stops everything. No daemon, no login item, no menu bar helper.
- The UI uses standard Apple components. Custom components are avoided as far as possible.
- Chat titles default to the first non-empty line of the first user message,
  with whitespace collapsed, trimmed, and truncated to 60 characters including an
  ellipsis when needed. Image-only chats use `Image`. A manual rename persists in the history index and takes precedence over automatic titles, including after forks.

### Chat

- Chat only by default. Each chat can opt into Tools mode from the composer's `+`
  menu, with a `Permission` submenu for `Read only` (the default) or `Read & write`. Read only
  enables read, grep, find, ls and the installed web tools; Read & write uses the
  full Pi setup without a tool restriction. The choice persists per chat. New
  chats start with Tools off. Changes apply only when no answer is running.
- One text box for input.
- Attachments: images, and text and code files. No PDF or Office files in version 1.
- Thinking level control for models that support it.
- Edit and resend a message. Regenerate an answer.
- System prompt: a short plain default, editable in settings.
- Copy link: one action copies the plain file path of the stored file of the current
  chat, so that other tools can read the chat content directly from that file.
- No export to a separate file.

### Output

- Answers show in blocks. Code shows in code blocks.
- One simple copy button on every code block and on every full answer.

### Models

- Model access comes from Pi auth (`~/.pi/agent/auth.json`). LiteChat has no login of its own.
- The model switcher lists all authenticated models, with a search field.
- Settings > General has a searchable `Default Model` picker with provider icons.
  The initial default is `openai-codex/gpt-5.6-luna` if available, otherwise the
  first available model. The quick bar, new chats and newly started windows use
  this setting. Switching models within a chat changes that chat only; reopening
  a saved chat restores its saved model.
- Version 1 does not list models that only a Pi extension provides, such as
  `grok-subscription`.

### Icons

- The app icon and LiteChat mark use Daybreak from `Resources/Logo/`.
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

- The app and saved chats can browse and preview local Pi themes from `~/.pi/agent/themes/`. Refresh at launch and when opening the gear menu or Appearance settings. Keep preview and selection inline. Do not modify Pi files.
- System follows macOS; Light and Dark retain their original fixed appearances. Six named themes are also available: Ember, Paper, Midnight, Forest, Sand and Rose. Each has a fixed light or dark palette with AA text contrast. Theme selection persists.
- Each theme has a default accent colour. An accent colour setting overrides it.
- Each saved chat can override the app theme and accent independently through its
  header gear (`Chat Appearance`); new chats start without overrides. `Use App Default`
  clears both. The main window sidebar retains app appearance; pop-outs use chat
  appearance throughout. Overrides persist in the history index across edits and forks.

### Engine

- LiteChat starts `pi --mode rpc` as a child process with lean flags by default.
  Tools mode loads the normal Pi setup; turning Tools off restarts the engine with
  the lean flags. Changing chats restarts the engine if either chat has Tools on.
  Every child starts in `~/LiteChat Workspace`, created on first use. Before opening
  an older session with a different cwd in Tools mode, Pi forks it into the workspace;
  the history row keeps its id and points to the new file.
- Pi writes each chat as a JSONL file in an app-only session folder.
- A SQLite file holds the history list and the FTS5 search index.

### History

- LiteChat keeps its own chat store, separate from Pi terminal sessions.
- LiteChat chats do not appear in `pi --resume`.
- The history shows only chats that started in LiteChat.
- Full-text search across message text, with SQLite FTS5.
- History stays on each Mac. No sync.

### Redesign (version 1.1)

The look and feel follow the Claude macOS app. The design brief is `DESIGN.md`.

- Standard SwiftUI controls, arranged and styled to match the Claude look. No
  custom-drawn controls.
- Sidebar: native sidebar search field (FTS5; Cmd+F focuses, Esc clears), then a
  "New" row, a "Pinned" section, and a "Recents" section with plain chat titles.
  Each chat row has a vertical ellipsis menu in system secondary colour on hover
  and when selected. A plain secondary gear button (`Settings`) is pinned to the
  sidebar's bottom right. Its native menu offers Theme (all nine choices with colour tiles),
  Accent Colour (Default and named presets, with real colour swatches and checkmarks on current choices),
  and Settings… to open the full Settings window. Appearance values stay in sync
  with the Settings window.
- Sidebar rows show hover and selection only as a soft background highlight, like a
  standard macOS source list. No vertical bar or strip on any row.
- The sidebar is the system sidebar (`NavigationSplitView` with a `.sidebar` list): on
  macOS 26 and later, Apple's floating Liquid Glass sidebar; on macOS 15, the standard
  sidebar material. No custom sidebar background, margins or dividers. The toolbar is
  the system unified toolbar with a transparent detail background, no divider, and
  a plain sidebar toggle on macOS 26+. The conversation colour continues up to the
  window's top edge.
- Pinned chats: a chat can be pinned and unpinned.
- Header: chat title and icon-only Copy Link in the system toolbar, not a separate band. Hover the title for a pencil; click it or double-click the title to rename inline. Return or clicking away saves, Esc cancels, and empty titles are rejected. Rename in both sidebar row menus edits the open header or the unopened row inline.
- Copy buttons for code and tree show `Copied` with a checkmark
  for about 1.5 seconds after copying, then restore their original label. Answer
  Copy and both header Copy Link buttons use the same feedback with only the checkmark icon, without text.
- Empty chat: a short time-based greeting with the LiteChat mark, and the composer in
  the centre. The composer moves to the bottom after the first message.
- Composer: a rounded card with one centred row by default: "+", `Ask anything`, and
  send/stop. It grows upward with the text (including wrapped lines) to eight visible
  lines, then scrolls with a scrollbar. The buttons stay on the bottom row; attachment
  chips sit above the input. Return sends, Shift+Return makes a new line. Paste and
  drop of images work in the composer.
- The composer's `+` opens a native menu with `Attach Files…` (Cmd+U, also when
  closed), a divider, a `Tools` toggle and a `Permission` submenu for
  `Read only` / `Read & write`, enabled only when Tools is on. A small wrench
  beside the model menu indicates Tools is on.
- Model and thinking level: small menus under the right edge of the composer, with the
  provider icon.
- Messages: user messages in right-aligned bubbles. Answers as plain text with no
  bubble and no role labels. Edit is an icon-only pencil below the user bubble,
  aligned to its trailing edge. Answer Copy and Regenerate are also icon-only.
  These actions appear on hover and have help tooltips.
- Answers render full Markdown (headings, lists, quotes, tables, code) through
  `MarkdownUI` 2.4.1 (MIT). This replaces the earlier "no third-party packages" rule
  for this one dependency.
- Typography and colour: SF Pro for all text, a serif only for the greeting,
  Claude-like dark greys with a warm accent, and matching light greys in light mode.

### Answer format (version 1.1)

- Settings has an "Answer format" choice: `Plain`, `My Pi style` and `Custom`.
  - `Plain`: the short Markdown instruction that LiteChat 1.0 used.
  - `My Pi style`: LiteChat reads `~/.pi/agent/APPEND_SYSTEM.md` when it starts `pi`
    and passes that text with `--append-system-prompt`. LiteChat never copies the text,
    because `~/.pi/AGENTS.md` keeps the response style only in that file.
  - `Custom`: the user's own text, edited in Settings.
- The default is `My Pi style`. If the file is missing, LiteChat uses `Plain` and shows
  a short note in Settings.
- The composer has an Answer Format menu after thinking level in main and pop-out
  windows. New chats start with the Settings default; their selected format is saved
  with the first message in the history index and survives forks. Existing chats
  migrated without a format follow Settings until a format is chosen. Changing a
  chat format does not change Settings. Quick bar has no format selector: new chats
  use Settings, continued chats retain their format.
- A change applies when no answer is running, like a system prompt change.
- A tree answer shows inside one block (a rounded card) with its own `Copy` button.
- The block hides the root line when it is `Answer`, because the block already is the
  answer. If exactly one row with no nested blocks remains after hiding that root,
  display its text as ordinary Markdown without a tree block or connector. `Copy`
  still copies the original text.
- Tree rows have one consistent height, and a nested block has the same space above and
  below it, so the vertical spacing stays even across leaves.
- Tree answers (lines with `├─`, `│`, `└─`) show in a fixed-width font with exact
  spacing. Fenced code inside a tree leaf still shows as a code block with `Copy`.
- Tree connectors look unbroken: every vertical line runs without gaps from its parent
  to its last child, also beside a nested code block, and every horizontal stub meets
  it. LiteChat draws the connectors as lines from the parsed tree, not as font glyphs,
  so line height cannot break them. `Copy` still copies the original text.
- Optional colour for tree answers, like the Pi terminal renderer
  (`~/.pi/agent/extensions/ui-tree-response-style`): heading labels coloured by kind,
  and the semantic tags `[I]`, `[P]`, `[M]`, `[S]`, `[O]` and `[!]` coloured in visual
  code blocks.
  - Settings: `Colour tree answers` (on by default) and `Colour preset`: `Same as Pi`
    (default; reads `preset` from
    `~/.pi/agent/state/ui-tree-response-style/config.json`), `Semantic`, `Vivid`,
    `Soft`, `Accessible` and `Mono`.
  - LiteChat ports the label rules and palettes from that extension. A change there does
    not reach LiteChat until LiteChat is updated.

### Quick bar (version 1.1)

- The global hotkey shows a floating quick-entry bar near the top centre of the active
  screen, above other apps. Its look follows the owner's reference: one wide rounded
  bar with the LiteChat mark, an input, a chat menu and a send button.
- Chat menu: `New Chat` (default) and the 5 most recent chats, so a message can continue
  one of them.
- Controls: the model menu with the provider icon, `+` for attachments, and paste and
  drop for images. No `Open in New Window` button in the bar.
- The quick bar input also grows to eight visible lines before scrolling; attachments
  sit above the input and the controls stay aligned to its bottom row.
- Return sends. The bar hides, and the chat opens in the main window with the answer
  streaming there. The main window opens if it was closed.
- The bar hides on Esc, on the hotkey again, and when another app or window gets focus.
  A draft that was not sent stays in the bar for the next time.
- The bar does not answer by itself, so it needs no `pi` process of its own. It uses the
  model list from the last engine start.

### Window sizing (version 1.1)

- Every window is resizable: the main window, pop-out windows and Settings.
- Layouts adapt to the window size. The conversation column and the composer keep a
  maximum width of 720 pt and shrink with the window.
- Below about 760 pt wide, the main window hides the sidebar. A toolbar button shows it.
- Minimum sizes: main window 480 x 400, pop-out window 360 x 320, Settings 460 x 360.

### Pop-out chat windows (version 1.1)

- "Open in New Window" in the chat's "..." menu and in the File menu opens that chat in
  its own window.
- A pop-out window is a full chat: conversation and composer, with no sidebar.
- Each chat window has its own `pi` process (about 150 MB each), so several windows can
  answer at the same time. A window's `pi` stops when that window closes.
- A chat is open in at most one window at a time.
- Option per window: float on top of other apps.
- Colour tag per chat, shown as a small dot: before the title in the history list, and
  before the title of the pop-out window. The pop-out title, dot, icon-only Copy Link (left of the pin), and float-on-top
  pin are in the native unified title bar beside the traffic lights, over the same
  seamless conversation surface. The main and pop-out titles and the pop-out pin are
  plain, with no glass capsule or bubble. No colour strip anywhere.
- Pop-out windows reopen where they were when LiteChat starts again.

### Speed and resources

- The window opens at once.
- An engine process may stay alive while the window is open.
- Nothing runs after Cmd-Q.

### Packaging

- Source folder: `~/ClaudCode/LiteChat`.
- Delivery: one DMG, for the owner's own Macs.
- Apple Silicon only, on macOS 15 up to the latest macOS.
- App data lives in `~/Library/Application Support/LiteChat/`.
- Not notarized. On each other Mac, the user allows the first open in System Settings.
- Prerequisite on each Mac: Node, Pi installed, Pi logged in.
- LiteChat ships no credentials.

### Updates

- Check the public GitHub latest-release endpoint on launch after a short delay,
  then every 24 hours. The General setting `Check for updates automatically` is
  on by default. Automatic failures are logged silently; the app menu's
  `Check for Updates…` reports a result. Tests do not check the network unless
  explicitly opted in with `LITECHAT_LIVE=1`.
- Compare the release tag numerically with the installed version; ignore drafts
  and prereleases. Download only the `LiteChat.dmg` asset, mount read-only, stage
  the app, detach, and verify the signature, bundle identifier, version and absence
  of quarantine metadata before prompting.
- One modeless native prompt offers `Restart Now` (normal quit, swap, relaunch)
  or `Later` (swap on normal quit without relaunch). The helper waits for LiteChat
  and its normal Pi shutdown, replaces the writable bundle at its current path,
  restores the old bundle if the swap fails, and exits. An unwritable location
  is skipped and logged. No packages, daemon or installer are added.

### Error cases that LiteChat must handle

- `pi` is missing: show the install step.
- No provider is logged in: show a clear message, not an empty model list.
- A provider rejects a request (no balance, no plan, rate limit): show the provider
  error in the chat.

## Open

No decision is open. The build plan must cover the three findings in "RPC feature
test" below.

## Deferred

- A theme editor inside LiteChat.
- What a future provider without an icon shows. None exists today.
- Models that only a Pi extension provides.
- PDF and Office attachments.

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

## RPC feature test, 2026-11-30

Setup: `pi --mode rpc` with lean flags, model `openai-codex/gpt-5.6-luna`, one run each.

| Feature | RPC command | Result |
|---|---|---|
| Image attachment | `prompt` with `images` | works: the model named a red and a blue test image |
| Thinking level | `set_thinking_level` | works: `high` gave a thinking block, `off` gave none |
| List of levels | `get_available_thinking_levels` | works: seven levels for this model |
| Edit and resend | `fork`, then `prompt` | works: the model kept `apple`, dropped `river`, took `stone` |
| Regenerate | `fork` at the last message, then `prompt` | works |

### Findings

- `fork` writes a new session file each time and keeps the old file. The new file names
  its parent in `parentSession`. LiteChat must show an edited chat as one chat in the
  history, not as one entry per file.
- The file path that "Copy link" copies changes after an edit or a regenerate, because
  the chat moves to the new file.
- Lean flags do not keep `~/.pi/agent/APPEND_SYSTEM.md` out. Without a fix, LiteChat
  answers follow the owner's Pi response style. One test showed that the
  `--append-system-prompt` flag replaces that file, so LiteChat must always pass it.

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
