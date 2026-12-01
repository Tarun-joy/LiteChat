import XCTest
@testable import LiteChatCore

final class TreeColourRulesTests: XCTestCase {
    func testClassifierPriorityPluralAndFallback() {
        let cases: [(String, TreeLabelKind)] = [("**Errors** in tests", .error), ("Caveats", .warning), ("Next step", .next), ("My check", .validation), ("Commit", .commit), ("Updated files", .file), ("Done", .success), ("Steps", .action), ("Summary", .info)]
        for (label, kind) in cases { XCTAssertEqual(TreeColourRules.classify(label, depth: 0, headingOrdinal: 0), kind) }
        XCTAssertEqual(TreeColourRules.classify("Chapter 1", depth: 2, headingOrdinal: 0), .detail)
        XCTAssertEqual((0..<6).map { TreeColourRules.classify("Topic", depth: 0, headingOrdinal: $0) }, [.info, .action, .file, .validation, .commit, .info])
    }

    // Cases ported from ui-tree-response-style/index.test.ts: a plain leaf has
    // no heading colour and only visual fences, not source or marker logs, qualify.
    func testPlainLeafAndVisualFenceCases() throws {
        guard case .tree(let tree) = TreeAnswerParser.split("Answer\n└─ Topic\n   └─ Plain leaf").first else { return XCTFail("Expected tree") }
        XCTAssertEqual(TreeColourRules.headingKinds(in: tree), [.info, nil])
        let visual = "CHAT-SAFE VISUAL CODE\n┌──────────────────┐\n│ [I] → [P]        │\n│ [M] → [O]        │\n│ [S]   [!]        │\n└──────────────────┘"
        for language in ["txt", "markdown", "mermaid"] { XCTAssertTrue(VisualCodeColours.isVisual(visual, language: language)) }
        XCTAssertFalse(VisualCodeColours.isVisual(visual, language: "typescript"))
        XCTAssertFalse(VisualCodeColours.isVisual("[I] request accepted\n[O] response sent", language: "txt"))
        let markers = VisualCodeColours.markers(in: visual)
        XCTAssertEqual(markers.map(\.kind), [.file, .action, .commit, .success, .validation, .error])
        XCTAssertEqual(markers.map { TreeColourRules.rgb($0.kind, preset: .semantic) }, [0x60A5FA, 0xA855F7, 0xEC4899, 0x22C55E, 0x14B8A6, 0xF87171])
        XCTAssertEqual(markers.map { String(visual[$0.range]) }, ["[I]", "[P]", "[M]", "[O]", "[S]", "[!]"])
    }

    func testPalettesAndSameAsPiFallback() throws {
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let url = home.appending(path: ".pi/agent/state/ui-tree-response-style/config.json")
        XCTAssertEqual(TreeColourRules.resolve(.sameAsPi, home: home), .semantic)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        for preset in TreeColourPreset.allCases where preset != .sameAsPi {
            try Data("{\"preset\":\"\(preset.rawValue.lowercased())\"}".utf8).write(to: url)
            XCTAssertEqual(TreeColourRules.resolve(.sameAsPi, home: home), preset)
        }
        try Data("{\"preset\":\"unknown\"}".utf8).write(to: url)
        XCTAssertEqual(TreeColourRules.resolve(.sameAsPi, home: home), .semantic)
        XCTAssertEqual(TreeColourRules.resolve(.vivid, home: home), .vivid)
        XCTAssertEqual(TreeColourRules.rgb(.success, preset: .vivid), 0x00FF87)
        XCTAssertEqual(TreeColourRules.rgb(.warning, preset: .soft), 0xFCD34D)
        XCTAssertEqual(TreeColourRules.rgb(.commit, preset: .accessible), 0xD55E00)
        XCTAssertTrue(TreeLabelKind.allCases.allSatisfy { TreeColourRules.rgb($0, preset: .mono) == 0xE2E8F0 })
    }
}
