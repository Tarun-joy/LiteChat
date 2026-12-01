const cwd = "/Users/nota/ClaudCode/LiteChat";
const model = "openai-codex/gpt-6.2-sol";

const common = [
  "You are building LiteChat 1.1, a redesign of a small native macOS chat app. Work only in the git repo at /Users/nota/ClaudCode/LiteChat (branch main). LiteChat 1.0 already works; you change it.",
  "",
  "READ FIRST, fully: REQUIREMENTS.md (all 'version 1.1' sections are the new scope; everything under 'Decided' still applies unless a 1.1 section replaces it), DESIGN.md (sizes, colour tokens, exact UI text, tree answer rules), PLAN.md (section 'Version 1.1 build' has the shape and the stages), and the existing code under Sources/ and Tests/. Look at the design frames in docs/design/*.png (exported from Figma, 2x). Match them closely. Figma used stand-in fonts; the app uses system fonts (SF Pro, New York serif for the greeting only, SF Mono).",
  "",
  "AUTHORITY AND LIMITS",
  "- Create and edit files in this repo. Commit at the end of each stage with specific files. Run git add and git commit as separate commands. Never push.",
  "- Never edit or delete anything under ~/.pi. You may READ ~/.pi/agent/APPEND_SYSTEM.md, ~/.pi/agent/state/ui-tree-response-style/config.json and ~/.pi/agent/extensions/ui-tree-response-style/*.ts (to port the tree colour rules). Never read or print ~/.pi/agent/auth.json.",
  "- Pi workflow hooks run on this Mac: rm -rf is blocked; pkill -f is blocked (find PIDs with pgrep -fl, then kill <pid>). Use mktemp -d for staging.",
  "- One third-party Swift package is allowed: MarkdownUI 2.4.1 (https://github.com/gonzalezreal/swift-markdown-ui, exact: \"2.4.1\") and whatever it depends on. No other packages.",
  "- Standard Apple components (SwiftUI first, AppKit where SwiftUI has no equivalent, for example NSPanel for the quick bar and window level for Float on Top). Style them to match the design. No custom-drawn controls, except the tree connector lines, which DESIGN.md requires.",
  "- No features beyond REQUIREMENTS.md. Deferred items stay out.",
  "- If a small decision is missing, choose the simplest option that fits the documents, record it in your report, and continue. Stop only if you would need to push, touch ~/.pi, delete user data, or handle credentials.",
  "",
  "ENVIRONMENT (verified)",
  "- Apple Silicon, macOS 27.2, Xcode 27.2, Swift 6.4.2. Deployment target macOS 15.",
  "- pi 1.5.2 at /opt/homebrew/bin/pi (a Node script). node is at /Users/nota/.local/node-v24.22.2-darwin-arm64/bin/node (non-standard; ExecutableResolver already handles it).",
  "- Pi RPC facts are in REQUIREMENTS.md ('RPC feature test') and the 1.0 code (EngineClient, ChatViewModel). `pi --append-system-prompt` accepts text OR a file path, so 'My Pi style' can pass the path of ~/.pi/agent/APPEND_SYSTEM.md directly (no copying of its text).",
  "- For live checks use model openai-codex/gpt-5.6-luna, thinking off, very short prompts. Several API-key providers on this Mac fail for account reasons; do not use them.",
  "",
  "BUILD RULES",
  "- Keep the Makefile entry points: make build, make test, make app, make dmg, make run. make test must pass before every commit. Live tests run with LITECHAT_LIVE=1 and use temporary data directories and isolated UserDefaults suites, never ~/Library/Application Support/LiteChat or the real defaults.",
  "- Packaging trap: SwiftPM resource bundles (Bundle.module) break inside a hand-made .app. If MarkdownUI or a dependency ships a resource bundle, copy it into LiteChat.app correctly and prove it loads from inside the copied app. Icons already load from Contents/Resources/Icons.",
  "- Logic that needs tests (tree parser, colour classifier, store migration, settings, window-session bookkeeping, quick bar hand-off) lives in LiteChatCore with no SwiftUI where practical. No production code that exists only for tests.",
  "- Visual check: add a small test-target or script that renders key SwiftUI views with sample data to PNG using ImageRenderer (for example into a mktemp directory or dist/snapshots, which is git-ignored), and compare them by eye with docs/design/*.png. Read the PNGs you render. Fix clear mismatches. Do not commit rendered snapshots.",
  "- Never log message text or credentials.",
  "",
  "REPORT at the end of each turn: files changed, every check with its real result, decisions you made, known gaps. Never claim a check you did not run. End with exactly one line: STAGE_STATUS: done   or   STAGE_STATUS: blocked (reason).",
  ""
].join("\n");

const sA = [
  "STAGE A of D: foundations (PLAN.md 'Version 1.1 build', stage A).",
  "- Introduce a WindowSession (EngineClient + ChatViewModel) per chat window. The main window owns one now; pop-out windows come in stage D. One shared HistoryStore for the app.",
  "- HistoryStore: add pinned (bool) and colour (text, nullable: yellow, green, blue, pink, purple, grey) with an in-place migration of an existing 1.0 index.sqlite (ALTER TABLE ... ADD COLUMN, guarded by a schema version). Add store APIs for pin/unpin, set colour, pinned list, recents list, and the 5 most recent chats.",
  "- Settings: answer format (plain, piStyle, custom; default piStyle) with custom text; colour tree answers (default on); colour preset (sameAsPi default, semantic, vivid, soft, accessible, mono); hotkey label becomes Show Quick Bar. Keep the 1.0 keys working.",
  "- Engine start: pass --append-system-prompt according to the answer format: plain = the 1.0 Markdown text; piStyle = the path of ~/.pi/agent/APPEND_SYSTEM.md if it exists, otherwise plain plus a flag that Settings can show ('APPEND_SYSTEM.md was not found. LiteChat uses Plain.'); custom = the custom text. A change applies when no answer is running, like the system prompt.",
  "CHECKS: make test passes with tests for the migration (create a 1.0-shaped database in a temp dir, open with the new store, confirm rows survive and new columns work), pin/colour/recents, settings defaults and persistence, and the append-system-prompt choice. LITECHAT_LIVE=1 make test passes, including a live check that piStyle and plain both start pi and answer (do not assert exact answer text; for piStyle you may assert the answer contains a tree connector character if it reliably does, otherwise just that it answers). make app works. Commit."
].join("\n");

const sB = [
  "STAGE B of D: main window redesign (stage B). Match docs/design 01, 02, 03, 04, 05, 06, 07, 09, 11, 12, 15.",
  "- Colour tokens from DESIGN.md for dark and light, applied to window, sidebar, surface, border, text, secondary, accent (with the accent setting override), selection, danger. Follow the system appearance unless the theme setting forces one.",
  "- Sidebar: New and Search rows, Pinned and Recents sections, plain titles, an 8 pt colour dot before titles that have a colour, hover and selection only as a soft rounded background (no vertical bars), and a '...' menu on hover with Pin/Unpin, Open in New Window (wire it in stage D; for now it may be disabled), Copy Link, Colour submenu, Delete. Search filters with FTS5.",
  "- Header: chat title on the left, Copy Link on the right. Sidebar toggle button. Below about 760 pt window width the sidebar hides automatically; the toolbar button shows it.",
  "- Empty chat: time-based greeting (exact strings in DESIGN.md) in the serif font with the LiteChat mark (an accent speech bubble, for example SF Symbol bubble.left.fill tinted), composer centred. After the first message the composer sits at the bottom.",
  "- Composer card: placeholder 'Ask anything', Return sends, Shift+Return inserts a new line, '+' for attachments (file picker; paste and drop for images still work), attachment chips, send button in accent that becomes stop while running. Under its right edge: provider icon + model name menu (searchable, grouped by provider) and the thinking level menu (hidden for models without reasoning).",
  "- Messages: user messages in right-aligned bubbles; answers as plain text with no bubble and no role labels; hover actions Copy and Regenerate (last answer), Edit on user messages with an inline editor (Cancel, Send). Running state with 'Thinking…'. Errors per DESIGN.md (Pi missing, Node missing, no login, inline provider error in danger colour).",
  "- Plain answers render with MarkdownUI 2.4.1 (headings, lists, bold, quotes, tables, links, code). Code blocks get a header with the language and a Copy button, SF Mono, surface fill, radius 8. Keep the 1.0 answer splitter only if still needed.",
  "- All windows resizable; conversation column and composer max 720 pt and shrink with the window; main window minimum 480 x 400.",
  "CHECKS: make test passes (add tests for any new view-model logic, such as greeting by hour and sidebar section building). LITECHAT_LIVE=1 make test passes. make app works and 'open dist/LiteChat.app' starts without a crash (check the log, quit with osascript -e 'quit app \"LiteChat\"' wrapped in a 15 s timeout such as perl -e 'alarm 15; exec @ARGV' osascript ..., then confirm no LiteChat pi child is left). Render snapshots of the empty state, a conversation with Markdown and a code block, the model menu if possible, and the narrow layout, in dark and light, and compare them with docs/design. Commit."
].join("\n");

const sC = [
  "STAGE C of D: tree answers (stage C). Match docs/design/13-tree-answer-dark.png and the owner's terminal reference /Users/nota/clip/clip-20261130-200254.png. Follow DESIGN.md 'Tree answers' and REQUIREMENTS.md 'Answer format (version 1.1)' exactly.",
  "- Parser in LiteChatCore: detect tree sections in an answer (rows using the connectors ├─ └─ ╰─ with indent units │, ┃ or spaces, as in ~/.pi/agent/extensions/ui-tree-response-style/index.ts tryMatchTreeLine), keep prose before and after outside the tree, attach fenced code blocks that are nested under a leaf (their lines carry the tree indent prefix) to that leaf, and keep the original text for Copy.",
  "- Rendering: the whole tree inside one block card (radius 8, surface, 1 pt border, 12 pt padding, Copy at top right copying the original text including the root line). Hide the root line when it is exactly 'Answer'. SF Mono 13 on exactly 18 pt rows with no extra gap. Connectors drawn as continuous 1 pt lines (SwiftUI Path or Canvas) from the parsed structure, in the secondary colour: each vertical line runs without a gap from its parent down to its last child, through nested blocks; stubs meet the line at the row's vertical middle; with a hidden root, the trunk starts at the middle of the first branch row. Nested code blocks use the window colour inside the card, keep their own Copy, and have exactly 6 pt above and below. Long lines wrap or scroll without breaking connectors (choose one, record it).",
  "- Colours (when 'Colour tree answers' is on): port the label classification and the five palettes from ui-tree-response-style index.ts (classifyLabel, LABEL_KEYWORDS, FALLBACK_CONTEXTS, PRESETS, heading rule: depth 0 or has children) and the semantic tag colouring for [I] [P] [M] [S] [O] [!] in visual code blocks from visual-code.ts. 'Same as Pi' reads preset from ~/.pi/agent/state/ui-tree-response-style/config.json (fall back to semantic). Links underlined in a blue link colour; inline code in a warm code colour. Add a short comment that names the source file and says it is a port.",
  "CHECKS: make test passes with parser tests (root hidden, nested fence attached to its leaf, prose outside, original text preserved, deep nesting, └─ last child closes the line), classifier tests ported from a few cases in ~/.pi/agent/extensions/ui-tree-response-style/index.test.ts, and a connector-geometry test (for a sample tree, the computed vertical segments have no gaps between consecutive rows and run beside the nested block). Render a snapshot of the frame-13 sample tree with colour on and off and compare with docs/design/13-tree-answer-dark.png; zoom in to confirm no gaps. Commit."
].join("\n");

const sD = [
  "STAGE D of D: pop-out windows, quick bar, settings, packaging (stage D). Match docs/design 08, 10, 14, 16, 17.",
  "- Pop-out windows: 'Open in New Window' in the row menu and in the File menu opens that chat in its own window (WindowSession with its own pi). Compact layout without sidebar; title bar shows an 8 pt colour dot before the title (none for no colour) and a pin toggle 'Float on Top' (window level floating). A chat is open in at most one window: opening it again focuses the existing window. Closing a window stops its pi. Open pop-outs (chat id, frame, float state) reopen on the next launch. Minimum 360 x 320.",
  "- Quick bar: the global hotkey (default Option+Space, Carbon RegisterEventHotKey as in 1.0) shows a floating NSPanel near the top centre of the active screen, about 760 x 64, radius 14, matching frame 17. LiteChat mark, input 'Ask anything', chat menu ('New Chat' plus the 5 most recent chats), model menu with provider icon (model list from the last engine start), '+' for attachments, paste and drop for images, send. No 'Open in New Window' button. Return sends: the bar hides, the main window opens (starting its pi if needed) on the chosen chat (new or recent) with the chosen model, and the message is sent there so the answer streams in the main window. The bar hides on Esc, on the hotkey again, and when it loses key focus; an unsent draft stays for next time. The bar owns no pi.",
  "- Settings window (tabs General, Appearance, Shortcut, per frames 10 and 14): system prompt editor showing the default, Reset, Apply; Answer Format (Plain, My Pi style, Custom with editor; caption 'Uses ~/.pi/agent/APPEND_SYSTEM.md'; the missing-file note); Theme, Accent Colour with Use Default, Colour Tree Answers, Colour Preset; Show Quick Bar with modifier and key menus. Resizable, minimum 460 x 360.",
  "- README.md: update for 1.1 (features, settings, quick bar, pop-outs, data location, install). PLAN.md: mark 1.1 status and note differences from the plan.",
  "CHECKS: make test and LITECHAT_LIVE=1 make test pass, including a live test with two WindowSessions answering at the same time on different chats, a test that opening a chat already open in another session is refused or focuses the existing one, and a quick bar hand-off test at the view-model level (draft + target + model reach the main session and are sent). make dmg works. Mount the DMG with hdiutil attach, copy LiteChat.app to a fresh mktemp -d directory, open the copy, confirm in the log that the engine became ready with a model count above 0 and that icons (and any package resources) loaded from inside the copy, quit it with the timeout wrapper, confirm no LiteChat pi child is left, detach the DMG. Report app and DMG sizes. Commit."
].join("\n");

function done(child) {
  return Boolean(child && child.ok && typeof child.output === "string" && child.output.includes("STAGE_STATUS: done"));
}
const keep = "\n\nKeep following the limits, build rules and report format from the first brief.";

const reports = {};
let child = await runs.run("stage-a", { label: "Build window sessions and settings", agent: "worker", model, fast: true, cwd, task: common + sA });
reports.stageA = child.output;
if (!done(child)) return { stoppedAt: "stage-a", reports };

child = await runs.run("stage-b", { label: "Build main window redesign", resume: child.runId, task: sB + keep });
reports.stageB = child.output;
if (!done(child)) return { stoppedAt: "stage-b", reports };

child = await runs.run("stage-c", { label: "Build tree answers", resume: child.runId, task: sC + keep });
reports.stageC = child.output;
if (!done(child)) return { stoppedAt: "stage-c", reports };

child = await runs.run("stage-d", { label: "Build pop-outs, quick bar, DMG", resume: child.runId, task: sD + keep });
reports.stageD = child.output;
if (!done(child)) return { stoppedAt: "stage-d", reports };

const review = await runs.run("review", {
  label: "Review LiteChat 1.1",
  agent: "reviewer",
  model,
  fast: true,
  cwd,
  task: [
    "Review LiteChat 1.1 in /Users/nota/ClaudCode/LiteChat (branch main). Read-only: do not edit, commit or push. Do not touch ~/.pi; never read ~/.pi/agent/auth.json.",
    "Read REQUIREMENTS.md (version 1.1 sections and 'Decided'), DESIGN.md, PLAN.md 'Version 1.1 build', then the Swift sources, Makefile and tests. Compare the UI code with docs/design/*.png.",
    "Find real defects only: a 1.1 requirement or DESIGN.md rule missing or wrong (especially: tree connectors continuous and drawn as lines, hidden Answer root, 18 pt rows and 6 pt around nested blocks, Return sends, sidebar without vertical bars, colour dots, quick bar hand-off, one pi per window and pi stopped on window close, chat open in at most one window, pop-outs restored, answer format via APPEND_SYSTEM.md path without copying text, store migration safe for existing data), a bug a user would hit, a process leak, a data-safety problem, a broken build or packaging step (including package resources inside the .app), or a test that cannot fail.",
    "You may run make test, make app and read-only commands to prove a finding. No rm -rf, no pkill -f.",
    "Ignore style nits and deferred features.",
    "Output a numbered list: severity (high, medium, low), file and line, what is wrong, evidence (command and result, or exact code path), smallest fix. Do not invent findings."
  ].join("\n")
});
reports.review = review.output;

child = await runs.run("fix", {
  label: "Fix proven review findings",
  resume: child.runId,
  task: [
    "A reviewer checked LiteChat 1.1. Its findings follow. Verify each one yourself first. Fix it only if it is a real defect against REQUIREMENTS.md or DESIGN.md or a real bug, with the smallest change. Reject wrong, style-only or deferred findings and say why.",
    "Then run make test, LITECHAT_LIVE=1 make test, make app and make dmg again, repeat the mounted-DMG start check from stage D, and commit.",
    "In the report, list each finding as fixed or rejected with the reason." + keep,
    "",
    "REVIEW FINDINGS:",
    String(review.output || "(the reviewer returned no output)")
  ].join("\n")
});
reports.fix = child.output;
return { stoppedAt: done(child) ? null : "fix", reports };
