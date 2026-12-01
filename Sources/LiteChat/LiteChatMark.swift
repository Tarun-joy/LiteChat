import SwiftUI
import LiteChatCore

extension EnvironmentValues {
    // Snapshots supply the source resource directory instead of an app bundle.
    @Entry var liteChatLogoDirectory: URL? = nil
}

struct LiteChatMark: View {
    let size: CGFloat
    @Environment(\.chatColours) private var colours
    @Environment(\.liteChatLogoDirectory) private var directory

    var body: some View {
        if let directory = directory ?? LiteChatLogo.directory(),
           let image = LiteChatLogo.load(from: directory) {
            Image(nsImage: image)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .foregroundStyle(colours.accent)
                .accessibilityHidden(true)
        }
    }
}
