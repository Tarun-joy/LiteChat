import XCTest
import SQLite3
@testable import LiteChatCore

final class HistoryStoreTests: XCTestCase {
    func testMigratesVersionOneIndexInPlace() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appending(path: "index.sqlite")
        let id = UUID()
        func createLegacyIndex() throws {
            var db: OpaquePointer?
            XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
            defer { sqlite3_close(db) }
            let sql = """
                CREATE TABLE chats (id TEXT PRIMARY KEY, title TEXT NOT NULL, path TEXT NOT NULL, provider TEXT NOT NULL, model TEXT NOT NULL, created REAL NOT NULL, updated REAL NOT NULL);
                CREATE VIRTUAL TABLE search USING fts5(chat_id UNINDEXED, body);
                INSERT INTO chats VALUES ('\(id.uuidString)', 'Original', '/saved.jsonl', 'p', 'm', 100, 200);
                INSERT INTO search VALUES ('\(id.uuidString)', 'Original');
                INSERT INTO search VALUES ('\(id.uuidString)', 'apple river');
                """
            XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK)
        }
        try createLegacyIndex()
        let original = HistoryChat(id: id, title: "Original", sessionPath: "/saved.jsonl", provider: "p", modelID: "m", created: Date(timeIntervalSince1970: 100), updated: Date(timeIntervalSince1970: 200))
        do {
            let migrated = try HistoryStore(url: url)
            XCTAssertEqual(try migrated.chats(), [original])
            XCTAssertEqual(try migrated.chats(matching: "river"), [original])
            try migrated.setPinned(id, pinned: true)
            try migrated.setColour(id, colour: .purple)
        }
        let reopened = try HistoryStore(url: url)
        var tagged = original
        tagged.pinned = true; tagged.colour = .purple
        XCTAssertEqual(try reopened.pinnedChats(), [tagged])
        XCTAssertEqual(try reopened.chats(matching: "river"), [tagged])
        XCTAssertTrue(try reopened.recentChats().isEmpty)
        try reopened.setPinned(id, pinned: false)
        try reopened.setColour(id, colour: nil)
        XCTAssertEqual(try reopened.recentChats(), [original])
    }

    func testMigratesVersionThreeToolsAndPersistsAcrossFork() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appending(path: "index.sqlite")
        let id = UUID()
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, """
            CREATE TABLE chats (id TEXT PRIMARY KEY, title TEXT NOT NULL, path TEXT NOT NULL, provider TEXT NOT NULL, model TEXT NOT NULL, created REAL NOT NULL, updated REAL NOT NULL, pinned INTEGER NOT NULL DEFAULT 0, colour TEXT, renamed INTEGER NOT NULL DEFAULT 0);
            INSERT INTO chats VALUES ('\(id.uuidString)', 'Manual title', '/saved', 'p', 'm', 100, 200, 1, 'green', 1);
            PRAGMA user_version=3;
            """, nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)
        let store = try HistoryStore(url: url)
        var row = try XCTUnwrap(store.chat(id))
        XCTAssertEqual(row.tools, .init())
        try store.setTools(id, tools: .init(enabled: true, permission: .readWrite))
        row.sessionPath = "/fork"
        try store.save(row, messageTexts: ["body"])
        let reopened = try HistoryStore(url: url)
        XCTAssertEqual(try reopened.chat(id)?.tools, .init(enabled: true, permission: .readWrite))
        XCTAssertEqual(try reopened.chat(id)?.sessionPath, "/fork")
        XCTAssertEqual(try reopened.chat(id)?.title, "Manual title")
        try reopened.setTools(id, tools: .init(enabled: false, permission: .readWrite))
        XCTAssertEqual(try store.chat(id)?.tools, .init(enabled: false, permission: .readWrite))
        let new = HistoryChat(title: "New", sessionPath: "/new", provider: "p", modelID: "m", tools: .init(enabled: true))
        try store.save(new, messageTexts: ["new"])
        XCTAssertEqual(try reopened.chat(new.id)?.tools, .init(enabled: true))
    }

    func testMigratesVersionFourChatPreferencesAndPersistsAcrossFork() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appending(path: "index.sqlite")
        let id = UUID()
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, """
            CREATE TABLE chats (id TEXT PRIMARY KEY, title TEXT NOT NULL, path TEXT NOT NULL, provider TEXT NOT NULL, model TEXT NOT NULL, created REAL NOT NULL, updated REAL NOT NULL, pinned INTEGER NOT NULL DEFAULT 0, colour TEXT, renamed INTEGER NOT NULL DEFAULT 0, tools INTEGER NOT NULL DEFAULT 0, tool_permission TEXT NOT NULL DEFAULT 'readOnly');
            INSERT INTO chats VALUES ('\(id.uuidString)', 'Manual title', '/saved', 'p', 'm', 100, 200, 1, 'green', 1, 1, 'readWrite');
            PRAGMA user_version=4;
            """, nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)
        let store = try HistoryStore(url: url)
        var row = try XCTUnwrap(store.chat(id))
        XCTAssertNil(row.theme); XCTAssertNil(row.accent); XCTAssertNil(row.answerFormat)
        XCTAssertNil(row.cinema)
        var cinema = Cinema(.flow)
        cinema.variant = .third
        cinema.adaptive = false
        cinema.opacity = 0.55
        cinema[framing: .forest].zoom = 2.1
        cinema[framing: .forest].position = 0.74
        cinema[framing: .forest].paused = true
        try store.setAppearance(id, theme: .forest, accent: "123456", cinema: cinema)
        try store.setAnswerFormat(id, format: .custom)
        row.sessionPath = "/fork"
        try store.save(row, messageTexts: ["body"])
        let reopened = try HistoryStore(url: url)
        let saved = try XCTUnwrap(reopened.chat(id))
        XCTAssertEqual(saved.cinema, cinema)
        XCTAssertEqual(saved.theme, .forest)
        XCTAssertEqual(saved.accent, "123456")
        XCTAssertEqual(saved.answerFormat, .custom)
        XCTAssertEqual(saved.sessionPath, "/fork")
        XCTAssertEqual(saved.tools, .init(enabled: true, permission: .readWrite))
        try reopened.setAppearance(id, theme: nil, accent: nil)
        XCTAssertNil(try store.chat(id)?.cinema)
        XCTAssertNil(try store.chat(id)?.theme)
        XCTAssertNil(try store.chat(id)?.accent)
        XCTAssertEqual(try store.chat(id)?.answerFormat, .custom)
        let new = HistoryChat(title: "New", sessionPath: "/new", provider: "p", modelID: "m", created: Date(timeIntervalSince1970: 100), updated: Date(timeIntervalSince1970: 200), theme: .rose, accent: "007AFF", answerFormat: .plain)
        try store.save(new, messageTexts: ["new"])
        XCTAssertEqual(try reopened.chat(new.id), new)
        let imported = try XCTUnwrap(ChatTheme(rawValue: "pi:Forest"))
        try store.setAppearance(new.id, theme: imported, accent: nil)
        XCTAssertEqual(try reopened.chat(new.id)?.theme, imported)
        XCTAssertNotEqual(imported, .forest)
    }

    func testRenameProtectsTitleFromStaleEngineSnapshots() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appending(path: "index.sqlite")
        let store = try HistoryStore(url: url)
        var row = HistoryChat(title: "First message", sessionPath: "/original", provider: "p", modelID: "m")
        try store.save(row, messageTexts: ["First message"])
        XCTAssertThrowsError(try store.rename(row.id, title: " \n "))
        XCTAssertThrowsError(try store.rename(UUID(), title: "Missing"))
        try store.rename(row.id, title: "  My title  ")
        XCTAssertEqual(try store.chat(row.id)?.title, "My title")
        row.title = "Edited first message"; row.sessionPath = "/fork"
        try store.save(row, messageTexts: [row.title])
        let reopened = try HistoryStore(url: url)
        XCTAssertEqual(try reopened.fiveMostRecentChats().first?.title, "My title")
        XCTAssertEqual(try reopened.chats(matching: "Edited").first?.sessionPath, "/fork")
        try reopened.rename(row.id, title: "Another title")
        XCTAssertEqual(try reopened.chat(row.id)?.title, "Another title")
    }

    func testMigratesVersionTwoWithoutLockingAutomaticTitles() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appending(path: "index.sqlite")
        let id = UUID()
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, """
            CREATE TABLE chats (id TEXT PRIMARY KEY, title TEXT NOT NULL, path TEXT NOT NULL, provider TEXT NOT NULL, model TEXT NOT NULL, created REAL NOT NULL, updated REAL NOT NULL, pinned INTEGER NOT NULL DEFAULT 0, colour TEXT);
            INSERT INTO chats VALUES ('\(id.uuidString)', 'Original', '/saved', 'p', 'm', 100, 200, 1, 'green');
            PRAGMA user_version=2;
            """, nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)
        let store = try HistoryStore(url: url)
        var row = try XCTUnwrap(store.chat(id))
        XCTAssertEqual(row.title, "Original")
        XCTAssertTrue(row.pinned); XCTAssertEqual(row.colour, .green)
        row.title = "Automatic update"
        try store.save(row, messageTexts: [])
        XCTAssertEqual(try store.chat(id)?.title, row.title)
        try store.rename(id, title: "Manual")
        try store.save(row, messageTexts: [])
        XCTAssertEqual(try store.chat(id)?.title, "Manual")
    }

    func testPinnedRecentsAndMostRecentOrdering() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HistoryStore(url: root.appending(path: "index.sqlite"))
        let rows = try (0..<7).map { index in
            let chat = HistoryChat(title: "Chat \(index)", sessionPath: "/\(index).jsonl", provider: "p", modelID: "m", updated: Date(timeIntervalSince1970: Double(index)))
            try store.save(chat, messageTexts: [index.isMultiple(of: 2) ? "even" : "odd"])
            return chat
        }
        try store.setPinned(rows[6].id, pinned: true)
        try store.setPinned(rows[1].id, pinned: true)
        for colour in ChatColour.allCases {
            try store.setColour(rows[6].id, colour: colour)
            XCTAssertEqual(try store.chat(rows[6].id)?.colour, colour)
        }
        XCTAssertEqual(try store.pinnedChats().map(\.id), [rows[6].id, rows[1].id])
        XCTAssertEqual(try store.pinnedChats(matching: "odd").map(\.id), [rows[1].id])
        XCTAssertEqual(try store.recentChats().map(\.id), [5, 4, 3, 2, 0].map { rows[$0].id })
        XCTAssertEqual(try store.recentChats(matching: "even").map(\.id), [4, 2, 0].map { rows[$0].id })
        XCTAssertEqual(try store.fiveMostRecentChats().map(\.id), rows.suffix(5).reversed().map(\.id))
        // Engine snapshots may predate pinning or colouring a row.
        var stale = rows[6]
        stale.sessionPath = "/fork.jsonl"
        try store.save(stale, messageTexts: ["changed"])
        let saved = try XCTUnwrap(store.chat(stale.id))
        XCTAssertTrue(saved.pinned)
        XCTAssertEqual(saved.colour, .grey)
        XCTAssertEqual(saved.sessionPath, stale.sessionPath)
    }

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
