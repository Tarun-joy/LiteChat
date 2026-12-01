import AppKit
import XCTest
@testable import LiteChat
@testable import LiteChatCore

final class ThemeTests: XCTestCase {
    func testAllThemeTextMeetsAA() {
        func luminance(_ rgb: UInt32) -> Double {
            let components = [16, 8, 0].map { shift -> Double in
                let c = Double((rgb >> shift) & 255) / 255
                return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * components[0] + 0.7152 * components[1] + 0.0722 * components[2]
        }
        for theme in ChatTheme.allCases {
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

    @MainActor func testNativeMenuImagesCarryOriginalColour() throws {
        let suite = "ThemeMenuTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = ChatSettings(defaults: defaults)
        settings.theme = .midnight
        settings.accent = "123456"
        let coordinator = AppearanceMenuButton(settings: settings, dark: true, openSettings: {}).makeCoordinator()
        let menu = coordinator.menu()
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
        for theme in ChatTheme.allCases {
            let item = try XCTUnwrap(menu.item(withTitle: theme.rawValue))
            let image = try XCTUnwrap(item.image)
            XCTAssertFalse(image.isTemplate)
            XCTAssertEqual(image.size, NSSize(width: 14, height: 14))
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation)))
            let palette = ThemePalette.resolve(theme, systemDark: false)
            let second = theme == .system ? ThemePalette.resolve(.dark, systemDark: true).window : palette.accent
            let w = bitmap.pixelsWide, h = bitmap.pixelsHigh
            // NSBitmapImageRep rows start at the top. Both colours reach the edges.
            try assertPixel(bitmap, x: w / 4, y: h / 4, rgb: palette.window)
            try assertPixel(bitmap, x: w * 3 / 4, y: h * 3 / 4, rgb: second)
            try assertPixel(bitmap, x: 0, y: h / 2, rgb: palette.window)
            try assertPixel(bitmap, x: w - 1, y: h / 2, rgb: second)
            XCTAssertLessThan(try XCTUnwrap(bitmap.colorAt(x: 0, y: 0)).alphaComponent, 0.5)
            XCTAssertEqual(item.state, theme == .midnight ? .on : .off)
        }
        let blue = try XCTUnwrap(menu.item(withTitle: "Blue")?.image)
        XCTAssertFalse(blue.isTemplate)
        XCTAssertEqual(blue.size, NSSize(width: 14, height: 14))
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
            let item = try XCTUnwrap(menu.item(withTitle: name))
            let image = try XCTUnwrap(item.image)
            XCTAssertFalse(image.isTemplate)
            XCTAssertEqual(image.size, NSSize(width: 14, height: 14))
            let tile = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation)))
            try assertPixel(tile, x: 0, y: tile.pixelsHigh / 2, rgb: rgb)
            try assertPixel(tile, x: tile.pixelsWide * 3 / 4, y: tile.pixelsHigh * 3 / 4, rgb: rgb)
            XCTAssertEqual(item.state, name == "Custom" ? .on : .off)
        }
        XCTAssertNotNil(menu.item(withTitle: "Settings…")?.image)
        settings.accent = nil
        let defaultMenu = coordinator.menu()
        XCTAssertEqual(defaultMenu.item(withTitle: "Default")?.state, .on)
        XCTAssertNil(defaultMenu.item(withTitle: "Custom"))
    }
}
