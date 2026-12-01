# LiteChat build plan

Status: version 1 implementation complete on 2026-11-30 (CST). Second-Mac installation and manual UI checks remain for the owner.

This plan covers version 1 as defined in `REQUIREMENTS.md`.

## Shape

```txt
[I] user input ──> [P] ChatViewModel ──> [P] EngineClient ──stdin──> [M] pi --mode rpc
                         │                     ▲                          │
                         │                     └──────stdout events───────┤
                         ▼                                                ▼
                  [S] HistoryStore                              [S] session files
                  index.sqlite (list, FTS5)                     sessions/*.jsonl
                         │
                         ▼
                  [O] history list, search, copy link
```

One `pi` process serves the whole window. LiteChat changes chats with `new_session` and
`switch_session`. A test showed that both take about 0.06 s inside a running process.

The shape that I rejected starts one `pi` process per chat. It costs about 0.3 s on
each chat change, and it gives nothing that LiteChat needs.

## Who owns what

| State | Owner | Notes |
|---|---|---|
| Message content | `pi` (session JSONL) | LiteChat never parses these files. It asks `pi` with `get_messages`. |
| Chat list, title, current file, model per chat | `HistoryStore` (SQLite) | One row per chat. |
| Search text | `HistoryStore` (FTS5) | A copy of the message text, replaced after each finished turn. |
| Model list | `pi` | From `get_available_models`. Held in memory only. |
| Settings | `UserDefaults` | System prompt, theme, accent, hotkey. |

A chat stays one row when `fork` moves it to a new file. The row keeps a stable chat id
and points to the newest file.

`switch_session` did not reliably restore the model of a chat in the test. So
`HistoryStore` keeps the model per chat, and LiteChat sends `set_model` after each switch.

## Parts

| Part | Job |
|---|---|
| `LiteChatApp` | App start, the window, the Dock, the global hotkey. |
| `EngineClient` | Start and stop `pi`. Frame JSONL. Match responses to commands. Publish events. |
| `ChatViewModel` | The open chat: messages, the streaming answer, model, thinking level. |
| `HistoryStore` | SQLite: chat rows and the FTS5 index. |
| `ModelCatalog` | The model list and the provider-to-icon map. |
| `AnswerView` | Split an answer into prose blocks and code blocks. Show the copy buttons. |
| `SettingsView` | System prompt, theme, accent, hotkey. |

## Approved choices

1. Build with Swift Package Manager and one small script that makes the `.app` and the
   DMG. No Xcode project file.
2. No third-party Swift packages. SQLite comes from macOS.
3. Answer rendering uses the Markdown support in macOS plus a small splitter for code
   blocks. Version 1 has no syntax colours in code blocks.
4. The chat title is the first user message, cut short. No extra model call.
5. The app targets macOS 15 up to the latest macOS.
6. Data lives in `~/Library/Application Support/LiteChat/`: `sessions/` and
   `index.sqlite`.
7. `pi` starts when the window opens and stops when the window closes.
8. `pi` always runs with the lean flags, `--system-prompt` and `--append-system-prompt`.
9. The app is not sandboxed, because it starts `pi` and `pi` reads `~/.pi`.
10. The UI uses standard Apple components (SwiftUI and AppKit). Custom components are
    avoided as far as possible.

## Steps

Each step ends with a check that I run before the next step starts.

| Step | Work | Check |
|---|---|---|
| 1 | Project skeleton and an empty window. | The app builds and opens from Finder. |
| 2 | `EngineClient`. Find `pi` and `node` when Finder starts the app. | A test lists models through a real `pi`. The same works from Finder. |
| 3 | Chat screen: input box, streaming answer, stop button. | A prompt gives a streamed answer. Stop ends it. |
| 4 | Model switcher with search, icons and thinking level. | A model change and a level change reach `pi`. Icons show. |
| 5 | `AnswerView` with copy buttons. | Tests cover the splitter. Copy puts the right text on the clipboard. |
| 6 | `HistoryStore`, history list, new chat, open chat, search, copy link. | Tests cover the store. A reopened chat keeps its context. |
| 7 | Edit and resend, and regenerate. | An edited chat stays one row. The model forgets the replaced message. |
| 8 | Attachments: images, and text and code files. | The model names a test image. File text reaches the model. |
| 9 | Settings, themes, accent, global hotkey. | Each setting survives a restart. The hotkey shows the window. |
| 10 | Error screens: no `pi`, no login, provider error. | Each case shows its message. |
| 11 | DMG. | The DMG installs and runs on this Mac. You test it on a second Mac. |

## Tests

- Unit tests for JSONL framing and response matching, the answer splitter, and
  `HistoryStore`.
- One opt-in test that talks to a real `pi`. It needs a Pi login and sends one short
  prompt to a model.
- No tests for view layout.

## Risks

- An app that Finder starts does not get the shell `PATH`. `pi` is a Node script, so
  LiteChat must find both `pi` and `node`. Step 2 proves this.
- SVG loading is verified on macOS 27.2 using NSImage and the app's own Resources/Icons directory; no PDF conversion was needed.
- A Pi update can change the RPC protocol. The tests ran on Pi 1.5.2.
- Version 1 cannot rebuild a lost `index.sqlite`. The chat files stay, but the history
  list would be empty.
- Option+Space can clash with another app on your Mac.

## Implementation notes

- The Makefile assembles the app and compressed DMG directly rather than using a separate packaging script.
- The live integration test grew to cover model selection, abort, history, forks, attachments and system-prompt restart. Tests use temporary data and isolated settings.
- Settings offer System, Light and Dark; the default accent is the native macOS accent. A custom accent can override it. Hotkeys use Carbon with modifier/key pickers.
- Deleting a history row leaves its JSONL session files in place. The index is not rebuilt from session files.
- Manual visual/clipboard/drag-and-drop checks, hotkey activation and second-Mac verification are not automated.

## Not in version 1

See "Deferred" in `REQUIREMENTS.md`. This plan also leaves out syntax colours, an index
rebuild, and automatic updates.

## Version 1.1 build

Status: 1.1 implemented on 2026-11-30 (CST); manual interactive and second-Mac checks remain. Sources: `REQUIREMENTS.md` (version 1.1 sections),
`DESIGN.md`, and the frame exports in `docs/design/` (Figma file
`iQ7ZgUi8o619Y8LfTqtXqB`, page "LiteChat 1.1").

### Shape changes

- One `WindowSession` per chat window: its own `EngineClient` (`pi` process) and its own
  `ChatViewModel`. The main window and every pop-out window each own one.
- One shared `HistoryStore` for the app. A chat is open in at most one window.
- The quick bar owns no engine. It hands its draft, target chat, model and attachments
  to the main window.
- `HistoryStore` gains `pinned` and `colour` columns through an in-place migration of the
  existing `index.sqlite`.
- Answer rendering: `MarkdownUI` 2.4.1 for plain answers, and LiteChat's own tree view
  for tree answers (parsed rows, connectors drawn as lines, colours ported from
  `~/.pi/agent/extensions/ui-tree-response-style`).

### Stages

| Stage | Work | Check |
|---|---|---|
| A | Window sessions, store migration, new settings (answer format, tree colours), engine start with the answer format. | Unit tests; live test that `My Pi style` and `Plain` reach `pi`. |
| B | Main window redesign: sidebar, header, greeting, composer, model and thinking under the composer, bubbles, Markdown answers, hover actions, inline edit, running and error states, light and dark tokens, resizing and sidebar auto-hide. | Tests for view models; app starts; rendered snapshots compared with `docs/design/`. |
| C | Tree answers: parser, block card, hidden `Answer` root, continuous connectors, nested blocks, even rhythm, colour presets. | Parser and colour tests ported from the Pi extension fixtures; snapshot of frame 13 content. |
| D | Pop-out windows, quick bar, Settings tabs, README and DMG. | Live test with two windows answering; quick bar hand-off test; DMG start check. |

Implementation differences: native NSWindow hosts pop-outs and NSPanel hosts the quick bar. A central reservation registry prevents multiple windows from opening one chat. The quick bar retains its draft if the main window is busy, has an unsent draft, or cannot accept the target. Tree lines scroll horizontally. MarkdownUI 2.4.1 and its dependencies have no runtime resource bundles. SwiftUI snapshots use ImageRenderer for measurement and an offscreen NSHostingView to capture native controls.
