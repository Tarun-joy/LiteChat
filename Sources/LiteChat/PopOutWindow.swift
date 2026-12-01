import SwiftUI
import AppKit
import LiteChatCore

struct PopOutView: View {
    @Bindable var chat: ChatViewModel
    let initialChat: HistoryChat
    let icons: URL?
    @Binding var floating: Bool
    let restored: Bool
    let restoring: Bool
    let retry: () -> Void
    var body: some View {
        PopOutLayout(row: chat.currentChat ?? initialChat, floating: $floating) {
            if restored && chat.currentChat?.id == initialChat.id {
                ChatConversation(chat: chat, icons: icons)
            } else {
                VStack(spacing: 12) {
                    if restoring { ProgressView("Opening chat…") }
                    else { Text("Could not restore this chat."); Button("Retry", action: retry) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.alert("LiteChat", isPresented: Binding(get: { chat.notice != nil }, set: { if !$0 { chat.notice = nil } })) {
            Button("OK") { chat.notice = nil }
        } message: { Text(chat.notice ?? "") }
    }
}

struct PopOutLayout<Conversation: View>: View {
    let row: HistoryChat
    @Binding var floating: Bool
    @ViewBuilder let conversation: Conversation
    @Environment(\.chatColours) private var colours
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Color.clear.frame(width: 64, height: 1)
                Spacer(minLength: 0)
                if let tag = row.colour { Circle().fill(ChatColours.tag(tag)).frame(width: 8, height: 8) }
                Text(row.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
                Button { floating.toggle() } label: {
                    Image(systemName: "pin.fill").foregroundStyle(floating ? colours.accent : colours.secondary)
                        .frame(width: 30, height: 26).background(floating ? colours.selection : .clear, in: RoundedRectangle(cornerRadius: 6))
                }.buttonStyle(.plain).help("Float on Top").accessibilityLabel("Float on Top")
            }.padding(.horizontal, 16).frame(height: 48)
            conversation
        }.chatAppearance()
    }
}

@MainActor @Observable final class PopOutController: NSObject, NSWindowDelegate {
    let session: WindowSession
    let initialChat: HistoryChat
    private(set) var restored = false
    private(set) var restoring = true
    @ObservationIgnored private var isClosed = false
    var floating: Bool { didSet { window.level = floating ? .floating : .normal; changed() } }
    @ObservationIgnored let window: NSWindow
    @ObservationIgnored private let changed: () -> Void
    @ObservationIgnored private let closed: () -> Void
    @ObservationIgnored private let historyChanged: () -> Void
    @ObservationIgnored private var placementSave: Task<Void, Never>?
    init(session: WindowSession, chat: HistoryChat, placement: PopOutPlacement?, settings: ChatSettings, icons: URL?, changed: @escaping () -> Void, closed: @escaping () -> Void, historyChanged: @escaping () -> Void, models: @escaping ([ChatModel]) -> Void) {
        self.session = session; initialChat = chat; floating = placement?.floating ?? false
        self.changed = changed; self.closed = closed; self.historyChanged = historyChanged
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 640), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        window.title = chat.title; window.titleVisibility = .hidden; window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true; window.isReleasedWhenClosed = false; window.contentMinSize = NSSize(width: 360, height: 320)
        window.level = floating ? .floating : .normal
        window.contentView = NSHostingView(rootView: PopOutHost(controller: self, settings: settings, icons: icons, models: models))
        if let frame = placement?.frame, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) { window.setFrame(frame, display: false) }
        else { window.center() }
        window.delegate = self
    }
    var placement: PopOutPlacement { .init(chatID: initialChat.id, frame: window.frame, floating: floating) }
    func show() { window.makeKeyAndOrderFront(nil) }
    func restore() async -> Bool {
        guard !isClosed else { return false }
        restoring = true
        let success = await session.chat.restoreChat(initialChat)
        restored = success && !isClosed
        restoring = false
        return restored
    }
    private func schedulePlacementSave() {
        placementSave?.cancel()
        placementSave = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            self?.changed()
        }
    }
    func windowDidMove(_ notification: Notification) { schedulePlacementSave() }
    func windowDidResize(_ notification: Notification) { schedulePlacementSave() }
    func windowDidEndLiveResize(_ notification: Notification) {
        placementSave?.cancel(); changed()
    }
    func historyDidChange() { historyChanged() }
    func windowWillClose(_ notification: Notification) {
        placementSave?.cancel()
        isClosed = true; session.close(); closed()
        window.contentView = nil
    }
}

private struct PopOutHost: View {
    @Bindable var controller: PopOutController
    let settings: ChatSettings
    let icons: URL?
    let models: ([ChatModel]) -> Void
    var body: some View {
        let chat = controller.session.chat
        PopOutView(chat: chat, initialChat: controller.initialChat, icons: icons, floating: $controller.floating, restored: controller.restored, restoring: controller.restoring, retry: { Task { _ = await controller.restore(); models(chat.models) } })
            .frame(minWidth: 360, minHeight: 320)
            .chatSettingsAppearance(settings)
            .onChange(of: controller.restored) { if controller.restored { models(chat.models) } }
            .onChange(of: chat.models) { if !chat.models.isEmpty { models(chat.models) } }
            .onChange(of: chat.history) { controller.historyDidChange() }
            .applyPromptSettings(settings, chat: chat)
    }
}

extension View {
    func chatSettingsAppearance(_ settings: ChatSettings) -> some View {
        preferredColorScheme(settings.colorScheme).environment(\.chatAccent, settings.tint)
            .environment(\.treeAnswerStyle, TreeAnswerStyle(colourEnabled: settings.colourTreeAnswers, preset: TreeColourRules.resolve(settings.colourPreset)))
    }
    func applyPromptSettings(_ settings: ChatSettings, chat: ChatViewModel) -> some View {
        self.onChange(of: settings.systemPrompt) { Task { await chat.applySystemPromptIfIdle() } }
            .onChange(of: settings.answerFormat) { Task { await chat.applySystemPromptIfIdle() } }
            .onChange(of: settings.customAnswerPrompt) { Task { await chat.applySystemPromptIfIdle() } }
            .onChange(of: chat.canChange) { if chat.canChange { Task { await chat.applySystemPromptIfIdle() } } }
    }
}
