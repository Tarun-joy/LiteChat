import AppKit

/// Resources are copied directly into Contents/Resources, without Bundle.module fallback.
@MainActor public enum ProviderIcons {
    public static func directory(in bundle: Bundle = .main) -> URL? {
        bundle.resourceURL?.appending(path: "Icons", directoryHint: .isDirectory)
    }

    public static func load(filename: String, from directory: URL, template: Bool) -> NSImage? {
        guard let image = NSImage(contentsOf: directory.appending(path: filename)), image.isValid else { return nil }
        image.isTemplate = template
        return image
    }
}
