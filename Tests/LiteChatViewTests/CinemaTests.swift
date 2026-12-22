import XCTest
import Metal
import AppKit
import SwiftUI
import CoreVideo
@testable import LiteChat
@testable import LiteChatCore

final class CinemaTests: XCTestCase {
    func testClassicKeepsTheAnimatedLookAcrossSaveAndModeSwitches() throws {
        XCTAssertEqual(Cinema().mode, .classic)
        var orbit = Cinema(.solar)
        XCTAssertEqual(orbit.mode, .cinematic)
        orbit.isNativeSolar = true
        orbit.mode = .adaptive
        orbit.themeOverlay = 0.37
        orbit[framing: .paper].zoom = 2.4
        var look = CinemaLook(theme: .paper, cinema: orbit)
        look.cinema.mode = .classic
        let data = try JSONEncoder().encode(look.favourite)
        var restored = try JSONDecoder().decode(CinemaLook.self, from: data)
        XCTAssertEqual(restored.cinema.mode, .classic)
        restored.cinema.mode = .cinematic
        restored.cinema.mode = .adaptive
        XCTAssertEqual(restored.cinema, orbit)
    }

    func testSolarFavouritesRestoreTheSelectedClip() throws {
        for variant in Cinema.Variant.allCases {
            var solar = Cinema(.solar)
            XCTAssertFalse(solar.adaptive)
            solar.variant = variant
            XCTAssertFalse(solar.dimBehindText)
            solar.dimBehindText = true
            solar.contrast = 1.45
            let look = CinemaLook(theme: .midnight, cinema: solar)
            let copy = try JSONDecoder().decode(CinemaLook.self, from: JSONEncoder().encode(look))
            XCTAssertEqual(copy, look)
            XCTAssertEqual(copy.cinema.name, ["Orbit Geometry · Original Video", "Solar System · Solar Spiral",
                                               "Solar System · Earth Zoom", "Jupiter Journey · Original Video"][variant.rawValue])
        }
    }

    @MainActor func testSolarRenderersAreIndependentAndWorkWithoutMovies() throws {
        let legacy = #"{"effect":"Solar System","variant":0,"adaptive":false,"speed":0.5,"intensity":0.6,"opacity":0.95,"reactive":false,"nativeOrbit":true}"#
        var scene = try JSONDecoder().decode(Cinema.self, from: Data(legacy.utf8))
        XCTAssertTrue(scene.isNativeSolar)
        for variant in [Cinema.Variant.second, .third] {
            scene.variant = variant
            XCTAssertFalse(scene.isNativeSolar)
            scene[framing: .paper].zoom = 2
            XCTAssertTrue(SolarClips.resolved(scene, clips: [:]).isNativeSolar)
            scene.isNativeSolar = true
            XCTAssertEqual(scene[framing: .paper].zoom, 1)
            scene[framing: .paper].zoom = 3
        }
        var look = CinemaLook(theme: .paper, cinema: scene)
        let zoom = look.favourite
        look.cinema.variant = .second
        look.cinema.isNativeSolar = false
        look.recall(zoom)
        XCTAssertEqual(look.cinema.variant, .third)
        XCTAssertTrue(look.cinema.isNativeSolar)
        look.cinema.variant = .second
        XCTAssertFalse(look.cinema.isNativeSolar)

        var restored = try JSONDecoder().decode(Cinema.self, from: JSONEncoder().encode(scene))
        for variant in Cinema.Variant.standard {
            restored.variant = variant
            XCTAssertTrue(restored.isNativeSolar)
            XCTAssertEqual(restored[framing: .paper].zoom, variant == .first ? 1 : 3)
            restored.isNativeSolar = false
            XCTAssertEqual(restored[framing: .paper].zoom, variant == .first ? 1 : 2)
        }
    }

    @MainActor func testJupiterKeepsItsOriginalVideoAndNativeLookSeparate() throws {
        var scene = Cinema(.solar)
        scene.orbitSelection = .saturn
        scene.variant = .jupiter
        scene[framing: .paper].zoom = 1.8
        let file = URL(fileURLWithPath: "/tmp/jupiter.mp4")
        XCTAssertEqual(SolarClips.resolved(scene, clips: [.jupiter: file]), scene)
        let fallback = SolarClips.resolved(scene, clips: [:])
        XCTAssertEqual(fallback.name, "Jupiter Journey · Native")
        XCTAssertTrue(fallback.isNativeSolar)
        XCTAssertEqual(fallback[framing: .paper].zoom, 1)
        var native = CinemaLook(theme: .paper, cinema: fallback)
        native.framing.position = 0.44
        native.framing.paused = true
        let data = try JSONEncoder().encode(native.favourite)
        var restored = CinemaLook(theme: .paper, cinema: scene)
        restored.recall(try JSONDecoder().decode(CinemaLook.self, from: data))
        XCTAssertEqual(restored, native)
        restored.cinema.variant = .third
        XCTAssertFalse(restored.cinema.isNativeSolar)
        restored.cinema.variant = .jupiter
        XCTAssertTrue(restored.cinema.isNativeSolar)
        restored.cinema.isNativeSolar = false
        XCTAssertEqual(restored.framing, scene[framing: .paper])
        restored.cinema.variant = .first
        XCTAssertEqual(restored.cinema.orbitSelection, .saturn)
    }

    func testBothOriginalsRemainSelectableAfterUsingAnotherOrbitPattern() throws {
        var scene = Cinema(.solar)
        scene.orbitSelection = .saturn
        scene.orbitStyle.radius = 0.72
        scene.orbitSelection = nil
        XCTAssertFalse(scene.isNativeSolar)
        XCTAssertEqual(scene.name, "Orbit Geometry · Original Video")
        scene.orbitSelection = .original
        XCTAssertTrue(scene.isNativeSolar)
        XCTAssertEqual(scene.name, "Earth–Moon · Native")
        var saved = try JSONDecoder().decode(Cinema.self, from: JSONEncoder().encode(scene))
        XCTAssertEqual(saved.orbitSelection, .original)
        saved.orbitSelection = .saturn
        XCTAssertEqual(saved.orbitStyle.radius, 0.72)
    }

    func testDesignerKeepsStylesAndFramesSeparateAcrossFavouritesAndVideo() throws {
        var scene = Cinema(.solar)
        scene.isNativeSolar = true
        scene[framing: .paper].zoom = 2
        scene.orbitDesign = .venus
        XCTAssertEqual(scene[framing: .paper].zoom, 1)
        scene.orbitStyle.palette = .mint
        scene.orbitStyle.radius = 0.7
        scene[framing: .paper].degrees = 45
        let rose = CinemaLook(theme: .paper, cinema: scene).favourite
        scene.orbitDesign = .solar
        scene.orbitStyle.planets = 5
        scene.orbitStyle.centre = .earth
        scene[framing: .paper].zoom = 1.6
        let data = try JSONEncoder().encode(scene)
        var saved = CinemaLook(theme: .paper, cinema: try JSONDecoder().decode(Cinema.self, from: data))
        saved.recall(rose)
        XCTAssertEqual(saved.favourite, rose)
        XCTAssertEqual(saved.framing.degrees, 45)
        saved.cinema.isNativeSolar = false
        XCTAssertEqual(saved.framing, .init())
        saved.cinema.isNativeSolar = true
        saved.cinema.orbitDesign = .original
        XCTAssertEqual(saved.framing.zoom, 2)
        saved.cinema.orbitDesign = .solar
        XCTAssertEqual(saved.cinema.orbitStyle.planets, 5)
        XCTAssertEqual(saved.cinema.orbitStyle.centre, .earth)
        XCTAssertEqual(saved.framing.zoom, 1.6)
    }

    func testPreContrastVideoSettingsRemainNeutral() throws {
        let old = #"{"effect":"Solar System","variant":1,"adaptive":true,"speed":0.42,"intensity":0.6,"opacity":0.72,"reactive":false}"#
        let saved = try JSONDecoder().decode(Cinema.self, from: Data(old.utf8))
        XCTAssertEqual(saved.mode, .adaptive)
        XCTAssertEqual(saved.themeOverlay, 1)
        XCTAssertEqual(saved.contrast, 1)
        var edited = saved
        edited.contrast = 0.6
        edited.contrast = 1
        XCTAssertEqual(saved, edited)
    }

    @MainActor func testPortraitFilmBlendsIntoTheFullSkyAndFollowsThemeOnlyWhenAdaptive() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Metal device required") }
        let renderer = try CinemaRenderer(device: device)
        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
        var image: CVPixelBuffer?
        let options = [kCVPixelBufferMetalCompatibilityKey: true] as CFDictionary
        CVPixelBufferCreate(nil, 64, 128, kCVPixelFormatType_32BGRA, options, &image)
        let pixelBuffer = try XCTUnwrap(image)
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        let bytes = try XCTUnwrap(CVPixelBufferGetBaseAddress(pixelBuffer))
        for row in 0..<128 {
            let line = bytes.advanced(by: row * CVPixelBufferGetBytesPerRow(pixelBuffer))
            line.initializeMemory(as: UInt32.self, repeating: 0xFFFF2408, count: 64)
        }
        CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
        let film = try XCTUnwrap(FilmFrame(pixelBuffer, cache: try XCTUnwrap(cache)))
        let spec = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 240, height: 120, mipmapped: false)
        spec.storageMode = .shared
        spec.usage = .renderTarget
        let target = try XCTUnwrap(device.makeTexture(descriptor: spec))
        func sample(adaptive: Bool, accent: Color, x: Int, y: Int = 16, contrast: Double = 1,
                    dim: Bool = false, preview: Bool = false, overlay: Double = 1, variant: Cinema.Variant = .first) throws -> [UInt8] {
            var cinema = Cinema(.solar)
            cinema.variant = variant
            cinema.adaptive = adaptive
            cinema.themeOverlay = overlay
            cinema.contrast = contrast
            cinema.dimBehindText = dim
            let colours = ChatColours(dark: true, theme: .midnight, overrideAccent: accent)
            var frame = CinemaRenderer.Frame(cinema, colours: colours, reading: false, preview: preview)
            frame.film.z = 700
            let buffer = try XCTUnwrap(renderer.render(frame, time: 1, into: target, film: film))
            buffer.waitUntilCompleted()
            XCTAssertEqual(buffer.status, .completed)
            var bgra = [UInt8](repeating: 0, count: 4)
            target.getBytes(&bgra, bytesPerRow: 4, from: MTLRegionMake2D(x, y, 1, 1), mipmapLevel: 0)
            return bgra
        }
        // A portrait Jupiter frame used to stop abruptly at x=90 and x=150.
        for x in [75, 165] {
            let filmPixel = try sample(adaptive: false, accent: .blue, x: x, y: 60, variant: .jupiter)
            XCTAssertGreaterThan(filmPixel[2], 200)
            XCTAssertNotEqual(try sample(adaptive: true, accent: .blue, x: x, y: 60, variant: .jupiter), filmPixel)
        }
        let sky = try sample(adaptive: false, accent: .blue, x: 2, variant: .jupiter)
        XCTAssertNotEqual(sky, [0x2E, 0x21, 0x19, 255])
        XCTAssertLessThan(sky[2], 100)

        let behindText = try sample(adaptive: false, accent: .blue, x: 120, y: 46)
        XCTAssertGreaterThan(behindText[2], 210)
        XCTAssertLessThan(try sample(adaptive: false, accent: .blue, x: 120, y: 46, dim: true)[2], 100)
        XCTAssertEqual(try sample(adaptive: false, accent: .blue, x: 120, y: 46, dim: true, preview: true), behindText)
        let centre = try sample(adaptive: false, accent: .blue, x: 120)
        XCTAssertGreaterThan(centre[2], 210)
        XCTAssertEqual(try sample(adaptive: true, accent: .blue, x: 120, overlay: 0), centre)
        let partial = try sample(adaptive: true, accent: .blue, x: 120, overlay: 0.5)
        XCTAssertLessThan(partial[2], centre[2])
        XCTAssertGreaterThan(partial[2], try sample(adaptive: true, accent: .blue, x: 120)[2])
        XCTAssertEqual(centre, try sample(adaptive: false, accent: .green, x: 120))
        XCTAssertNotEqual(try sample(adaptive: true, accent: .blue, x: 120),
                          try sample(adaptive: true, accent: .green, x: 120))
        let edge = try sample(adaptive: false, accent: .green, x: 2)
        let softer = try sample(adaptive: false, accent: .blue, x: 120, contrast: 0)
        let stronger = try sample(adaptive: false, accent: .blue, x: 120, contrast: 2)
        XCTAssertGreaterThan(softer[1], centre[1])
        XCTAssertLessThan(stronger[1], centre[1])
        XCTAssertNotEqual(try sample(adaptive: true, accent: .blue, x: 120, contrast: 0),
                          try sample(adaptive: true, accent: .blue, x: 120, contrast: 2))
        XCTAssertEqual(edge, try sample(adaptive: false, accent: .green, x: 2, contrast: 0))
        XCTAssertLessThan(edge[2], 100)
        XCTAssertNotEqual(edge, [0x2E, 0x21, 0x19, 255])
    }

    @MainActor func testMetalVariantsAnimateAndAdaptToTheBase() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Metal device required") }
        let renderer = try CinemaRenderer(device: device)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 192, height: 120, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = .renderTarget
        let target = try XCTUnwrap(device.makeTexture(descriptor: descriptor))
        func render(_ cinema: Cinema, at time: Float, theme: ChatTheme = .midnight) throws -> Data {
            let colours = ChatColours(dark: theme.fixedDark == true, theme: theme)
            let frame = CinemaRenderer.Frame(cinema, colours: colours, reading: false)
            let buffer = try XCTUnwrap(renderer.render(frame, time: time, into: target))
            buffer.waitUntilCompleted()
            XCTAssertEqual(buffer.status, .completed)
            var image = Data(count: target.width * target.height * 4)
            image.withUnsafeMutableBytes { raw in
                target.getBytes(raw.baseAddress!, bytesPerRow: target.width * 4,
                                from: MTLRegionMake2D(0, 0, target.width, target.height), mipmapLevel: 0)
            }
            return image
        }

        var frames = Set<Data>()
        let blank = try render(Cinema(), at: 0)
        for effect in Cinema.Effect.allCases where effect != .off && effect != .solar {
            for variant in Cinema.Variant.standard {
                var choice = Cinema(effect)
                choice.variant = variant
                let image = try render(choice, at: 1)
                XCTAssertTrue(frames.insert(image).inserted, choice.name)
                XCTAssertFalse(image == blank, choice.name)
                XCTAssertFalse(try render(choice, at: 2) == image, choice.name)
                XCTAssertFalse(try render(choice, at: 1, theme: .paper) == image, choice.name)
                choice.adaptive = false
                XCTAssertFalse(try render(choice, at: 1) == image, choice.name)
                choice.opacity = 0
                XCTAssertTrue(try render(choice, at: 1) == blank, choice.name)
            }
        }
        XCTAssertEqual(frames.count, 27)

        var nativeScenes = [Cinema]()
        for variant in Cinema.Variant.allCases {
            var scene = Cinema(.solar)
            scene.variant = variant
            scene.isNativeSolar = true
            let native = try render(scene, at: 1)
            XCTAssertTrue(frames.insert(native).inserted, scene.name)
            XCTAssertNotEqual(try render(scene, at: 2), native)
            var invisible = scene
            invisible.opacity = 0
            XCTAssertEqual(try render(invisible, at: 1), blank)
            if variant == .jupiter {
                // Without a film texture, each camera stage must still show a distinct scene.
                let stages = try [Float(2), 12, 18, 22, 29].map { try render(scene, at: $0) }
                XCTAssertEqual(Set(stages).count, stages.count)
                XCTAssertFalse(stages.contains(blank))
                var earth = scene
                earth.variant = .third
                earth.isNativeSolar = true
                XCTAssertNotEqual(native, try render(earth, at: 1))
            }
            nativeScenes.append(scene)
        }
        var geometry = Cinema(.solar)
        geometry.isNativeSolar = true
        for design in OrbitDesign.allCases where design != .original {
            geometry.orbitDesign = design
            let image = try render(geometry, at: 1)
            XCTAssertTrue(frames.insert(image).inserted, design.name)
            XCTAssertNotEqual(try render(geometry, at: 2), image)
            var noTrail = geometry
            noTrail.orbitStyle.trail = 0
            XCTAssertNotEqual(try render(noTrail, at: 1), image)
            nativeScenes.append(geometry)
        }
        geometry.orbitDesign = .solar
        let full = try render(geometry, at: 1)
        geometry.orbitStyle.planets = 3
        XCTAssertNotEqual(try render(geometry, at: 1), full)
        let paused = try render(geometry, at: 1)
        geometry.orbitStyle.speed = 2
        XCTAssertEqual(try render(geometry, at: 1), paused)
        for change in [\OrbitDesign.Style.radius, \.trail] {
            var adjusted = geometry
            adjusted.orbitStyle[keyPath: change] = 0.6
            XCTAssertNotEqual(try render(adjusted, at: 1), paused)
        }
        geometry.orbitStyle.palette = .mint
        XCTAssertNotEqual(try render(geometry, at: 1), paused)
        let mint = try render(geometry, at: 1)
        geometry.orbitStyle.centre = .saturn
        XCTAssertNotEqual(try render(geometry, at: 1), mint)
        for effect in nativeScenes + [Cinema(.flow)] {
            let original = try render(effect, at: 1)
            var tinted = effect
            tinted.mode = .cinematic
            let source = try render(tinted, at: 1)
            tinted.mode = .adaptive
            tinted.themeOverlay = 0
            XCTAssertEqual(try render(tinted, at: 1), source)
            tinted.themeOverlay = 0.5
            let half = try render(tinted, at: 1)
            XCTAssertNotEqual(half, source)
            tinted.themeOverlay = 1
            XCTAssertNotEqual(half, try render(tinted, at: 1))
            var moved = effect
            moved[framing: .midnight].x = 0.18
            XCTAssertNotEqual(try render(moved, at: 1), original)
            moved = effect
            moved[framing: .midnight].degrees = 62
            XCTAssertNotEqual(try render(moved, at: 1), original)
            moved = effect
            moved[framing: .midnight].zoom = 1.75
            XCTAssertNotEqual(try render(moved, at: 1), original)
            moved[framing: .midnight] = .init()
            XCTAssertEqual(try render(moved, at: 1), original)
        }
    }
}
