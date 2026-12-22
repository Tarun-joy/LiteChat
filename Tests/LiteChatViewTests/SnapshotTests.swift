import AppKit
import SwiftUI
import XCTest
@testable import LiteChatCore
@testable import LiteChat

final class SnapshotTests: XCTestCase {
    @MainActor func testSnapshots() throws {
        guard ProcessInfo.processInfo.environment["LITECHAT_SNAPSHOTS"] == "1" else { throw XCTSkip("Set LITECHAT_SNAPSHOTS=1 to render design checks") }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let directory = root.appending(path: "dist/snapshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let icons = root.appending(path: "Resources/Icons")
        func model(_ provider: String, _ id: String, _ name: String) throws -> ChatModel {
            try XCTUnwrap(ChatModel(.object(["provider": .string(provider), "id": .string(id), "name": .string(name), "reasoning": .bool(true)])))
        }
        let luna = try model("openai-codex", "luna", "GPT-5.6 Luna")
        let models = [luna, try model("anthropic", "sonnet", "Sonnet"), try model("openrouter", "deepseek", "DeepSeek V3")]
        let titles = ["Swift concurrency question", "Trip packing list", "HEIF to JPG conversion", "Regex for dates", "SQLite FTS5 ranking", "Swift package layout", "Time zones in Calendar", "Batch resize images", "Markdown tables", "Swift date formatting", "Compare two folders", "CSV column names", "Keyboard shortcuts", "Sort files by date"]
        let rows = titles.enumerated().map { index, title in HistoryChat(title: title, sessionPath: "/example", provider: luna.provider, modelID: luna.modelID, pinned: index < 2, colour: index == 2 ? .yellow : nil) }
        let messages = [ChatMessage(role: .user, text: titles[2]), ChatMessage(role: .assistant, text: """
            # Convert a photo without losing the original

            On a Mac, you can make a JPEG copy without installing anything.

            - **Open** the HEIF image in Preview.
            - **Export** a copy from the File menu and choose JPEG.
            - **Save** it beside the original with a .jpg extension.

            For a repeatable conversion, use sips in Terminal. The output path keeps the source untouched.

            ```sh
            sips -s format jpeg harbour.heic --out harbour.jpg
            ```
            """), ChatMessage(role: .user, text: "Can I convert a whole folder the same way?")]
        let attachments = [try ChatAttachment.image(name: "harbour.heic", data: Data(), mimeType: "image/png"), ChatAttachment(name: "notes.txt", text: "Example notes", image: nil)]
        let narrowMessages = [ChatMessage(role: .user, text: "Answer Format"), ChatMessage(role: .assistant, text: "## My Pi style\n\nUses ~/.pi/agent/APPEND_SYSTEM.md\n\nChanges apply when no answer is running.")]
        let suite = "LiteChatSidebarSnapshot.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite)); defer { defaults.removePersistentDomain(forName: suite) }
        let settings = ChatSettings(defaults: defaults)
        let previewTheme = PiThemes.shared.palettes.keys.sorted { $0.name < $1.name }.first ?? .forest
        settings.theme = previewTheme
        try render(ThemeBrowser(settings: settings, expanded: true, choose: { _ in }).frame(width: 320),
                   to: directory.appending(path: "theme-browser.png"), scheme: .dark)
        let singleLeaf = [ChatMessage(role: .user, text: "How are you?"), ChatMessage(role: .assistant, text: "Answer\n└─ I'm doing **well**, thanks.")]
        for theme in [ChatTheme.dark, .light, .midnight, .forest, .sand] {
            let scheme: ColorScheme = theme.fixedDark == true ? .dark : .light
            let suffix = theme.rawValue.lowercased()
            settings.theme = theme
            for (name, content, width, height) in [("empty", [ChatMessage](), 1200.0, 800.0), ("conversation", messages, 1200, 800), ("narrow", narrowMessages, 640, 720), ("single-leaf", singleLeaf, 1000, 600)] {
                let title = content.isEmpty ? nil : content.first?.text
                let layout = MainChatLayout(title: title, copyLink: content.isEmpty ? nil : {}, rename: { _ in }) {
                    HistorySidebar(settings: settings, sections: HistorySections(chats: name == "single-leaf" ? Array(rows.prefix(3)) : rows), selectedID: content.isEmpty ? nil : rows[2].id, search: .constant(""), canChange: true, newChat: {}, openChat: { _ in }, pin: { _ in }, colour: { _, _ in }, delete: { _ in })
                } conversation: {
                    ConversationView(messages: content, running: false, streaming: "", canChange: true, greeting: "Good evening", startupError: nil, starting: false, edit: { _, _ in }, regenerate: {}) {
                        ComposerView(draft: .constant(""), attachments: name == "conversation" ? attachments : [], model: luna, models: models, thinking: "high", thinkingLevels: ["off", "low", "medium", "high"], running: false, stopping: false, canSend: name == "conversation", canChange: true, icons: icons, send: {}, stop: {}, attachFile: { _ in }, addImage: { _ in }, removeAttachment: { _ in }, selectModel: { _ in }, selectThinking: { _ in })
                    }
                }
                try render(layout.environment(\.liteChatLogoDirectory, root.appending(path: "Resources/Logo")).environment(\.showMessageActions, true).environment(\.chatTheme, theme).environment(\.showTitleActions, true).environment(\.colorScheme, scheme).frame(width: width, height: height), to: directory.appending(path: "\(name)-\(suffix).png"), scheme: scheme)
            }
            if theme != .dark && theme != .light { continue }
            let sidebar = HistorySidebar(settings: settings, sections: HistorySections(chats: Array(rows.prefix(5))), selectedID: rows[2].id, search: .constant(""), canChange: true, newChat: {}, openChat: { _ in }, pin: { _ in }, colour: { _, _ in }, delete: { _ in })
            try render(sidebar.environment(\.colorScheme, scheme).frame(width: 260, height: 500), to: directory.appending(path: "sidebar-\(suffix).png"), scheme: scheme)
            try render(ModelPicker(models: models, selected: luna, search: .constant(""), icons: icons, select: { _ in }).environment(\.colorScheme, scheme).frame(width: 244, height: 212), to: directory.appending(path: "models-\(suffix).png"))
            for (name, count, running) in [("0", 0, false), ("1", 1, false), ("3", 3, false), ("12", 12, false), ("streaming", 0, true)] {
                let text = (0..<count).map { "Line \($0 + 1) of the draft" }.joined(separator: "\n")
                let composer = ComposerView(draft: .constant(text), attachments: [], model: luna, models: models, thinking: "high", thinkingLevels: ["off", "high"], running: running, stopping: false, canSend: count > 0 && !running, canChange: !running, icons: icons, send: {}, stop: {}, attachFile: { _ in }, addImage: { _ in }, removeAttachment: { _ in }, selectModel: { _ in }, selectThinking: { _ in })
                try render(composer.chatAppearance().environment(\.colorScheme, scheme).frame(width: 520), to: directory.appending(path: "composer-\(name)-\(suffix).png"))
            }
        }
    }

    @MainActor func testScrollToLatestSnapshot() throws {
        guard ProcessInfo.processInfo.environment["LITECHAT_SNAPSHOTS"] == "1" else { throw XCTSkip("Set LITECHAT_SNAPSHOTS=1") }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let directory = root.appending(path: "dist/snapshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let model = try XCTUnwrap(ChatModel(.object(["provider": .string("openai-codex"), "id": .string("luna"), "name": .string("GPT-5.6 Luna")])))
        let messages = (1...12).flatMap { step in
            [ChatMessage(role: .user, text: "How do I organise the photos from day \(step)?"),
             ChatMessage(role: .assistant, text: "Create a dated folder for day \(step), keep the original images, and export smaller copies for sharing. Check the exported files before moving on.")]
        }
        func conversation(streaming: String) -> some View {
            PopOutLayout {
                ConversationView(messages: messages, running: true, streaming: streaming, canChange: false, greeting: "Good evening", startupError: nil, starting: false, edit: { _, _ in }, regenerate: {}) {
                    ComposerView(draft: .constant(""), attachments: [], model: model, models: [model], thinking: "high", thinkingLevels: ["off", "high"], running: true, stopping: false, canSend: false, canChange: false, icons: root.appending(path: "Resources/Icons"), send: {}, stop: {}, attachFile: { _ in }, addImage: { _ in }, removeAttachment: { _ in }, selectModel: { _ in }, selectThinking: { _ in })
                }
            }.environment(\.colorScheme, .dark).frame(width: 520, height: 640)
        }
        try render(conversation(streaming: "Keep the originals."), to: directory.appending(path: "scroll-to-latest-dark.png"), scheme: .dark) { host in
            @MainActor func transcript(in view: NSView) -> NSScrollView? {
                if let scroll = view as? NSScrollView, let document = scroll.documentView,
                   document.bounds.height > scroll.contentSize.height + 40 { return scroll }
                return view.subviews.lazy.compactMap { transcript(in: $0) }.first
            }
            let scroll = try XCTUnwrap(transcript(in: host))
            @MainActor func distanceFromBottom() throws -> CGFloat {
                let document = try XCTUnwrap(scroll.documentView)
                let visible = scroll.documentVisibleRect
                return document.isFlipped ? document.bounds.maxY - visible.maxY : visible.minY - document.bounds.minY
            }
            XCTAssertLessThanOrEqual(try distanceFromBottom(), 40)
            let expanding = "Keep the originals. " + String(repeating: "Export a JPEG copy for sharing. ", count: 10)
            host.rootView = conversation(streaming: expanding)
            RunLoop.main.run(until: Date().addingTimeInterval(0.25))
            XCTAssertLessThanOrEqual(try distanceFromBottom(), 40, "Streaming should follow at the bottom")
            // Scrolling up is checked in the running app through accessibility: an offscreen
            // hosting window does not keep programmatic or synthetic scrolls reliably.
        }
    }

    @MainActor func testToolsSnapshots() throws {
        guard ProcessInfo.processInfo.environment["LITECHAT_SNAPSHOTS"] == "1" else { throw XCTSkip("Set LITECHAT_SNAPSHOTS=1") }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let directory = root.appending(path: "dist/snapshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let model = try XCTUnwrap(ChatModel(.object(["provider": .string("openai-codex"), "id": .string("luna"), "name": .string("GPT-5.6 Luna")])) )
        for enabled in [false, true] {
            let tools = ChatTools(enabled: enabled)
            let suffix = enabled ? "on" : "off"
            // The native menu is inspected interactively; offscreen hosts capture only its closed button.
            let composer = ComposerView(draft: .constant(""), attachments: [], model: model, models: [model], thinking: "off", thinkingLevels: ["off"], running: false, stopping: false, canSend: false, canChange: true, icons: root.appending(path: "Resources/Icons"), send: {}, stop: {}, attachFile: { _ in }, addImage: { _ in }, removeAttachment: { _ in }, selectModel: { _ in }, selectThinking: { _ in }, tools: tools)
            try render(composer.chatAppearance().environment(\.colorScheme, .dark).frame(width: 520), to: directory.appending(path: "tools-composer-\(suffix).png"), scheme: .dark)
        }
    }

    @MainActor func testTreeSnapshots() throws {
        guard ProcessInfo.processInfo.environment["LITECHAT_SNAPSHOTS"] == "1" else { throw XCTSkip("Set LITECHAT_SNAPSHOTS=1 to render design checks") }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let directory = root.appending(path: "dist/snapshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let model = try XCTUnwrap(ChatModel(.object(["provider": .string("openai-codex"), "id": .string("luna"), "name": .string("GPT-5.6 Luna"), "reasoning": .bool(true)])))
        let messages = [ChatMessage(role: .user, text: "Answer Format"), ChatMessage(role: .assistant, text: """
            Answer
            ├─ Status
            │  └─ My Pi style
            ├─ Steps
            │  └─ Uses ~/.pi/agent/APPEND_SYSTEM.md
            │     ```txt
            │     [I] input  → [P] process → [M] model
            │                               ↓
            │     [!] risk   ← [O] output  ← [S] store
            │     ```
            └─ Caveats
               └─ Changes apply when no answer is running.
            """)]
        for enabled in [true, false] {
            let layout = MainChatLayout(title: "Answer Format", copyLink: {}) {
                EmptyView()
            } conversation: {
                ConversationView(messages: messages, running: false, streaming: "", canChange: true, greeting: "Good evening", startupError: nil, starting: false, edit: { _, _ in }, regenerate: {}) {
                    ComposerView(draft: .constant(""), attachments: [], model: model, models: [model], thinking: "high", thinkingLevels: ["off", "low", "medium", "high"], running: false, stopping: false, canSend: true, canChange: true, icons: root.appending(path: "Resources/Icons"), send: {}, stop: {}, attachFile: { _ in }, addImage: { _ in }, removeAttachment: { _ in }, selectModel: { _ in }, selectThinking: { _ in })
                }
            }
            let name = enabled ? "tree-colour-on.png" : "tree-colour-off.png"
            try render(layout.environment(\.treeAnswerStyle, TreeAnswerStyle(colourEnabled: enabled, preset: .semantic))
                .environment(\.colorScheme, .dark).frame(width: 720, height: 720), to: directory.appending(path: name))
        }
    }

    @MainActor func testNativeThemeMenuSnapshot() throws {
        guard ProcessInfo.processInfo.environment["LITECHAT_MENU_SNAPSHOT"] == "1" else {
            throw XCTSkip("Set LITECHAT_MENU_SNAPSHOT=1 to display and capture the native theme menu")
        }
        _ = NSApplication.shared
        let suite = "LiteChatThemeSnapshot.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = ChatSettings(defaults: defaults)
        let owner = AppearanceMenuButton(settings: settings, dark: true).makeCoordinator()
        let root = owner.menu()
        let menu = try XCTUnwrap(root.item(withTitle: "Theme")?.submenu)
        root.item(withTitle: "Theme")?.submenu = nil
        let preview = try XCTUnwrap(menu.items.last?.view)
        let directory = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "dist/snapshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        final class Capture: NSObject {
            let body: () -> Void
            init(_ body: @escaping () -> Void) { self.body = body }
            @objc func fire(_ timer: Timer) { body() }
        }
        let capture = Capture {
            defer { menu.cancelTracking() }
            guard let view = preview.window?.contentView,
                  let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
                XCTFail("Theme menu did not present its preview"); return
            }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            do {
                let image = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                try image.write(to: directory.appending(path: "native-themes.png"))
            } catch { XCTFail("Failed to capture theme menu: \(error)") }
        }
        let timer = Timer(timeInterval: 0.35, target: capture, selector: #selector(Capture.fire(_:)), userInfo: nil, repeats: false)
        RunLoop.main.add(timer, forMode: .eventTracking)
        defer { timer.invalidate() }
        let screen = try XCTUnwrap(NSScreen.main).visibleFrame
        withExtendedLifetime(owner) {
            _ = menu.popUp(positioning: nil, at: NSPoint(x: screen.midX, y: screen.midY), in: nil)
        }
    }

    @MainActor func testWindowSnapshots() throws {
        guard ProcessInfo.processInfo.environment["LITECHAT_SNAPSHOTS"] == "1" else { throw XCTSkip("Set LITECHAT_SNAPSHOTS=1") }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let directory = root.appending(path: "dist/snapshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let icons = root.appending(path: "Resources/Icons")
        let model = try XCTUnwrap(ChatModel(.object(["provider": .string("openai-codex"), "id": .string("luna"), "name": .string("GPT-5.6 Luna"), "reasoning": .bool(true)])))
        let row = HistoryChat(title: "HEIF to JPG conversion", sessionPath: "/example", provider: model.provider, modelID: model.modelID, colour: .yellow)
        let draft = QuickBarDraft(); draft.models = [model]; draft.modelID = model.id; draft.recents = [row]
        for scheme in [ColorScheme.dark, .light] {
            try render(QuickBarView(draft: draft, icons: icons, send: {}, pickFiles: {}).environment(\.liteChatLogoDirectory, root.appending(path: "Resources/Logo")).environment(\.colorScheme, scheme).frame(width: 760), to: directory.appending(path: "quick-\(scheme == .dark ? "dark" : "light").png"))
        }
        let messages = [ChatMessage(role: .user, text: row.title), ChatMessage(role: .assistant, text: "## Convert a photo without losing the original\n\nOpen the HEIF image in Preview. Choose File → Export and select JPEG to save a copy beside the original.\n\n```sh\nsips -s format jpeg harbour.heic --out harbour.jpg\n```" )]
        for (width, height) in [(520.0, 640.0), (380.0, 420.0)] {
            let view = PopOutLayout {
                ConversationView(messages: messages, running: false, streaming: "", canChange: true, greeting: "Good evening", startupError: nil, starting: false, edit: { _, _ in }, regenerate: {}) {
                    ComposerView(draft: .constant(""), attachments: [], model: model, models: [model], thinking: "high", thinkingLevels: ["off", "high"], running: false, stopping: false, canSend: true, canChange: true, icons: icons, send: {}, stop: {}, attachFile: { _ in }, addImage: { _ in }, removeAttachment: { _ in }, selectModel: { _ in }, selectThinking: { _ in })
                }
            }.environment(\.colorScheme, .dark).frame(width: width, height: height)
            try render(view, to: directory.appending(path: "popout-\(Int(width)).png"))
        }
        let suite = "LiteChatSnapshotSettings.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite)); defer { defaults.removePersistentDomain(forName: suite) }
        let settings = ChatSettings(defaults: defaults); settings.theme = .dark
        let header = HStack {
            PopOutTitle(row: row, editing: .constant(false), rename: { _ in })
            Spacer()
            HeaderCopyLink(action: {})
            AppearanceMenuButton(settings: settings, dark: true, chat: row).frame(width: 24, height: 24)
            Button("Float on Top", systemImage: "pin", action: {}).labelStyle(.iconOnly).buttonStyle(.plain)
        }.padding(12).environment(\.showTitleActions, true).chatAppearance().environment(\.colorScheme, .dark).frame(width: 520)
        try render(header, to: directory.appending(path: "popout-header.png"), scheme: .dark)
        let mainHeader = HStack {
            Image(systemName: "sidebar.left")
            InlineChatTitle(title: row.title, editing: .constant(false), rename: { _ in }).font(.system(size: 13, weight: .semibold))
            Spacer()
            HeaderCopyLink(action: {})
            AppearanceMenuButton(settings: settings, dark: true, chat: row).frame(width: 24, height: 24)
        }.padding(12).environment(\.showTitleActions, true).chatAppearance().environment(\.colorScheme, .dark).frame(width: 720)
        try render(mainHeader, to: directory.appending(path: "main-header.png"), scheme: .dark)
        // Native tab chrome cannot be rendered by ImageRenderer; render the actual tab contents.
        try render(GeneralSettings(settings: settings, models: [model], icons: icons).environment(\.colorScheme, .dark).frame(width: 520, height: 372), to: directory.appending(path: "settings-0.png"))
        try render(AppearanceSettings(settings: settings).environment(\.colorScheme, .dark).frame(width: 520, height: 372), to: directory.appending(path: "settings-1.png"))
        for dark in [true, false] {
            let menu = AppearanceMenuButton(settings: settings, dark: dark, openSettings: {}).makeCoordinator().menu()
            let items = menu.items.flatMap { $0.submenu?.items.first?.submenu?.items ?? [] }
            let tiles = VStack(alignment: .leading, spacing: 4) {
                ForEach(items, id: \.title) { item in
                    HStack {
                        if let image = item.image { Image(nsImage: image).renderingMode(.original) }
                        Text(item.title)
                    }
                }
            }.padding(12).background(dark ? Color.black : Color.white)
                .foregroundStyle(dark ? Color.white : Color.black)
            try render(tiles, to: directory.appending(path: "appearance-tiles-\(dark ? "dark" : "light").png"), scheme: dark ? .dark : .light)
        }
        try render(ShortcutSettings(settings: settings, hotKeyError: nil).environment(\.colorScheme, .dark).frame(width: 520, height: 372), to: directory.appending(path: "settings-2.png"))
    }

    @MainActor private func render<V: View>(_ view: V, to url: URL, scheme: ColorScheme? = nil, afterLayout: ((NSHostingView<V>) throws -> Void)? = nil) throws {
        // ImageRenderer omits AppKit-backed controls and native scroll views on macOS.
        // Measure with it, then capture the same SwiftUI view in an offscreen host.
        let renderer = ImageRenderer(content: view)
        let image = try XCTUnwrap(renderer.cgImage)
        let size = NSSize(width: image.width, height: image.height)
        let hosting = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        if let scheme { window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua) }
        window.contentView = hosting
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.12))
        hosting.layoutSubtreeIfNeeded()
        if let afterLayout {
            try afterLayout(hosting)
            RunLoop.main.run(until: Date().addingTimeInterval(0.35))
            hosting.layoutSubtreeIfNeeded()
        }
        let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: url)
        window.contentView = nil
    }
}
