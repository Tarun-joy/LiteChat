# LiteChat

A native, tool-free macOS chat app using your local Pi installation. Requires an Apple Silicon Mac running macOS 15 or later.

## Install

Install Node.js and Pi (`npm install -g @earendil-works/pi-coding-agent`), then run `pi` in Terminal and log in to your model provider. LiteChat uses Pi's login; it contains no credentials.

Download [LiteChat.dmg](https://github.com/Tarun-joy/LiteChat/releases/latest/download/LiteChat.dmg), open it and drag LiteChat to Applications. To build from source with Xcode, run `make app` or `make dmg`. The app is ad hoc signed, not notarized. If macOS blocks the first launch, open System Settings → Privacy & Security and choose **Open Anyway** for LiteChat, then confirm.

## Use LiteChat

- Start a chat, select an authenticated model and thinking level, attach images or text/code files, and send with Return (Shift+Return adds a line). Answers stream with Markdown, code blocks and Pi-style trees. Copy, edit and regenerate messages.
- Search your local history, pin chats, assign colours, and copy a chat's session file path with Copy Link.
- Open a chat in its own window from the row menu or File menu; float it on top with the pin. Pop-outs reopen in their saved locations. Each window runs its own Pi; closing it stops that process.
- Option+Space shows the Quick Bar while LiteChat runs. Choose New Chat or a recent chat, optionally select a model or attach a file, and press Return to send in the main window. Escape or the hotkey hides the bar and preserves the draft. If the main window is busy or has an unsent draft, the quick bar retains its message instead of replacing it.
- LiteChat checks for updates automatically on launch and daily. General settings can disable this; LiteChat → Check for Updates… checks manually. A downloaded update installs on Restart Now or the next quit if you choose Later.
- Settings: General controls system prompt and answer format (My Pi style by default, reading `~/.pi/agent/APPEND_SYSTEM.md`; Plain or Custom also available). Appearance controls theme, accent and tree colours/preset. Shortcut changes Show Quick Bar.

### Choose a background

Open **Gear → Cinematic…** in the sidebar for app defaults or in a chat for that chat only. **Classic** shows a searchable theme list with no animation. **Cinematic** uses the animation’s original colours. **Adaptive** adds a **Theme Overlay** slider: 0% keeps the original colours and 100% applies the full theme tint. **Opacity** controls the visibility of the animation separately.

Switching to Classic keeps your animation settings. Choose **Apply** to save or **Cancel** to discard the preview.

### Frame an animation

Choose **Gear → Cinematic… → Frame…**. Drag the preview to move it, pinch to zoom, or twist to rotate. The sliders provide the same controls without a trackpad.

Drag the timeline to pause on a frame. It covers the entire clip or one minute of generated animation. Choose **Play** to start from that point, or leave playback paused to save a still. **Reset** restores the current framing. **Apply** saves it for this theme, effect, variant and renderer. **Cancel** discards the preview.

### Solar System

Choose **Gear → Cinematic… → Solar System** and select an animation:

- **Orbit Geometry** draws the Sun, Earth, Moon and their geometric trails.
- **Solar Spiral** follows the Sun and eight planets as they trace spirals against a galaxy.
- **Earth Zoom** pulls back from Earth and the Moon to the solar system and a spiral galaxy, then returns.
- **Jupiter Journey** starts at Jupiter and its four Galilean moons. The camera pulls back through the solar system and heliosphere to the galaxy, then returns.

**Native** renders original, stylised scenes in Metal without video. The geography, scale and motion are illustrative. The renderer uses up to 4096 pixels on the long edge and targets 60 fps (24 fps in Low Power Mode or compact previews).

If a local clip is available, switch between **Video** and **Native**. **Apply** saves the renderer for each animation separately. Existing video selections stay on Video. Without a clip, the animation uses Native.

All four native scenes work without movies. To compare them with your own videos, put the files in `~/Library/Application Support/LiteChat/Backgrounds/` before launching LiteChat. The separate developer preview (`make cinema-preview`) uses `~/Library/Application Support/LiteChat Cinema/Backgrounds/` and its own chats and settings. The comparison slots are `orbit.mp4` (Orbit Geometry), `spiral.mp4` (Solar Spiral), `earth.mp4` (Earth Zoom) and `jupiter.mp4` (Jupiter Journey). No video is bundled or fetched by the app.

For **Jupiter Journey**, choose **Native** for a live Metal scene without a video decoder. Choose **Video** for the original portrait clip. Cinema may crop the top and bottom to fit the window. Use **Frame…** to adjust each version separately.

The clips blend into the full chat background. **Cinematic** keeps the source colours against a star field. **Adaptive** tints the scene using the theme and accent. **Contrast** adjusts the scene from 0% to 200%. At 100%, contrast stays unchanged. Speed starts at 50% (normal playback). **Dim behind text** is off by default. Turn it on to soften the chat background without dimming the previews. Playback loops silently and pauses when hidden or inactive. Reduce Motion shows a still.

### Orbit Designer

Choose **Gear → Cinematic… → Solar System → Orbit Geometry**. Select **Original Video** or **Earth–Moon (Native)** directly. Both also appear at the top of **Orbit Designer…**. Opening the designer keeps your current selection. **Cancel** restores the previous look. **Apply** saves the changes.

Choose Earth–Moon, Venus Rose, Jupiter Symphony, Saturn Mandala, Mars Bloom, Neptune Lotus, Binary Stars or Solar Mandala. The [Venus reference](https://x.com/ToughSf/status/1357312956518735872) inspired the five-petal geometry. All patterns are drawn in Metal without downloading media.

Each design remembers its own speed multiplier, radius, trail length and colour palette. Choose a centre for designs with a single central body, except Earth–Moon. Solar Mandala supports two to eight planets. In Adaptive mode, lower **Theme Overlay** to reveal the trail palette. **Reset** restores the current design’s controls. Choose **Back → Frame…** to adjust framing independently.

### Browse themes

Use the sidebar gear for app defaults or the chat gear for a single chat. Hover over a theme or accent colour to preview it in the conversation and composer. Click to save. Press Escape to cancel. **Use App Default** clears a chat’s theme, accent and animation overrides.

Choose **Theme → Search Themes…** to filter by name. Use the arrow keys to preview matches and Return to select one. You can also search in **Settings → Appearance**.

LiteChat reads local JSON palettes from `~/.pi/agent/themes/` at launch and when you open the gear menu or Appearance settings. It uses Pi’s hex colours and variable references, adjusts low-contrast text, and skips unsupported files. No theme files are bundled or uploaded. The nine built-in options work without Pi themes.

Quitting stops all Pi processes and unregisters the hotkey. Chat files and the SQLite index live in `~/Library/Application Support/LiteChat/`. Existing 1.0 indexes migrate in place. Removing a chat from history leaves its session files intact. Diagnostic logs live in `~/Library/Logs/LiteChat/litechat.log`.

## Publish a release

From clean `main`, with GitHub CLI authenticated and push access, run `make release VERSION=x.y` only when ready to publish. It bumps the short version and increments the build in Info.plist, builds the DMG, commits Info.plist, tags `vX.Y`, pushes main and the tag, and publishes `dist/LiteChat.dmg` as the release asset. This is not part of building or testing.

## Checks

`make test` runs unit tests. Set `LITECHAT_PI_THEME_COUNT` to the expected number of local Pi palettes to check discovery and contrast. `LITECHAT_LIVE=1 make test` also checks real Pi integration. `LITECHAT_SNAPSHOTS=1 swift test --filter SnapshotTests` renders sample views into `dist/snapshots`. `make run` builds and opens the app.
