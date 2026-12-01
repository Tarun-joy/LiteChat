import XCTest
@testable import LiteChat

final class ComposerHeightTests: XCTestCase {
    @MainActor func testLineHeightClampsAtEight() {
        XCTAssertEqual(ComposerHeight.height(lines: 0), 26)
        XCTAssertEqual(ComposerHeight.height(lines: 1), 26)
        XCTAssertEqual(ComposerHeight.height(lines: 3), 26 + 2 * ComposerHeight.lineHeight)
        XCTAssertEqual(ComposerHeight.height(lines: 12), ComposerHeight.height(lines: 8))
        XCTAssertEqual(ComposerHeight.height(lines: 1, rowHeight: 32), 32)
    }

    @MainActor func testVisualLinesIncludeWrappingAndTrailingNewlines() {
        XCTAssertEqual(ComposerHeight.lineCount(text: "", width: 200), 1)
        XCTAssertEqual(ComposerHeight.lineCount(text: "One", width: 200), 1)
        XCTAssertEqual(ComposerHeight.lineCount(text: "One\nTwo\n", width: 200), 3)
        XCTAssertEqual(ComposerHeight.lineCount(text: String(repeating: "Line\n", count: 11) + "Last", width: 200), 12)
        XCTAssertGreaterThan(ComposerHeight.lineCount(text: "A long line that wraps at a narrow width", width: 60), 1)
        XCTAssertEqual(ComposerHeight.lineCount(text: "A long line that wraps at a narrow width", width: 500), 1)
    }
}
