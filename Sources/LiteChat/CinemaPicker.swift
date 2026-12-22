import SwiftUI
import LiteChatCore

private extension Cinema.Effect {
    var symbol: String {
        switch self {
        case .off: "circle.slash"
        case .flow: "infinity"
        case .aurora: "waveform"
        case .space: "sparkles"
        case .glass: "drop"
        case .eclipse: "sun.haze"
        case .ocean: "water.waves"
        case .rain: "cloud.rain"
        case .silk: "wind"
        case .hole: "tornado"
        case .solar: "film"
        }
    }
}

/// The popover owns uncommitted changes. Hover never writes preferences or a chat row.
struct CinemaPicker: View {
    static let preferredSize = CGSize(width: 392, height: 660)
    let maximumHeight: CGFloat
    @State private var hoveredTheme: ChatTheme?
    let settings: ChatSettings
    let chat: HistoryChat?
    let finish: (CinemaLook?) -> Void
    @State private var draft: CinemaLook
    @State private var hovering: Cinema?
    private enum Page { case effects, framing, designer }
    @State private var page = Page.effects
    @State private var solar = Cinema(.solar)
    @State private var generated = Cinema(.flow)
    @State private var variants: [Cinema.Effect: Cinema.Variant] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduced

    init(settings: ChatSettings, chat: HistoryChat?, initial: CinemaLook,
         maximumHeight: CGFloat = Self.preferredSize.height, finish: @escaping (CinemaLook?) -> Void) {
        self.maximumHeight = maximumHeight
        self.settings = settings
        self.chat = chat
        self.finish = finish
        var look = initial
        look.cinema = SolarClips.resolved(initial.cinema)
        _draft = State(initialValue: look)
    }

    private var shown: CinemaLook {
        var result = draft
        if enabled, let hovering { result.cinema = hovering }
        if !enabled, let hoveredTheme { result.theme = hoveredTheme }
        return result
    }

    private var enabled: Bool { draft.cinema.mode != .classic }
    private var favourite: Bool { settings.favourites.contains(draft.favourite) }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(page == .designer ? "Orbit Designer" : "Cinematic").font(.headline)
                Text(chat == nil ? "App default" : "This chat").foregroundStyle(.secondary)
                Spacer()
                if enabled {
                    Button(page == .effects ? "Frame…" : "Back") {
                        hovering = nil
                        page = page == .effects ? .framing : .effects
                    }
                }
                if page == .effects { favourites }
            }
            // Keep navigation and Apply/Cancel fixed, even on short screens.
            let height = max(80, maximumHeight - 110)
            VStack(spacing: 12) {
                if page == .effects {
                    Picker("Mode", selection: $draft.cinema.mode) {
                        ForEach(Cinema.Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).labelsHidden()
                }
                if enabled {
                    ScrollView {
                        VStack(spacing: 12) {
                            switch page {
                            case .framing:
                                CinemaFramingView(look: $draft) { report in banner(report: report) }
                            case .designer:
                                banner()
                                OrbitDesigner(cinema: $draft.cinema)
                            case .effects:
                                banner()
                                options
                            }
                        }.fixedSize(horizontal: false, vertical: true)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .id(page)
                } else {
                    ThemeBrowser(settings: settings, chat: chat, expanded: true, resultsHeight: max(20, height - 70),
                                 selection: draft.theme, previewTheme: { hoveredTheme = $0 },
                                 cancel: { finish(nil) }) { draft.theme = $0 }
                }
            }
            .frame(height: height, alignment: .top)
            Divider()
            HStack {
                if enabled && CinemaRenderer.shared == nil {
                    Text("Metal unavailable").foregroundStyle(.secondary)
                } else if enabled {
                    Toggle("Dim behind text", isOn: $draft.cinema.dimBehindText)
                        .help("Soften the background under chat text. Previews stay undimmed.")
                } else {
                    Text("Effects off").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") { finish(nil) }.keyboardShortcut(.cancelAction)
                Button("Apply") { finish(draft) }.keyboardShortcut(.defaultAction)
            }
        }
        .controlSize(.small)
        .padding(16).frame(width: Self.preferredSize.width)
        .onChange(of: draft.cinema.mode) { hovering = nil; hoveredTheme = nil }
        .onChange(of: shown) { settings.preview = (chat?.id, .look(shown)) }
        .onDisappear { if settings.preview?.chatID == chat?.id { settings.preview = nil } }
    }

    @ViewBuilder private var options: some View {
        HStack {
            Text("Base theme")
            Spacer()
            Menu {
                ForEach(ChatTheme.builtIns) { base in themeItem(base) }
                let imported = PiThemes.ordered(PiThemes.shared.palettes)
                if !imported.isEmpty {
                    Divider()
                    ForEach(imported) { base in themeItem(base) }
                }
            } label: { Text(draft.theme.name).lineLimit(1) }
            .frame(width: 206).accessibilityLabel("Base theme")
        }
        if draft.cinema.mode == .adaptive {
            slider("Theme Overlay", $draft.cinema.themeOverlay)
                .help("Blend the original colours with the base theme and accent")
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            ForEach(Cinema.Effect.allCases.dropFirst().filter { $0 != .solar }, id: \.self) { effect in
                choice(effect.rawValue, symbol: effect.symbol, value: option(effect), selected: effect == draft.cinema.effect) {
                    select(effect)
                }
            }
        }
        HStack {
            choice("Solar System", value: option(.solar), selected: draft.cinema.effect == .solar) { select(.solar) }
            if draft.cinema.isOrbitGeometry {
                Button {
                    hovering = nil
                    page = .designer
                } label: {
                    Label("Orbit Designer…", systemImage: "circle.hexagongrid")
                }.help("Explore the original video and native orbit patterns")
            } else if draft.cinema.effect == .solar && SolarClips.files[draft.cinema.variant] != nil {
                Picker("Solar renderer", selection: $draft.cinema.isNativeSolar) {
                    Text("Video").tag(false)
                    Text("Native").tag(true)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 164)
                    .help("Compare the original clip with a live Metal animation")
            }
        }
        Group {
            HStack(spacing: 4) {
                ForEach(Cinema.Variant.standard, id: \.self) { variant in
                    let effect = draft.cinema.effect
                    choice(effect.variants[variant.rawValue], value: option(effect, variant), selected: draft.cinema.variant == variant) {
                        draft.cinema = option(effect, variant)
                    }
                }
            }
            if draft.cinema.isOrbitGeometry {
                OrbitChoices(cinema: $draft.cinema)
            }
            if draft.cinema.effect == .solar {
                let jupiter = option(.solar, .jupiter)
                choice(jupiter.effect.variants[jupiter.variant.rawValue], value: jupiter,
                       selected: draft.cinema.variant == .jupiter) {
                    draft.cinema = jupiter
                }
            }
            Divider()
            VStack(spacing: 5) {
                slider("Intensity", $draft.cinema.intensity)
                if draft.cinema.effect == .solar {
                    slider("Contrast", $draft.cinema.contrast, maximum: 2)
                        .help("100% keeps the original contrast")
                }
                slider("Speed", $draft.cinema.speed).disabled(reduced)
                slider("Opacity", $draft.cinema.opacity)
            }
            HStack {
                Spacer()
                Toggle("React to chat", isOn: $draft.cinema.reactive).disabled(reduced)
                    .help("Subtle motion while typing and receiving replies")
            }
            if reduced { Text("Reduce Motion is on. Effects appear as stills.").font(.caption) }
        }
    }

    private func themeItem(_ theme: ChatTheme) -> some View {
        Button { draft.theme = theme } label: {
            if theme == draft.theme { Label(theme.name, systemImage: "checkmark") }
            else { Text(theme.name) }
        }
    }

    private var favourites: some View {
        HStack(spacing: 6) {
            Button {
                if favourite { settings.favourites.removeAll { $0 == draft.favourite } }
                else { settings.favourites.append(draft.favourite) }
            } label: {
                Label(favourite ? "Remove favourite" : "Save favourite", systemImage: favourite ? "star.fill" : "star")
            }.labelStyle(.iconOnly).buttonStyle(.borderless)
                .help(favourite ? "Remove favourite" : "Save this combination")
            Menu("Favourites") {
                ForEach(Array(settings.favourites.enumerated()), id: \.offset) { index, item in
                    Button("\(index + 1). \(item.theme.name) · \(item.cinema.name)") {
                        hovering = nil
                        draft.recall(item)
                        draft.cinema = SolarClips.resolved(draft.cinema)
                    }
                }
            }.fixedSize().disabled(settings.favourites.isEmpty)
        }
    }

    private func banner(report: ((Double) -> Void)? = nil) -> some View {
        let look = shown
        let palette = PiThemes.shared.palettes[look.theme]
        let accent = look.accent.flatMap { UInt32($0, radix: 16) }.map(ChatColours.rgb)
        let dark = palette?.isDark ?? look.theme.fixedDark ?? (NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        return ZStack(alignment: .bottomLeading) {
            ChatColours.rgb((palette ?? .resolve(look.theme, systemDark: dark)).window)
            CinemaBackdrop(cinema: look.cinema, reading: page == .designer, responding: false, draft: "", preview: true, onProgress: report)
            if page == .effects {
                Text(look.cinema.name).font(.caption.weight(.medium))
                    .padding(.horizontal, 8).padding(.vertical, 4).background(.regularMaterial, in: Capsule()).padding(8)
            }
        }
        .environment(\.chatTheme, look.theme).environment(\.piPalette, palette)
        .environment(\.chatAccent, accent).environment(\.colorScheme, dark ? .dark : .light)
        .frame(height: page == .framing ? 280 : (page == .designer ? 174 : 96)).clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func option(_ effect: Cinema.Effect, _ variant: Cinema.Variant? = nil) -> Cinema {
        var result = draft.cinema
        if effect == .solar && result.effect != .solar { result = solar }
        if effect != .solar && result.effect == .solar { result = generated }
        result.copyScenePreferences(from: draft.cinema)
        result.dimBehindText = draft.cinema.dimBehindText
        result.effect = effect
        result.mode = draft.cinema.mode
        result.themeOverlay = draft.cinema.themeOverlay
        result.variant = variant ?? (effect == draft.cinema.effect ? draft.cinema.variant : variants[effect] ?? .first)
        return SolarClips.resolved(result)
    }

    private func select(_ effect: Cinema.Effect) {
        hovering = nil
        if draft.cinema.effect == .solar { solar = draft.cinema }
        else { generated = draft.cinema }
        variants[draft.cinema.effect] = draft.cinema.variant
        draft.cinema = option(effect)
    }

    private func choice(_ title: String, symbol: String? = nil, value: Cinema, selected: Bool,
                        action: @escaping () -> Void) -> some View {
        Button { hovering = nil; action() } label: {
            VStack(spacing: 4) {
                if let symbol { Image(systemName: symbol).font(.system(size: 15)).frame(height: 17) }
                Text(title).lineLimit(1).minimumScaleFactor(0.88)
            }
            .frame(maxWidth: .infinity, minHeight: symbol == nil ? 26 : 47)
            .background(selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(hovering == value ? 0.10 : 0.045),
                        in: RoundedRectangle(cornerRadius: 7))
            .overlay { if selected { RoundedRectangle(cornerRadius: 7).strokeBorder(Color.accentColor) } }
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .onHover { inside in
                if inside { hovering = value }
                else if hovering == value { hovering = nil }
            }
    }

    private func slider(_ name: String, _ value: Binding<Double>, maximum: Double = 1) -> some View {
        HStack {
            Text(name).frame(minWidth: 60, alignment: .leading)
            Slider(value: value, in: 0...maximum, step: 0.01).accessibilityLabel(name)
                .accessibilityValue(Text(value.wrappedValue, format: .percent.precision(.fractionLength(0))))
            Text(value.wrappedValue, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                .frame(width: 44, alignment: .trailing)
        }
    }
}
