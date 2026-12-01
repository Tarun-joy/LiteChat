import SwiftUI
import AppKit
import LiteChatCore

struct PopOutView: View {
    @Bindable var chat: ChatViewModel
    let initialChat: HistoryChat
    let icons: URL?
    let restored: Bool
    let restoring: Bool
    let retry: () -> Void
    var body: some View {
        PopOutLayout {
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
    @ViewBuilder let conversation: Conversation
    var body: some View {
        conversation.chatAppearance()
    }
}

private struct PopOutTitle: View {
    let row: HistoryChat
    var body: some View {
        HStack(spacing: 6) {
            if let colour = row.colour { Circle().fill(ChatColours.tag(colour)).frame(width: 8, height: 8) }
            Text(row.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
        }.frame(maxWidth: 220).fixedSize(horizontal: false, vertical: true)
    }
}

@MainActor @Observable final class PopOutController: NSObject, NSWindowDelegate, NSToolbarDelegate {
    let session: WindowSession
    let initialChat: HistoryChat
    private(set) var restored = false
    private(set) var restoring = true
    @ObservationIgnored private var isClosed = false
    var floating: Bool { didSet { window.level = floating ? .floating : .normal; updateToolbar(); changed() } }
    private static let titleItem = NSToolbarItem.Identifier("ChatTitle")
    private static let pinItem = NSToolbarItem.Identifier("FloatOnTop")
    @ObservationIgnored let window: NSWindow
    @ObservationIgnored private let titleAccessory = NSTitlebarAccessoryViewController()
    @ObservationIgnored private let pinAccessory = NSTitlebarAccessoryViewController()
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
        window.titlebarSeparatorStyle = .none
        window.toolbarStyle = .unified
        let toolbar = NSToolbar(identifier: "PopOutToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.centeredItemIdentifiers = [Self.titleItem]
        window.toolbar = toolbar
        // AppKit's plain toolbar item style still uses Liquid Glass on macOS 26.
        // Titlebar accessories keep native controls in the same row without that background.
        if #available(macOS 26, *) {
            titleAccessory.layoutAttribute = .left
            titleAccessory.view = titleView(chat)
            window.addTitlebarAccessoryViewController(titleAccessory)
            pinAccessory.layoutAttribute = .right
            let pin = NSButton(image: NSImage(systemSymbolName: floating ? "pin.fill" : "pin", accessibilityDescription: "Float on Top") ?? NSImage(), target: self, action: #selector(toggleFloating))
            pin.isBordered = false
            pin.toolTip = "Float on Top"
            pin.setAccessibilityLabel("Float on Top")
            pin.frame = NSRect(x: 0, y: 0, width: 36, height: 28)
            pinAccessory.view = pin
            window.addTitlebarAccessoryViewController(pinAccessory)
        }
        window.isMovableByWindowBackground = true; window.isReleasedWhenClosed = false; window.contentMinSize = NSSize(width: 360, height: 320)
        window.level = floating ? .floating : .normal
        window.contentView = NSHostingView(rootView: PopOutHost(controller: self, settings: settings, icons: icons, models: models))
        if let frame = placement?.frame, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) { window.setFrame(frame, display: false) }
        else { window.center() }
        window.delegate = self
    }
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        if #available(macOS 26, *) { return [] }
        return [Self.titleItem, .flexibleSpace, Self.pinItem]
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: identifier)
        if identifier == Self.titleItem {
            item.label = "Chat Title"
            item.view = titleView(session.chat.currentChat ?? initialChat)
            item.visibilityPriority = .high
        } else if identifier == Self.pinItem {
            item.label = "Float on Top"
            item.toolTip = "Float on Top"
            item.image = NSImage(systemSymbolName: floating ? "pin.fill" : "pin", accessibilityDescription: "Float on Top")
            item.target = self
            item.action = #selector(toggleFloating)
            item.visibilityPriority = .user
        } else { return nil }
        return item
    }
    private func titleView(_ row: HistoryChat) -> NSView {
        let view = NSHostingView(rootView: PopOutTitle(row: row))
        view.frame.size = view.fittingSize
        return view
    }
    @objc private func toggleFloating() { floating.toggle() }
    func updateToolbar() {
        let row = session.chat.currentChat ?? initialChat
        window.title = row.title
        if #available(macOS 26, *) {
            // Resize the installed accessory rather than replacing its view hierarchy.
            if let view = titleAccessory.view as? NSHostingView<PopOutTitle> {
                view.rootView = PopOutTitle(row: row)
                view.frame.size.width = view.fittingSize.width
            }
            (pinAccessory.view as? NSButton)?.image = NSImage(systemSymbolName: floating ? "pin.fill" : "pin", accessibilityDescription: "Float on Top")
        }
        for item in window.toolbar?.items ?? [] {
            if item.itemIdentifier == Self.titleItem { item.view = titleView(row) }
            if item.itemIdentifier == Self.pinItem {
                item.image = NSImage(systemSymbolName: floating ? "pin.fill" : "pin", accessibilityDescription: "Float on Top")
            }
        }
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
        PopOutView(chat: chat, initialChat: controller.initialChat, icons: icons, restored: controller.restored, restoring: controller.restoring, retry: { Task { _ = await controller.restore(); models(chat.models) } })
            .frame(minWidth: 360, minHeight: 320)
            .chatSettingsAppearance(settings)
            .onChange(of: chat.currentChat) { controller.updateToolbar() }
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
