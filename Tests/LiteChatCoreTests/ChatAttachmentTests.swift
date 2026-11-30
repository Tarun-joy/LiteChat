import XCTest
@testable import LiteChatCore

final class ChatAttachmentTests: XCTestCase {
    func testRejectsPiFilesAndSymlinkAliases() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let agent = root.appending(path: ".pi/agent")
        let sessions = agent.appending(path: "sessions/project")
        try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
        let auth = agent.appending(path: "auth.json")
        let session = sessions.appending(path: "chat.jsonl")
        let ordinary = root.appending(path: "ordinary.txt")
        for file in [auth, session, ordinary] { try Data("fixture".utf8).write(to: file) }
        for (index, protected) in [auth, session].enumerated() {
            let alias = root.appending(path: "alias-\(index).txt")
            try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: protected)
            for url in [protected, alias] {
                XCTAssertThrowsError(try ChatAttachment.file(url, home: root)) { error in
                    XCTAssertEqual(error.localizedDescription, "Pi authentication and terminal session files cannot be attached.")
                }
            }
        }
        XCTAssertEqual(try ChatAttachment.file(ordinary, home: root).text, "fixture")
    }
}
