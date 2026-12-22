import SwiftUI
import AppKit
import LiteChatCore

struct MainChatLayout<Sidebar: View, Conversation: View>: View {
    let title: String?
    let copyLink: (() -> Void)?
    var search: Binding<String> = .constant("")
    var editingTitle: Binding<Bool> = .constant(false)
    var rename: ((String) -> Void)? = nil
    var appearance: AppearanceMenuButton? = nil
    @ViewBuilder let sidebar: Sidebar
    @ViewBuilder let conversation: Conversation
    @State private var visibility: NavigationSplitViewVisibility = .all
    @State private var sizing = MainSplitSizing()
    @FocusState private var searchFocused: Bool
    @Environment(\.chatColours) private var appColours
    @Environment(\.colorScheme) private var appScheme
    @State private var systemDark = NSApplication.shared.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

    var body: some View {
        let detail = appearance.map { $0.settings.appearance(for: $0.chat) }
        let theme = detail?.theme ?? appColours.theme
        let accent = detail.map { $0.accent.flatMap { UInt32($0, radix: 16) }.map(ChatColours.rgb) } ?? appColours.overrideAccent
        let palette = PiThemes.shared.palettes[theme]
        let dark = palette?.isDark ?? theme.fixedDark ?? (theme == .system ? systemDark : appScheme == .dark)
        let colours = ChatColours(dark: dark, theme: theme, overrideAccent: accent, piPalette: palette)
        let detailScheme: ColorScheme = dark ? .dark : .light
        NavigationSplitView(columnVisibility: $visibility) {
            sidebar.navigationSplitViewColumnWidth(260)
                .toolbar(removing: .sidebarToggle)
        } detail: {
            ZStack {
                if #available(macOS 26, *) {
                    colours.window.backgroundExtensionEffect()
                } else {
                    colours.window.ignoresSafeArea()
                }
                conversation
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(colours.text)
                    .tint(colours.accent)
            }
            .frame(minWidth: 480)
            .navigationTitle(rename == nil ? (title ?? "") : "")
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .toolbar {
                if let copyLink {
                    if #available(macOS 26, *) {
                        ToolbarItem(placement: .primaryAction) { copyLinkButton(copyLink) }
                            .sharedBackgroundVisibility(.hidden)
                    } else {
                        ToolbarItem(placement: .primaryAction) { copyLinkButton(copyLink) }
                    }
                }
                if let appearance {
                    if #available(macOS 26, *) {
                        ToolbarItem(placement: .primaryAction) { appearance.frame(width: 24, height: 24) }
                            .sharedBackgroundVisibility(.hidden)
                    } else {
                        ToolbarItem(placement: .primaryAction) { appearance.frame(width: 24, height: 24) }
                    }
                }
            }
            .environment(\.chatTheme, theme)
            .environment(\.piPalette, palette)
            .environment(\.chatAccent, accent)
            .environment(\.colorScheme, detailScheme)
        }
        .toolbar {
            if #available(macOS 26, *) {
                ToolbarItem(placement: .navigation) { sidebarToggle }
                    .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .navigation) { titleControl.environment(\.colorScheme, detailScheme) }
                    .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .navigation) { sidebarToggle }
                ToolbarItem(placement: .navigation) { titleControl.environment(\.colorScheme, detailScheme) }
            }
        }
        .searchable(text: search, placement: .sidebar, prompt: "Search")
        .searchFocused($searchFocused)
        .onKeyPress(.escape) {
            guard searchFocused || !search.wrappedValue.isEmpty else { return .ignored }
            search.wrappedValue = ""
            searchFocused = false
            return .handled
        }
        .onGeometryChange(for: Bool.self, of: { $0.size.width < 760 }) { narrow in
            visibility = narrow ? .detailOnly : .all
        }
        .onChange(of: visibility) { _, value in
            if value != .detailOnly, !sizing.makeRoomForSidebar() { visibility = .detailOnly }
        }
        .background(MainWindowReader { sizing.window = $0 })
        .onReceive(NSApplication.shared.publisher(for: \.effectiveAppearance)) { appearance in
            systemDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
    }

    private var sidebarToggle: some View {
        Button("Toggle Sidebar", systemImage: "sidebar.left") {
            visibility = visibility == .detailOnly ? .all : .detailOnly
        }.help("Toggle Sidebar")
    }

    @ViewBuilder private var titleControl: some View {
        if let title, let rename {
            InlineChatTitle(title: title, editing: editingTitle, rename: rename)
                .font(.system(size: 13, weight: .semibold))
        }
    }

    private func copyLinkButton(_ copyLink: @escaping () -> Void) -> some View {
        HeaderCopyLink(action: copyLink).id(title)
    }
}

/// The detail keeps its 480 pt minimum. Only grow the window when a manual
/// reveal cannot fit both columns, clamping the result to the current screen.
@MainActor final class MainSplitSizing {
    weak var window: NSWindow?

    func makeRoomForSidebar() -> Bool {
        guard let window, let screen = window.screen else { return true }
        let minimum = 480.0 + 260.0 + 1.0 // divider
        guard window.frame.width < minimum else { return true }
        let available = screen.visibleFrame
        guard available.width >= minimum, !window.styleMask.contains(.fullScreen) else { return false }
        var frame = window.frame
        frame.size.width = min(max(minimum, frame.width + 260), available.width)
        frame.origin.x = max(available.minX, min(frame.minX, available.maxX - frame.width))
        window.setFrame(frame, display: true)
        return true
    }
}

struct ChatView: View {
    @Bindable var chat: ChatViewModel
    let settings: ChatSettings
    let icons: URL?
    var popOut: ((HistoryChat) -> Void)? = nil
    var openHistory: ((HistoryChat) -> Void)? = nil
    var renamePopOut: ((UUID) -> Bool)? = nil
    var historyChanged: () -> Void = {}
    @State private var editingTitle = false

    var body: some View {
        MainChatLayout(title: chat.currentChat?.title, copyLink: chat.currentChat.map { row in { copyToPasteboard(row.sessionPath) } }, search: $chat.search, editingTitle: $editingTitle, rename: chat.currentChat.map { row in { rename(row.id, $0) } }, appearance: chat.currentChat.map { row in
            AppearanceMenuButton(settings: settings, dark: NSApplication.shared.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua, chat: row, changeChat: { theme, accent, cinema in
                chat.setAppearance(theme: theme, accent: accent, cinema: cinema)
                historyChanged()
            })
        }) {
            HistorySidebar(settings: settings, sections: chat.historySections, selectedID: chat.currentChat?.id, search: $chat.search,
                           canChange: chat.canChange && !chat.inputLocked, newChat: { Task { await chat.newChat() } },
                           openChat: { row in if let openHistory { openHistory(row) } else { Task { await chat.openChat(row) } } },
                           pin: { chat.setPinned($0, pinned: !$0.pinned) },
                           colour: { chat.setColour($0, colour: $1) }, delete: { row in Task { await chat.deleteChat(row) } },
                           popOut: popOut, rename: { rename($0.id, $1) }, beginRename: { row in
                               if row.id == chat.currentChat?.id { editingTitle = true; return true }
                               return renamePopOut?(row.id) ?? false
                           })
        } conversation: {
            ChatConversation(chat: chat, settings: settings, icons: icons)
        }
        .onChange(of: chat.currentChat?.id) { editingTitle = false }
        .alert("LiteChat", isPresented: Binding(get: { chat.notice != nil }, set: { if !$0 { chat.notice = nil } })) {
            Button("OK") { chat.notice = nil }
        } message: { Text(chat.notice ?? "") }
    }
    private func rename(_ id: UUID, _ title: String) {
        chat.renameChat(id, title: title)
        historyChanged()
    }
}

struct ChatConversation: View {
    @Bindable var chat: ChatViewModel
    let settings: ChatSettings
    let icons: URL?
    var body: some View {
        if chat.restorationFailed {
            VStack(spacing: 12) {
                Text("Could not restore the chat. Your saved chat is unchanged.")
                Button("Retry") { Task { await chat.retryRestoration() } }.disabled(chat.isChangingModel)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ConversationView(messages: chat.messages, running: chat.isRunning, streaming: chat.streamingText,
                             canChange: chat.canChange && !chat.inputLocked, greeting: ChatGreeting.text(hour: Calendar.current.component(.hour, from: Date())),
                             startupError: PresentationError.from(chat.engine.state), starting: chat.engine.state == .starting,
                             edit: { message, text in Task { await chat.editAndResend(message, text: text) } },
                             regenerate: { Task { await chat.regenerate() } }) {
                ComposerView(draft: Binding(get: { chat.draft }, set: { if chat.canEditInput { chat.draft = $0 } }), attachments: chat.attachments, model: chat.selectedModel,
                             models: chat.models, thinking: chat.thinkingLevel, thinkingLevels: chat.thinkingLevels,
                             running: chat.isRunning, stopping: chat.isStopping, canSend: chat.canSend, canChange: chat.canChange,
                             icons: icons, send: { Task { await chat.send() } }, stop: { Task { await chat.stop() } },
                             attachFile: chat.attachFile, addImage: { data in
                                 do {
                                     guard let image = NSImage(data: data), let tiff = image.tiffRepresentation,
                                           let bitmap = NSBitmapImageRep(data: tiff), let png = bitmap.representation(using: .png, properties: [:]) else { return }
                                     chat.addAttachment(try .image(name: "Pasted image.png", data: png, mimeType: "image/png"))
                                 } catch { chat.notice = error.localizedDescription }
                             }, removeAttachment: chat.removeAttachment,
                             selectModel: { model in Task { await chat.selectModel(model) } },
                             selectThinking: { level in Task { await chat.selectThinking(level) } },
                             tools: chat.tools, selectTools: { choice in Task { await chat.setTools(choice) } },
                             answerFormat: settings.effectiveAnswerFormat(chat.answerFormatOverride),
                             selectAnswerFormat: { format in Task { await chat.selectAnswerFormat(format) } })
                    .disabled(!chat.canEditInput)
            }
            .background {
                CinemaBackdrop(cinema: settings.appearance(for: chat.currentChat).cinema,
                               reading: !chat.messages.isEmpty || chat.isRunning,
                               responding: chat.isRunning, draft: chat.draft)
                    .ignoresSafeArea()
            }
        }
    }
}
