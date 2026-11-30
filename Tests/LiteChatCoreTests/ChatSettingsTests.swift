import XCTest
@testable import LiteChatCore

final class ChatSettingsTests: XCTestCase {
    @MainActor func testSettingsSurviveRecreation() throws {
        let suite = "LiteChatSettingsTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = ChatSettings(defaults: defaults)
        XCTAssertEqual(first.systemPrompt, ChatSettings.defaultPrompt)
        XCTAssertEqual(first.theme, .system)
        XCTAssertNil(first.accent)
        XCTAssertEqual(first.hotKeyModifier, .option)
        XCTAssertEqual(first.hotKeyKey, .space)
        first.systemPrompt = "Be concise."
        first.theme = .dark
        first.accent = "AABBCC"
        first.hotKeyModifier = .control
        first.hotKeyKey = .f2
        let restored = ChatSettings(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
        XCTAssertEqual(restored.systemPrompt, "Be concise.")
        XCTAssertEqual(restored.theme, .dark)
        XCTAssertEqual(restored.accent, "AABBCC")
        XCTAssertEqual(restored.hotKeyModifier, .control)
        XCTAssertEqual(restored.hotKeyKey, .f2)
        restored.accent = nil
        XCTAssertNil(ChatSettings(defaults: defaults).accent)
    }
}
