import SwiftUI
import LiteChatCore

/// Keep gestures inside the preview; the transcript and text editor retain their normal input.
struct CinemaFramingView<Preview: View>: View {
    @Binding var look: CinemaLook
    let preview: (@escaping (Double) -> Void) -> Preview
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var dragOrigin: CGPoint?
    @State private var startZoom: Double?
    @State private var startAngle: Double?
    @State private var playhead: Double?

    private var stationary: Bool { reduced || look.cinema.speed == 0 }
    private var playing: Bool { !stationary && !look.framing.paused }
    private var progress: Double {
        (playing ? playhead : nil) ?? look.framing.position ?? 0
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(look.cinema.name).font(.subheadline.weight(.medium))
                Spacer()
                Button("Reset") {
                    playhead = nil
                    look.framing = .init()
                }
            }
            preview { value in
                if playing { playhead = value }
            }
            .overlay {
                GeometryReader { proxy in
                    Color.clear.contentShape(Rectangle())
                        .gesture(drag(in: proxy.size))
                        .simultaneousGesture(magnify)
                        .simultaneousGesture(rotate)
                }
            }
            Text("Drag to move · Pinch to zoom · Twist to rotate")
                .foregroundStyle(.secondary).font(.caption)
            VStack(spacing: 6) {
                slider("Horizontal", $look.framing.x, -0.75...0.75)
                slider("Vertical", $look.framing.y, -0.75...0.75)
                slider("Zoom", $look.framing.zoom, 0.25...4)
                slider("Rotation", $look.framing.degrees, -180...180, angle: true)
            }
            Divider()
            HStack {
                Button {
                    if playing { look.framing.position = progress }
                    look.framing.paused.toggle()
                } label: {
                    Label(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill")
                        .labelStyle(.iconOnly).frame(width: 20)
                }.disabled(stationary)
                Slider(value: Binding(get: { progress }, set: { value in
                    look.framing.paused = true
                    look.framing.position = value
                    playhead = value
                }), in: 0...1)
                .accessibilityLabel("Timeline")
                .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(1))))
                Text(progress, format: .percent.precision(.fractionLength(1)))
                    .monospacedDigit().frame(width: 56, alignment: .trailing)
            }
            Text(reduced ? "Reduce Motion is on. Scrub to choose a still." :
                 stationary ? "Speed is zero. Scrub to choose a still." :
                 "Scrub to pause. Press Play to resume from this frame.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func slider(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, angle: Bool = false) -> some View {
        let label = angle ? "\(Int(value.wrappedValue.rounded()))°" : "\(Int((100 * value.wrappedValue).rounded()))%"
        return HStack {
            Text(name).frame(width: 70, alignment: .leading)
            Slider(value: value, in: range, step: angle ? 1 : 0.01)
                .accessibilityLabel(name).accessibilityValue(label)
            Text(label).monospacedDigit().frame(width: 48, alignment: .trailing)
        }
    }

    private func drag(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                let origin = dragOrigin ?? CGPoint(x: look.framing.x, y: look.framing.y)
                dragOrigin = origin
                look.framing.x = max(-0.75, min(0.75, origin.x + value.translation.width / max(1, size.width)))
                look.framing.y = max(-0.75, min(0.75, origin.y + value.translation.height / max(1, size.height)))
            }
            .onEnded { _ in dragOrigin = nil }
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let origin = startZoom ?? look.framing.zoom
                startZoom = origin
                look.framing.zoom = max(0.25, min(4, origin * value.magnification))
            }
            .onEnded { _ in startZoom = nil }
    }

    private var rotate: some Gesture {
        RotateGesture()
            .onChanged { value in
                let origin = startAngle ?? look.framing.degrees
                startAngle = origin
                look.framing.degrees = (origin + value.rotation.degrees).remainder(dividingBy: 360)
            }
            .onEnded { _ in startAngle = nil }
    }
}
