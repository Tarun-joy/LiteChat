import Foundation

public struct ChatModel: Identifiable, Equatable, Sendable {
    public let provider: String
    public let modelID: String
    public let name: String
    public let supportsImages: Bool
    public let reasoning: Bool
    public var id: String { "\(provider)/\(modelID)" }

    public init?(_ json: JSONValue) {
        guard let provider = json["provider"]?.string, let id = json["id"]?.string else { return nil }
        self.provider = provider
        modelID = id
        name = json["name"]?.string ?? id
        supportsImages = json["input"]?.array?.contains(.string("image")) == true
        reasoning = json["reasoning"] == .bool(true)
    }
}

public enum ModelCatalog {
    public struct Icon: Equatable, Sendable {
        public let filename: String
        public let isTemplate: Bool
    }

    public static func icon(for provider: String) -> Icon? {
        switch provider {
        case "openrouter", "deepseek": Icon(filename: "\(provider)-color.svg", isTemplate: false)
        case "kimi-coding": Icon(filename: "kimi-color.svg", isTemplate: false)
        case "openai", "openai-codex": Icon(filename: "openai.svg", isTemplate: true)
        case "grok-subscription": Icon(filename: "grok.svg", isTemplate: true)
        case "moonshotai": Icon(filename: "moonshot.svg", isTemplate: true)
        case "zai-coding-cn": Icon(filename: "zai.svg", isTemplate: true)
        case "anthropic", "xai", "cursor": Icon(filename: "\(provider).svg", isTemplate: true)
        default: nil
        }
    }
}
