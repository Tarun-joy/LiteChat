import AppKit
import XCTest
@testable import LiteChat
@testable import LiteChatCore

final class ComposerToolsMenuTests: XCTestCase {
    @MainActor func testNativeMenuImagesAndToolsSwitch() throws {
        var selected: ChatTools?
        var attached = false
        let coordinator = ComposerToolsMenu(tools: ChatTools(), canChange: true,
                                            attach: { attached = true }, selectTools: { selected = $0 }).makeCoordinator()
        let menu = coordinator.menu()
        XCTAssertEqual(menu.items.map(\.title), ["Attach Files…", "", "Tools", "Permission"])
        XCTAssertTrue(menu.items[1].isSeparatorItem)
        for name in ["Attach Files…", "Tools", "Permission"] {
            XCTAssertNotNil(menu.item(withTitle: name)?.image, name)
        }
        let attach = try XCTUnwrap(menu.item(withTitle: "Attach Files…"))
        XCTAssertEqual(attach.keyEquivalent, "u")
        XCTAssertEqual(attach.keyEquivalentModifierMask, .command)
        coordinator.attachFiles()
        XCTAssertTrue(attached)

        let tools = try XCTUnwrap(menu.item(withTitle: "Tools"))
        let row = try XCTUnwrap(tools.view)
        XCTAssertNotNil(row.subviews.first { $0 is NSImageView })
        let toggle = try XCTUnwrap(row.subviews.compactMap { $0 as? NSSwitch }.first)
        XCTAssertTrue(toggle.isEnabled)
        XCTAssertEqual(toggle.state, .off)
        let permission = try XCTUnwrap(menu.item(withTitle: "Permission"))
        let choices = try XCTUnwrap(permission.submenu).items
        XCTAssertEqual(choices.map(\.title), ["Read only", "Read & write"])
        XCTAssertEqual(choices.map(\.state), [.on, .off])
        XCTAssertFalse(permission.isEnabled)
        XCTAssertTrue(choices.allSatisfy { !$0.isEnabled })
        toggle.state = .on
        XCTAssertTrue(toggle.sendAction(toggle.action, to: toggle.target))
        XCTAssertEqual(selected, ChatTools(enabled: true, permission: .readOnly))

        coordinator.parent = ComposerToolsMenu(tools: ChatTools(enabled: true, permission: .readWrite), canChange: true,
                                               attach: {}, selectTools: { selected = $0 })
        let enabledMenu = coordinator.menu()
        let enabledPermission = try XCTUnwrap(enabledMenu.item(withTitle: "Permission"))
        XCTAssertTrue(enabledPermission.isEnabled)
        let enabledChoices = try XCTUnwrap(enabledPermission.submenu).items
        XCTAssertTrue(enabledChoices.allSatisfy(\.isEnabled))
        XCTAssertEqual(enabledChoices.map(\.state), [.off, .on])
        coordinator.selectPermission(enabledChoices[0])
        XCTAssertEqual(selected, ChatTools(enabled: true, permission: .readOnly))

        coordinator.parent = ComposerToolsMenu(tools: ChatTools(enabled: true, permission: .readWrite), canChange: false,
                                               attach: {}, selectTools: { selected = $0 })
        let busyMenu = coordinator.menu()
        let busyTools = try XCTUnwrap(busyMenu.item(withTitle: "Tools"))
        let busyToggle = try XCTUnwrap(busyTools.view?.subviews.compactMap { $0 as? NSSwitch }.first)
        XCTAssertEqual(busyToggle.state, .on)
        XCTAssertFalse(busyToggle.isEnabled)
        XCTAssertFalse(busyTools.isEnabled)
        XCTAssertFalse(try XCTUnwrap(busyMenu.item(withTitle: "Permission")).isEnabled)
        XCTAssertTrue(try XCTUnwrap(busyMenu.item(withTitle: "Attach Files…")).isEnabled)
    }
}
