import AppKit
import XCTest
@testable import LiteChat
@testable import LiteChatCore

final class ThemeTests: XCTestCase {
    @MainActor func testAppearancePlacementUsesAnchorDisplayAndLeavesRoomForControls() {
        let visible = CGRect(x: -1440, y: 1117, width: 1440, height: 900)
        func placement(x: CGFloat, y: CGFloat, flipped: Bool = true) -> AppearancePlacement {
            let anchor = CGRect(x: visible.minX + x, y: visible.minY + y, width: 24, height: 24)
            return AppearancePlacement(anchor: anchor, visible: visible, flipped: flipped, size: CinemaPicker.preferredSize)
        }
        XCTAssertEqual(placement(x: 40, y: 10).edge, .minY)
        XCTAssertEqual(placement(x: 40, y: 10, flipped: false).edge, .maxY)
        XCTAssertEqual(placement(x: 1380, y: 850).edge, .maxY)
        XCTAssertEqual(placement(x: 90, y: 410).edge, .maxX)
        XCTAssertEqual(placement(x: 1370, y: 410).edge, .minX)

        let small = CGRect(x: 0, y: 0, width: 760, height: 580)
        let centred = CGRect(x: 368, y: 278, width: 24, height: 24)
        let layout = AppearancePlacement(anchor: centred, visible: small, flipped: true, size: CinemaPicker.preferredSize)
        XCTAssertLessThan(layout.height, small.maxY - centred.maxY)
        XCTAssertGreaterThan(layout.height, 180)
    }

    @MainActor func testPiDiscoverySearchAndSafeFallbacks() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        XCTAssertTrue(PiThemes.load(from: directory).isEmpty)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "theme.json")
        let json = ##"""
        {"name":"morning-mist","vars":{"ink":"#242424","link":"#204080"},
         "colors":{"text":"ink","accent":"link","muted":"#dddddd","selectedBg":"#e6ebfe"},
         "export":{"pageBg":"#fafafa","cardBg":"#ffffff"}}
        """##
        try Data(json.utf8).write(to: file)
        try Data("invalid".utf8).write(to: directory.appending(path: "bad.json"))
        let catalog = PiThemes.load(from: directory)
        let theme = try XCTUnwrap(ChatTheme(rawValue: "pi:morning-mist"))
        XCTAssertEqual(ThemeBrowser.matches("Morning mist", in: ChatTheme.builtIns + Array(catalog.keys)), [theme])
        let palette = try XCTUnwrap(catalog[theme])
        XCTAssertFalse(palette.isDark)
        XCTAssertEqual(palette.text, 0x242424)
        XCTAssertEqual(palette.accent, 0x204080)
        XCTAssertEqual(palette.selection, 0xe6ebfe)
        XCTAssertLessThan(ThemePalette.luminance(palette.secondary), 0.18)
        try Data(json.replacingOccurrences(of: "#242424", with: "ink").utf8).write(to: file)
        XCTAssertTrue(PiThemes.load(from: directory).isEmpty)
    }

    func testInstalledPiThemes() throws {
        guard let expected = ProcessInfo.processInfo.environment["LITECHAT_PI_THEME_COUNT"].flatMap(Int.init)
        else { throw XCTSkip("Set LITECHAT_PI_THEME_COUNT to verify local Pi themes") }
        let palettes = PiThemes.load()
        XCTAssertEqual(palettes.count, expected)
        for (theme, palette) in palettes {
            for fg in [palette.text, palette.secondary, palette.accent, palette.danger] {
                for bg in [palette.window, palette.surface] {
                    let a = ThemePalette.luminance(fg), b = ThemePalette.luminance(bg)
                    XCTAssertGreaterThanOrEqual((max(a, b) + 0.05) / (min(a, b) + 0.05), 4.5, theme.name)
                }
            }
        }
    }

    func testAllThemeTextMeetsAA() {
        func luminance(_ rgb: UInt32) -> Double {
            let components = [16, 8, 0].map { shift -> Double in
                let c = Double((rgb >> shift) & 255) / 255
                return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * components[0] + 0.7152 * components[1] + 0.0722 * components[2]
        }
        for theme in ChatTheme.builtIns {
            for dark in [true, false] {
                let p = ThemePalette.resolve(theme, systemDark: dark)
                for foreground in [p.text, p.secondary] {
                    for background in [p.window, p.surface] {
                        let a = luminance(foreground), b = luminance(background)
                        XCTAssertGreaterThanOrEqual((max(a, b) + 0.05) / (min(a, b) + 0.05), 4.5, theme.rawValue)
                    }
                }
            }
        }
    }

    @MainActor func testChatAppearanceMenuPalettesAndReset() throws {
        _ = NSApplication.shared // NSMenu dispatch needs an application even when running this test alone.
        let suite = "ChatAppearanceMenuTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = ChatSettings(defaults: defaults)
        settings.theme = .paper; settings.accent = "34C759"
        var row = HistoryChat(title: "Chat", sessionPath: "/saved", provider: "p", modelID: "m", theme: .forest, accent: "007AFF")
        func coordinator() -> AppearanceMenuButton.Coordinator {
            AppearanceMenuButton(settings: settings, dark: false, chat: row, changeChat: { theme, accent, cinema in
                row.theme = theme; row.accent = accent; row.cinema = cinema
            }).makeCoordinator()
        }
        let actions = coordinator()
        let menu = actions.menu()
        XCTAssertEqual(menu.items.map(\.title), ["Theme", "Accent Colour", "Cinematic…", "", "Use App Default"])
        XCTAssertTrue(menu.items[3].isSeparatorItem)
        XCTAssertEqual(menu.items[4].state, .off)
        for item in menu.items.prefix(2) {
            let palette = try XCTUnwrap(item.submenu?.items.first?.submenu)
            XCTAssertEqual(palette.presentationStyle, .palette)
            XCTAssertEqual(palette.selectionMode, .selectOne)
            XCTAssertTrue(palette.items.allSatisfy { $0.image?.isTemplate == false })
        }
        let theme = try XCTUnwrap(menu.items[0].submenu?.items.first?.submenu)
        let accent = try XCTUnwrap(menu.items[1].submenu?.items.first?.submenu)
        XCTAssertEqual(theme.items.filter { $0.state == .on }.map(\.title), ["Forest"])
        XCTAssertEqual(accent.items.filter { $0.state == .on }.map(\.title), ["Blue"])
        actions.menu(theme, willHighlight: theme.item(withTitle: "Rose"))
        XCTAssertEqual(settings.appearance(for: row).theme, .rose)
        XCTAssertEqual(settings.appearance(for: nil).theme, .paper)
        XCTAssertEqual(row.theme, .forest)
        actions.menu(accent, willHighlight: accent.item(withTitle: "Default"))
        XCTAssertEqual(settings.appearance(for: row).accent, "34C759")
        XCTAssertEqual(row.accent, "007AFF")
        actions.menu(accent, willHighlight: nil)
        XCTAssertEqual(settings.appearance(for: row).accent, "007AFF")
        theme.performActionForItem(at: ChatTheme.builtIns.firstIndex(of: .rose)!)
        XCTAssertEqual(row.theme, .rose)
        accent.performActionForItem(at: 0)
        XCTAssertNil(row.accent)
        menu.performActionForItem(at: 4)
        XCTAssertNil(row.theme); XCTAssertNil(row.accent)
        let resetActions = coordinator()
        let reset = resetActions.menu()
        XCTAssertEqual(reset.items[4].state, .on)
        XCTAssertTrue(try XCTUnwrap(reset.items[0].submenu?.items.first?.submenu).items.allSatisfy { $0.state == .off })
        XCTAssertEqual(reset.items[1].submenu?.items.first?.submenu?.item(withTitle: "Default")?.state, .on)
        XCTAssertEqual(settings.theme, .paper)
        XCTAssertEqual(settings.accent, "34C759")
    }

    @MainActor func testInlinePiRowsPreserveChatAndAppScopes() throws {
        _ = NSApplication.shared
        let suite = "InlineThemeMenu.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = ChatSettings(defaults: defaults)
        let themes = try (1...20).map { try XCTUnwrap(ChatTheme(rawValue: "pi:test-\($0)")) }
        let palette = ThemePalette.resolve(.forest, systemDark: true)
        let imported = Dictionary(uniqueKeysWithValues: themes.map { ($0, palette) })
        let global = AppearanceMenuButton(settings: settings, dark: true).makeCoordinator()
        func rows(_ actions: AppearanceMenuButton.Coordinator) throws -> [NSMenu] {
            let root = actions.menu(palettes: imported)
            let holder = try XCTUnwrap(root.item(withTitle: "Theme")?.submenu)
            return holder.items.compactMap(\.submenu)
        }
        let palettes = try rows(global)
        XCTAssertEqual(palettes.map { $0.items.count }, [9, 9, 9, 2])
        let tiles = palettes.dropFirst().flatMap(\.items)
        XCTAssertEqual(tiles.map(\.title), themes.map(\.name))
        XCTAssertTrue(tiles.allSatisfy { $0.image?.isTemplate == false && $0.toolTip == $0.title })
        let last = try XCTUnwrap(palettes.last)
        global.menu(last, willHighlight: last.items[1])
        XCTAssertEqual(settings.appearance(for: nil).theme, themes[19])
        XCTAssertEqual(ChatSettings(defaults: defaults).theme, .system)
        last.performActionForItem(at: 1)
        XCTAssertEqual(settings.theme, themes[19])

        var chat = HistoryChat(title: "Chat", sessionPath: "/saved", provider: "p", modelID: "m", accent: "007AFF")
        let local = AppearanceMenuButton(settings: settings, dark: true, chat: chat, changeChat: { theme, accent, cinema in
            chat.theme = theme; chat.accent = accent; chat.cinema = cinema
        }).makeCoordinator()
        let localRows = try rows(local)
        localRows[2].performActionForItem(at: 0)
        XCTAssertEqual(chat.theme, themes[9])
        XCTAssertEqual(chat.accent, "007AFF")
        XCTAssertEqual(settings.theme, themes[19])
        XCTAssertEqual(try rows(global).flatMap(\.items).filter { $0.state == .on }.map(\.title), ["test-20"])
    }

    @MainActor func testNativeMenuImagesCarryOriginalColour() throws {
        _ = NSApplication.shared
        let suite = "ThemeMenuTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = ChatSettings(defaults: defaults)
        settings.theme = .midnight
        settings.accent = "123456"
        var openedSettings = false
        let coordinator = AppearanceMenuButton(settings: settings, dark: true, openSettings: { openedSettings = true }).makeCoordinator()
        let menu = coordinator.menu()
        XCTAssertEqual(menu.items.map(\.title), ["Theme", "Accent Colour", "Cinematic…", "", "Check for Updates…", "Settings…"])
        XCTAssertTrue(menu.items[3].isSeparatorItem)
        XCTAssertNotNil(menu.items[0].image)
        XCTAssertNotNil(menu.items[1].image)
        XCTAssertTrue(menu.items[0].isEnabled)
        XCTAssertTrue(menu.items[1].isEnabled)
        XCTAssertNotNil(menu.items[0].submenu?.item(withTitle: "Search Themes…"))
        XCTAssertEqual(menu.items[1].submenu?.items.count, 1)
        let themeMenu = try XCTUnwrap(menu.items[0].submenu?.items.first?.submenu)
        let accentMenu = try XCTUnwrap(menu.items[1].submenu?.items.first?.submenu)
        for submenu in [themeMenu, accentMenu] {
            XCTAssertEqual(submenu.presentationStyle, .palette)
            XCTAssertEqual(submenu.selectionMode, .selectOne)
            for item in submenu.items { XCTAssertEqual(item.toolTip, item.title) }
        }
        XCTAssertEqual(themeMenu.items.map(\.title), ChatTheme.builtIns.map(\.rawValue))
        XCTAssertEqual(accentMenu.items.map(\.title), ["Default", "Orange", "Blue", "Purple", "Pink", "Green", "Graphite", "Custom"])
        let updates = try XCTUnwrap(menu.item(withTitle: "Check for Updates…"))
        XCTAssertNotNil(updates.image)
        XCTAssertNil(updates.target)
        XCTAssertEqual(updates.action, #selector(AppDelegate.checkForUpdates(_:)))
        XCTAssertNotNil(menu.item(withTitle: "Settings…")?.image)
        menu.performActionForItem(at: menu.indexOfItem(withTitle: "Settings…"))
        XCTAssertTrue(openedSettings)
        func assertPixel(_ bitmap: NSBitmapImageRep, x: Int, y: Int, rgb: UInt32, file: StaticString = #filePath, line: UInt = #line) throws {
            let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), file: file, line: line)
            XCTAssertEqual(pixel.alphaComponent, 1, accuracy: 0.02, file: file, line: line)
            // Compare against the centre of a solid tile rasterised on the same display,
            // since AppKit's image colour space can differ from the palette's sRGB.
            let reference = AppearanceTile.image(background: rgb)
            let rep = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(reference.tiffRepresentation)))
            let expected = try XCTUnwrap(rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh / 2)?.usingColorSpace(.sRGB))
            XCTAssertEqual(pixel.redComponent, expected.redComponent, accuracy: 0.02, file: file, line: line)
            XCTAssertEqual(pixel.greenComponent, expected.greenComponent, accuracy: 0.02, file: file, line: line)
            XCTAssertEqual(pixel.blueComponent, expected.blueComponent, accuracy: 0.02, file: file, line: line)
        }
        for theme in ChatTheme.builtIns {
            let item = try XCTUnwrap(themeMenu.item(withTitle: theme.rawValue))
            let image = try XCTUnwrap(item.image)
            XCTAssertFalse(image.isTemplate)
            XCTAssertEqual(image.size, NSSize(width: 16, height: 16))
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation)))
            let palette = ThemePalette.resolve(theme, systemDark: false)
            let w = bitmap.pixelsWide, h = bitmap.pixelsHigh
            // The window colour fills the centre, both halves and the edges.
            try assertPixel(bitmap, x: w / 2, y: h / 2, rgb: palette.window)
            try assertPixel(bitmap, x: w / 4, y: h / 4, rgb: palette.window)
            try assertPixel(bitmap, x: w * 3 / 4, y: h * 3 / 4, rgb: palette.window)
            try assertPixel(bitmap, x: 0, y: h / 2, rgb: palette.window)
            try assertPixel(bitmap, x: w - 1, y: h / 2, rgb: palette.window)
            XCTAssertLessThan(try XCTUnwrap(bitmap.colorAt(x: 0, y: 0)).alphaComponent, 0.5)
            XCTAssertEqual(item.state, theme == .midnight ? .on : .off)
        }
        let blue = try XCTUnwrap(accentMenu.item(withTitle: "Blue")?.image)
        XCTAssertFalse(blue.isTemplate)
        XCTAssertEqual(blue.size, NSSize(width: 16, height: 16))
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(blue.tiffRepresentation)))
        try assertPixel(bitmap, x: 0, y: bitmap.pixelsHigh / 2, rgb: 0x007AFF)
        let pixel = try XCTUnwrap(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(pixel.blueComponent - pixel.redComponent, 0.65)
        let accentQuarter = try XCTUnwrap(bitmap.colorAt(x: bitmap.pixelsWide / 6, y: bitmap.pixelsHigh / 6)?.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(accentQuarter.blueComponent - accentQuarter.redComponent, 0.65, "Accent fills the square rather than a small central dot")
        let corner = try XCTUnwrap(bitmap.colorAt(x: 0, y: 0))
        XCTAssertLessThan(corner.alphaComponent, 0.5, "Rounded corner remains transparent")
        for (name, rgb) in [("Default", ThemePalette.resolve(.midnight, systemDark: true).accent),
                            ("Orange", 0xD97757), ("Blue", 0x007AFF), ("Purple", 0xAF52DE),
                            ("Pink", 0xFF2D55), ("Green", 0x34C759), ("Graphite", 0x8E8E93), ("Custom", 0x123456)] {
            let item = try XCTUnwrap(accentMenu.item(withTitle: name))
            let image = try XCTUnwrap(item.image)
            XCTAssertFalse(image.isTemplate)
            XCTAssertEqual(image.size, NSSize(width: 16, height: 16))
            let tile = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation)))
            try assertPixel(tile, x: 0, y: tile.pixelsHigh / 2, rgb: rgb)
            try assertPixel(tile, x: tile.pixelsWide * 3 / 4, y: tile.pixelsHigh * 3 / 4, rgb: rgb)
            XCTAssertEqual(item.state, name == "Custom" ? .on : .off)
        }
        themeMenu.performActionForItem(at: ChatTheme.builtIns.firstIndex(of: .forest)!)
        XCTAssertEqual(settings.theme, .forest)
        accentMenu.performActionForItem(at: 2)
        XCTAssertEqual(settings.accent, "007AFF")
        let selectedMenu = coordinator.menu()
        XCTAssertEqual(selectedMenu.item(withTitle: "Theme")?.submenu?.items.first?.submenu?.item(withTitle: "Forest")?.state, .on)
        XCTAssertEqual(selectedMenu.item(withTitle: "Accent Colour")?.submenu?.items.first?.submenu?.item(withTitle: "Blue")?.state, .on)
        accentMenu.performActionForItem(at: 0)
        XCTAssertNil(settings.accent)
        let defaultMenu = try XCTUnwrap(coordinator.menu().item(withTitle: "Accent Colour")?.submenu?.items.first?.submenu)
        XCTAssertEqual(defaultMenu.item(withTitle: "Default")?.state, .on)
        XCTAssertNil(defaultMenu.item(withTitle: "Custom"))
    }
}
