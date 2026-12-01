import XCTest
@testable import LiteChatCore

final class AppUpdateTests: XCTestCase {
    private func release(tag: String = "v1.10", draft: Bool = false, prerelease: Bool = false, includeDMG: Bool = true) throws -> UpdateRelease {
        let other = #"{"name":"Source.zip","browser_download_url":"https://example.com/Source.zip"}"#
        let dmg = #"{"name":"LiteChat.dmg","browser_download_url":"https://example.com/LiteChat.dmg"}"#
        let assets = includeDMG ? "\(other),\(dmg)" : other
        return try JSONDecoder().decode(UpdateRelease.self, from: Data("""
        {"tag_name":"\(tag)","draft":\(draft),"prerelease":\(prerelease),"assets":[\(assets)]}
        """.utf8))
    }

    func testNumericVersionCompare() {
        XCTAssertTrue(UpdateRelease.isNewer("1.10", than: "1.9"))
        XCTAssertTrue(UpdateRelease.isNewer("2.0", than: "1.99"))
        XCTAssertFalse(UpdateRelease.isNewer("1.9", than: "1.10"))
        XCTAssertFalse(UpdateRelease.isNewer("1.1", than: "1.1"))
    }

    func testReleaseJSONAndAssetSelection() throws {
        let latest = try release()
        XCTAssertEqual(latest.version, "1.10")
        XCTAssertEqual(latest.dmg?.name, "LiteChat.dmg")
        XCTAssertEqual(latest.dmg?.browserDownloadURL.absoluteString, "https://example.com/LiteChat.dmg")
        XCTAssertEqual(try release(tag: "1.2").version, "1.2")
        XCTAssertNil(try release(includeDMG: false).dmg)
    }

    func testUpdateDecision() throws {
        XCTAssertEqual(try release().decision(currentVersion: "1.9"), .download(URL(string: "https://example.com/LiteChat.dmg")!))
        XCTAssertEqual(try release().decision(currentVersion: "1.10"), .upToDate)
        XCTAssertEqual(try release().decision(currentVersion: "2.0"), .upToDate)
        XCTAssertEqual(try release(draft: true).decision(currentVersion: "1.9"), .upToDate)
        XCTAssertEqual(try release(prerelease: true).decision(currentVersion: "1.9"), .upToDate)
        XCTAssertEqual(try release(includeDMG: false).decision(currentVersion: "1.9"), .missingAsset)
    }

    @MainActor func testLocalFeed() async throws {
        let fixture = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: fixture) }
        try Data(#"{"tag_name":"v1.1","draft":false,"prerelease":false,"assets":[{"name":"LiteChat.dmg","browser_download_url":"file:///tmp/LiteChat.dmg"}]}"#.utf8).write(to: fixture)
        let latest = try await AppUpdate(feed: fixture).latestRelease()
        XCTAssertEqual(latest.decision(currentVersion: "1.0"), .download(URL(fileURLWithPath: "/tmp/LiteChat.dmg")))
    }

    @MainActor func testLiveRelease() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LITECHAT_LIVE"] == "1")
        let latest = try await AppUpdate().latestRelease()
        XCTAssertFalse(latest.draft)
        XCTAssertFalse(latest.prerelease)
        XCTAssertNotNil(latest.dmg)
        XCTAssertFalse(latest.version.isEmpty)
    }
}
