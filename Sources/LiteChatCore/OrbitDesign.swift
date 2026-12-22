import Foundation

/// Stable shader IDs. Earth–Moon is the existing Orbit Geometry scene.
public enum OrbitDesign: Int, CaseIterable, Codable, Sendable {
    case original = 0, venus = 1, jupiter = 2, saturn = 3, mars = 4, neptune = 5, binary = 6, solar = 7

    public var name: String {
        switch self {
        case .original: "Earth–Moon"
        case .venus: "Venus Rose"
        case .jupiter: "Jupiter Symphony"
        case .saturn: "Saturn Mandala"
        case .mars: "Mars Bloom"
        case .neptune: "Neptune Lotus"
        case .binary: "Binary Stars"
        case .solar: "Solar Mandala"
        }
    }

    // Matches the solar system material indices in FlightShader.
    public enum Centre: Int, CaseIterable, Codable, Sendable {
        case sun = 0, mercury, venus, earth, mars, jupiter, saturn, uranus, neptune
        public var name: String { String(describing: self).capitalized }
    }

    public enum Palette: String, CaseIterable, Codable, Sendable {
        case dawn = "Dawn", frost = "Frost", amber = "Amber", iris = "Iris", mint = "Mint", rose = "Rose"
    }

    public struct Style: Equatable, Codable, Sendable {
        public var centre: Centre
        public var palette: Palette
        public var speed = 1.0
        public var radius = 1.0
        public var trail = 1.0
        public var planets = 8
    }

    public var defaults: Style {
        switch self {
        case .original: Style(centre: .sun, palette: .dawn)
        case .venus: Style(centre: .sun, palette: .rose)
        case .jupiter: Style(centre: .jupiter, palette: .mint)
        case .saturn: Style(centre: .saturn, palette: .amber)
        case .mars: Style(centre: .mars, palette: .rose)
        case .neptune: Style(centre: .neptune, palette: .frost)
        case .binary: Style(centre: .sun, palette: .iris)
        case .solar: Style(centre: .sun, palette: .dawn)
        }
    }

    public var hasSelectableCentre: Bool { self != .original && self != .binary }
}
