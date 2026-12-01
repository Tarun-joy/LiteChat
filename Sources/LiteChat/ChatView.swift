import SwiftUI
import AppKit
import LiteChatCore

struct MainChatLayout<Sidebar: View, Conversation: View>: View {
    let title: String?
    let copyLink: (() -> Void)?
    @ViewBuilder let sidebar: (_ toggle: @escaping () -> Void) -> Sidebar
    @ViewBuilder let conversation: Conversation
    @State private var sidebarOverride: Bool?
    @Environment(\.chatColours) private var colours

    var body: some View {
        GeometryReader { geometry in
            let narrow = geometry.size.width < 760
            let showSidebar = sidebarOverride ?? !narrow
            HStack(spacing: 0) {
                if showSidebar && !narrow { sidebar { sidebarOverride = false } }
                VStack(spacing: 0) {
                    HStack(spacing: 14) {
                        if !showSidebar || narrow {
                            Button("Show Sidebar", systemImage: "sidebar.left") { sidebarOverride = !showSidebar }
                                .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(colours.secondary)
                                .padding(.leading, 62)
                        }
                        if let title { Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1) }
                        Spacer()
                        if let copyLink {
                            Button("Copy Link", systemImage: "link", action: copyLink)
                                .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(colours.secondary).help("Copy Link")
                        }
                    }.padding(.horizontal, 22).frame(height: 52)
                    conversation
                }
            }
            .onChange(of: narrow) { sidebarOverride = nil }
            .overlay(alignment: .leading) {
                if narrow && showSidebar {
                    sidebar { sidebarOverride = false }.shadow(radius: 8)
                }
            }
        }.chatAppearance()
    }
}

struct ChatView: View {
    @Bindable var chat: ChatViewModel
    let icons: URL?
    var popOut: ((HistoryChat) -> Void)? = nil
    var openHistory: ((HistoryChat) -> Void)? = nil

    var body: some View {
        MainChatLayout(title: chat.currentChat?.title, copyLink: chat.currentChat.map { row in { copyToPasteboard(row.sessionPath) } }) { toggle in
            HistorySidebar(sections: chat.historySections, selectedID: chat.currentChat?.id, search: $chat.search,
                           canChange: chat.canChange && !chat.inputLocked, newChat: { Task { await chat.newChat() } },
                           openChat: { row in if let openHistory { openHistory(row) } else { Task { await chat.openChat(row) } } },
                           pin: { chat.setPinned($0, pinned: !$0.pinned) },
                           colour: { chat.setColour($0, colour: $1) }, delete: { row in Task { await chat.deleteChat(row) } },
                           popOut: popOut, toggleSidebar: toggle)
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
