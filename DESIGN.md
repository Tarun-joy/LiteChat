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

Do not copy Claude brand marks or text. The original LiteChat mark is Daybreak
(`Resources/Logo/glyph.svg`, Figma node 29:236): an off-centre sun over a tapered
horizon, a wider-than-tall glyph shown as a template in the current accent colour.
Fit it proportionally within 25 pt for greetings and error cards, and 21 pt for the
quick bar. Do not use the Claude sparkle. (Reply Heel was used briefly and replaced
on 2026-12-01 because the owner did not want a letter-L mark.)

The Daybreak app icon pairs the glyph with a gradient squircle background. The
Figma exports in `Resources/Logo/` include light, dark and monochrome designs;
the light design is the standard macOS icon.

## Platform and sizes (points)

- macOS 15 and later. Standard traffic lights, unified title bar, no visible toolbar
  border.
- Main window: 1200 x 800. Minimum 480 x 400. All windows are resizable, and layouts
  adapt. Below about 760 wide the sidebar hides and a toolbar button (SF Symbol
  `sidebar.left`) shows it.
- Sidebar: 260 wide. It is the system sidebar of `NavigationSplitView` with a
  `List` in `.sidebar` style. On macOS 26 and later this is Apple's floating Liquid
  Glass sidebar, inset from the window edges. On macOS 15 it is the standard sidebar
  material. LiteChat draws no custom sidebar fill, inset or divider.
- Toolbar: the system unified toolbar, with the conversation colour extending to the
  window's top edge, no custom background band and no divider. On macOS 26 and later
  the sidebar toggle has no shared glass button background.
- Conversation column and composer: centred, maximum 720 wide.
- Pop-out window: 520 x 640, no sidebar. Minimum 360 x 320.
- Settings window: 520 wide, standard macOS Settings with tabs. Minimum 460 x 360.

## Colour and type

System follows macOS. Light and Dark retain the original fixed palettes; Paper and Ember are named aliases of those palettes. Midnight, Forest, Sand and Rose are additional fixed appearances.

| Token | Dark | Light | Use |
|---|---|---|---|
| `window` | `#1F1F1E` | `#FAF9F5` | Conversation background |
| `sidebar` | system | system | Not used: the system sidebar draws itself |
| `surface` | `#30302E` | `#FFFFFF` | Composer card, user bubble, code block |
| `border` | `#3E3E3A` | `#E3E1D8` | Composer and code block border, 1 pt |
| `text` | `#F2F1EC` | `#1F1F1E` | Main text |
| `secondary` | `#9C9A92` | `#6E6C66` | Captions, section headings, hints |
| `accent` | `#D97757` | `#C96442` | Default accent: send button, mark, focus |
| `selection` | `#3A3A37` | `#E6E3D9` | Pop-out pin control and other custom highlights; sidebar selection is system |
| `danger` | `#E5534B` | `#C93C37` | Errors, Delete |

| Token | Midnight (dark) | Forest (dark) | Sand (light) | Rose (light) |
|---|---|---|---|---|
| `window` | `#19212E` | `#202B26` | `#F4EBDC` | `#F8EEF0` |
| `surface` | `#263345` | `#2D3C34` | `#FFF8EB` | `#FFF8FA` |
| `border` | `#39495D` | `#415448` | `#D9C9AF` | `#E5CDD4` |
| `text` | `#E7EDF5` | `#EDF2E8` | `#342B21` | `#3B2931` |
| `secondary` | `#A8B8CC` | `#B0C1B3` | `#6D5C48` | `#795764` |
| `accent` | `#8BB8E8` | `#9FC69B` | `#986333` | `#A35475` |
| `selection` | `#344760` | `#405449` | `#E6D5BA` | `#ECD5DC` |
| `danger` | `#FF918C` | `#F69D91` | `#A63832` | `#AD354D` |

Text and secondary text meet WCAG AA (4.5:1) on window and surface in all palettes.

- SF Pro Text for all UI and answer text. Body 14, captions 12, section headings 12
  semibold in `secondary`.
- New York (system serif) only for the greeting, 32.
- SF Mono 13 for code.
- Corner radius: composer 14, user bubble 14, code block 8. Sidebar rows use system styling.
- The accent colour is a setting. Show every accent use in `accent` so a change is easy
  to see.

## UI text (use exactly these strings)

- Sidebar: native sidebar search field (`Search`), then `New`, `Pinned`, `Recents`.
  Cmd+F focuses search; Esc clears it.
- Row menu: a vertical ellipsis in the system secondary colour, visible on hover and
  on the selected row. Items: `Pin`, `Unpin`, `Open in New Window`, `Rename`, `Copy Link`, `Colour`, `Delete`.
- Sidebar bottom right: plain secondary `gearshape` button with help `Settings`.
  The gear opens an AppKit `NSMenu` with four items: `Theme` (`circle.lefthalf.filled`,
  submenu: `System`, `Light`, `Dark`, `Ember`, `Paper`, `Midnight`, `Forest`, `Sand`, `Rose`),
  `Accent Colour` (`paintpalette`, submenu: `Default`, `Orange`, `Blue`, `Purple`, `Pink`,
  `Green`, `Graphite`; `Custom` if a different colour is set), then a divider,
  `Check for Updates…` (`arrow.triangle.2.circlepath`) and `Settings…` (`gearshape`).
  Both submenus use the native palette presentation: a horizontal row of colour
  tiles without visible titles, single selection, and the current choice selected.
  AppKit draws a palette inline in its parent menu, so each palette is nested one level
  down: the top-level item opens a submenu that holds the palette.
  The Theme submenu shows Pi palettes below the built-in row, nine tiles per row.
  Hover shows a sample in the same menu. A click applies the theme without a sheet.
  Appearance settings include an inline search field and scrollable theme list.
  Each tile retains its title for accessibility and tooltip. Theme and accent choices
  use non-template rounded-square tiles (16 × 16 pt in the menu, 14 × 14 pt in
  Settings, 3 pt radius, one solid fill, no border, inner square or diagonal split).
  Built-in theme tiles use the theme's window colour (Light's window colour for System).
  Pi tiles also show the accent along the bottom edge to distinguish similar backgrounds.
  Accent tiles use the accent colour (the current theme's accent for Default). Settings
  keeps labelled theme choices. `Settings…` opens
  the full Settings window. The menu shares its appearance values with Settings.
- Colour submenu: `None`, `Yellow`, `Green`, `Blue`, `Pink`, `Purple`, `Grey`.
- Header: chat title, icon-only `link` button with help `Copy Link`, and an icon-only `gearshape` button with help and accessibility label `Chat Appearance`, in the unified toolbar without a bubble. The gear is shown only for a saved chat. Its native menu shares the sidebar gear's Theme and Accent Colour palettes, followed by a divider and `Use App Default` (checked when neither value is overridden). The accent palette's Default clears the chat's accent override. Chat appearance changes the detail and composer, not the sidebar; in a pop-out it changes the whole window.
- Chat titles default to the first non-empty line of the first user message, whitespace
  collapsed and trimmed, at most 60 characters including a truncation ellipsis. Hover the title to reveal a pencil; click it or double-click the title to edit inline. Return or click away saves, Esc cancels; whitespace-only titles are rejected. Rename from the row menu edits the open header or the row itself. Manual titles persist across message edits and regenerations.
- Sidebar rows: system hover and selection styling. No vertical bar or strip.
  A chat with a colour shows an 8 pt dot before its title.
- Quick bar: placeholder `Ask anything`, chat menu label `New Chat` (items: `New Chat`,
  a divider, then recent chat titles), `+`, model menu, send. No `Open in New Window`
  button.
- Greeting by local time: `Good morning` (5 to 12), `Good afternoon` (12 to 17),
  `Good evening` (17 to 22), `Late night thoughts` (22 to 5).
- Composer: one vertically centred row by default, with `+` on the left, the native
  text input (`Ask anything`) in the middle, and send/stop on the right. The text
  grows upward with visual lines (including wrapping) to eight lines, then scrolls
  with a scrollbar. Buttons stay on the bottom row. Attachment chips sit above the
  input inside the card. Same rule in the empty state, conversation, pop-out and quick
  bar. Return sends; Shift+Return adds a line; image paste and drop are supported.
- Main and pop-out composers use a native round 26 pt send/stop button, matching
  Scroll to Latest: disabled `arrow.up` with the glass style when sending is
  unavailable; accent-tinted prominent glass with `arrow.up` when ready or
  `stop.fill` while running. On macOS 15 use bordered and bordered prominent
  circle styles instead. Accessibility labels and help are `Send` and `Stop`.
- The composer's `+` opens an AppKit `NSMenu` beneath the button with item images:
  `Attach Files…` (paperclip, Cmd+U, also available with the menu closed), a divider,
  `Tools` (wrench.and.screwdriver, a padded native `NSSwitch` row), and `Permission`
  (lock, submenu with `Read only` and
  `Read & write`, checkmark on the current choice). The submenu is disabled while
  Tools is off. Both mode controls are disabled while an answer
  or session change is running. New chats have Tools off; the initial permission
  is `Read only`. When Tools is on, a small secondary-colour SF Symbol `wrench`
  appears to the left of the model menu. The quick bar keeps its attachment action.
- When the transcript is more than 40 pt from the latest message, show a small native
  round `chevron.down` button centred just above the composer, with accessibility label
  and help `Scroll to Latest`. Use Liquid Glass on macOS 26 and later, a bordered circle
  on macOS 15, and a short fade and scale transition. Clicking scrolls smoothly to the
  bottom and resumes following a streaming answer; scrolling up pauses following.
- Under the composer, right side: provider icon, model name, thinking level (for
  example `GPT-5.6 Luna` then `High`), then the native `Answer Format` menu (`Plain`,
  `My Pi style`, `Custom`). Thinking level is hidden for models without reasoning.
  Answer Format is disabled while an answer or session change is running. A new chat
  starts with the Settings default, and its format is saved with the first message;
  Custom uses the Settings text. Quick bar has no separate format control.
- Model menu: search field placeholder `Search models`, sections by provider name.
- Answer actions on hover: icons only, `doc.on.doc` and `arrow.clockwise` (last answer
  only for regenerate), with help `Copy` and `Regenerate`.
- User message action on hover: `square.and.pencil` icon with help `Edit`, below and aligned
  with the trailing edge of the bubble.
- Edit state: the bubble becomes an editor with `Cancel` and `Send`.
- Code block header: language name on the left, `Copy` on the right.
- Copy buttons (code and tree): `Copied` with a `checkmark`
  icon for about 1.5 seconds, then the original label and icon. Answer Copy and both header link buttons use the same feedback but show only the icon, never text.
- Running state: the send button becomes a stop button. `Thinking…` in `secondary`
  before the first text, with a soft `text`-colour highlight sweeping left to right every
  1.4 s (static when Reduce Motion is on).
- Pop-out window title bar: a small colour dot (8 pt) before the chat title, and a pin
  toggle with help text `Float on Top`, with the icon-only Copy Link and Chat Appearance gear left of the pin, all in the native traffic-light title bar row.
  Plain title and pin, with no glass capsule or bubble; the main title is plain too.
  No colour strip, tinted bar or second header row. The pop-out uses a native
  compact unified SwiftUI toolbar (`.unifiedCompact`, shorter than the main window's) on an
  opaque titlebar, with the system scroll-edge effect on macOS 26
  and later to keep scrolling transcript text from showing underneath the header controls.
  A chat with colour `None` shows no dot.
- Errors:
  - Pi missing: title `Pi is not installed`, body
    `Install Pi with npm install -g @earendil-works/pi-coding-agent, then reopen LiteChat.`
  - Node missing: title `Node is not installed`, body
    `Install Node, then reopen LiteChat.`
  - No login: title `No model is logged in`, body
    `Run pi in Terminal and log in to a provider, then reopen LiteChat.`
  - Provider error in the conversation: one line in `danger` under the user message,
    with the provider text.
- Settings tabs: `General` (`Default Model`, a searchable picker with the same
  provider icons and model list as the composer; initially GPT-5.6 Luna if available,
  otherwise the first available model; directly below it, the `Check for updates automatically`
  toggle (on by default), `Current X.Y` and `Latest X.Y` captions (`Latest —` until a
  check succeeds; opening Settings runs a quiet check), and a `Check Now` button; system prompt editor showing the default
  `You are a helpful assistant.`, `Reset`, `Apply`; `Answer Format` with `Plain`,
  `My Pi style`, `Custom`; for `Custom`, an editor below it; for `My Pi style`, the
  caption `Uses ~/.pi/agent/APPEND_SYSTEM.md`; hint
  `Changes apply when no answer is running.`), `Appearance` (`Theme`: `System`,
  `Light`, `Dark`, `Ember`, `Paper`, `Midnight`, `Forest`, `Sand`, `Rose` with the same rounded-square colour tiles as the menu; `Accent Colour` with a solid rounded-square tile and `Use Default`; `Colour Tree Answers` toggle;
  `Colour Preset` with `Same as Pi`, `Semantic`, `Vivid`, `Soft`, `Accessible`,
  `Mono`), `Shortcut` (`Show Quick Bar` with modifier and key menus).
- App menu: `Check for Updates…` immediately below About; the sidebar gear menu has the
  same item (`arrow.triangle.2.circlepath`) above `Settings…`. A manual check reports
  `You’re up to date` or an error in a native alert; a verified newer app shows one
  small non-modal panel: `LiteChat X.Y is ready`, `Restart Now`, `Later`.
- Missing Pi style file note in Settings:
  `APPEND_SYSTEM.md was not found. LiteChat uses Plain.`

## Tree answers

- A tree answer sits inside one block: a rounded card (radius 8) in `surface` with a
  1 pt `border`, 12 pt padding, and a `Copy` button at its top right that copies the
  whole tree text. A code block nested in the tree uses the `window` colour inside that
  card so it stays visible. Prose before or after the tree stays outside the block.
- The card does not show the root line when it is `Answer`. The first visible rows are
  the top-level branches, and the trunk line starts at the middle of the first branch
  row. `Copy` still copies the original text, including the root line.
- If hiding the `Answer` root leaves exactly one row with no nested blocks, render
  that row's text as ordinary Markdown, with no tree card or connector. The answer
  Copy action still copies the original text.
- Vertical rhythm in a tree is consistent: every row is 18 pt tall with no extra gap, and
  a nested block (code block or diagram) has the same 6 pt space above and below it.
  Rows after a nested block continue on the same 18 pt rhythm. The connector lines run
  through these spaces without a gap.
- A tree answer shows in SF Mono 13 with exact spacing. Connectors (`├─`, `│`, `└─`)
  are in `secondary`.
- Reference for the target look: `/Users/nota/clip/clip-20261130-200254.png` (the owner's
  Pi terminal). Tight rows, connected lines, coloured branch labels, links in blue with
  an underline, and inline code (such as a commit hash) in a warm code colour.
- Connectors must look unbroken. Each vertical line runs without gaps from its parent
  branch down to its last child (`└─`), through line spacing and through any code block
  nested under a leaf. Each horizontal stub meets its vertical line exactly. Draw the
  connectors as continuous 1 pt lines, not as separate text glyphs with gaps between
  lines.
- With colour on, heading labels (the root line and labels that have children) use the
  preset colour for their kind. Leaves stay in `text`.
- Semantic preset colours (dark mode): root `#38BDF8`, success `#22C55E`, action
  `#A855F7`, validation `#14B8A6`, file `#60A5FA`, commit `#EC4899`, next `#FB923C`,
  warning `#F59E0B`, error `#F87171`, info `#818CF8`, detail `#94A3B8`.
- In a visual code block, the tags `[I]` input, `[P]` process, `[M]` model, `[S]` store,
  `[O]` output and `[!]` risk use distinct colours from the same preset.
- A fenced code block inside a leaf stays a code block with a `Copy` button, indented
  under its leaf.

## Frames to draw

Put all frames on one page named `LiteChat 1.1`. Name each frame with its number and
name. Use auto layout. Use realistic sample content, not lorem ipsum.

1. `01 Main – Empty (Dark)`: greeting with the mark, centred composer, model and
   thinking controls under it. Sidebar with 2 pinned and about 12 recent chats, one
   recent chat with a yellow colour dot before its title. No row has a vertical bar.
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
8. `08 Pop-out Window (Dark)`: a compact chat window with the colour dot before the
   title and the pin toggle on, beside a small part of the main window.
9. `09 Errors (Dark)`: three small frames for Pi missing, Node missing and no login,
   plus one conversation with an inline provider error.
10. `10 Settings (Dark)`: the three tabs, side by side.
11. `11 Main – Conversation (Light)`: frame 02 in light mode.
12. `12 Main – Empty (Light)`: frame 01 in light mode.
13. `13 Tree Answer (Dark)`: a conversation where the answer is a tree with a root
    `Answer`, three branches (for example `Status`, `Steps`, `Caveats`), leaves, and one
    fenced `txt` code block under a leaf with semantic tags. Two variants side by side:
    colour on (Semantic preset) and colour off.
14. `14 Settings – General and Appearance (Dark)`: the updated `General` tab with
    `Answer Format` set to `My Pi style`, a second variant set to `Custom` with its
    editor, and the updated `Appearance` tab.
15. `15 Main – Narrow (Dark)`: the main window at 640 x 720 with the sidebar hidden, the
    sidebar button in the toolbar, and the conversation and composer at full width.
16. `16 Pop-out – Small (Dark)`: a pop-out window at 380 x 420 showing how the
    conversation and composer adapt.
17. `17 Quick Bar (Dark)`: the quick bar floating over a blurred desktop. Size about
    760 x 64, radius 14, `surface` with a subtle shadow and `border`. Left: the LiteChat
    mark, then the input. Right: the chat menu `New Chat`, the model menu with provider
    icon, `+`, and the accent send button. Variants: (a) empty,
    (b) typed text with one image chip above the input, (c) chat menu open with
    `New Chat` and 5 recent titles, (d) light mode.

All sidebars in frames 01 to 16: replace any vertical colour bar on a row with the
colour dot, and show hover and selection only as a soft background.

## Sample content

Use chat titles about everyday technical topics, for example `HEIF to JPG conversion`,
`Swift concurrency question`, `Trip packing list`, `Regex for dates`,
`SQLite FTS5 ranking`. Do not use real personal data from the reference screenshots.

## Out of scope

Projects, Artifacts, Plugins, account menu, plan badges, microphone, voice, Share,
back and forward buttons, and anything under "Deferred" in `REQUIREMENTS.md`.
