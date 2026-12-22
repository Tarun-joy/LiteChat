import SwiftUI
import AppKit
import LiteChatCore

struct PopOutView: View {
    @Bindable var chat: ChatViewModel
    let initialChat: HistoryChat
    let settings: ChatSettings
    let icons: URL?
    let restored: Bool
    let restoring: Bool
    let retry: () -> Void
    var body: some View {
        PopOutLayout {
            if restored && chat.currentChat?.id == initialChat.id {
                ChatConversation(chat: chat, settings: settings, icons: icons)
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
    @ViewBuilder let conversation: Conversation
    @Environment(\.chatColours) private var colours
    var body: some View {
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
    }
}

struct PopOutTitle: View {
    let row: HistoryChat
    @Binding var editing: Bool
    let rename: (String) -> Void
    var body: some View {
        HStack(spacing: 6) {
            if let colour = row.colour { Circle().fill(ChatColours.tag(colour)).frame(width: 8, height: 8) }
            InlineChatTitle(title: row.title, editing: $editing, rename: rename)
                .font(.system(size: 13, weight: .semibold))
        }.frame(maxWidth: 220).fixedSize(horizontal: false, vertical: true)
    }
}

@MainActor @Observable final class PopOutController: NSObject, NSWindowDelegate {
    let session: WindowSession
    let initialChat: HistoryChat
    private(set) var restored = false
    private(set) var restoring = true
    @ObservationIgnored private var isClosed = false
    var floating: Bool { didSet { window.level = floating ? .floating : .normal; changed() } }
    var editingTitle = false
    @ObservationIgnored let window: NSWindow
    @ObservationIgnored private let changed: () -> Void
    @ObservationIgnored private let closed: () -> Void
    @ObservationIgnored private let historyChanged: () -> Void
    @ObservationIgnored private var placementSave: Task<Void, Never>?
    init(session: WindowSession, chat: HistoryChat, placement: PopOutPlacement?, settings: ChatSettings, icons: URL?, changed: @escaping () -> Void, closed: @escaping () -> Void, historyChanged: @escaping () -> Void, models: @escaping ([ChatModel]) -> Void) {
        self.session = session; initialChat = chat; floating = placement?.floating ?? false
        self.changed = changed; self.closed = closed; self.historyChanged = historyChanged
        window = PopOutWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 640), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        // Keep the titlebar non-transparent, matching the main window; a transparent titlebar drops the native scroll edge effect.
        window.title = chat.title; window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.toolbarStyle = .unifiedCompact
        window.isMovableByWindowBackground = true; window.isReleasedWhenClosed = false
        window.level = floating ? .floating : .normal
        // Bridge the SwiftUI toolbar into the window so AppKit supplies the native scroll edge.
        let host = NSHostingController(rootView: PopOutHost(controller: self, settings: settings, icons: icons, models: models))
        host.sceneBridgingOptions = [.toolbars]
        host.sizingOptions = [] // The window owns its initial, minimum and restored sizes.
        window.contentViewController = host
        window.contentMinSize = PopOutWindow.minimum
        window.setContentSize(NSSize(width: 520, height: 640))
        if let frame = placement?.frame, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) { window.setFrame(frame, display: false) }
        else { window.center() }
        window.delegate = self
    }
    func beginRename() { editingTitle = true; show() }
    var placement: PopOutPlacement { .init(chatID: initialChat.id, frame: window.frame, floating: floating) }
    func show() {
        window.makeKeyAndOrderFront(nil)
        window.contentView?.layoutSubtreeIfNeeded()
    }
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
        window.contentViewController = nil
    }
}

/// The SwiftUI toolbar can reset AppKit's size constraints after layout.
private final class PopOutWindow: NSWindow {
    static let minimum = NSSize(width: 360, height: 320)
    override var contentMinSize: NSSize {
        get { super.contentMinSize }
        set {
            super.contentMinSize = NSSize(width: max(Self.minimum.width, newValue.width),
                                          height: max(Self.minimum.height, newValue.height))
        }
    }
}

private struct PopOutHost: View {
    @Bindable var controller: PopOutController
    let settings: ChatSettings
    let icons: URL?
    let models: ([ChatModel]) -> Void
    var body: some View {
        let chat = controller.session.chat
        let row = chat.currentChat ?? controller.initialChat
        PopOutView(chat: chat, initialChat: controller.initialChat, settings: settings, icons: icons, restored: controller.restored, restoring: controller.restoring, retry: { Task { _ = await controller.restore(); models(chat.models) } })
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .toolbar {
                if #available(macOS 26, *) {
                    ToolbarItem(placement: .navigation) { titleControl(row) }
                        .sharedBackgroundVisibility(.hidden)
                    ToolbarSpacer(.flexible, placement: .primaryAction)
                    ToolbarItem(placement: .primaryAction) { copyLinkButton(row) }
                        .sharedBackgroundVisibility(.hidden)
                    if let current = chat.currentChat {
                        ToolbarItem(placement: .primaryAction) { appearanceButton(current) }
                            .sharedBackgroundVisibility(.hidden)
                    }
                    ToolbarItem(placement: .primaryAction) { pinButton }
                        .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .principal) { titleControl(row) }
                    ToolbarItem(placement: .primaryAction) { copyLinkButton(row) }
                    if let current = chat.currentChat {
                        ToolbarItem(placement: .primaryAction) { appearanceButton(current) }
                    }
                    ToolbarItem(placement: .primaryAction) { pinButton }
                }
            }
            .chatSettingsAppearance(settings, chat: row)
            .onChange(of: row.title) { controller.window.title = row.title }
            .onChange(of: controller.restored) { if controller.restored { models(chat.models) } }
            .onChange(of: chat.models) { if !chat.models.isEmpty { models(chat.models) } }
            .onChange(of: chat.history) { controller.historyDidChange() }
            .applyPromptSettings(settings, chat: chat)
    }

    private func titleControl(_ row: HistoryChat) -> some View {
        PopOutTitle(row: row, editing: $controller.editingTitle, rename: { title in
            controller.session.chat.renameChat(row.id, title: title)
            controller.historyDidChange()
        })
    }

    private func copyLinkButton(_ row: HistoryChat) -> some View {
        HeaderCopyLink(action: { copyToPasteboard(row.sessionPath) })
    }

    private func appearanceButton(_ row: HistoryChat) -> some View {
        AppearanceMenuButton(settings: settings, dark: NSApplication.shared.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua,
                             chat: row, changeChat: { theme, accent, cinema in
            controller.session.chat.setAppearance(theme: theme, accent: accent, cinema: cinema)
            controller.historyDidChange()
        }).frame(width: 24, height: 24)
    }

    private var pinButton: some View {
        Button("Float on Top", systemImage: controller.floating ? "pin.fill" : "pin") {
            controller.floating.toggle()
        }.labelStyle(.iconOnly).buttonStyle(.plain).help("Float on Top")
    }
}

extension View {
    func chatSettingsAppearance(_ settings: ChatSettings, chat: HistoryChat? = nil) -> some View {
        let look = settings.appearance(for: chat)
        let theme = look.theme
        let accent = look.accent.flatMap { UInt32($0, radix: 16) }.map(ChatColours.rgb)
        let palette = PiThemes.shared.palettes[theme]
        return preferredColorScheme((palette?.isDark ?? theme.fixedDark).map { $0 ? .dark : .light })
            .environment(\.chatTheme, theme).environment(\.chatAccent, accent).environment(\.piPalette, palette)
            .environment(\.treeAnswerStyle, TreeAnswerStyle(colourEnabled: settings.colourTreeAnswers, preset: TreeColourRules.resolve(settings.colourPreset)))
    }
    func applyPromptSettings(_ settings: ChatSettings, chat: ChatViewModel) -> some View {
        self.onChange(of: settings.systemPrompt) { Task { await chat.applySystemPromptIfIdle() } }
            .onChange(of: settings.answerFormat) { Task { await chat.applySystemPromptIfIdle() } }
            .onChange(of: settings.customAnswerPrompt) { Task { await chat.applySystemPromptIfIdle() } }
            .onChange(of: chat.canChange) { if chat.canChange { Task { await chat.applySystemPromptIfIdle() } } }
    }
}
