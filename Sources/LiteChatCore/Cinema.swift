import Foundation

/// A nil chat override inherits the app setting. An explicit .off disables motion for that chat.
public struct Cinema: Codable, Equatable, Sendable {
    public enum Effect: String, CaseIterable, Codable, Sendable {
        case off = "Off", flow = "Infinity Flow", aurora = "Aurora", space = "Interstellar"
        case glass = "Liquid Glass", eclipse = "Solar Eclipse", ocean = "Ocean Depths"
        case rain = "Neon Rain", silk = "Silk", hole = "Black Hole"
        case solar = "Solar System"

        public var variants: [String] {
            switch self {
            case .off: []
            case .flow: ["Ribbon", "Vortex", "Möbius"]
            case .aurora: ["Arctic", "Nebula", "Borealis"]
            case .space: ["Stardust", "Galaxy", "Warp"]
            case .glass: ["Frosted", "Prism", "Mercury"]
            case .eclipse: ["Corona", "Twilight", "Totality"]
            case .ocean: ["Abyss", "Lagoon", "Bioluminescence"]
            case .rain: ["Tokyo", "Noir", "Cyberpunk"]
            case .silk: ["Satin", "Velvet", "Luminescent"]
            case .hole: ["Singularity", "Accretion", "Gravity"]
            case .solar: ["Orbit Geometry", "Solar Spiral", "Earth Zoom", "Jupiter Journey"]
            }
        }
    }

    public enum Variant: Int, CaseIterable, Codable, Sendable {
        case first, second, third, jupiter
        public static let standard: [Self] = [.first, .second, .third]
    }
    public var effect: Effect
    public var variant: Variant = .first
    public enum Mode: String, CaseIterable, Sendable {
        case classic = "Classic", cinematic = "Cinematic", adaptive = "Adaptive"
    }

    // Keep the previous effect and its controls intact when switching to a static theme.
    public var adaptive = true
    private var classic: Bool?
    private var overlayStrength: Double?

    public var mode: Mode {
        get { effect == .off || classic == true ? .classic : (adaptive ? .adaptive : .cinematic) }
        set {
            if newValue == .classic {
                classic = effect == .off ? nil : true
            } else {
                if effect == .off { effect = .flow }
                classic = nil
                adaptive = newValue == .adaptive
            }
        }
    }

    public var themeOverlay: Double {
        get { overlayStrength ?? 1 }
        set { overlayStrength = newValue >= 1 ? nil : max(0, newValue) }
    }

    public var speed = 0.42
    public var intensity = 0.60
    public var opacity = 0.72
    public var reactive = true
    private var dimming: Bool?
    public var dimBehindText: Bool {
        get { dimming == true }
        set { dimming = newValue ? true : nil }
    }

    public struct Framing: Codable, Equatable, Sendable {
        public var x = 0.0
        public var y = 0.0
        public var zoom = 1.0
        public var degrees = 0.0
        public var position: Double?
        public var paused = false
        public init() {}
    }

    // Missing in old preferences. Keep each source independent of theme, variant and renderer switches.
    private var frames: [String: Framing]?

    public subscript(framing theme: ChatTheme) -> Framing {
        get { frames?[frameKey(theme)] ?? Framing() }
        set {
            let key = frameKey(theme)
            if newValue == Framing() {
                frames?[key] = nil
                if frames?.isEmpty == true { frames = nil }
            } else {
                if frames == nil { frames = [:] }
                frames?[key] = newValue
            }
        }
    }

    private func frameKey(_ theme: ChatTheme) -> String {
        let source = isDesignedOrbit ? "orbit-\(orbitDesign.rawValue)" : (isNativeSolar ? "1" : "0")
        return "\(effect.rawValue):\(variant.rawValue):\(source):\(theme.rawValue)"
    }

    public mutating func copyScenePreferences(from other: Cinema) {
        frames = other.frames
        nativeOrbit = other.nativeOrbit
        nativeSpiral = other.nativeSpiral
        nativeEarth = other.nativeEarth
        nativeJupiter = other.nativeJupiter
        selectedDesign = other.selectedDesign
        orbitStyles = other.orbitStyles
    }

    private var selectedDesign: OrbitDesign?
    private var orbitStyles: [String: OrbitDesign.Style]?
    public var isOrbitGeometry: Bool { effect == .solar && variant == .first }
    private var isDesignedOrbit: Bool { isOrbitGeometry && isNativeSolar && orbitDesign != .original }
    public var orbitDesign: OrbitDesign {
        get { selectedDesign ?? .original }
        set { selectedDesign = newValue == .original ? nil : newValue }
    }
    /// A nil selection plays the original video without erasing the last native design.
    public var orbitSelection: OrbitDesign? {
        get { isOrbitGeometry && isNativeSolar ? orbitDesign : nil }
        set {
            guard isOrbitGeometry else { return }
            if let newValue { orbitDesign = newValue }
            isNativeSolar = newValue != nil
        }
    }
    public var orbitStyle: OrbitDesign.Style {
        get { orbitStyles?[String(orbitDesign.rawValue)] ?? orbitDesign.defaults }
        set {
            let key = String(orbitDesign.rawValue)
            if newValue == orbitDesign.defaults {
                orbitStyles?[key] = nil
                if orbitStyles?.isEmpty == true { orbitStyles = nil }
            } else {
                if orbitStyles == nil { orbitStyles = [:] }
                orbitStyles?[key] = newValue
            }
        }
    }

    // Preserve the original nativeOrbit coding key and the Video default for older looks.
    private var nativeOrbit: Bool?
    private var nativeSpiral: Bool?
    private var nativeEarth: Bool?
    private var nativeJupiter: Bool?
    public var isNativeSolar: Bool {
        get {
            guard effect == .solar else { return false }
            switch variant {
            case .first: return nativeOrbit == true
            case .second: return nativeSpiral == true
            case .third: return nativeEarth == true
            case .jupiter: return nativeJupiter == true
            }
        }
        set {
            let choice: Bool? = newValue ? true : nil
            switch variant {
            case .first: nativeOrbit = choice
            case .second: nativeSpiral = choice
            case .third: nativeEarth = choice
            case .jupiter: nativeJupiter = choice
            }
        }
    }

    // Older favourites and chat overrides omit this field. Neutral stays omitted.
    private var videoContrast: Double?
    public var contrast: Double {
        get { videoContrast ?? 1 }
        set { videoContrast = newValue == 1 ? nil : newValue }
    }

    public init(_ effect: Effect = .off) {
        self.effect = effect
        if effect == .solar {
            adaptive = false
            opacity = 0.95
            speed = 0.5
            reactive = false
        }
    }

    public var name: String {
        guard mode != .classic else { return Mode.classic.rawValue }
        if isOrbitGeometry {
            return orbitSelection.map { "\($0.name) · Native" } ?? "Orbit Geometry · Original Video"
        }
        if effect == .solar && variant == .jupiter {
            return isNativeSolar ? "Jupiter Journey · Native" : "Jupiter Journey · Original Video"
        }
        guard effect.variants.indices.contains(variant.rawValue) else { return effect.rawValue }
        return "\(effect.rawValue) · \(effect.variants[variant.rawValue])" + (isNativeSolar ? " · Native" : "")
    }
}

/// A favourite captures the resolved combination, not references to a particular chat.
public struct CinemaLook: Codable, Equatable, Sendable {
    public var theme: ChatTheme
    public var accent: String?
    public var cinema: Cinema

    public var framing: Cinema.Framing {
        get { cinema[framing: theme] }
        set { cinema[framing: theme] = newValue }
    }

    /// Save or restore just this scene, without rolling back other themes or renderers.
    private func mergingScene(into preferences: Cinema) -> CinemaLook {
        var result = self
        result.cinema.copyScenePreferences(from: preferences)
        if cinema.effect == .solar { result.cinema.isNativeSolar = cinema.isNativeSolar }
        if cinema.isOrbitGeometry && cinema.isNativeSolar {
            result.cinema.orbitDesign = cinema.orbitDesign
            result.cinema.orbitStyle = cinema.orbitStyle
        }
        result.framing = framing
        return result
    }

    public var favourite: CinemaLook { mergingScene(into: Cinema()) }

    public mutating func recall(_ favourite: CinemaLook) {
        self = favourite.mergingScene(into: cinema)
    }

    public init(theme: ChatTheme, accent: String? = nil, cinema: Cinema = Cinema()) {
        self.theme = theme
        self.accent = accent
        self.cinema = cinema
    }
}
