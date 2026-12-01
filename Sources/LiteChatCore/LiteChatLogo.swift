import AppKit

@MainActor public enum LiteChatLogo {
    public static func directory(in bundle: Bundle = .main) -> URL? {
        bundle.resourceURL?.appending(path: "Logo", directoryHint: .isDirectory)
    }

    public static func load(from directory: URL) -> NSImage? {
        ProviderIcons.load(filename: "glyph.svg", from: directory, template: true)
    }
}
