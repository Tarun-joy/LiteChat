import SwiftUI
import LiteChatCore

struct ThemeBrowser: View {
    let current: ChatTheme
    let accent: UInt32?
    let systemDark: Bool
    let finish: (ChatTheme?) -> Void
    @State private var query = ""
    @State private var selection: ChatTheme?

    static func matches(_ query: String, in themes: [ChatTheme]) -> [ChatTheme] {
        let words = query.split(whereSeparator: { $0.isWhitespace || $0 == "-" })
        return themes.filter { theme in words.allSatisfy { theme.name.localizedStandardContains(String($0)) } }
    }

    var body: some View {
        let palettes = PiThemes.shared.palettes
        let themes = ChatTheme.builtIns + palettes.keys.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let results = Self.matches(query, in: themes)
        let candidate = selection.flatMap { results.contains($0) ? $0 : nil } ?? results.first
        VStack(alignment: .leading, spacing: 14) {
            Text("Choose a Theme").font(.headline)
            TextField("Search \(themes.count) themes", text: $query)
                .textFieldStyle(.roundedBorder).accessibilityLabel("Search themes")
            HStack(spacing: 16) {
                ScrollViewReader { proxy in
                    List(results, selection: $selection) { theme in
                        let p = palettes[theme] ?? ThemePalette.resolve(theme, systemDark: systemDark)
                        HStack(spacing: 8) {
                            HStack(spacing: 0) {
                                ChatColours.rgb(p.window)
                                ChatColours.rgb(p.accent)
                            }.frame(width: 24, height: 16).clipShape(RoundedRectangle(cornerRadius: 4))
                                .accessibilityHidden(true)
                            Text(theme.name).lineLimit(1)
                            Spacer()
                            if theme == current { Image(systemName: "checkmark").accessibilityLabel("Current theme") }
                        }.tag(theme).id(theme)
                    }.listStyle(.inset)
                    .onAppear {
                        selection = results.contains(current) ? current : results.first
                        if let selection { proxy.scrollTo(selection, anchor: .center) }
                    }
                    .onChange(of: query) {
                        selection = results.first
                        if let selection { proxy.scrollTo(selection, anchor: .top) }
                    }
                }.frame(width: 234)
                if let candidate {
                    let p = palettes[candidate] ?? ThemePalette.resolve(candidate, systemDark: systemDark)
                    preview(candidate, p)
                } else {
                    ContentUnavailableView.search(text: query)
                }
            }.frame(height: 290)
            HStack {
                Text("\(results.count) of \(themes.count) themes").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { finish(nil) }.keyboardShortcut(.cancelAction)
                Button("Apply Theme") { finish(candidate) }.keyboardShortcut(.defaultAction).disabled(candidate == nil)
            }
        }.padding(20).frame(width: 590).background(Color(nsColor: .windowBackgroundColor))
            .task { await PiThemes.shared.refresh() }
    }

    private func preview(_ theme: ChatTheme, _ palette: ThemePalette) -> some View {
        let colours = ChatColours(dark: palette.isDark, theme: theme,
                                  overrideAccent: accent.map(ChatColours.rgb), piPalette: palette)
        return VStack(alignment: .leading, spacing: 14) {
            Text(theme.isPi ? "Pi theme" : "LiteChat").font(.caption).foregroundStyle(colours.secondary)
            Text(theme.name).font(.title2.bold()).lineLimit(2)
            Text("How does this look?").padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .chatCard(radius: 10, fill: colours.surface, border: colours.border)
            Label("Preview", systemImage: "sparkles").foregroundStyle(colours.accent)
            Text("This is how your answers will look.")
            Spacer(minLength: 0)
        }.padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(colours.text).chatCard(radius: 12, fill: colours.window, border: colours.border)
    }
}
