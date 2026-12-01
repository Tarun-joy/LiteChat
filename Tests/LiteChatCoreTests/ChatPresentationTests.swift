import XCTest
@testable import LiteChatCore

final class ChatPresentationTests: XCTestCase {
    func testGreetingBoundaries() {
        for hour in 0..<24 {
            let expected = hour < 5 || hour >= 22 ? "Late night thoughts" : hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening"
            XCTAssertEqual(ChatGreeting.text(hour: hour), expected)
        }
    }
    func testHistorySectionsKeepOrderAndExcludeDuplicates() {
        let rows = (0..<5).map { HistoryChat(title: "\($0)", sessionPath: "/\($0)", provider: "p", modelID: "m", pinned: $0.isMultiple(of: 2)) }
        let sections = HistorySections(chats: rows)
        XCTAssertEqual(sections.pinned, [rows[0], rows[2], rows[4]])
        XCTAssertEqual(sections.recents, [rows[1], rows[3]])
        XCTAssertEqual(HistorySections(chats: []).pinned, [])
    }
    func testModelSearchGroupsProviders() throws {
        func model(_ provider: String, _ id: String, _ name: String) throws -> ChatModel {
            try XCTUnwrap(ChatModel(.object(["provider": .string(provider), "id": .string(id), "name": .string(name)])))
        }
        let luna = try model("openai-codex", "luna", "GPT-5.6 Luna")
        let sonnet = try model("anthropic", "sonnet", "Sonnet")
        let router = try model("openrouter", "sonnet", "Sonnet")
        let sections = ModelSection.sections(models: [luna, sonnet, router], search: "SONNET")
        XCTAssertEqual(sections.map(\.title), ["Anthropic", "OpenRouter"])
        XCTAssertEqual(sections.flatMap(\.models), [sonnet, router])
        XCTAssertEqual(ModelSection.sections(models: [luna, sonnet, router], search: "codex").flatMap(\.models), [luna])
    }
}
