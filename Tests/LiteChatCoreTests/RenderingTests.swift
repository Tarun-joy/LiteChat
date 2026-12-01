import XCTest
@testable import LiteChatCore

final class RenderingTests: XCTestCase {
    func testProseAndCode() {
        XCTAssertEqual(AnswerSplitter.split("Before `inline`\n```swift\nlet x = 1\n```\nAfter"), [.prose("Before `inline`\n"), .code(language: "swift", text: "let x = 1\n"), .prose("After")])
    }

    func testStreamingFenceAndNestedFence() {
        XCTAssertEqual(AnswerSplitter.split("````md\n```\nhello"), [.code(language: "md", text: "```\nhello")])
        XCTAssertEqual(AnswerSplitter.split("~~~\nhi\n~~~"), [.code(language: nil, text: "hi\n")])
        XCTAssertEqual(AnswerSplitter.split("```"), [.code(language: nil, text: "")])
        XCTAssertEqual(AnswerSplitter.split(""), [])
    }

    func testProviderMap() {
        let expected = ["openrouter": "openrouter-color", "openai": "openai", "openai-codex": "openai", "anthropic": "anthropic", "grok-subscription": "grok", "moonshotai": "moonshot", "kimi-coding": "kimi-color", "xai": "xai", "zai-coding-cn": "zai", "deepseek": "deepseek-color", "cursor": "cursor"]
        for (provider, filename) in expected {
            XCTAssertEqual(ModelCatalog.icon(for: provider)?.filename, filename + ".svg")
            XCTAssertEqual(ModelCatalog.icon(for: provider)?.isTemplate, !filename.hasSuffix("-color"))
        }
        XCTAssertNil(ModelCatalog.icon(for: "unknown"))
    }

    @MainActor func testEverySVGLoads() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = root.appending(path: "Resources/Icons")
        try validateIcons(at: source)
        try validateLogo(at: root.appending(path: "Resources/Logo"))
        // When make app has run, verify the actual packaged resource directory too.
        let app = root.appending(path: "dist/LiteChat.app")
        if FileManager.default.fileExists(atPath: app.path) {
            let bundle = try XCTUnwrap(Bundle(url: app))
            let directory = try XCTUnwrap(ProviderIcons.directory(in: bundle))
            XCTAssertEqual(directory.path, app.appending(path: "Contents/Resources/Icons").path)
            try validateIcons(at: directory)
            let logo = try XCTUnwrap(LiteChatLogo.directory(in: bundle))
            XCTAssertEqual(logo.path, app.appending(path: "Contents/Resources/Logo").path)
            try validateLogo(at: logo)
        }
    }

    @MainActor private func validateLogo(at directory: URL) throws {
        let image = try XCTUnwrap(LiteChatLogo.load(from: directory))
        XCTAssertTrue(image.isTemplate)
        XCTAssertGreaterThan(image.size.width, 0)
        // Daybreak glyph: 158 x 113 points in Resources/Logo/glyph.svg.
        XCTAssertEqual(image.size.width / image.size.height, 158.0 / 113.0, accuracy: 0.001)
    }

    @MainActor private func validateIcons(at directory: URL) throws {
        let files = ["openrouter", "openrouter-color", "openai", "anthropic", "grok", "moonshot", "kimi", "kimi-color", "xai", "zai", "deepseek", "deepseek-color", "cursor"].map { $0 + ".svg" }
        for file in files {
            let image = try XCTUnwrap(ProviderIcons.load(filename: file, from: directory, template: !file.hasSuffix("-color.svg")), file)
            XCTAssertGreaterThan(image.size.width, 0, file)
            XCTAssertGreaterThan(image.size.height, 0, file)
        }
    }
}
