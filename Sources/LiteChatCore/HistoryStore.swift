import Foundation
import SQLite3

public struct HistoryChat: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var sessionPath: String
    public var provider: String
    public var modelID: String
    public let created: Date
    public var updated: Date
    public init(id: UUID = UUID(), title: String, sessionPath: String, provider: String, modelID: String, created: Date = Date(), updated: Date = Date()) {
        self.id = id; self.title = title; self.sessionPath = sessionPath; self.provider = provider; self.modelID = modelID; self.created = created; self.updated = updated
    }
}

public final class HistoryStore {
    private let db: OpaquePointer
    public struct Failure: LocalizedError { public var errorDescription: String? { "Could not update or read chat history." } }

    public init(url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var handle: OpaquePointer?
        guard sqlite3_open(url.path, &handle) == SQLITE_OK, let handle else { sqlite3_close(handle); throw Failure() }
        db = handle
        try execute("CREATE TABLE IF NOT EXISTS chats (id TEXT PRIMARY KEY, title TEXT NOT NULL, path TEXT NOT NULL, provider TEXT NOT NULL, model TEXT NOT NULL, created REAL NOT NULL, updated REAL NOT NULL)")
        try execute("CREATE VIRTUAL TABLE IF NOT EXISTS search USING fts5(chat_id UNINDEXED, body)")
    }
    deinit { sqlite3_close(db) }

    private func statement(_ sql: String, _ values: [String] = [], body: (OpaquePointer) throws -> Void) throws {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { throw Failure() }
        defer { sqlite3_finalize(stmt) }
        for (index, value) in values.enumerated() {
            guard sqlite3_bind_text(stmt, Int32(index + 1), value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK else { throw Failure() }
        }
        try body(stmt)
    }
    private func execute(_ sql: String, _ values: [String] = []) throws {
        try statement(sql, values) { guard sqlite3_step($0) == SQLITE_DONE else { throw Failure() } }
    }
    private func transaction(_ body: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE")
        do { try body(); try execute("COMMIT") } catch { try? execute("ROLLBACK"); throw error }
    }
    public func save(_ chat: HistoryChat, messageTexts: [String]) throws {
        try transaction {
            try execute("INSERT INTO chats VALUES(?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET title=excluded.title,path=excluded.path,provider=excluded.provider,model=excluded.model,updated=excluded.updated", [chat.id.uuidString, chat.title, chat.sessionPath, chat.provider, chat.modelID, String(chat.created.timeIntervalSince1970), String(chat.updated.timeIntervalSince1970)])
            try execute("DELETE FROM search WHERE chat_id=?", [chat.id.uuidString])
            for text in messageTexts { try execute("INSERT INTO search VALUES(?,?)", [chat.id.uuidString, text]) }
        }
    }
    public func delete(_ id: UUID) throws {
        try transaction {
            try execute("DELETE FROM search WHERE chat_id=?", [id.uuidString])
            try execute("DELETE FROM chats WHERE id=?", [id.uuidString])
        }
    }
    public func chats(matching query: String = "") throws -> [HistoryChat] {
        let words = query.split(whereSeparator: \.isWhitespace).map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        // Match each term against the whole chat, including existing per-message index rows.
        let condition = words.isEmpty ? "" : " WHERE " + words.map { _ in "id IN (SELECT chat_id FROM search WHERE search MATCH ?)" }.joined(separator: " AND ")
        var rows: [HistoryChat] = []
        try statement("SELECT id,title,path,provider,model,created,updated FROM chats" + condition + " ORDER BY updated DESC", words) { stmt in
            func text(_ i: Int32) -> String { sqlite3_column_text(stmt, i).map { String(cString: $0) } ?? "" }
            var status = sqlite3_step(stmt)
            while status == SQLITE_ROW {
                guard let id = UUID(uuidString: text(0)) else { throw Failure() }
                rows.append(.init(id: id, title: text(1), sessionPath: text(2), provider: text(3), modelID: text(4), created: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 5)), updated: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 6))))
                status = sqlite3_step(stmt)
            }
            guard status == SQLITE_DONE else { throw Failure() }
        }
        return rows
    }
}
