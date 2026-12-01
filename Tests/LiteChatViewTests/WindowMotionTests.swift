import AppKit
import XCTest
@testable import LiteChat
@testable import LiteChatCore

final class WindowMotionTests: XCTestCase {
    @MainActor func testManualSidebarRevealGrowsOnlyWhenNeeded() throws {
        let screen = try XCTUnwrap(NSScreen.main)
        let available = screen.visibleFrame
        try XCTSkipUnless(available.width >= 900)
        let window = NSWindow(contentRect: NSRect(x: available.maxX - 480, y: available.minY, width: 480, height: 400), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let sizing = MainSplitSizing(); sizing.window = window
        XCTAssertTrue(sizing.makeRoomForSidebar())
        XCTAssertEqual(window.frame.width, 741, accuracy: 1)
        XCTAssertLessThanOrEqual(window.frame.maxX, available.maxX)
        let frame = window.frame
        XCTAssertTrue(sizing.makeRoomForSidebar())
        XCTAssertEqual(window.frame, frame)
    }

    @MainActor func testPopOutMovePersistence() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let suite = "LiteChatMotion.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: root) }
        let session = WindowSession(configuration: .init(sessionDirectory: root.appending(path: "sessions")), store: try HistoryStore(url: root.appending(path: "index.sqlite")), defaults: defaults)
        let row = HistoryChat(title: "Motion test", sessionPath: "/example", provider: "example", modelID: "example")
        let persistence = PopOutPersistence(defaults: defaults)
        var writes = 0
        var controller: PopOutController!
        controller = PopOutController(session: session, chat: row, placement: nil, settings: ChatSettings(defaults: defaults), icons: nil, changed: {
            writes += 1
            persistence.save([controller.placement])
        }, closed: {}, historyChanged: {}, models: { _ in })
        defer { controller.window.close(); controller = nil }
        let toolbar = try XCTUnwrap(controller.window.toolbar)
        XCTAssertEqual(controller.window.title, row.title)
        XCTAssertEqual(controller.window.toolbarStyle, .unified)
        XCTAssertEqual(controller.window.titlebarSeparatorStyle, .none)
        if #available(macOS 26, *) {
            let accessories = controller.window.titlebarAccessoryViewControllers
            let title = try XCTUnwrap(accessories.first { $0.layoutAttribute == .left })
            let pin = try XCTUnwrap(accessories.first { $0.layoutAttribute == .right }?.view as? NSButton)
            XCTAssertGreaterThan(title.view.frame.width, 0)
            XCTAssertFalse(pin.isBordered)
            XCTAssertEqual(pin.toolTip, "Float on Top")
            XCTAssertTrue(toolbar.items.isEmpty)
            XCTAssertEqual(pin.action, NSSelectorFromString("toggleFloating"))
            let titleFrame = title.view.convert(title.view.bounds, to: nil)
            let pinFrame = pin.convert(pin.bounds, to: nil)
            let lights = try XCTUnwrap(controller.window.standardWindowButton(.closeButton))
            let lightsFrame = lights.convert(lights.bounds, to: nil)
            print("Header frames: title \(titleFrame), pin \(pinFrame), traffic lights \(lightsFrame)")
            XCTAssertEqual(titleFrame.midY, lightsFrame.midY, accuracy: 3)
            XCTAssertEqual(pinFrame.midY, lightsFrame.midY, accuracy: 3)
        } else {
            XCTAssertTrue(toolbar.items.contains { $0.itemIdentifier.rawValue == "ChatTitle" })
            let pin = try XCTUnwrap(toolbar.items.first { $0.itemIdentifier.rawValue == "FloatOnTop" })
            XCTAssertEqual(pin.label, "Float on Top")
        }
        let start = controller.window.frame.origin
        for i in 1...120 {
            controller.window.setFrameOrigin(NSPoint(x: start.x + CGFloat(i % 40), y: start.y))
        }
        XCTAssertEqual(writes, 0)
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(writes, 1)
        print("Pop-out: \(writes) placement saves for 120 position changes")
        XCTAssertEqual(persistence.load(), [controller.placement])
    }
}
