import SwiftUI
import LiteChatCore

struct HistorySidebar: View {
    let sections: HistorySections
    let selectedID: UUID?
    @Binding var search: String
    let canChange: Bool
    let newChat: () -> Void
    let openChat: (HistoryChat) -> Void
    let pin: (HistoryChat) -> Void
    let colour: (HistoryChat, ChatColour?) -> Void
    let delete: (HistoryChat) -> Void
    var popOut: ((HistoryChat) -> Void)? = nil
    let toggleSidebar: () -> Void
    @Environment(\.chatColours) private var colours
    @State private var searching = false
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Hide Sidebar", systemImage: "sidebar.left", action: toggleSidebar)
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(colours.secondary)
            }.padding(.horizontal, 12).frame(height: 52)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    sidebarButton("New", icon: "plus", selected: selectedID == nil && !searching, action: newChat)
                        .disabled(!canChange)
                    if searching || !search.isEmpty {
                        HStack(spacing: 9) {
                            Image(systemName: "magnifyingglass")
                            TextField("Search", text: $search).textFieldStyle(.plain).focused($searchFocused)
                            Button("Clear", systemImage: "xmark.circle.fill") {
                                search = ""; searching = false; searchFocused = false
                            }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(colours.secondary)
                        }.padding(.horizontal, 12).frame(height: 34)
                            .chatCard(radius: 8, fill: colours.surface, border: colours.accent)
                    } else {
                        sidebarButton("Search", icon: "magnifyingglass", selected: false) {
                            searching = true; searchFocused = true
                        }
                    }
                    section("Pinned", rows: sections.pinned)
                    section("Recents", rows: sections.recents)
                }.padding(.horizontal, 10).padding(.bottom, 12)
            }
        }
        .frame(width: 260)
        .background { Rectangle().fill(.thinMaterial).overlay(colours.sidebar.opacity(0.94)) }
    }

    private func section(_ title: String, rows: [HistoryChat]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(colours.secondary)
                .padding(.leading, 12).padding(.bottom, 7)
            ForEach(rows) { row in
                HistoryRow(row: row, selected: selectedID == row.id, search: search, canChange: canChange,
                           open: { openChat(row) }, pin: { pin(row) }, colour: { colour(row, $0) }, delete: { delete(row) },
                           popOut: popOut.map { action in { action(row) } })
            }
        }.padding(.top, 24)
    }

    private func sidebarButton(_ title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        HoverRow(selected: selected) {
            Button(action: action) {
                HStack(spacing: 12) { Image(systemName: icon).frame(width: 14); Text(title); Spacer() }
                    .padding(.horizontal, 12).frame(height: 34).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }
}

private struct HoverRow<Content: View>: View {
    let selected: Bool
    @ViewBuilder let content: Content
    @State private var hovered = false
    @Environment(\.chatColours) private var colours
    var body: some View {
        content.background(selected || hovered ? colours.selection : .clear, in: RoundedRectangle(cornerRadius: 8))
            .onHover { hovered = $0 }
    }
}

private struct HistoryRow: View {
    let row: HistoryChat
    let selected: Bool
    let search: String
    let canChange: Bool
    let open: () -> Void
    let pin: () -> Void
    let colour: (ChatColour?) -> Void
    let delete: () -> Void
    let popOut: (() -> Void)?
    @Environment(\.chatColours) private var colours
    @State private var hovered = false

    var body: some View {
        HStack(spacing: 4) {
            Button(action: open) {
                HStack(spacing: 10) {
                    if let tag = row.colour {
                        Circle().fill(ChatColours.tag(tag)).frame(width: 8, height: 8)
                    } else if row.pinned {
                        Image(systemName: "bubble.left").frame(width: 14)
                    }
                    Text(highlightedTitle).lineLimit(1)
                    Spacer(minLength: 0)
                }.padding(.leading, 12).frame(height: 34).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(!canChange)
            if hovered {
                Menu { actions } label: { Image(systemName: "ellipsis").frame(width: 18) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .foregroundStyle(colours.secondary).accessibilityLabel("Chat actions")
                    .padding(.trailing, 8)
            } else { Spacer().frame(width: 12) }
        }
        .background(selected || hovered ? colours.selection : .clear, in: RoundedRectangle(cornerRadius: 8))
        .onHover { hovered = $0 }
        .contextMenu { actions }
    }

    private var highlightedTitle: AttributedString {
        var title = AttributedString(row.title)
        for word in search.split(whereSeparator: \.isWhitespace) {
            var start = title.startIndex
            while start < title.endIndex, let range = title[start...].range(of: String(word), options: .caseInsensitive) {
                title[range].font = .system(size: 14, weight: .semibold)
                start = range.upperBound
            }
        }
        return title
    }

    @ViewBuilder private var actions: some View {
        Button(row.pinned ? "Unpin" : "Pin", action: pin)
        Button("Open in New Window") { popOut?() }.disabled(popOut == nil || !canChange)
        Button("Copy Link") { copyToPasteboard(row.sessionPath) }
        Menu("Colour") {
            Button { colour(nil) } label: { colourLabel("None", tag: nil) }
            ForEach(ChatColour.allCases) { tag in
                Button { colour(tag) } label: { colourLabel(tag.rawValue.capitalized, tag: tag) }
            }
        }
        Divider()
        Button("Delete", role: .destructive, action: delete).disabled(!canChange)
    }

    private func colourLabel(_ title: String, tag: ChatColour?) -> some View {
        HStack {
            if let tag { Image(systemName: "circle.fill").foregroundStyle(ChatColours.tag(tag)) }
            Text(title)
            if row.colour == tag { Image(systemName: "checkmark") }
        }
    }
}
