import Foundation
import SQLite3

public enum ChatColour: String, CaseIterable, Identifiable, Sendable {
    case yellow, green, blue, pink, purple, grey
    public var id: Self { self }
}

public enum ToolPermission: String, CaseIterable, Hashable, Sendable {
    case readOnly, readWrite
}

public struct ChatTools: Equatable, Sendable {
    public var enabled = false
    public var permission: ToolPermission = .readOnly
    public init(enabled: Bool = false, permission: ToolPermission = .readOnly) {
        self.enabled = enabled; self.permission = permission
    }
}

public struct HistoryChat: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var sessionPath: String
    public var provider: String
    public var modelID: String
    public let created: Date
    public var updated: Date
    public var pinned: Bool
    public var colour: ChatColour?
    public var tools: ChatTools
    public var theme: ChatTheme?
    public var accent: String?
    public var answerFormat: AnswerFormat?
    public var cinema: Cinema?
    public init(id: UUID = UUID(), title: String, sessionPath: String, provider: String, modelID: String, created: Date = Date(), updated: Date = Date(), pinned: Bool = false, colour: ChatColour? = nil, tools: ChatTools = .init(), theme: ChatTheme? = nil, accent: String? = nil, answerFormat: AnswerFormat? = nil, cinema: Cinema? = nil) {
        self.id = id; self.title = title; self.sessionPath = sessionPath; self.provider = provider; self.modelID = modelID; self.created = created; self.updated = updated
        self.pinned = pinned; self.colour = colour; self.tools = tools
        self.theme = theme; self.accent = accent; self.answerFormat = answerFormat; self.cinema = cinema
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
        try transaction {
            try execute("CREATE TABLE IF NOT EXISTS chats (id TEXT PRIMARY KEY, title TEXT NOT NULL, path TEXT NOT NULL, provider TEXT NOT NULL, model TEXT NOT NULL, created REAL NOT NULL, updated REAL NOT NULL)")
            try execute("CREATE VIRTUAL TABLE IF NOT EXISTS search USING fts5(chat_id UNINDEXED, body)")
            var version: Int32 = 0
            try statement("PRAGMA user_version") { stmt in
                guard sqlite3_step(stmt) == SQLITE_ROW else { throw Failure() }
                version = sqlite3_column_int(stmt, 0)
            }
            if version < 1 {
                try execute("ALTER TABLE chats ADD COLUMN pinned INTEGER NOT NULL DEFAULT 0")
                try execute("ALTER TABLE chats ADD COLUMN colour TEXT")
                try execute("PRAGMA user_version = 1")
            }
            if version < 2 {
                // Recover the original first line from the existing per-message index,
                // since older stored titles replaced newlines with spaces.
                var titles: [(String, String)] = []
                try statement("SELECT id, (SELECT body FROM search WHERE chat_id=chats.id ORDER BY rowid LIMIT 1) FROM chats") { stmt in
                    var status = sqlite3_step(stmt)
                    while status == SQLITE_ROW {
                        if let id = sqlite3_column_text(stmt, 0), let body = sqlite3_column_text(stmt, 1) {
                            titles.append((String(cString: id), ChatTitle.from(firstUserMessage: String(cString: body))))
                        }
                        status = sqlite3_step(stmt)
                    }
                    guard status == SQLITE_DONE else { throw Failure() }
                }
                for (id, title) in titles { try execute("UPDATE chats SET title=? WHERE id=?", [title, id]) }
                try execute("PRAGMA user_version = 2")
            }
            if version < 3 {
                try execute("ALTER TABLE chats ADD COLUMN renamed INTEGER NOT NULL DEFAULT 0")
                try execute("PRAGMA user_version = 3")
            }
            if version < 4 {
                try execute("ALTER TABLE chats ADD COLUMN tools INTEGER NOT NULL DEFAULT 0")
                try execute("ALTER TABLE chats ADD COLUMN tool_permission TEXT NOT NULL DEFAULT 'readOnly'")
                try execute("PRAGMA user_version = 4")
            }
            if version < 5 {
                try execute("ALTER TABLE chats ADD COLUMN theme TEXT")
                try execute("ALTER TABLE chats ADD COLUMN accent TEXT")
                try execute("ALTER TABLE chats ADD COLUMN answer_format TEXT")
                try execute("PRAGMA user_version = 5")
            }
            if version < 6 {
                try execute("ALTER TABLE chats ADD COLUMN cinema TEXT")
                try execute("PRAGMA user_version = 6")
            }
        }
    }
    deinit { sqlite3_close(db) }

    private func statement(_ sql: String, _ values: [String?] = [], body: (OpaquePointer) throws -> Void) throws {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { throw Failure() }
        defer { sqlite3_finalize(stmt) }
        for (index, value) in values.enumerated() {
            let status = if let value {
                sqlite3_bind_text(stmt, Int32(index + 1), value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            } else {
                sqlite3_bind_null(stmt, Int32(index + 1))
            }
            guard status == SQLITE_OK else { throw Failure() }
        }
        try body(stmt)
    }
    private func execute(_ sql: String, _ values: [String?] = []) throws {
        try statement(sql, values) { guard sqlite3_step($0) == SQLITE_DONE else { throw Failure() } }
    }
    private func transaction(_ body: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE")
        do { try body(); try execute("COMMIT") } catch { try? execute("ROLLBACK"); throw error }
    }
    public func save(_ chat: HistoryChat, messageTexts: [String]) throws {
        try transaction {
            // Existing chat preferences belong to the history row, not an engine snapshot.
            try execute("INSERT INTO chats(id,title,path,provider,model,created,updated,pinned,colour,tools,tool_permission,theme,accent,answer_format,cinema) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET title=CASE WHEN chats.renamed=1 THEN chats.title ELSE excluded.title END,path=excluded.path,provider=excluded.provider,model=excluded.model,updated=excluded.updated", [chat.id.uuidString, chat.title, chat.sessionPath, chat.provider, chat.modelID, String(chat.created.timeIntervalSince1970), String(chat.updated.timeIntervalSince1970), chat.pinned ? "1" : "0", chat.colour?.rawValue, chat.tools.enabled ? "1" : "0", chat.tools.permission.rawValue, chat.theme?.rawValue, chat.accent, chat.answerFormat?.rawValue, try encode(chat.cinema)])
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
    public func rename(_ id: UUID, title: String) throws {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\0") else { throw Failure() }
        try execute("UPDATE chats SET title=?,renamed=1 WHERE id=?", [trimmed, id.uuidString])
        guard sqlite3_changes(db) == 1 else { throw Failure() }
    }

    public func setPinned(_ id: UUID, pinned: Bool) throws {
        try execute("UPDATE chats SET pinned=? WHERE id=?", [pinned ? "1" : "0", id.uuidString])
    }

    public func setColour(_ id: UUID, colour: ChatColour?) throws {
        try execute("UPDATE chats SET colour=? WHERE id=?", [colour?.rawValue, id.uuidString])
    }

    public func setTools(_ id: UUID, tools: ChatTools) throws {
        try execute("UPDATE chats SET tools=?,tool_permission=? WHERE id=?", [tools.enabled ? "1" : "0", tools.permission.rawValue, id.uuidString])
    }

    private func encode(_ cinema: Cinema?) throws -> String? {
        try cinema.map { String(decoding: try JSONEncoder().encode($0), as: UTF8.self) }
    }

    public func setAppearance(_ id: UUID, theme: ChatTheme?, accent: String?, cinema: Cinema? = nil) throws {
        try execute("UPDATE chats SET theme=?,accent=?,cinema=? WHERE id=?", [theme?.rawValue, accent, try encode(cinema), id.uuidString])
    }

    public func setAnswerFormat(_ id: UUID, format: AnswerFormat) throws {
        try execute("UPDATE chats SET answer_format=? WHERE id=?", [format.rawValue, id.uuidString])
    }

    public func chats(matching query: String = "") throws -> [HistoryChat] {
        try list(matching: query)
    }

    public func pinnedChats(matching query: String = "") throws -> [HistoryChat] {
        try list(matching: query, pinned: true)
    }

    public func recentChats(matching query: String = "") throws -> [HistoryChat] {
        try list(matching: query, pinned: false)
    }

    /// The quick bar includes pinned chats if they are among the five latest.
    public func fiveMostRecentChats() throws -> [HistoryChat] {
        try list(limit: 5)
    }

    public func chat(_ id: UUID) throws -> HistoryChat? {
        try list(id: id).first
    }

    private func list(matching query: String = "", pinned: Bool? = nil, limit: Int? = nil, id: UUID? = nil) throws -> [HistoryChat] {
        var words = query.split(whereSeparator: \.isWhitespace).map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        // Match each term against the whole chat, including existing per-message index rows.
        var conditions = words.map { _ in "id IN (SELECT chat_id FROM search WHERE search MATCH ?)" }
        if let pinned { conditions.append(pinned ? "pinned=1" : "pinned=0") }
        if let id { conditions.append("id=?"); words.append(id.uuidString) }
        let condition = conditions.isEmpty ? "" : " WHERE " + conditions.joined(separator: " AND ")
        let suffix = limit.map { " LIMIT \($0)" } ?? ""
        var rows: [HistoryChat] = []
        try statement("SELECT id,title,path,provider,model,created,updated,pinned,colour,tools,tool_permission,theme,accent,answer_format,cinema FROM chats" + condition + " ORDER BY updated DESC, id" + suffix, words) { stmt in
            func text(_ i: Int32) -> String { sqlite3_column_text(stmt, i).map { String(cString: $0) } ?? "" }
            var status = sqlite3_step(stmt)
            while status == SQLITE_ROW {
                guard let id = UUID(uuidString: text(0)) else { throw Failure() }
                let cinema = sqlite3_column_text(stmt, 14).flatMap { try? JSONDecoder().decode(Cinema.self, from: Data(String(cString: $0).utf8)) }
                rows.append(.init(id: id, title: text(1), sessionPath: text(2), provider: text(3), modelID: text(4), created: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 5)), updated: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 6)), pinned: sqlite3_column_int(stmt, 7) != 0, colour: ChatColour(rawValue: text(8)), tools: ChatTools(enabled: sqlite3_column_int(stmt, 9) != 0, permission: ToolPermission(rawValue: text(10)) ?? .readOnly), theme: ChatTheme(rawValue: text(11)), accent: sqlite3_column_text(stmt, 12).map { String(cString: $0) }, answerFormat: AnswerFormat(rawValue: text(13)), cinema: cinema))
                status = sqlite3_step(stmt)
            }
            guard status == SQLITE_DONE else { throw Failure() }
        }
        return rows
    }
}
