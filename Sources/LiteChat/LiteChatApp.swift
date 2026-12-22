import AppKit
import SwiftUI
import LiteChatCore

@main struct LiteChatApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        Window("LiteChat", id: "chat") { ChatWindow(delegate: delegate) }
            .defaultSize(width: 1200, height: 800).windowToolbarStyle(.unified(showsTitle: true)).windowResizability(.contentMinSize)
            .commands {
                CommandGroup(after: .appInfo) {
                    Button("Check for Updates…") { delegate.checkForUpdates(nil) }
                }
                CommandGroup(after: .newItem) {
                    Button("Open in New Window") { delegate.openCurrentInNewWindow() }
                        .disabled(!delegate.canOpenCurrentInNewWindow)
                }
            }
        Settings {
            SettingsView(settings: delegate.settings, hotKeyError: delegate.hotKeyError, models: delegate.lastModels, icons: delegate.icons, updates: delegate.updates)
                .onChange(of: delegate.settings.hotKeyModifier) { delegate.updateHotKey() }
                .onChange(of: delegate.settings.hotKeyKey) { delegate.updateHotKey() }
        }.defaultSize(width: 520, height: 440).windowResizability(.contentMinSize)
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    // Side-by-side preview builds must never attach to the installed app's sessions.
    private static let isPreview = Bundle.main.bundleIdentifier == "dev.litechat.LiteChat.Cinema"
    static let folder = isPreview ? "LiteChat Cinema" : "LiteChat"
    private let dataDirectory = URL.applicationSupportDirectory.appending(path: AppDelegate.folder, directoryHint: .isDirectory)
    private let registry = WindowRegistry()
    private let persistence = PopOutPersistence()
    private var popOuts: [UUID: PopOutController] = [:]
    private var opening: Set<UUID> = []
    private var terminating = false
    lazy var historyStore = Result { try HistoryStore(url: dataDirectory.appending(path: "index.sqlite")) }
    lazy var mainSession = historyStore.map { makeSession(store: $0) }
    let settings: ChatSettings = {
        if AppDelegate.isPreview {
            let defaults = UserDefaults.standard
            var preview = Cinema(.solar)
            preview.isNativeSolar = true
            defaults.register(defaults: ["theme": ChatTheme.midnight.rawValue,
                                         "cinema": (try? JSONEncoder().encode(preview)) ?? Data()])
        }
        return ChatSettings()
    }()
    lazy var updates = UpdateController(settings: settings)
    let icons = ProviderIcons.directory()
    @Observable @MainActor final class HotKeyStatus { var error: String? }
    let hotKeyStatus = HotKeyStatus()
    var hotKeyError: String? { hotKeyStatus.error }
    private lazy var hotKey = GlobalHotKey { [weak self] in self?.toggleQuickBar() }
    private lazy var quickBar = QuickBarController(settings: settings, icons: icons) { [weak self] request in
        await self?.handOff(request) ?? false
    }
    @Observable @MainActor final class ModelCache { var models: [ChatModel] = [] }
    private let modelCache = ModelCache()
    var lastModels: [ChatModel] { modelCache.models }
    private func makeSession(store: HistoryStore) -> WindowSession {
        WindowSession(configuration: .init(sessionDirectory: dataDirectory.appending(path: "sessions"), logFile: URL.libraryDirectory.appending(path: "Logs/\(Self.folder)/litechat.log")), store: store, registry: registry)
    }
    func cacheModels(_ models: [ChatModel]) { if !models.isEmpty { modelCache.models = models } }
    /// Responder-chain target for the gear menu and Settings "Check Now".
    @objc func checkForUpdates(_ sender: Any?) { updates.checkManually() }
    func applicationDidFinishLaunching(_ notification: Notification) {
        (try? mainSession.get())?.engine.logIconDirectory(icons)
        (try? mainSession.get())?.engine.logLogoResource()
        updateHotKey()
        updates.start()
        let saved = persistence.load()
        Task { for placement in saved {
            if let row = try? historyStore.get().chat(placement.chatID) { await openPopOut(row, placement: placement) }
        } }
    }
    func updateHotKey() {
        guard !Self.isPreview else { return }
        hotKeyStatus.error = hotKey.register(modifier: settings.hotKeyModifier, key: settings.hotKeyKey)
        (try? mainSession.get())?.engine.logHotKeyRegistration(succeeded: hotKeyStatus.error == nil)
    }
    weak var mainWindow: NSWindow?
    private var mainFrameAutosaveName = ""
    func configureMainWindow(_ window: NSWindow) {
        guard mainWindow !== window else { return }
        mainWindow = window
        window.titlebarSeparatorStyle = .none
        window.isMovableByWindowBackground = false
        // AppKit's frame autosave writes preferences during every position change.
        // Keep SwiftUI's existing frame restoration, but save only on close/quit.
        Task { [weak self, weak window] in
            guard let self, let window, self.mainWindow === window else { return }
            self.mainFrameAutosaveName = window.frameAutosaveName
            window.setFrameAutosaveName("")
        }
    }
    func saveMainFrame() {
        if !mainFrameAutosaveName.isEmpty { mainWindow?.saveFrame(usingName: mainFrameAutosaveName) }
    }
    var reopenWindow: (() -> Void)?
    func showChat() { NSApp.activate(ignoringOtherApps: true); reopenWindow?() }
    func openHistory(_ row: HistoryChat) {
        if let existing = popOuts[row.id] { existing.show(); return }
        guard !opening.contains(row.id), let main = try? mainSession.get() else { return }
        Task { await main.chat.openChat(row) }
    }
    var canOpenCurrentInNewWindow: Bool {
        guard let chat = try? mainSession.get().chat else { return false }
        return chat.currentChat != nil && chat.canChange && !chat.inputLocked
    }
    func openCurrentInNewWindow() {
        if let existing = popOuts.values.first(where: { $0.window.isKeyWindow }) { existing.show(); return }
        if canOpenCurrentInNewWindow, let row = try? mainSession.get().chat.currentChat { Task { await openPopOut(row) } }
    }
    func openPopOut(_ row: HistoryChat, placement: PopOutPlacement? = nil) async {
        if let existing = popOuts[row.id] { existing.show(); return }
        guard opening.insert(row.id).inserted else { return }
        defer { opening.remove(row.id) }
        guard let store = try? historyStore.get(), let main = try? mainSession.get() else { return }
        var transferring = false
        defer { if transferring { main.chat.finishPopOutTransfer(to: nil) } }
        if registry.owner(of: row.id) == main.id {
            guard main.chat.canChange else { main.chat.notice = "Wait for the current answer to finish before moving this chat."; return }
            guard await main.chat.beginPopOutTransfer() else { return }
            transferring = true
            guard registry.owner(of: row.id) == nil else { return }
        }
        guard let latest = try? store.chat(row.id) else { return }
        let session = makeSession(store: store)
        guard registry.claim(row.id, by: session.id) else { return }
        let controller = PopOutController(session: session, chat: latest, placement: placement, settings: settings, icons: icons,
            changed: { [weak self] in self?.savePlacements() }, closed: { [weak self] in self?.popOutClosed(row.id) }, historyChanged: { [weak self] in self?.refreshHistory() }, models: { [weak self] in self?.cacheModels($0) })
        popOuts[row.id] = controller
        controller.show(); savePlacements()
        let restored = await controller.restore()
        if transferring, restored, popOuts[row.id] === controller {
            main.chat.finishPopOutTransfer(to: session.chat)
            transferring = false
        }
    }
    private func savePlacements() { if !terminating { persistence.save(popOuts.values.map(\.placement)) } }
    private func popOutClosed(_ id: UUID) {
        popOuts.removeValue(forKey: id); savePlacements(); refreshHistory()
    }
    func renamePopOut(_ id: UUID) -> Bool {
        guard let controller = popOuts[id] else { return false }
        controller.beginRename(); return true
    }
    func refreshHistory() {
        (try? mainSession.get())?.chat.refreshHistory()
        for controller in popOuts.values { controller.session.chat.refreshHistory() }
        if let store = try? historyStore.get() { quickBar.draft.recents = (try? store.fiveMostRecentChats()) ?? [] }
    }
    private func toggleQuickBar() {
        if let store = try? historyStore.get() { quickBar.draft.recents = (try? store.fiveMostRecentChats()) ?? [] }
        if let id = quickBar.draft.targetID, !quickBar.draft.recents.contains(where: { $0.id == id }) { quickBar.draft.targetID = nil }
        quickBar.toggle(models: lastModels)
    }
    private func handOff(_ request: QuickChatRequest) async -> Bool {
        guard let main = try? mainSession.get(), main.chat.draft.isEmpty, main.chat.attachments.isEmpty, !main.chat.isRunning else { return false }
        if let id = request.targetID, let pop = popOuts[id] {
            guard pop.session.chat.canChange, pop.session.chat.draft.isEmpty, pop.session.chat.attachments.isEmpty else { pop.show(); return false }
            pop.window.close()
        }
        showChat()
        // The SwiftUI main window owns starting the engine on appearance.
        for _ in 0..<300 {
            if main.chat.canChange { return await main.chat.handOff(request) }
            if main.chat.isRunning { main.chat.notice = "Wait for the current answer before sending from the quick bar."; return false }
            if case .failed = main.engine.state { return false }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return false
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showChat(); return true }
    func applicationWillTerminate(_ notification: Notification) {
        saveMainFrame(); savePlacements(); terminating = true; hotKey.unregister(); quickBar.hide()
        (try? mainSession.get())?.close()
        for controller in popOuts.values { controller.session.close() }
        updates.applicationWillTerminate()
    }
}

private struct ChatWindow: View {
    let delegate: AppDelegate
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Group {
            switch delegate.mainSession {
            case .success(let session):
                ChatView(chat: session.chat, settings: delegate.settings, icons: delegate.icons, popOut: { row in Task { await delegate.openPopOut(row) } }, openHistory: delegate.openHistory, renamePopOut: delegate.renamePopOut, historyChanged: delegate.refreshHistory)
                    .applyPromptSettings(delegate.settings, chat: session.chat)
                    .task { await session.start(); delegate.cacheModels(session.chat.models) }
                    .onChange(of: session.chat.models) { delegate.cacheModels(session.chat.models) }
                    .onChange(of: session.chat.history) { delegate.refreshHistory() }
                    .onDisappear { session.close() }
                    .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notification in
                        if let window = notification.object as? NSWindow, window === delegate.mainWindow { delegate.saveMainFrame(); session.close() }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in session.chat.refreshHistory() }
            case .failure(let error): Text(error.localizedDescription).foregroundStyle(.red).padding()
            }
        }.frame(minWidth: 480, minHeight: 400).chatSettingsAppearance(delegate.settings)
            .background(MainWindowReader { delegate.configureMainWindow($0) })
            .onAppear { delegate.reopenWindow = { [openWindow] in openWindow(id: "chat") } }
    }
}
