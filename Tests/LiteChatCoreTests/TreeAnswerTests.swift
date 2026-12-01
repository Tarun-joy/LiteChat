import XCTest
@testable import LiteChatCore

final class TreeAnswerTests: XCTestCase {
    private let sample = """
    Answer
    ├─ Status
    │  └─ My Pi style
    ├─ Steps
    │  └─ Uses ~/.pi/agent/APPEND_SYSTEM.md
    │     ```txt
    │     [I] input → [P] process → [M] model
    │                                ↓
    │     [!] risk  ← [O] output  ← [S] store
    │     ```
    └─ Caveats
       └─ Changes apply when no answer is running.
    """

    private func tree(_ text: String) throws -> TreeAnswer {
        let sections = TreeAnswerParser.split(text)
        guard sections.count == 1, case .tree(let tree) = sections.first else { throw NSError(domain: "Expected a tree", code: 1) }
        return tree
    }

    func testHiddenRootNestedFenceAndOriginalCopy() throws {
        let result = try tree(sample)
        XCTAssertEqual(result.root, "Answer")
        XCTAssertNil(result.visibleRoot)
        XCTAssertEqual(result.original, sample)
        XCTAssertEqual(result.rows.map(\.depth), [0, 1, 0, 1, 0, 1])
        XCTAssertEqual(result.rows.map(\.isLast), [false, true, false, true, true, true])
        XCTAssertEqual(result.rows[3].code.count, 1)
        XCTAssertEqual(result.rows[3].code[0].language, "txt")
        XCTAssertEqual(result.rows[3].code[0].displayLines, ["[I] input → [P] process → [M] model", "                           ↓", "[!] risk  ← [O] output  ← [S] store"])
        XCTAssertTrue(result.rows[2].code.isEmpty)
        XCTAssertEqual(TreeColourRules.headingKinds(in: result), [.info, nil, .action, nil, .warning, nil])
    }

    func testProseOutsideTreeAndSeparateTrees() throws {
        let original = "**Intro**\r\n\r\n" + sample.replacingOccurrences(of: "\n", with: "\r\n") + "\r\n\r\nAfterward.\r\n\r\nOther root\r\n╰─ Done"
        let sections = TreeAnswerParser.split(original)
        XCTAssertEqual(sections.count, 4)
        guard case .markdown(let before) = sections[0], case .tree(let first) = sections[1], case .markdown(let after) = sections[2], case .tree(let second) = sections[3] else { return XCTFail("Expected separate sections") }
        XCTAssertEqual(before, "**Intro**\r\n\r\n")
        XCTAssertEqual(after, "\r\nAfterward.\r\n\r\n")
        XCTAssertEqual(second.visibleRoot, "Other root")
        XCTAssertEqual(before + first.original + after + second.original, original)
    }

    func testSpacersAndStreamingFence() throws {
        let source = "Answer\n├─ Topic\n│  └─ Leaf\n│\n│     ```txt\n│     indented\n│     ```\n│\n└─ End"
        let result = try tree(source)
        XCTAssertEqual(result.rows.count, 3)
        XCTAssertEqual(result.rows[1].code.first?.text, "indented\n")
        XCTAssertEqual(result.original, source)
        let streaming = try tree("Answer\n└─ Leaf\n   ```txt\n   unfinished")
        XCTAssertEqual(streaming.rows.first?.code.first?.text, "unfinished")
        let adjacent = TreeAnswerParser.split("Here is the result.\n└─ Leaf")
        XCTAssertEqual(adjacent.first, .markdown("Here is the result.\n"))
        XCTAssertEqual(adjacent.count, 2)
    }

    func testIndentedMarkdownCodeIsNotTree() {
        let source = "    project/\n    ├─ Sources\n    └─ Tests\n"
        XCTAssertEqual(TreeAnswerParser.split(source), [.markdown(source)])
        XCTAssertEqual(TreeAnswerParser.split("    Answer\n    └─ Done"), [.markdown("    Answer\n    └─ Done")])
    }

    func testSingleLeafUsesPlainMarkdownAndPreservesOriginal() throws {
        let original = "Answer\n└─ I'm doing **well**, thanks."
        let result = try tree(original)
        XCTAssertEqual(result.plainMarkdown, "I'm doing **well**, thanks.")
        XCTAssertEqual(result.original, original)
        XCTAssertNil(try tree("Other root\n└─ Done").plainMarkdown)
        XCTAssertNil(try tree("└─ Done").plainMarkdown)
    }

    func testTwoLeavesKeepTreePresentation() throws {
        let result = try tree("Answer\n├─ One\n└─ Two")
        XCTAssertNil(result.plainMarkdown)
        XCTAssertEqual(result.rows.count, 2)
    }

    func testSingleLeafWithNestedCodeKeepsTreePresentation() throws {
        let result = try tree("Answer\n└─ Example\n   ```swift\n   let x = 1\n   ```")
        XCTAssertNil(result.plainMarkdown)
        XCTAssertEqual(result.rows.first?.code.first?.text, "let x = 1\n")
    }

    func testTopLevelLeafIsNotHeading() throws {
        let result = try tree("Answer\n└─ Done")
        XCTAssertFalse(result.isHeading(at: 0))
        XCTAssertEqual(TreeColourRules.headingKinds(in: result), [nil])
    }

    func testOrdinaryMarkdownFenceIsNotTree() {
        let source = "Prose\n\n```txt\nAnswer\n└─ File\n```\n\nEnd"
        XCTAssertEqual(TreeAnswerParser.split(source), [.markdown(source)])
    }

    func testDeepIndentHeavyVerticalAndClosedSpaces() throws {
        let source = "Other root\n├─ One\n┃  ├─ Two\n┃  │  └─ Three\n┃  │     ╰─ Four\n┃  └─ Five\n└─ Six\n   └─ Seven\n      ~~~swift\n      let x = 1\n      ~~~"
        let result = try tree(source)
        XCTAssertEqual(result.rows.map(\.depth), [0, 1, 2, 3, 1, 0, 1])
        XCTAssertEqual(result.rows[6].code.first?.text, "let x = 1\n")
        let geometry = TreeGeometry(tree: result)
        let depth1 = geometry.segments.filter { $0.from.x == TreeGeometry.trunkX(depth: 1) && $0.from.x == $0.to.x }
        XCTAssertEqual(depth1.count, 2)
        XCTAssertEqual(depth1[0].to.y, geometry.rows[4].middle)
        XCTAssertEqual(depth1[1].to.y, geometry.rows[6].middle)
        XCTAssertFalse(geometry.segments.contains { $0.from.x == TreeGeometry.trunkX(depth: 0) && $0.to.y > geometry.rows[5].middle })
    }

    func testConnectorGeometrySpansNestedBlockAndClosesAtLastChild() throws {
        let result = try tree(sample)
        let geometry = TreeGeometry(tree: result)
        let trunk = try XCTUnwrap(geometry.segments.first { $0.from.x == TreeGeometry.firstTrunk && $0.to.x == $0.from.x })
        XCTAssertEqual(trunk.from.y, 9)
        XCTAssertEqual(trunk.to.y, geometry.rows[4].middle)
        for index in 0...4 {
            XCTAssertTrue((trunk.from.y...trunk.to.y).contains(geometry.rows[index].middle))
        }
        let codeTop = geometry.rows[3].codeTops[0]
        XCTAssertEqual(codeTop, geometry.rows[3].top + 18 + 6)
        let codeBottom = codeTop + TreeGeometry.codeHeight(result.rows[3].code[0])
        XCTAssertEqual(geometry.rows[4].top, codeBottom + 6)
        XCTAssertLessThan(trunk.from.y, codeTop)
        XCTAssertGreaterThan(trunk.to.y, codeBottom)
        for (index, row) in result.rows.enumerated() {
            let x = TreeGeometry.trunkX(depth: row.depth)
            let mid = geometry.rows[index].middle
            XCTAssertTrue(geometry.segments.contains { $0.from == CGPoint(x: x, y: mid) && $0.to == CGPoint(x: x + 12, y: mid) })
        }
    }
}
