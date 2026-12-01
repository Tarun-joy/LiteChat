import SwiftUI
import AppKit
import LiteChatCore

struct MainChatLayout<Sidebar: View, Conversation: View>: View {
    let title: String?
    let copyLink: (() -> Void)?
    @ViewBuilder let sidebar: Sidebar
    @ViewBuilder let conversation: Conversation
    @State private var visibility: NavigationSplitViewVisibility = .all
    @State private var sizing = MainSplitSizing()
    @Environment(\.chatColours) private var colours

    var body: some View {
        NavigationSplitView(columnVisibility: $visibility) {
            sidebar.navigationSplitViewColumnWidth(260)
        } detail: {
            conversation
                .frame(minWidth: 480)
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(colours.text)
                .tint(colours.accent)
                .background {
                    if #available(macOS 26, *) {
                        // Extend only the background, not the interactive conversation,
                        // underneath the system's floating sidebar and toolbar.
                        colours.window.backgroundExtensionEffect()
                    } else {
                        colours.window
                    }
                }
                .navigationTitle(title ?? "")
                .toolbar {
                    if let copyLink {
                        ToolbarItem(placement: .primaryAction) {
                            Button("Copy Link", systemImage: "link", action: copyLink)
                                .labelStyle(.iconOnly).help("Copy Link")
                        }
                    }
                }
        }
        .navigationSplitViewStyle(.balanced)
        .onGeometryChange(for: Bool.self, of: { $0.size.width < 760 }) { narrow in
            visibility = narrow ? .detailOnly : .all
        }
        .onChange(of: visibility) { _, value in
            if value != .detailOnly, !sizing.makeRoomForSidebar() { visibility = .detailOnly }
        }
        .background(MainWindowReader { sizing.window = $0 })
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
    let icons: URL?
    var popOut: ((HistoryChat) -> Void)? = nil
    var openHistory: ((HistoryChat) -> Void)? = nil

    var body: some View {
        MainChatLayout(title: chat.currentChat?.title, copyLink: chat.currentChat.map { row in { copyToPasteboard(row.sessionPath) } }) {
            HistorySidebar(sections: chat.historySections, selectedID: chat.currentChat?.id, search: $chat.search,
                           canChange: chat.canChange && !chat.inputLocked, newChat: { Task { await chat.newChat() } },
                           openChat: { row in if let openHistory { openHistory(row) } else { Task { await chat.openChat(row) } } },
                           pin: { chat.setPinned($0, pinned: !$0.pinned) },
                           colour: { chat.setColour($0, colour: $1) }, delete: { row in Task { await chat.deleteChat(row) } },
                           popOut: popOut)
        } conversation: {
            ChatConversation(chat: chat, icons: icons)
        }
        .alert("LiteChat", isPresented: Binding(get: { chat.notice != nil }, set: { if !$0 { chat.notice = nil } })) {
            Button("OK") { chat.notice = nil }
        } message: { Text(chat.notice ?? "") }
    }
}

struct ChatConversation: View {
    @Bindable var chat: ChatViewModel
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
                             selectThinking: { level in Task { await chat.selectThinking(level) } })
                    .disabled(!chat.canEditInput)
            }
        }
    }
}
