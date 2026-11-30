import Foundation
import XCTest
@testable import LiteChatCore

final class EngineTests: XCTestCase {
    func testFramingSplitsOnlyLFAndPreservesSplitUTF8() throws {
        let first = Data("{\"text\":\"a\u{2028}b\u{2029}c雪\"}\r\n".utf8)
        let second = Data("{\"type\":\"event\"}\n".utf8)
        var framer = JSONLFramer()
        var records: [Data] = []
        for byte in first { records += framer.append(Data([byte])) }
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(try JSONDecoder().decode(JSONValue.self, from: records[0])["text"], .string("a\u{2028}b\u{2029}c雪"))
        XCTAssertEqual(framer.append(second + second + Data("partial".utf8)), [Data(second.dropLast()), Data(second.dropLast())])
        XCTAssertEqual(framer.append(Data("\n".utf8)), [Data("partial".utf8)])
    }

    func testResponseMatchingOutOfOrderAndEventsDoNotConsumeCommands() {
        var matcher = ResponseMatcher<Int>()
        matcher.insert(1, id: "first")
        matcher.insert(2, id: "second")
        XCTAssertNil(matcher.match(.object(["type": .string("event"), "id": .string("first")])))
        XCTAssertNil(matcher.match(.object(["type": .string("response")])))
        XCTAssertNil(matcher.match(.object(["type": .string("response"), "id": .string("unknown")])))
        let second = JSONValue.object(["type": .string("response"), "id": .string("second")])
        XCTAssertEqual(matcher.match(second), 2)
        XCTAssertNil(matcher.match(second))
        XCTAssertEqual(matcher.match(.object(["type": .string("response"), "id": .string("first")])), 1)
        matcher.insert(3, id: "pending")
        XCTAssertEqual(matcher.drain(), [3])
        XCTAssertTrue(matcher.drain().isEmpty)
    }

    func testPathResolutionUsesLoginAndCommonDirectories() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let login = root.appending(path: "login"), common = root.appending(path: "common")
        for directory in [login, common] { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
        func makeExecutable(_ url: URL) throws {
            try Data("#!/bin/sh\n".utf8).write(to: url)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
        let pi = common.appending(path: "pi"), node = login.appending(path: "node")
        try makeExecutable(pi)
        XCTAssertThrowsError(try ExecutableResolver.resolve(loginPath: login.path, inheritedPath: "", common: [common.path])) { error in
            guard case EngineError.missingNode = error else { return XCTFail("Expected missing Node") }
        }
        try makeExecutable(node)
        let resolved = try ExecutableResolver.resolve(loginPath: login.path, inheritedPath: login.path, common: [common.path])
        XCTAssertEqual(resolved.pi.path, pi.path)
        XCTAssertEqual(resolved.node.path, node.path)
        XCTAssertEqual(resolved.path, "\(login.path):\(common.path)")
        XCTAssertThrowsError(try ExecutableResolver.resolve(loginPath: login.path, inheritedPath: "", common: [])) { error in
            guard case EngineError.missingPi = error else { return XCTFail("Expected missing Pi") }
        }
    }

    @MainActor func testLiveListModels() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LITECHAT_LIVE"] == "1", "Set LITECHAT_LIVE=1 to run against Pi")
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let client = EngineClient(configuration: .init(sessionDirectory: root.appending(path: "sessions")))
        defer { client.stop(); try? FileManager.default.removeItem(at: root) }
        try await client.start()
        XCTAssertGreaterThan(client.models.count, 0)
        XCTAssertEqual(client.state, .ready(modelCount: client.models.count))
        client.stop()
        XCTAssertEqual(client.state, .stopped)
    }
}
