import SwiftUI
import LiteChatCore

struct ChatColours {
    let dark: Bool
    var overrideAccent: Color? = nil
    private func colour(_ darkHex: UInt32, _ lightHex: UInt32) -> Color { Self.rgb(dark ? darkHex : lightHex) }
    var window: Color { colour(0x1F1F1E, 0xFAF9F5) }
    var sidebar: Color { colour(0x262624, 0xF0EEE6) }
    var surface: Color { colour(0x30302E, 0xFFFFFF) }
    var border: Color { colour(0x3E3E3A, 0xE3E1D8) }
    var text: Color { colour(0xF2F1EC, 0x1F1F1E) }
    var secondary: Color { colour(0x9C9A92, 0x6E6C66) }
    var accent: Color { overrideAccent ?? colour(0xD97757, 0xC96442) }
    var selection: Color { colour(0x3A3A37, 0xE6E3D9) }
    var danger: Color { colour(0xE5534B, 0xC93C37) }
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
    @Entry var chatAccent: Color? = nil
    var chatColours: ChatColours { ChatColours(dark: colorScheme == .dark, overrideAccent: chatAccent) }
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
