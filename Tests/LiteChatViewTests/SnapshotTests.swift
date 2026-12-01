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
        for scheme in [ColorScheme.dark, .light] {
            let suffix = scheme == .dark ? "dark" : "light"
            for (name, content, width, height) in [("empty", [ChatMessage](), 1200.0, 800.0), ("conversation", messages, 1200, 800), ("narrow", narrowMessages, 640, 720)] {
                let title = content.isEmpty ? nil : name == "narrow" ? "Answer Format" : titles[2]
                let layout = MainChatLayout(title: title, copyLink: content.isEmpty ? nil : {}) { toggle in
                    HistorySidebar(sections: HistorySections(chats: rows), selectedID: content.isEmpty ? nil : rows[2].id, search: .constant(""), canChange: true, newChat: {}, openChat: { _ in }, pin: { _ in }, colour: { _, _ in }, delete: { _ in }, toggleSidebar: toggle)
                } conversation: {
                    ConversationView(messages: content, running: false, streaming: "", canChange: true, greeting: "Good evening", startupError: nil, starting: false, edit: { _, _ in }, regenerate: {}) {
                        ComposerView(draft: .constant(""), attachments: name == "conversation" ? attachments : [], model: luna, models: models, thinking: "high", thinkingLevels: ["off", "low", "medium", "high"], running: false, stopping: false, canSend: true, canChange: true, icons: icons, send: {}, stop: {}, attachFile: { _ in }, addImage: { _ in }, removeAttachment: { _ in }, selectModel: { _ in }, selectThinking: { _ in })
                    }
                }
                try render(layout.environment(\.colorScheme, scheme).frame(width: width, height: height), to: directory.appending(path: "\(name)-\(suffix).png"))
            }
            try render(ModelPicker(models: models, selected: luna, search: .constant(""), icons: icons, select: { _ in }).environment(\.colorScheme, scheme).frame(width: 244, height: 212), to: directory.appending(path: "models-\(suffix).png"))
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
            let layout = MainChatLayout(title: "Answer Format", copyLink: {}) { _ in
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

    @MainActor private func render<V: View>(_ view: V, to url: URL) throws {
        // ImageRenderer omits AppKit-backed controls and native scroll views on macOS.
        // Measure with it, then capture the same SwiftUI view in an offscreen host.
        let renderer = ImageRenderer(content: view)
        let image = try XCTUnwrap(renderer.cgImage)
        let size = NSSize(width: image.width, height: image.height)
        let hosting = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = hosting
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.12))
        hosting.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: url)
        window.contentView = nil
    }
}
