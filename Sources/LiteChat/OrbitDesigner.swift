import SwiftUI
import LiteChatCore

/// Both originals stay in the same place in the picker and the designer.
struct OrbitChoices: View {
    @Binding var cinema: Cinema
    var expanded = false

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
            choice("Original Video", design: nil)
                .disabled(SolarClips.files[.first] == nil)
                .help(SolarClips.files[.first] == nil ? "Requires orbit.mp4" : "Play the original Orbit Geometry video")
            choice("Earth–Moon (Native)", design: .original)
            if expanded {
                ForEach(OrbitDesign.allCases.filter { $0 != .original }, id: \.self) { design in
                    choice(design.name, design: design)
                }
            }
        }
    }

    private func choice(_ title: String, design: OrbitDesign?) -> some View {
        let selected = cinema.orbitSelection == design
        return Button {
            cinema.orbitSelection = design
        } label: {
            HStack {
                Text(title).lineLimit(1)
                Spacer(minLength: 0)
                if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
            }.frame(maxWidth: .infinity)
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct OrbitDesigner: View {
    @Binding var cinema: Cinema
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        VStack(spacing: 10) {
            OrbitChoices(cinema: $cinema, expanded: true)
            if cinema.isNativeSolar {
                controls
            } else {
                Text("Select a native design to edit its orbits and trails.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            HStack {
                if cinema.orbitDesign.hasSelectableCentre {
                    Picker("Centre", selection: $cinema.orbitStyle.centre) {
                        ForEach(OrbitDesign.Centre.allCases, id: \.self) { Text($0.name).tag($0) }
                    }.frame(maxWidth: 166)
                } else {
                    Text(cinema.orbitDesign == .binary ? "Twin stars" : "Sun · Earth · Moon")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if cinema.orbitDesign == .solar {
                    Stepper("\(cinema.orbitStyle.planets) planets", value: $cinema.orbitStyle.planets, in: 2...8)
                }
                Button("Reset") { cinema.orbitStyle = cinema.orbitDesign.defaults }
                    .help("Restore this design’s controls")
            }
            HStack {
                Text("Trail colours")
                Spacer()
                ForEach(OrbitDesign.Palette.allCases, id: \.self) { palette in
                    let pair = palette.colours
                    let selected = cinema.orbitStyle.palette == palette
                    Button { cinema.orbitStyle.palette = palette } label: {
                        Capsule().fill(LinearGradient(colors: [ChatColours.rgb(pair.0), ChatColours.rgb(pair.1)],
                                                      startPoint: .leading, endPoint: .trailing))
                            .frame(width: 29, height: 14).padding(3)
                            .overlay { if selected { Capsule().strokeBorder(Color.primary, lineWidth: 1.5) } }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help(palette.rawValue).accessibilityLabel(palette.rawValue)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            control("Orbit speed", $cinema.orbitStyle.speed, 0.25...2).disabled(reduced)
            control("Radius", $cinema.orbitStyle.radius, 0.5...1.3)
            control("Trail length", $cinema.orbitStyle.trail, 0...1)
            if cinema.mode == .adaptive {
                control("Theme Overlay", $cinema.themeOverlay, 0...1)
                    .help("Lower the overlay to see more of the trail colours")
            }
        }
    }

    private func control(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(name).frame(width: 88, alignment: .leading)
            Slider(value: value, in: range, step: 0.01).accessibilityLabel(name)
                .accessibilityValue(Text(value.wrappedValue, format: .percent.precision(.fractionLength(0))))
            Text(value.wrappedValue, format: .percent.precision(.fractionLength(0)))
                .monospacedDigit().frame(width: 43, alignment: .trailing)
        }
    }
}
