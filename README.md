# LiteChat

A native, tool-free macOS chat app using your local Pi installation. Requires an Apple Silicon Mac running macOS 15 or later.

## Prerequisites on each Mac

Install Node.js and Pi (`npm install -g @earendil-works/pi-coding-agent`), then run `pi` in Terminal and log in to your model provider. LiteChat uses Pi's login; it contains no credentials.

## Build and install

With Xcode installed, run `make test`, `make app` or `make dmg` in this repository. `make run` builds and opens the app. The optional live integration test runs with `LITECHAT_LIVE=1 make test`.

Open `dist/LiteChat.dmg` and drag LiteChat to Applications. The app is ad hoc signed, not notarized. If macOS blocks the first launch, open System Settings → Privacy & Security and choose **Open Anyway** for LiteChat, then confirm. This is a one-time step for that installation.

Open LiteChat from the Dock. Option+Space shows the chat window while the app runs; change it in Settings. Closing the window stops Pi; quitting LiteChat also unregisters the hotkey.

Chat files and the SQLite index live in `~/Library/Application Support/LiteChat/`. Removing a chat from history leaves its session files intact. Diagnostic logs live in `~/Library/Logs/LiteChat/litechat.log`.
