import Foundation
import Observation

/// Reservations include chats that are still loading, preventing concurrent switches to one file.
@MainActor public final class WindowRegistry {
    private var owners: [UUID: UUID] = [:]
    public init() {}
    public func owner(of chatID: UUID) -> UUID? { owners[chatID] }
    @discardableResult public func claim(_ chatID: UUID, by windowID: UUID) -> Bool {
        guard owners[chatID] == nil || owners[chatID] == windowID else { return false }
        owners[chatID] = windowID
        return true
    }
    public func release(_ chatID: UUID, by windowID: UUID) {
        if owners[chatID] == windowID { owners.removeValue(forKey: chatID) }
    }
    public func releaseAll(by windowID: UUID) { owners = owners.filter { $0.value != windowID } }
}

public struct PopOutPlacement: Codable, Equatable, Sendable {
    public let chatID: UUID
    public var frame: CGRect
    public var floating: Bool
    public init(chatID: UUID, frame: CGRect, floating: Bool) {
        self.chatID = chatID; self.frame = frame; self.floating = floating
    }
}

@MainActor public struct PopOutPersistence {
    private let defaults: UserDefaults
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    public func load() -> [PopOutPlacement] {
        guard let data = defaults.data(forKey: "popOutWindows"), let rows = try? JSONDecoder().decode([PopOutPlacement].self, from: data) else { return [] }
        return rows
    }
    public func save(_ placements: [PopOutPlacement]) {
        if let data = try? JSONEncoder().encode(placements) { defaults.set(data, forKey: "popOutWindows") }
    }
}

public struct QuickChatRequest: Sendable {
    public var draft: String
    public var targetID: UUID?
    public var modelID: String?
    public var attachments: [ChatAttachment]
    public init(draft: String, targetID: UUID?, modelID: String?, attachments: [ChatAttachment] = []) {
        self.draft = draft; self.targetID = targetID; self.modelID = modelID; self.attachments = attachments
    }
    public var hasContent: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty }
}

@MainActor @Observable public final class QuickBarDraft {
    public var text = ""
    public var targetID: UUID?
    public var modelID: String?
    public var attachments: [ChatAttachment] = []
    public var notice: String?
    public var models: [ChatModel] = []
    public var recents: [HistoryChat] = []
    public var selectedModel: ChatModel? { models.first { $0.id == modelID } }
    public var request: QuickChatRequest { .init(draft: text, targetID: targetID, modelID: modelID, attachments: attachments) }
    public var canSend: Bool { request.hasContent && (selectedModel?.supportsImages == true || !attachments.contains { $0.image != nil }) }
    public init() {}
    public func prepare(models: [ChatModel], settings: ChatSettings) {
        self.models = models
        modelID = settings.defaultModel(in: models)?.id
    }
    public func clear() { text = ""; targetID = nil; attachments = []; notice = nil }
}
