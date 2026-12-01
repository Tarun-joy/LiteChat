import Foundation

public enum ChatTitle {
    public static func from(firstUserMessage text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline)
            .lazy.map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .first { !$0.isEmpty } ?? "Image"
        return line.count > 60 ? String(line.prefix(59)).trimmingCharacters(in: .whitespaces) + "…" : line
    }
}

public enum ChatGreeting {
    public static func text(hour: Int) -> String {
        switch hour {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        case 17..<22: "Good evening"
        default: "Late night thoughts"
        }
    }
}

public struct HistorySections: Equatable, Sendable {
    public let pinned: [HistoryChat]
    public let recents: [HistoryChat]
    public init(chats: [HistoryChat]) {
        pinned = chats.filter(\.pinned)
        recents = chats.filter { !$0.pinned }
    }
}

public struct ModelSection: Identifiable, Equatable, Sendable {
    public let provider: String
    public let models: [ChatModel]
    public var id: String { provider }
    public var title: String {
        switch provider {
        case "openai-codex": "OpenAI Codex"
        case "openai": "OpenAI"
        case "openrouter": "OpenRouter"
        case "deepseek": "DeepSeek"
        case "xai": "xAI"
        default: provider.replacingOccurrences(of: "-", with: " ").capitalized
        }
    }
    public static func sections(models: [ChatModel], search: String) -> [Self] {
        let filtered = models.filter { search.isEmpty || $0.id.localizedCaseInsensitiveContains(search) || $0.name.localizedCaseInsensitiveContains(search) }
        return Dictionary(grouping: filtered, by: \.provider).map { Self(provider: $0.key, models: $0.value) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
}
