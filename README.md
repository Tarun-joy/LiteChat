# LiteChat

A native, tool-free macOS chat app using your local Pi installation. Requires an Apple Silicon Mac running macOS 15 or later.

## Install

Install Node.js and Pi (`npm install -g @earendil-works/pi-coding-agent`), then run `pi` in Terminal and log in to your model provider. LiteChat uses Pi's login; it contains no credentials.

With Xcode installed, use `make app` or `make dmg` in this repository. Open `dist/LiteChat.dmg` and drag LiteChat to Applications. The app is ad hoc signed, not notarized. If macOS blocks the first launch, open System Settings → Privacy & Security and choose **Open Anyway** for LiteChat, then confirm.

## Use LiteChat

- Start a chat, select an authenticated model and thinking level, attach images or text/code files, and send with Return (Shift+Return adds a line). Answers stream with Markdown, code blocks and Pi-style trees. Copy, edit and regenerate messages.
- Search your local history, pin chats, assign colours, and copy a chat's session file path with Copy Link.
- Open a chat in its own window from the row menu or File menu; float it on top with the pin. Pop-outs reopen in their saved locations. Each window runs its own Pi; closing it stops that process.
- Option+Space shows the Quick Bar while LiteChat runs. Choose New Chat or a recent chat, optionally select a model or attach a file, and press Return to send in the main window. Escape or the hotkey hides the bar and preserves the draft. If the main window is busy or has an unsent draft, the quick bar retains its message instead of replacing it.
- LiteChat checks for updates automatically on launch and daily. General settings can disable this; LiteChat → Check for Updates… checks manually. A downloaded update installs on Restart Now or the next quit if you choose Later.
- Settings: General controls system prompt and answer format (My Pi style by default, reading `~/.pi/agent/APPEND_SYSTEM.md`; Plain or Custom also available). Appearance controls theme, accent and tree colours/preset. Shortcut changes Show Quick Bar.

### Browse themes

Open **gear → Theme** in the sidebar or a saved chat. Built-in colours appear first, followed by Pi themes in alphabetical order. Hover for a preview, then click a tile to apply it. Close the menu without clicking to keep your current theme. **Use App Default** clears a chat’s theme and accent overrides.

To find an app theme by name, search in **Settings → Appearance** and click a result.

LiteChat reads local JSON palettes from `~/.pi/agent/themes/` at launch and when you open the gear menu or Appearance settings. It uses Pi’s hex colours and variable references, adjusts low-contrast text, and skips unsupported files. No theme files are bundled or uploaded. The nine built-in options work without Pi themes.

Quitting stops all Pi processes and unregisters the hotkey. Chat files and the SQLite index live in `~/Library/Application Support/LiteChat/`. Existing 1.0 indexes migrate in place. Removing a chat from history leaves its session files intact. Diagnostic logs live in `~/Library/Logs/LiteChat/litechat.log`.

## Publish a release

From clean `main`, with GitHub CLI authenticated and push access, run `make release VERSION=x.y` only when ready to publish. It bumps the short version and increments the build in Info.plist, builds the DMG, commits Info.plist, tags `vX.Y`, pushes main and the tag, and publishes `dist/LiteChat.dmg` as the release asset. This is not part of building or testing.

## Checks

`make test` runs unit tests. Set `LITECHAT_PI_THEME_COUNT` to the expected number of local Pi palettes to check discovery and contrast. `LITECHAT_LIVE=1 make test` also checks real Pi integration. `LITECHAT_SNAPSHOTS=1 swift test --filter SnapshotTests` renders sample views into `dist/snapshots`. `make run` builds and opens the app.
