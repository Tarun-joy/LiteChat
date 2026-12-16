import SwiftUI
import LiteChatCore

struct ThemePalette: Equatable, Sendable {
    let window: UInt32, surface: UInt32, border: UInt32, text: UInt32
    let secondary: UInt32, accent: UInt32, selection: UInt32, danger: UInt32

    static func resolve(_ theme: ChatTheme, systemDark: Bool) -> Self {
        switch theme {
        case .midnight: .init(window: 0x19212E, surface: 0x263345, border: 0x39495D, text: 0xE7EDF5, secondary: 0xA8B8CC, accent: 0x8BB8E8, selection: 0x344760, danger: 0xFF918C)
        case .forest: .init(window: 0x202B26, surface: 0x2D3C34, border: 0x415448, text: 0xEDF2E8, secondary: 0xB0C1B3, accent: 0x9FC69B, selection: 0x405449, danger: 0xF69D91)
        case .sand: .init(window: 0xF4EBDC, surface: 0xFFF8EB, border: 0xD9C9AF, text: 0x342B21, secondary: 0x6D5C48, accent: 0x986333, selection: 0xE6D5BA, danger: 0xA63832)
        case .rose: .init(window: 0xF8EEF0, surface: 0xFFF8FA, border: 0xE5CDD4, text: 0x3B2931, secondary: 0x795764, accent: 0xA35475, selection: 0xECD5DC, danger: 0xAD354D)
        default:
            (theme.fixedDark ?? systemDark)
                ? .init(window: 0x1F1F1E, surface: 0x30302E, border: 0x3E3E3A, text: 0xF2F1EC, secondary: 0x9C9A92, accent: 0xD97757, selection: 0x3A3A37, danger: 0xE5534B)
                : .init(window: 0xFAF9F5, surface: 0xFFFFFF, border: 0xE3E1D8, text: 0x1F1F1E, secondary: 0x6E6C66, accent: 0xC96442, selection: 0xE6E3D9, danger: 0xC93C37)
        }
    }
}

struct ChatColours {
    let dark: Bool
    var theme: ChatTheme = .system
    var overrideAccent: Color? = nil
    var piPalette: ThemePalette? = nil
    var palette: ThemePalette { piPalette ?? .resolve(theme, systemDark: dark) }
    var window: Color { Self.rgb(palette.window) }
    var surface: Color { Self.rgb(palette.surface) }
    var border: Color { Self.rgb(palette.border) }
    var text: Color { Self.rgb(palette.text) }
    var secondary: Color { Self.rgb(palette.secondary) }
    var accent: Color { overrideAccent ?? Self.rgb(palette.accent) }
    var selection: Color { Self.rgb(palette.selection) }
    var danger: Color { Self.rgb(palette.danger) }
    static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
    static func tag(_ colour: ChatColour) -> Color {
        let hex: UInt32 = switch colour {
        case .yellow: 0xE7C65F
        case .green: 0x8BB98A
        case .blue: 0x80A9D2
        case .pink: 0xDB98AD
        case .purple: 0xB09BD3
        case .grey: 0xA0A09D
        }
        return rgb(hex)
    }
}

extension EnvironmentValues {
    @Entry var chatTheme: ChatTheme = .system
    @Entry var chatAccent: Color? = nil
    @Entry var piPalette: ThemePalette? = nil
    var chatColours: ChatColours {
        ChatColours(dark: piPalette?.isDark ?? chatTheme.fixedDark ?? (colorScheme == .dark),
                    theme: chatTheme, overrideAccent: chatAccent, piPalette: piPalette)
    }
}

struct ChatAppearance: ViewModifier {
    @Environment(\.chatColours) private var colours
    func body(content: Content) -> some View {
        content.font(.system(size: 14, weight: .regular)).foregroundStyle(colours.text)
            .tint(colours.accent).background(colours.window)
    }
}

extension View {
    func chatAppearance() -> some View { modifier(ChatAppearance()) }
    func chatCard(radius: CGFloat, fill: Color, border: Color) -> some View {
        background(fill, in: RoundedRectangle(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(border, lineWidth: 1) }
    }
}
