import Foundation
import Observation

/// Store only the identifier in defaults and SQLite, even if a Pi file is temporarily missing.
public struct ChatTheme: RawRepresentable, Hashable, Identifiable, Codable, Sendable {
    public let rawValue: String
    public var id: Self { self }
    private init(_ name: String) { rawValue = name }
    public static let system = Self("System"), light = Self("Light"), dark = Self("Dark")
    public static let ember = Self("Ember"), paper = Self("Paper"), midnight = Self("Midnight")
    public static let forest = Self("Forest"), sand = Self("Sand"), rose = Self("Rose")
    public static let builtIns: [Self] = [.system, .light, .dark, .ember, .paper, .midnight, .forest, .sand, .rose]

    public init?(rawValue: String) {
        self.init(rawValue)
        guard Self.builtIns.contains(self) || (isPi && rawValue.count > 3) else { return nil }
    }

    public var isPi: Bool { rawValue.hasPrefix("pi:") }
    public var name: String { isPi ? String(rawValue.dropFirst(3)) : rawValue }
    public var fixedDark: Bool? {
        switch self {
        case .dark, .ember, .midnight, .forest: true
        case .light, .paper, .sand, .rose: false
        default: nil
        }
    }
}

public enum AnswerFormat: String, CaseIterable, Identifiable, Sendable {
    case plain = "Plain", piStyle = "My Pi style", custom = "Custom"
    public var id: Self { self }

    public func appendPrompt(customText: String = "", home: URL = FileManager.default.homeDirectoryForCurrentUser) -> AppendSystemPrompt {
        switch self {
        case .plain:
            return .plain
        case .piStyle:
            let path = home.appending(path: ".pi/agent/APPEND_SYSTEM.md").path
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), !isDirectory.boolValue {
                return AppendSystemPrompt(argument: path, missingPiStyle: false)
            }
            return AppendSystemPrompt(argument: AppendSystemPrompt.plain.argument, missingPiStyle: true)
        case .custom:
            return AppendSystemPrompt(argument: customText, missingPiStyle: false)
        }
    }
}

public struct AppendSystemPrompt: Equatable, Sendable {
    public let argument: String
    public let missingPiStyle: Bool
    public static let plain = Self(argument: "Format answers in Markdown.", missingPiStyle: false)
}

public enum TreeColourPreset: String, CaseIterable, Identifiable, Sendable {
    case sameAsPi = "Same as Pi", semantic = "Semantic", vivid = "Vivid", soft = "Soft", accessible = "Accessible", mono = "Mono"
    public var id: Self { self }
}

public enum HotKeyModifier: String, CaseIterable, Identifiable, Sendable {
    case option = "Option", command = "Command", control = "Control", optionShift = "Option+Shift", commandShift = "Command+Shift"
    public var id: Self { self }
}

public enum HotKeyKey: String, CaseIterable, Identifiable, Sendable {
    case space = "Space", a = "A", c = "C", l = "L", k = "K", returnKey = "Return", f2 = "F2", f3 = "F3", f4 = "F4"
    public var id: Self { self }
}

@MainActor @Observable public final class ChatSettings {
    public static let defaultPrompt = "You are a helpful assistant."
    public static let initialModelID = "openai-codex/gpt-5.6-luna"
    @ObservationIgnored private let defaults: UserDefaults
    public var checkForUpdatesAutomatically: Bool { didSet { defaults.set(checkForUpdatesAutomatically, forKey: "checkForUpdatesAutomatically") } }
    public var systemPrompt: String { didSet { defaults.set(systemPrompt, forKey: "systemPrompt") } }
    public var defaultModelID: String { didSet { defaults.set(defaultModelID, forKey: "defaultModelID") } }

    public func defaultModel(in models: [ChatModel]) -> ChatModel? {
        models.first { $0.id == defaultModelID } ?? models.first
    }
    public var answerFormat: AnswerFormat { didSet { defaults.set(answerFormat.rawValue, forKey: "answerFormat") } }
    public var customAnswerPrompt: String { didSet { defaults.set(customAnswerPrompt, forKey: "customAnswerPrompt") } }
    public var colourTreeAnswers: Bool { didSet { defaults.set(colourTreeAnswers, forKey: "colourTreeAnswers") } }
    public var colourPreset: TreeColourPreset { didSet { defaults.set(colourPreset.rawValue, forKey: "colourPreset") } }
    public var appendSystemPrompt: AppendSystemPrompt { appendSystemPrompt(for: nil) }
    public func effectiveAnswerFormat(_ override: AnswerFormat?) -> AnswerFormat { override ?? answerFormat }
    public func appendSystemPrompt(for override: AnswerFormat?) -> AppendSystemPrompt {
        effectiveAnswerFormat(override).appendPrompt(customText: customAnswerPrompt)
    }
    // Only committed choices reach defaults or history. A nil chat ID previews the app default.
    public var cinema: Cinema {
        didSet { defaults.set(try? JSONEncoder().encode(cinema), forKey: "cinema") }
    }
    public var favourites: [CinemaLook] {
        didSet { defaults.set(try? JSONEncoder().encode(favourites), forKey: "cinemaFavourites") }
    }

    public enum AppearanceChoice { case theme(ChatTheme), accent(String?), look(CinemaLook) }
    public var preview: (chatID: UUID?, choice: AppearanceChoice)?

    public func appearance(for chat: HistoryChat?) -> CinemaLook {
        var result = CinemaLook(theme: chat?.theme ?? theme, accent: chat?.accent ?? accent, cinema: chat?.cinema ?? cinema)
        guard let preview, preview.chatID == nil || preview.chatID == chat?.id else { return result }
        switch preview.choice {
        case .look(let look):
            if preview.chatID != nil { return look }
            result.theme = chat?.theme ?? look.theme
            result.accent = chat?.accent ?? look.accent
            result.cinema = chat?.cinema ?? look.cinema
        case .theme(let value):
            if preview.chatID != nil || chat?.theme == nil { result.theme = value }
        case .accent(let value):
            if preview.chatID != nil { result.accent = value ?? accent }
            else if chat?.accent == nil { result.accent = value }
        }
        return result
    }

    public var theme: ChatTheme { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    public var accent: String? { didSet { defaults.set(accent, forKey: "accent") } }
    public var hotKeyModifier: HotKeyModifier { didSet { defaults.set(hotKeyModifier.rawValue, forKey: "hotKeyModifier") } }
    public var hotKeyKey: HotKeyKey { didSet { defaults.set(hotKeyKey.rawValue, forKey: "hotKeyKey") } }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        checkForUpdatesAutomatically = defaults.object(forKey: "checkForUpdatesAutomatically") as? Bool ?? true
        systemPrompt = defaults.string(forKey: "systemPrompt") ?? Self.defaultPrompt
        // The old defaultModel key was the last chat selection, not an explicit setting.
        defaultModelID = defaults.string(forKey: "defaultModelID") ?? Self.initialModelID
        answerFormat = defaults.string(forKey: "answerFormat").flatMap(AnswerFormat.init(rawValue:)) ?? .piStyle
        customAnswerPrompt = defaults.string(forKey: "customAnswerPrompt") ?? ""
        colourTreeAnswers = defaults.object(forKey: "colourTreeAnswers") as? Bool ?? true
        colourPreset = defaults.string(forKey: "colourPreset").flatMap(TreeColourPreset.init(rawValue:)) ?? .sameAsPi
        cinema = defaults.data(forKey: "cinema").flatMap { try? JSONDecoder().decode(Cinema.self, from: $0) } ?? Cinema()
        favourites = defaults.data(forKey: "cinemaFavourites").flatMap { try? JSONDecoder().decode([CinemaLook].self, from: $0) } ?? []
        theme = defaults.string(forKey: "theme").flatMap(ChatTheme.init(rawValue:)) ?? .system
        accent = defaults.string(forKey: "accent")
        hotKeyModifier = defaults.string(forKey: "hotKeyModifier").flatMap(HotKeyModifier.init(rawValue:)) ?? .option
        hotKeyKey = defaults.string(forKey: "hotKeyKey").flatMap(HotKeyKey.init(rawValue:)) ?? .space
    }
}
