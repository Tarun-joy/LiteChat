import AVFoundation
import LiteChatCore
import Metal

/// Local media only. Neither the app bundle nor a saved look contains the movies.
@MainActor enum SolarClips {
    static let files = discover(in: URL.applicationSupportDirectory
        .appending(path: AppDelegate.folder).appending(path: "Backgrounds"))

    static func resolved(_ cinema: Cinema, clips: [Cinema.Variant: URL] = files) -> Cinema {
        var result = cinema
        if result.effect == .solar && clips[result.variant] == nil {
            result.isNativeSolar = true
        }
        return result
    }

    static func discover(in directory: URL) -> [Cinema.Variant: URL] {
        let names: [Cinema.Variant: String] = [.first: "orbit.mp4", .second: "spiral.mp4", .third: "earth.mp4", .jupiter: "jupiter.mp4"]
        return names.compactMapValues { name in
            let url = directory.appending(path: name)
            guard let file = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  file.isRegularFile == true, (file.fileSize ?? 0) > 0 else { return nil }
            return url
        }
    }
}

/// Keep the Core Video backing store alive until the GPU finishes sampling it.
final class FilmFrame: @unchecked Sendable {
    let texture: MTLTexture
    private let backing: CVMetalTexture

    init?(_ image: CVPixelBuffer, cache: CVMetalTextureCache) {
        var result: CVMetalTexture?
        guard CVMetalTextureCacheCreateTextureFromImage(nil, cache, image, nil, .bgra8Unorm,
              CVPixelBufferGetWidth(image), CVPixelBufferGetHeight(image), 0, &result) == kCVReturnSuccess,
              let result, let texture = CVMetalTextureGetTexture(result) else { return nil }
        backing = result
        self.texture = texture
    }
}

/// Decode only. The same Metal surface as the other effects draws every visible pixel.
@MainActor final class MovieBackdrop: NSObject, AVPlayerItemOutputPullDelegate {
    let url: URL
    private let player: AVPlayer
    private let output: AVPlayerItemVideoOutput
    private let cache: CVMetalTextureCache
    private var last: FilmFrame?
    private let redraw: () -> Void
    private var rate: Float = 0
    private var ready: NSKeyValueObservation?
    private var pendingPosition: Double?
    private var seeking = false

    private var duration: Double? {
        guard let seconds = player.currentItem?.duration.seconds, seconds.isFinite, seconds > 0 else { return nil }
        return seconds
    }

    var progress: Double? {
        guard let duration, !seeking else { return nil }
        let now = player.currentTime().seconds
        return now.isFinite ? min(1, max(0, now / duration)) : nil
    }

    init?(url: URL, device: MTLDevice, redraw: @escaping () -> Void) {
        var textureCache: CVMetalTextureCache?
        guard CVMetalTextureCacheCreate(nil, nil, device, nil, &textureCache) == kCVReturnSuccess,
              let textureCache else { return nil }
        cache = textureCache
        self.url = url
        self.redraw = redraw
        output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true
        ])
        let item = AVPlayerItem(url: url)
        player = AVPlayer(playerItem: item)
        super.init()
        player.isMuted = true
        player.allowsExternalPlayback = false
        output.suppressesPlayerRendering = true
        output.setDelegate(self, queue: .main)
        item.add(output)
        ready = item.observe(\.status, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor in self?.seekIfReady() }
        }
        // A paused surface (Reduce Motion) also needs to draw its first decoded frame.
        output.requestNotificationOfMediaDataChange(withAdvanceInterval: 0)
        NotificationCenter.default.addObserver(self, selector: #selector(rewind),
            name: AVPlayerItem.didPlayToEndTimeNotification, object: item)
    }

    nonisolated func outputMediaDataWillChange(_ sender: AVPlayerItemOutput) {
        Task { @MainActor [weak self] in self?.redraw() }
    }

    @objc private func rewind() {
        if !seeking && rate > 0 { seek(to: 0) }
    }

    func seek(to position: Double) {
        pendingPosition = position
        seekIfReady()
    }

    // Keep at most one seek in flight. A fast drag replaces, rather than queues, intermediate frames.
    private func seekIfReady() {
        guard !seeking, let position = pendingPosition, let duration,
              player.currentItem?.status == .readyToPlay else { return }
        pendingPosition = nil
        seeking = true
        let seconds = max(0, min(duration - 1.0 / 30, position * duration))
        let target = CMTime(seconds: seconds, preferredTimescale: 60000)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.seeking = false
                if self.pendingPosition != nil { self.seekIfReady(); return }
                self.player.rate = self.rate
                self.output.requestNotificationOfMediaDataChange(withAdvanceInterval: 0)
                self.redraw()
            }
        }
    }

    func setRate(_ next: Float) {
        guard rate != next else { return }
        rate = next
        player.rate = next
    }

    func frame() -> FilmFrame? {
        let time = player.currentTime()
        if output.hasNewPixelBuffer(forItemTime: time),
           let image = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil),
           let frame = FilmFrame(image, cache: cache) {
            last = frame
        }
        return last
    }
}
