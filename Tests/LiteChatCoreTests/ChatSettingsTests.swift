import XCTest
@testable import LiteChatCore

final class ChatSettingsTests: XCTestCase {
    @MainActor func testCinematicPreviewInheritsWithoutSavingOrOverwritingOtherChats() throws {
        let suite = "Cinema.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = ChatSettings(defaults: defaults)
        var chat = HistoryChat(title: "Test", sessionPath: "/fixture", provider: "p", modelID: "m")
        XCTAssertEqual(settings.appearance(for: chat).cinema.effect, .off)
        let look = CinemaLook(theme: try XCTUnwrap(ChatTheme(rawValue: "pi:night")), accent: "EDAD42", cinema: Cinema(.rain))
        settings.cinema = Cinema(.silk)
        settings.favourites = [look]
        settings.preview = (chat.id, .look(look))
        XCTAssertEqual(settings.appearance(for: chat), look)
        XCTAssertEqual(settings.appearance(for: nil).cinema.effect, .silk)
        let restored = ChatSettings(defaults: defaults)
        XCTAssertEqual(restored.favourites, [look])
        XCTAssertEqual(restored.appearance(for: chat).cinema.effect, .silk)
        chat.cinema = Cinema(.off)
        settings.preview = (nil, .look(look))
        XCTAssertEqual(settings.appearance(for: chat).cinema.effect, .off)
        XCTAssertEqual(settings.appearance(for: chat).theme, look.theme)
    }

    @MainActor func testFramingIsScopedToThemeAndAnimationAndOnlySavedOnApply() throws {
        let suite = "Cinema.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = ChatSettings(defaults: defaults)
        var look = CinemaLook(theme: .midnight, cinema: Cinema(.solar))
        look.framing.x = 0.15
        look.framing.y = -0.2
        look.framing.zoom = 1.75
        look.framing.degrees = 47
        look.framing.position = 0.42
        look.framing.paused = true
        let video = look.framing
        let favourite = look.favourite
        look.cinema.isNativeSolar = true
        XCTAssertEqual(look.framing, .init())
        look.framing.zoom = 2
        look.theme = .forest
        XCTAssertEqual(look.framing, .init())
        look.framing.x = 0.3
        settings.preview = (nil, .look(look))
        XCTAssertEqual(settings.appearance(for: nil).framing.x, 0.3)
        XCTAssertEqual(ChatSettings(defaults: defaults).cinema.effect, .off)
        settings.preview = nil
        var recalled = look
        recalled.recall(favourite)
        XCTAssertEqual(recalled.favourite, favourite)
        recalled.cinema.isNativeSolar = true
        XCTAssertEqual(recalled.cinema[framing: .forest].x, 0.3)
        settings.cinema = look.cinema
        var saved = ChatSettings(defaults: defaults).cinema
        XCTAssertEqual(saved[framing: .midnight].zoom, 2)
        saved[framing: .midnight] = .init()
        XCTAssertEqual(saved[framing: .forest].x, 0.3)
        saved.isNativeSolar = false
        XCTAssertEqual(saved[framing: .midnight], video)
        saved.variant = .second
        XCTAssertEqual(saved[framing: .midnight], .init())
    }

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
