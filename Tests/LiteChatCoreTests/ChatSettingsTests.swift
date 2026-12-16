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
        XCTAssertEqual(first.answerFormat, .piStyle)
        XCTAssertEqual(first.customAnswerPrompt, "")
        XCTAssertTrue(first.colourTreeAnswers)
        XCTAssertTrue(first.checkForUpdatesAutomatically)
        XCTAssertEqual(first.colourPreset, .sameAsPi)
        first.systemPrompt = "Be concise."
        first.theme = .dark
        first.accent = "AABBCC"
        first.hotKeyModifier = .control
        first.hotKeyKey = .f2
        first.answerFormat = .custom
        first.customAnswerPrompt = "Use short headings."
        first.colourTreeAnswers = false
        first.checkForUpdatesAutomatically = false
        first.colourPreset = .accessible
        let restored = ChatSettings(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
        XCTAssertEqual(restored.systemPrompt, "Be concise.")
        XCTAssertEqual(restored.theme, .dark)
        XCTAssertEqual(restored.accent, "AABBCC")
        XCTAssertEqual(restored.hotKeyModifier, .control)
        XCTAssertEqual(restored.hotKeyKey, .f2)
        XCTAssertEqual(restored.answerFormat, .custom)
        XCTAssertEqual(restored.customAnswerPrompt, "Use short headings.")
        XCTAssertFalse(restored.colourTreeAnswers)
        XCTAssertFalse(restored.checkForUpdatesAutomatically)
        XCTAssertEqual(restored.colourPreset, .accessible)
        restored.accent = nil
        XCTAssertNil(ChatSettings(defaults: defaults).accent)
        for theme in ChatTheme.builtIns + [try XCTUnwrap(ChatTheme(rawValue: "pi:morning-mist"))] {
            restored.theme = theme
            XCTAssertEqual(ChatSettings(defaults: defaults).theme, theme)
        }
    }

    @MainActor func testEffectiveAnswerFormatUsesChatOverrideOrDefault() throws {
        let suite = "LiteChatFormatResolution.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = ChatSettings(defaults: defaults)
        settings.answerFormat = .custom
        settings.customAnswerPrompt = "Use headings."
        XCTAssertEqual(settings.effectiveAnswerFormat(nil), .custom)
        XCTAssertEqual(settings.effectiveAnswerFormat(.plain), .plain)
        XCTAssertEqual(settings.appendSystemPrompt(for: .plain), .plain)
        XCTAssertEqual(settings.appendSystemPrompt(for: nil).argument, "Use headings.")
        settings.answerFormat = .plain
        XCTAssertEqual(settings.effectiveAnswerFormat(nil), .plain)
        XCTAssertEqual(settings.appendSystemPrompt(for: .custom).argument, "Use headings.")
        XCTAssertEqual(settings.effectiveAnswerFormat(.piStyle), .piStyle)
    }

    func testAppendSystemPromptChoice() throws {
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let file = home.appending(path: ".pi/agent/APPEND_SYSTEM.md")
        let fallback = AnswerFormat.piStyle.appendPrompt(home: home)
        XCTAssertEqual(fallback.argument, "Format answers in Markdown.")
        XCTAssertTrue(fallback.missingPiStyle)
        XCTAssertEqual(AnswerFormat.plain.appendPrompt(home: home), .plain)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("Example style".utf8).write(to: file)
        let style = AnswerFormat.piStyle.appendPrompt(home: home)
        XCTAssertEqual(style.argument, file.path)
        XCTAssertFalse(style.missingPiStyle)
        XCTAssertEqual(AnswerFormat.plain.appendPrompt(home: home), .plain)
        let custom = AnswerFormat.custom.appendPrompt(customText: "Use headings.\nBe concise.", home: home)
        XCTAssertEqual(custom.argument, "Use headings.\nBe concise.")
        XCTAssertFalse(custom.missingPiStyle)
        XCTAssertEqual(AnswerFormat.custom.appendPrompt(home: home).argument, "")
    }
}
