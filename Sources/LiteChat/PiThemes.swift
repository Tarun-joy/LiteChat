import Foundation
import LiteChatCore
import Observation

/// A snapshot keeps filesystem access out of SwiftUI rendering and SQLite lookups.
@MainActor @Observable final class PiThemes {
    static let shared = PiThemes()
    private(set) var palettes = PiThemes.load()

    static func ordered(_ palettes: [ChatTheme: ThemePalette]) -> [ChatTheme] {
        palettes.keys.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func refresh() {
        let updated = Self.load()
        if updated != palettes { palettes = updated }
    }

    nonisolated static func load(from directory: URL = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: ".pi/agent/themes")) -> [ChatTheme: ThemePalette] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles) else { return [:] }
        var result = [ChatTheme: ThemePalette]()
        for file in files.sorted(by: { $0.path < $1.path }) where file.pathExtension.lowercased() == "json" {
            guard let info = try? file.resourceValues(forKeys: keys), info.isRegularFile == true,
                  info.isSymbolicLink != true, let size = info.fileSize, size <= 262_144,
                  let data = try? Data(contentsOf: file),
                  let source = try? JSONDecoder().decode(PiThemeFile.self, from: data),
                  let theme = ChatTheme(rawValue: "pi:" + source.name.trimmingCharacters(in: .whitespacesAndNewlines)),
                  result[theme] == nil, let palette = source.palette else { continue }
            result[theme] = palette
        }
        return result
    }
}

private struct PiThemeFile: Decodable {
    let name: String
    let vars: [String: String]?
    let colors: [String: String]
    let export: [String: String]?

    private func rgb(_ value: String?) -> UInt32? {
        var current = value
        var seen = Set<String>()
        while let key = current, seen.insert(key).inserted {
            if key.hasPrefix("#"), key.count == 7 { return UInt32(key.dropFirst(), radix: 16) }
            current = vars?[key]
        }
        return nil
    }

    var palette: ThemePalette? {
        guard let window = rgb(export?["pageBg"]) ?? rgb(vars?["bg"]),
              let surface = rgb(export?["cardBg"]) ?? rgb(colors["userMessageBg"]),
              let text = rgb(colors["text"]), let accent = rgb(colors["accent"]) else { return nil }
        let backgrounds = [window, surface].map(ThemePalette.luminance)
        // Keep Pi colours when readable. Lift or darken low-contrast text just enough for both surfaces.
        func readable(_ colour: UInt32) -> UInt32? {
            let target = backgrounds[0] < 0.179 ? 255 : 0
            for step in 0...32 {
                var candidate: UInt32 = 0
                for shift in [16, 8, 0] {
                    let channel = Int((colour >> shift) & 255)
                    candidate |= UInt32((channel * (32 - step) + target * step) / 32) << shift
                }
                let l = ThemePalette.luminance(candidate)
                if backgrounds.allSatisfy({ (max(l, $0) + 0.05) / (min(l, $0) + 0.05) >= 4.5 }) { return candidate }
            }
            return nil
        }
        guard let body = readable(text) else { return nil }
        return ThemePalette(window: window, surface: surface, border: rgb(colors["border"]) ?? surface,
            text: body, secondary: readable(rgb(colors["muted"]) ?? text) ?? body,
            accent: readable(accent) ?? body,
            selection: rgb(colors["selectedBg"]) ?? rgb(export?["infoBg"]) ?? surface,
            danger: readable(rgb(colors["error"]) ?? 0xE5534B) ?? body)
    }
}

extension ThemePalette {
    static func luminance(_ rgb: UInt32) -> Double {
        func channel(_ shift: Int) -> Double {
            let c = Double((rgb >> shift) & 255) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }
    var isDark: Bool { Self.luminance(window) < Self.luminance(text) }
}
