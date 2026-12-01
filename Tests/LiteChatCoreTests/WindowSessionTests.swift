import XCTest
@testable import LiteChatCore

final class WindowSessionTests: XCTestCase {
    @MainActor func testReservationAndPlacementPersistence() throws {
        let registry = WindowRegistry(), chat = UUID(), first = UUID(), second = UUID()
        XCTAssertTrue(registry.claim(chat, by: first))
        XCTAssertFalse(registry.claim(chat, by: second))
        registry.release(chat, by: second)
        XCTAssertEqual(registry.owner(of: chat), first)
        registry.releaseAll(by: first)
        XCTAssertTrue(registry.claim(chat, by: second))
        let suite = "LiteChatWindows.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let placement = PopOutPlacement(chatID: chat, frame: CGRect(x: 40, y: 60, width: 520, height: 640), floating: true)
        PopOutPersistence(defaults: defaults).save([placement])
        XCTAssertEqual(PopOutPersistence(defaults: defaults).load(), [placement])
        PopOutPersistence(defaults: defaults).save([])
        XCTAssertTrue(PopOutPersistence(defaults: defaults).load().isEmpty)
    }

    @MainActor func testLiveConcurrentSessionsAndQuickBarHandOff() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LITECHAT_LIVE"] == "1")
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let suite = "LiteChatWindows.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let settings = ChatSettings(defaults: defaults); settings.answerFormat = .plain
        let store = try HistoryStore(url: root.appending(path: "index.sqlite")), registry = WindowRegistry()
        let configuration = EngineConfiguration(sessionDirectory: root.appending(path: "sessions"))
        let main = WindowSession(configuration: configuration, store: store, defaults: defaults, registry: registry)
        let other = WindowSession(configuration: configuration, store: store, defaults: defaults, registry: registry)
        defer { main.close(); other.close(); defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: root) }
        async let a: Void = main.start(); async let b: Void = other.start(); _ = await (a, b)
        let model = try XCTUnwrap(main.chat.models.first { $0.id == "openai-codex/gpt-5.6-luna" })
        await main.chat.selectModel(model); await other.chat.selectModel(model)
        await main.chat.selectThinking("off"); await other.chat.selectThinking("off")
        main.chat.draft = "Name five fruits."; other.chat.draft = "Name five colours."
        async let first: Void = main.chat.send(); async let second: Void = other.chat.send(); _ = await (first, second)
        XCTAssertTrue(main.chat.isRunning && other.chat.isRunning)
        try await wait { !main.chat.isRunning && !other.chat.isRunning }
        for chat in [main.chat, other.chat] {
            XCTAssertTrue(chat.messages.contains { $0.role == .assistant && !$0.text.isEmpty })
            XCTAssertFalse(chat.messages.contains { $0.role == .error })
        }
        let target = try XCTUnwrap(other.chat.currentChat), original = try XCTUnwrap(main.chat.currentChat)
        XCTAssertNotEqual(target.id, original.id)
        await main.chat.openChat(target)
        XCTAssertEqual(main.chat.currentChat?.id, original.id)
        XCTAssertNotNil(main.chat.notice)
        other.close(); main.chat.notice = nil
        let input = QuickBarDraft(); input.text = "Name one animal."; input.targetID = target.id; input.modelID = model.id
        let file = root.appending(path: "note.txt"); try Data("Example note".utf8).write(to: file)
        input.attachments = [try .file(file)]
        let sent = await main.chat.handOff(input.request)
        XCTAssertTrue(sent); XCTAssertEqual(main.chat.currentChat?.id, target.id)
        XCTAssertEqual(main.chat.selectedModel?.id, model.id)
        try await wait { !main.chat.isRunning }
        XCTAssertTrue(main.chat.messages.contains { $0.role == .user && $0.text.contains("Name one animal.") && $0.text.contains("Example note") })
        XCTAssertTrue(main.chat.messages.last?.role == .assistant)
        XCTAssertTrue(main.chat.attachments.isEmpty)
    }
    @MainActor private func wait(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(30)
        while !condition() { guard ContinuousClock.now < deadline else { throw EngineError.timedOut }; try await Task.sleep(for: .milliseconds(10)) }
    }
}
