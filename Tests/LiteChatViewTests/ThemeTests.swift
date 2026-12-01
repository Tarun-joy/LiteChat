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
        let coordinator = AppearanceMenuButton(settings: settings, dark: true, openSettings: {}).makeCoordinator()
        let menu = coordinator.menu()
        for theme in ChatTheme.allCases {
            let item = try XCTUnwrap(menu.item(withTitle: theme.rawValue))
            XCTAssertFalse(try XCTUnwrap(item.image).isTemplate)
        }
        let blue = try XCTUnwrap(menu.item(withTitle: "Blue")?.image)
        XCTAssertFalse(blue.isTemplate)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(blue.tiffRepresentation)))
        let pixel = try XCTUnwrap(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(pixel.blueComponent - pixel.redComponent, 0.65)
        let forest = try XCTUnwrap(menu.item(withTitle: "Forest")?.image)
        let tile = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(forest.tiffRepresentation)))
        let centre = try XCTUnwrap(tile.colorAt(x: tile.pixelsWide / 2, y: tile.pixelsHigh / 2)?.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(centre.greenComponent - centre.redComponent, 0.08)
    }
}
