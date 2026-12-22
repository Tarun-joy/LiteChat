import AppKit
import LiteChatCore
import MetalKit
import SwiftUI

extension Cinema.Effect {
    // Stable Metal dispatch IDs. The second pair is the effect's original palette.
    var artwork: (id: Float, first: UInt32, second: UInt32) {
        switch self {
        case .off:     (0, 0, 0)
        case .solar:   (10, 0x769DF9, 0xD2A1EF)
        case .flow:    (1, 0x69E2FF, 0xB48AFF)
        case .aurora:  (2, 0x41EDB4, 0xAB74FF)
        case .space:   (3, 0xFFDAB2, 0x859AFF)
        case .glass:   (4, 0xC7E5FF, 0xE39CFF)
        case .eclipse: (5, 0xFFC05C, 0xF05D3F)
        case .ocean:   (6, 0x1E9FFF, 0x66FFDE)
        case .rain:    (7, 0xF757A6, 0x47D6FF)
        case .silk:    (8, 0xFFCBA6, 0xBA6590)
        case .hole:    (9, 0xFFAA52, 0xC595FF)
        }
    }
}

/// Shared pipeline; each visible conversation only owns a drawable and its animation clock.
@MainActor final class CinemaRenderer {
    static let shared: CinemaRenderer? = {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        do { return try CinemaRenderer(device: device) }
        catch { NSLog("Cinema unavailable: %@", error.localizedDescription); return nil }
    }()
    let device: MTLDevice
    private let pipeline: MTLRenderPipelineState
    private let filmPipeline: MTLRenderPipelineState
    private let orbitPipeline: MTLRenderPipelineState
    private let threadPipeline: MTLRenderPipelineState
    private let geometryThreads: MTLRenderPipelineState
    private let geometryBodies: MTLRenderPipelineState
    private struct FlightPass {
        let sky, trails, bodies: MTLRenderPipelineState
        let trailCount, bodyCount: Int
    }
    private let flightPass: FlightPass
    private let jovianPass: FlightPass
    private let queue: MTLCommandQueue

    init(device: MTLDevice) throws {
        self.device = device
        let library = try device.makeLibrary(source: CinemaShader.source, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        let colour = descriptor.colorAttachments[0]!
        colour.pixelFormat = .bgra8Unorm
        func make(_ vertex: String, _ fragment: String) throws -> MTLRenderPipelineState {
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            descriptor.fragmentFunction = library.makeFunction(name: fragment)
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        pipeline = try make("fullscreen", "cinema")
        filmPipeline = try make("fullscreen", "solarFilm")
        orbitPipeline = try make("fullscreen", "orbitSky")
        let flightSky = try make("fullscreen", "flightSky")
        let jovianSky = try make("fullscreen", "jovianSky")
        colour.isBlendingEnabled = true
        colour.sourceRGBBlendFactor = .sourceAlpha
        colour.destinationRGBBlendFactor = .oneMinusSourceAlpha
        colour.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        threadPipeline = try make("orbitThread", "orbitThreadColour")
        geometryThreads = try make("geometryThread", "orbitThreadColour")
        geometryBodies = try make("geometryBody", "flightSurface")
        flightPass = try FlightPass(sky: flightSky, trails: make("flightTrail", "orbitThreadColour"),
                                    bodies: make("flightBody", "flightSurface"),
                                    trailCount: FlightShader.trails, bodyCount: FlightShader.bodies)
        jovianPass = try FlightPass(sky: jovianSky, trails: make("jovianTrail", "jovianThread"),
                                    bodies: make("jovianBody", "flightSurface"),
                                    trailCount: JovianShader.trails, bodyCount: JovianShader.bodies)
        guard let queue = device.makeCommandQueue() else { throw CocoaError(.featureUnsupported) }
        self.queue = queue
    }

    struct Frame: Equatable {
        private static let nativeSolarID: Float = 11
        var isNativeSolar: Bool { view.w == Self.nativeSolarID }
        var isJupiterJourney: Bool { isNativeSolar && controls.x == Float(Cinema.Variant.jupiter.rawValue) }
        var view: SIMD4<Float>
        var controls: SIMD4<Float>
        let paper: SIMD4<Float>
        let inkA: SIMD4<Float>
        let inkB: SIMD4<Float>
        var film: SIMD4<Float>
        let camera: SIMD4<Float>
        let orbit: SIMD4<Float>
        let cold: SIMD4<Float>
        let warm: SIMD4<Float>
        let dim: Float
        let nucleus: Float
        let pathCount: Float

        init(_ cinema: Cinema, colours: ChatColours, reading: Bool, preview: Bool = false) {
            dim = cinema.dimBehindText && !preview ? 1 : 0
            func vector(_ hex: UInt32) -> SIMD4<Float> {
                SIMD4(Float(hex >> 16 & 255), Float(hex >> 8 & 255), Float(hex & 255), 255) / 255
            }
            let design = cinema.isOrbitGeometry && cinema.isNativeSolar ? cinema.orbitDesign : nil
            let style = design == nil ? OrbitDesign.original.defaults : cinema.orbitStyle
            orbit = SIMD4(Float(design?.rawValue ?? 0), Float(min(1.3, max(0.5, style.radius))),
                          Float(min(1, max(0, style.trail))), Float(min(2, max(0.25, style.speed))))
            let pair = style.palette.colours
            cold = vector(pair.0)
            warm = vector(pair.1)
            nucleus = Float(style.centre.rawValue)
            switch design {
            case .solar: pathCount = Float(min(8, max(2, style.planets)))
            case .jupiter, .saturn: pathCount = 3
            default: pathCount = 2
            }
            let framing = cinema[framing: colours.theme]
            camera = SIMD4(Float(framing.x), Float(framing.y), Float(max(0.25, min(4, framing.zoom))),
                           Float(framing.degrees * .pi / 180))
            let art = cinema.effect.artwork
            view = SIMD4(0, 0, 0, cinema.isNativeSolar ? Self.nativeSolarID : art.id)
            controls = SIMD4(Float(cinema.variant.rawValue), Float(cinema.intensity), Float(cinema.opacity), reading ? 1 : 0)
            paper = vector(colours.palette.window)
            let weight = cinema.mode == .adaptive ? Float(cinema.themeOverlay) : 0
            film = SIMD4(weight, colours.dark ? 1 : 0, 0, Float(cinema.contrast))
            let factor: Float = colours.dark ? 1 : 0.64
            let originalA = vector(art.first) * factor
            let originalB = vector(art.second) * factor
            if weight > 0 {
                let accent = NSColor(colours.accent).usingColorSpace(.sRGB) ?? .systemBlue
                let a = SIMD4(Float(accent.redComponent), Float(accent.greenComponent), Float(accent.blueComponent), 1)
                let text = vector(colours.palette.text)
                let themedA = a * 0.76 + text * 0.24
                let themedB = SIMD4(a.z, a.x, a.y, 1) * 0.55 + text * 0.32 + a * 0.13
                inkA = originalA * (1 - weight) + themedA * weight
                inkB = originalB * (1 - weight) + themedB * weight
            } else {
                inkA = originalA
                inkB = originalB
            }
        }
    }

    func render(_ frame: Frame, time: Float, into texture: MTLTexture, film: FilmFrame? = nil, present: MTLDrawable? = nil) -> MTLCommandBuffer? {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        var uniforms = frame
        uniforms.view = SIMD4(Float(texture.width), Float(texture.height), time, frame.view.w)
        let flight: FlightPass? = if frame.isNativeSolar && frame.controls.x != 0 {
            frame.isJupiterJourney ? jovianPass : flightPass
        } else { nil }
        if frame.isNativeSolar {
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<Frame>.stride, index: 0)
            encoder.setRenderPipelineState(flight?.sky ?? orbitPipeline)
        } else {
            encoder.setRenderPipelineState(film == nil ? pipeline : filmPipeline)
        }
        if let film {
            encoder.setFragmentTexture(film.texture, index: 0)
            buffer.addCompletedHandler { _ in withExtendedLifetime(film) {} }
        }
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Frame>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        if let flight {
            encoder.setRenderPipelineState(flight.trails)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: flight.trailCount)
            encoder.setRenderPipelineState(flight.bodies)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: flight.bodyCount)
        } else if frame.orbit.x > 0 {
            let paths = Int(frame.pathCount)
            encoder.setRenderPipelineState(geometryThreads)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4,
                                   instanceCount: paths * GeometryShader.segments)
            encoder.setRenderPipelineState(geometryBodies)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: paths + 1)
        } else if frame.isNativeSolar {
            encoder.setRenderPipelineState(threadPipeline)
            // Live chord, historical chords and their connected lunar path.
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: 1 + OrbitShader.samples + OrbitShader.curveSegments)
        }
        encoder.endEncoding()
        if let present { buffer.present(present) }
        buffer.commit()
        return buffer
    }
}

struct CinemaBackdrop: View {
    let cinema: Cinema
    let reading: Bool
    let responding: Bool
    let draft: String
    var preview = false
    var onProgress: ((Double) -> Void)? = nil
    @Environment(\.chatColours) private var colours
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lastInput: TimeInterval = 0

    var body: some View {
        let look = SolarClips.resolved(cinema)
        if look.mode != .classic, look.opacity > 0, let renderer = CinemaRenderer.shared {
            let framing = look[framing: colours.theme]
            MetalBackdrop(renderer: renderer,
                          frame: .init(look, colours: colours, reading: reading, preview: preview),
                          movieURL: look.effect == .solar && !look.isNativeSolar ? SolarClips.files[look.variant] : nil,
                          position: framing.position, onProgress: onProgress,
                          speed: reduceMotion || framing.paused ? 0 : look.speed,
                          responding: responding && look.reactive,
                          lastInput: look.reactive ? lastInput : 0)
                .allowsHitTesting(false).accessibilityHidden(true)
                .onChange(of: draft) { lastInput = ProcessInfo.processInfo.systemUptime }
        }
    }
}

extension NSView {
    func observeCinemaVisibility(_ action: Selector) {
        let center = NotificationCenter.default
        let windowEvents = [NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeMainNotification,
                            NSWindow.didResignMainNotification, NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification]
        let appEvents = [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification,
                         Notification.Name.NSProcessInfoPowerStateDidChange]
        for event in windowEvents + appEvents {
            center.removeObserver(self, name: event, object: nil)
            if let window {
                center.addObserver(self, selector: action, name: event,
                                   object: windowEvents.contains(event) ? window : nil)
            }
        }
    }

    var canAnimateCinema: Bool {
        let focused = window?.isKeyWindow == true || window?.isMainWindow == true
        return NSApp.isActive && focused && window?.occlusionState.contains(.visible) == true && !isHiddenOrHasHiddenAncestor
    }
}

private struct MetalBackdrop: NSViewRepresentable {
    let renderer: CinemaRenderer
    let frame: CinemaRenderer.Frame
    let movieURL: URL?
    let position: Double?
    let onProgress: ((Double) -> Void)?
    let speed: Double
    let responding: Bool
    let lastInput: TimeInterval

    func makeNSView(context: Context) -> Surface {
        let view = Surface(frame: .zero, device: renderer.device)
        view.isPaused = true
        view.autoResizeDrawable = false
        view.colorPixelFormat = .bgra8Unorm
        view.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        return view
    }

    func updateNSView(_ view: Surface, context: Context) {
        let old = view.input
        let sourceChanged = old?.movieURL != movieURL || old?.frame.view.w != frame.view.w ||
            old?.frame.controls.x != frame.controls.x || old?.frame.orbit.x != frame.orbit.x
        let seek = sourceChanged || old?.position != position
        if view.input?.frame.isNativeSolar != frame.isNativeSolar { view.needsLayout = true }
        view.input = self
        if view.movie?.url != movieURL {
            view.movie?.setRate(0)
            view.movie = movieURL.flatMap { url in
                MovieBackdrop(url: url, device: renderer.device) { [weak view] in
                    if view?.isPaused == true { view?.needsDisplay = true }
                }
            }
            view.needsLayout = true
        }
        if seek { view.seek(to: position) }
        if sourceChanged || old?.speed != speed { view.refresh() }
        else if view.isPaused && (seek || old?.frame != frame) { view.needsDisplay = true }
    }

    static func dismantleNSView(_ view: Surface, coordinator: ()) {
        view.isPaused = true
        view.movie?.setRate(0)
        view.movie = nil
        view.input = nil
    }

    final class Surface: MTKView {
        var input: MetalBackdrop?
        var movie: MovieBackdrop?
        private var time: Float = 1.5
        private var lastFrame: TimeInterval = 0
        private var lastProgress: TimeInterval = 0

        // Procedural effects have no fixed end. Scrub a minute of shader time.
        private static let span: Float = 60

        func seek(to position: Double?) {
            time = position.map { Float($0) * Self.span } ?? (input?.frame.isJupiterJourney == true ? 0 : 1.5)
            if position != nil || movie?.progress != nil { movie?.seek(to: position ?? 0) }
            lastFrame = 0
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observeCinemaVisibility(#selector(refresh))
            refresh()
        }

        override func viewDidChangeBackingProperties() {
            super.viewDidChangeBackingProperties()
            needsLayout = true
        }
        override func viewDidHide() { super.viewDidHide(); refresh() }
        override func viewDidUnhide() { super.viewDidUnhide(); refresh() }
        override func layout() {
            super.layout()
            let native = input?.frame.isNativeSolar == true
            let density = native || movie != nil ? (window?.backingScaleFactor ?? 1) : 1
            let limit: CGFloat = native ? 4096 : (movie == nil ? 1280 : 2560)
            let scale = min(density, limit / max(1, max(bounds.width, bounds.height)))
            let target = CGSize(width: max(1, (bounds.width * scale).rounded()), height: max(1, (bounds.height * scale).rounded()))
            if target != drawableSize {
                drawableSize = target
                if isPaused { needsDisplay = true }
            }
        }

        @objc func refresh() {
            let animate = canAnimateCinema && (input?.speed ?? 0) > 0
            let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            if input?.frame.isNativeSolar == true {
                preferredFramesPerSecond = lowPower || bounds.height < 150 ? 24 : 60
            } else {
                preferredFramesPerSecond = lowPower ? 12 : (movie == nil ? 24 : 30)
            }
            movie?.setRate(animate ? Float(input?.speed ?? 0) * 2 : 0)
            isPaused = !animate
            enableSetNeedsDisplay = !animate
            lastFrame = 0
            if !animate && window?.occlusionState.contains(.visible) == true { needsDisplay = true }
        }

        override func draw(_ dirtyRect: NSRect) {
            guard let input, let drawable = currentDrawable else { return }
            let now = ProcessInfo.processInfo.systemUptime
            let dt = min(0.1, max(0, now - lastFrame))
            if lastFrame > 0 && !isPaused {
                let pulse = max(0, 1 - (now - input.lastInput) * 1.6)
                // Match Jupiter's outbound journey to the original 30-second film at normal speed.
                let playbackRate = input.speed * 2 * (input.responding || pulse > 0.25 ? 1.12 : 1)
                movie?.setRate(Float(playbackRate))
                let rate = input.frame.isJupiterJourney ? playbackRate :
                    input.speed * (input.responding ? 1.65 : 1.3) + pulse * input.speed * 0.8
                // Change velocity, not elapsed phase: adjusting speed must not jump a paused frame.
                time += Float(dt * rate) * input.frame.orbit.w
            }
            lastFrame = now
            var frame = input.frame
            frame.film.z = input.onProgress == nil ? Float(bounds.height) : 700
            if let report = input.onProgress, !isPaused, now - lastProgress >= 0.1 {
                lastProgress = now
                let phase = Double(time.truncatingRemainder(dividingBy: Self.span) / Self.span)
                if let value = movie == nil ? phase : movie?.progress {
                    Task { @MainActor in report(value) }
                }
            }
            _ = input.renderer.render(frame, time: time, into: drawable.texture, film: movie?.frame(), present: drawable)
        }
    }
}
