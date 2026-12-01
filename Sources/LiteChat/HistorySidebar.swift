import SwiftUI
import LiteChatCore

struct HistorySidebar: View {
    let settings: ChatSettings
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
    var rename: ((HistoryChat, String) -> Void)? = nil
    var beginRename: (HistoryChat) -> Bool = { _ in false }

    var body: some View {
        List(selection: selection) {
            Button("New", systemImage: "plus", action: newChat)
                .buttonStyle(.plain).disabled(!canChange).selectionDisabled()
            section("Pinned", rows: sections.pinned)
            section("Recents", rows: sections.recents)
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            SidebarSettingsMenu(settings: settings)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(12)
        }
    }

    // The open chat remains the source of truth: switching is asynchronous and
    // may fail or activate a pop-out rather than change the main conversation.
    private var selection: Binding<UUID?> {
        Binding(get: { selectedID }, set: { id in
            guard canChange, let id, id != selectedID,
                  let row = (sections.pinned + sections.recents).first(where: { $0.id == id }) else { return }
            openChat(row)
        })
    }

    private func section(_ title: String, rows: [HistoryChat]) -> some View {
        Section(title) {
            ForEach(rows) { row in
                HistoryRow(row: row, search: search, canChange: canChange, selected: row.id == selectedID,
                           pin: { pin(row) }, colour: { colour(row, $0) }, delete: { delete(row) },
                           popOut: popOut.map { action in { action(row) } }, rename: rename.map { action in { action(row, $0) } }, beginRename: { beginRename(row) })
                    .tag(row.id)
                    .selectionDisabled(!canChange && row.id != selectedID)
            }
        }
    }
}

private struct HistoryRow: View {
    let row: HistoryChat
    let search: String
    let canChange: Bool
    let selected: Bool
    let pin: () -> Void
    let colour: (ChatColour?) -> Void
    let delete: () -> Void
    let popOut: (() -> Void)?
    let rename: ((String) -> Void)?
    let beginRename: () -> Bool
    @State private var editing = false
    @State private var hovered = false
    private var actionsVisible: Bool { hovered || selected }

    var body: some View {
        HStack {
            if let tag = row.colour {
                Circle().fill(ChatColours.tag(tag)).frame(width: 8, height: 8)
            } else if row.pinned {
                Image(systemName: "bubble.left")
            }
            if editing, let rename {
                InlineChatTitle(title: row.title, editing: $editing, showPencil: false, rename: rename)
            } else {
                Text(highlightedTitle).lineLimit(1)
            }
            Spacer(minLength: 0)
            Menu { actions } label: { Image(systemName: "ellipsis") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .foregroundStyle(.secondary).tint(.secondary)
                .rotationEffect(.degrees(90))
                .accessibilityLabel("Chat actions")
                .opacity(actionsVisible ? 1 : 0).allowsHitTesting(actionsVisible).accessibilityHidden(!actionsVisible)
        }
        .contentShape(Rectangle())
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
        Button("Rename") { if !beginRename() { editing = true } }.disabled(rename == nil)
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
