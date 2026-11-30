import XCTest
@testable import LiteChatCore

final class HistoryStoreTests: XCTestCase {
    func testInsertForkSearchAndDelete() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HistoryStore(url: root.appending(path: "index.sqlite"))
        var chat = HistoryChat(title: "First", sessionPath: "/old.jsonl", provider: "p", modelID: "m", created: Date(timeIntervalSince1970: 100), updated: Date(timeIntervalSince1970: 100))
        try store.save(chat, messageTexts: ["apple", "river"])
        XCTAssertEqual(try store.chats(), [chat])
        XCTAssertEqual(try store.chats(matching: "river"), [chat])
        XCTAssertEqual(try store.chats(matching: "apple river"), [chat])
        XCTAssertTrue(try store.chats(matching: "apple stone").isEmpty)
        chat.sessionPath = "/fork.jsonl"
        chat.updated = Date(timeIntervalSince1970: 200)
        try store.save(chat, messageTexts: ["apple", "stone"])
        XCTAssertEqual(try store.chats(), [chat])
        XCTAssertEqual(try store.chats(matching: "stone"), [chat])
        XCTAssertEqual(try store.chats(matching: "apple stone"), [chat])
        XCTAssertTrue(try store.chats(matching: "apple river").isEmpty)
        XCTAssertTrue(try store.chats(matching: "river").isEmpty)
        try store.delete(chat.id)
        XCTAssertTrue(try store.chats().isEmpty)
        XCTAssertTrue(try store.chats(matching: "apple").isEmpty)
    }
}
