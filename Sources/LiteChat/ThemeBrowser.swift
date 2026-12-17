import SwiftUI
import LiteChatCore

/// Preview inside the menu or Settings without committing a hover to chat history.
struct ThemeSample: View {
    let theme: ChatTheme

    var body: some View {
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let p = PiThemes.shared.palettes[theme] ?? ThemePalette.resolve(theme, systemDark: dark)
        HStack(spacing: 7) {
            Text("Aa").fontWeight(.semibold).foregroundStyle(ChatColours.rgb(p.accent))
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(ChatColours.rgb(p.surface), in: RoundedRectangle(cornerRadius: 4))
            Text(theme.name).foregroundStyle(ChatColours.rgb(p.text)).lineLimit(1)
        }.font(.callout).padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            .chatCard(radius: 6, fill: ChatColours.rgb(p.window), border: ChatColours.rgb(p.border))
            .padding(.horizontal, 6).accessibilityElement(children: .combine)
    }
}

struct ThemeBrowser: View {
    let current: ChatTheme
    let choose: (ChatTheme) -> Void
    @State private var query = ""
    @State private var hovered: ChatTheme?

    static func matches(_ query: String, in themes: [ChatTheme]) -> [ChatTheme] {
        let words = query.split(whereSeparator: { $0.isWhitespace || $0 == "-" })
        return themes.filter { theme in words.allSatisfy { theme.name.localizedStandardContains(String($0)) } }
    }

    var body: some View {
        let palettes = PiThemes.shared.palettes
        let themes = ChatTheme.builtIns + PiThemes.ordered(palettes)
        let results = Self.matches(query, in: themes)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TextField("Search \(themes.count) themes", text: $query)
                    .textFieldStyle(.roundedBorder).accessibilityLabel("Search themes")
                    .onSubmit { if let first = results.first { choose(first) } }
                ThemeSample(theme: hovered ?? current)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 2), spacing: 4) {
                        ForEach(results) { theme in
                            Button { choose(theme) } label: {
                                HStack(spacing: 6) {
                                    Image(nsImage: AppearanceTile.theme(theme, palette: palettes[theme]))
                                    Text(theme.name).lineLimit(1)
                                    Spacer(minLength: 0)
                                    if current == theme { Image(systemName: "checkmark") }
                                }.padding(.horizontal, 5).frame(height: 22).contentShape(Rectangle())
                                    .background(hovered == theme ? Color.primary.opacity(0.08) : .clear,
                                                in: RoundedRectangle(cornerRadius: 4))
                            }.buttonStyle(.plain).id(theme)
                                .accessibilityAddTraits(current == theme ? .isSelected : [])
                                .onHover { inside in
                                    if inside { hovered = theme }
                                    else if hovered == theme { hovered = nil }
                                }
                        }
                    }
                }.frame(height: 100)
                    .overlay { if results.isEmpty { Text("No matching themes").foregroundStyle(.secondary) } }
                    .onAppear { proxy.scrollTo(current, anchor: .center) }
                    .onChange(of: query) {
                        hovered = nil
                        if let first = results.first { proxy.scrollTo(first, anchor: .top) }
                    }
            }
        }.onAppear { PiThemes.shared.refresh() }
    }
}
