# LiteChat 1.1 design brief

Status: brief for the Figma design. Decided on 2026-11-30 (CST).

Figma file: https://www.figma.com/design/iQ7ZgUi8o619Y8LfTqtXqB/LiteChat (file key
`iQ7ZgUi8o619Y8LfTqtXqB`).

## Direction

LiteChat 1.1 follows the look and feel of the Claude macOS app: a quiet dark sidebar, a
wide calm conversation column, a rounded composer card, and small controls under the
composer. LiteChat stays a macOS app built from standard SwiftUI controls (List,
TextEditor, Menu, Button, Toggle, Form). Draw only what those controls can produce with
layout and styling. Do not draw custom-drawn controls.

Do not copy Claude brand marks or text. The LiteChat mark is original: a simple speech
bubble shape in the accent colour. Do not use the Claude sparkle.

## Platform and sizes (points)

- macOS 15 and later. Standard traffic lights, unified title bar, no visible toolbar
  border.
- Main window: 1200 x 800. Minimum 720 x 480.
- Sidebar: 260 wide, translucent sidebar material.
- Conversation column and composer: centred, maximum 720 wide.
- Pop-out window: 520 x 640, no sidebar.
- Settings window: 520 wide, standard macOS Settings with tabs.

## Colour and type

Dark mode first. Light mode uses matching light greys.

| Token | Dark | Light | Use |
|---|---|---|---|
| `window` | `#1F1F1E` | `#FAF9F5` | Conversation background |
| `sidebar` | `#262624` (translucent) | `#F0EEE6` (translucent) | Sidebar |
| `surface` | `#30302E` | `#FFFFFF` | Composer card, user bubble, code block |
| `border` | `#3E3E3A` | `#E3E1D8` | Composer and code block border, 1 pt |
| `text` | `#F2F1EC` | `#1F1F1E` | Main text |
| `secondary` | `#9C9A92` | `#6E6C66` | Captions, section headings, hints |
| `accent` | `#D97757` | `#C96442` | Default accent: send button, mark, focus |
| `selection` | `#3A3A37` | `#E6E3D9` | Selected sidebar row |
| `danger` | `#E5534B` | `#C93C37` | Errors, Delete |

- SF Pro Text for all UI and answer text. Body 14, captions 12, section headings 12
  semibold in `secondary`.
- New York (system serif) only for the greeting, 32.
- SF Mono 13 for code.
- Corner radius: composer 14, user bubble 14, code block 8, sidebar row 8.
- The accent colour is a setting. Show every accent use in `accent` so a change is easy
  to see.

## UI text (use exactly these strings)

- Sidebar: `New`, `Search`, `Pinned`, `Recents`.
- Row menu: `Pin`, `Unpin`, `Open in New Window`, `Copy Link`, `Colour`, `Delete`.
- Colour submenu: `None`, `Yellow`, `Green`, `Blue`, `Pink`, `Purple`, `Grey`.
- Header: chat title, `Copy Link` (icon `link`, with the text on hover).
- Greeting by local time: `Good morning` (5 to 12), `Good afternoon` (12 to 17),
  `Good evening` (17 to 22), `Late night thoughts` (22 to 5).
- Composer placeholder: `Ask anything`.
- Under the composer, right side: provider icon, model name, thinking level (for
  example `GPT-5.6 Luna` then `High`). Thinking level is hidden for models without
  reasoning.
- Model menu: search field placeholder `Search models`, sections by provider name.
- Answer actions on hover: `Copy` and `Regenerate` (last answer only).
- User message action on hover: `Edit`.
- Edit state: the bubble becomes an editor with `Cancel` and `Send`.
- Code block header: language name on the left, `Copy` on the right.
- Running state: the send button becomes a stop button. `Thinking…` in `secondary`
  before the first text.
- Pop-out window title bar: chat title, colour strip, and a pin toggle with help text
  `Float on Top`.
- Errors:
  - Pi missing: title `Pi is not installed`, body
    `Install Pi with npm install -g @earendil-works/pi-coding-agent, then reopen LiteChat.`
  - Node missing: title `Node is not installed`, body
    `Install Node, then reopen LiteChat.`
  - No login: title `No model is logged in`, body
    `Run pi in Terminal and log in to a provider, then reopen LiteChat.`
  - Provider error in the conversation: one line in `danger` under the user message,
    with the provider text.
- Settings tabs: `General` (system prompt editor, `Reset`, `Apply`, hint
  `Changes apply when no answer is running.`), `Appearance` (`Theme`: `System`,
  `Light`, `Dark`; `Accent Colour` with `Use Default`), `Shortcut` (`Show LiteChat`
  with modifier and key menus).

## Frames to draw

Put all frames on one page named `LiteChat 1.1`. Name each frame with its number and
name. Use auto layout. Use realistic sample content, not lorem ipsum.

1. `01 Main – Empty (Dark)`: greeting with the mark, centred composer, model and
   thinking controls under it. Sidebar with 2 pinned and about 12 recent chats, one
   recent chat with a colour strip.
2. `02 Main – Conversation (Dark)`: header with title and Copy Link. A user bubble, then
   an answer with a heading, a bullet list with bold lead words, a paragraph, and one
   code block with a Copy button. A second user bubble. Composer at the bottom with one
   image chip and one text-file chip. Hover actions shown on the last answer.
3. `03 Main – Running (Dark)`: an answer that is still streaming, the stop button, and
   `Thinking…` in a second variant.
4. `04 Model Menu (Dark)`: the model menu open from under the composer, search field,
   sections for OpenAI Codex, Anthropic and OpenRouter, provider icons, a check on the
   current model. Also the thinking level menu open in a second variant.
5. `05 Row Menu (Dark)`: the `...` menu open on a recent chat, with the Colour submenu
   open.
6. `06 Search (Dark)`: Search active in the sidebar, with matching chats and the
   matched words in `text` weight semibold.
7. `07 Edit Message (Dark)`: a user bubble in edit state.
8. `08 Pop-out Window (Dark)`: a compact chat window with the colour strip and the pin
   toggle on, beside a small part of the main window.
9. `09 Errors (Dark)`: three small frames for Pi missing, Node missing and no login,
   plus one conversation with an inline provider error.
10. `10 Settings (Dark)`: the three tabs, side by side.
11. `11 Main – Conversation (Light)`: frame 02 in light mode.
12. `12 Main – Empty (Light)`: frame 01 in light mode.

## Sample content

Use chat titles about everyday technical topics, for example `HEIF to JPG conversion`,
`Swift concurrency question`, `Trip packing list`, `Regex for dates`,
`SQLite FTS5 ranking`. Do not use real personal data from the reference screenshots.

## Out of scope

Projects, Artifacts, Plugins, account menu, plan badges, microphone, voice, Share,
back and forward buttons, and anything under "Deferred" in `REQUIREMENTS.md`.
