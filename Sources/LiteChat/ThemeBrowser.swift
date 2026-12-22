import SwiftUI
import LiteChatCore

/// Preview inside the menu or Settings without committing a hover to chat history.
struct ThemeSample: View {
    let theme: ChatTheme
    var selected = false

    var body: some View {
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let p = PiThemes.shared.palettes[theme] ?? ThemePalette.resolve(theme, systemDark: dark)
        HStack(spacing: 7) {
            Text("Aa").fontWeight(.semibold).foregroundStyle(ChatColours.rgb(p.accent))
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(ChatColours.rgb(p.surface), in: RoundedRectangle(cornerRadius: 4))
            Text(theme.name).foregroundStyle(ChatColours.rgb(p.text)).lineLimit(1)
            if selected {
                Spacer(minLength: 0)
                Image(systemName: "checkmark").fontWeight(.semibold)
                    .foregroundStyle(ChatColours.rgb(p.text)).accessibilityHidden(true)
            }
        }.font(.callout).padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            .chatCard(radius: 6, fill: ChatColours.rgb(p.window), border: ChatColours.rgb(p.border))
            .padding(.horizontal, 6).accessibilityElement(children: .combine)
    }
}

struct ThemeBrowser: View {
    let settings: ChatSettings
    var chat: HistoryChat? = nil
    var expanded = false
    var resultsHeight: CGFloat = 308
    var selection: ChatTheme?
    var previewTheme: ((ChatTheme?) -> Void)?
    var cancel: () -> Void = {}
    let choose: (ChatTheme) -> Void
    @State private var query = ""
    @State private var highlighted: ChatTheme?
    @FocusState private var searching: Bool

    static func matches(_ query: String, in themes: [ChatTheme]) -> [ChatTheme] {
        let words = query.split(whereSeparator: { $0.isWhitespace || $0 == "-" })
        return themes.filter { theme in words.allSatisfy { theme.name.localizedStandardContains(String($0)) } }
    }

    private var current: ChatTheme { selection ?? chat?.theme ?? settings.theme }

    private func highlight(_ theme: ChatTheme?) {
        highlighted = theme
        if let previewTheme { previewTheme(theme); return }
        if let theme { settings.preview = (chat?.id, .theme(theme)) }
        else if settings.preview?.chatID == chat?.id { settings.preview = nil }
    }

    private func select(_ theme: ChatTheme) {
        highlight(nil)
        choose(theme)
    }

    var body: some View {
        let palettes = PiThemes.shared.palettes
        let themes = ChatTheme.builtIns + PiThemes.ordered(palettes)
        let results = Self.matches(query, in: themes)
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    TextField("Search \(themes.count) themes", text: $query)
                        .textFieldStyle(.roundedBorder).accessibilityLabel("Search themes")
                        .focused($searching)
                        .onSubmit { if let value = highlighted ?? results.first { select(value) } }
                        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                            guard !results.isEmpty else { return .ignored }
                            let step = press.key == .downArrow ? 1 : -1
                            let index = results.firstIndex(of: highlighted ?? current).map { $0 + step } ?? 0
                            let next = results[min(max(index, 0), results.count - 1)]
                            highlight(next)
                            proxy.scrollTo(next)
                            return .handled
                        }
                    if !expanded { ThemeSample(theme: highlighted ?? current) }
                }
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: expanded ? 1 : 2), spacing: 3) {
                        group("Built-in", results.filter { !$0.isPi })
                        group("Pi Themes", results.filter(\.isPi))
                    }
                }
                .frame(height: expanded ? resultsHeight : 118)
                .overlay { if results.isEmpty { Text("No matching themes").foregroundStyle(.secondary) } }
                .onAppear {
                    PiThemes.shared.refresh()
                    searching = expanded
                    if current.isPi || (!expanded && ChatTheme.builtIns.dropFirst(6).contains(current)) {
                        proxy.scrollTo(current, anchor: .center)
                    }
                }
                .onChange(of: query) {
                    highlight(query.isEmpty ? nil : results.first)
                    if let first = results.first { proxy.scrollTo(first, anchor: .top) }
                }
            }
        }
        .onExitCommand { highlight(nil); cancel() }
        .onDisappear { highlight(nil) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in highlight(nil) }
    }

    @ViewBuilder private func group(_ title: String, _ themes: [ChatTheme]) -> some View {
        if !themes.isEmpty {
            Section {
                ForEach(themes) { theme in
                    Button { select(theme) } label: {
                        ThemeSample(theme: theme, selected: current == theme)
                            .overlay {
                                if highlighted == theme {
                                    RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary, lineWidth: 2)
                                        .padding(.horizontal, 5)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).id(theme).help(theme.name)
                    .accessibilityLabel(theme.name)
                    .accessibilityAddTraits(current == theme ? .isSelected : [])
                    .onHover { inside in
                        if inside { highlight(theme) }
                        else if highlighted == theme { highlight(nil) }
                    }
                }
            } header: {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 6)
            }
        }
    }
}
