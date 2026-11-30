import Foundation
import Observation

public enum ChatTheme: String, CaseIterable, Identifiable, Sendable {
    case system = "System", light = "Light", dark = "Dark"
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
    @ObservationIgnored private let defaults: UserDefaults
    public var systemPrompt: String { didSet { defaults.set(systemPrompt, forKey: "systemPrompt") } }
    public var theme: ChatTheme { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    public var accent: String? { didSet { defaults.set(accent, forKey: "accent") } }
    public var hotKeyModifier: HotKeyModifier { didSet { defaults.set(hotKeyModifier.rawValue, forKey: "hotKeyModifier") } }
    public var hotKeyKey: HotKeyKey { didSet { defaults.set(hotKeyKey.rawValue, forKey: "hotKeyKey") } }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        systemPrompt = defaults.string(forKey: "systemPrompt") ?? Self.defaultPrompt
        theme = defaults.string(forKey: "theme").flatMap(ChatTheme.init(rawValue:)) ?? .system
        accent = defaults.string(forKey: "accent")
        hotKeyModifier = defaults.string(forKey: "hotKeyModifier").flatMap(HotKeyModifier.init(rawValue:)) ?? .option
        hotKeyKey = defaults.string(forKey: "hotKeyKey").flatMap(HotKeyKey.init(rawValue:)) ?? .space
    }
}
