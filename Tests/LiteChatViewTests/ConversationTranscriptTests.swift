import SwiftUI
import XCTest
@testable import LiteChat

final class ConversationTranscriptTests: XCTestCase {
    func testScrollToLatestThreshold() {
        func away(offset: CGFloat, height: CGFloat = 500, bottomInset: CGFloat = 0) -> Bool {
            transcriptIsAwayFromBottom(ScrollGeometry(contentOffset: CGPoint(x: 0, y: offset),
                                                      contentSize: CGSize(width: 300, height: height),
                                                      contentInsets: EdgeInsets(top: 0, leading: 0, bottom: bottomInset, trailing: 0),
                                                      containerSize: CGSize(width: 300, height: 200)))
        }
        XCTAssertFalse(away(offset: 300))
        XCTAssertFalse(away(offset: 260))
        XCTAssertTrue(away(offset: 259))
        XCTAssertFalse(away(offset: 0, height: 100))
        XCTAssertFalse(away(offset: 310, bottomInset: 10))
        XCTAssertTrue(away(offset: 269, bottomInset: 10))
    }
}
