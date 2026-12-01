import AppKit
import SwiftUI
import LiteChatCore

@main
struct LiteChatApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("LiteChat", id: "chat") {
            ChatWindow(delegate: delegate)
        }
        .defaultSize(width: 1200, height: 800)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        Settings {
            SettingsView(settings: delegate.settings, hotKeyError: delegate.hotKeyError)
                .onChange(of: delegate.settings.hotKeyModifier) { delegate.updateHotKey() }
                .onChange(of: delegate.settings.hotKeyKey) { delegate.updateHotKey() }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let dataDirectory = URL.applicationSupportDirectory.appending(path: "LiteChat", directoryHint: .isDirectory)
    lazy var historyStore = Result { try HistoryStore(url: dataDirectory.appending(path: "index.sqlite")) }
    lazy var mainSession = historyStore.map { store in
        WindowSession(configuration: EngineConfiguration(
            sessionDirectory: dataDirectory.appending(path: "sessions", directoryHint: .isDirectory),
            logFile: URL.libraryDirectory.appending(path: "Logs/LiteChat/litechat.log")
        ), store: store)
    }
    let settings = ChatSettings()
    let icons = ProviderIcons.directory()
    @Observable @MainActor final class HotKeyStatus { var error: String? }
    let hotKeyStatus = HotKeyStatus()
    var hotKeyError: String? { hotKeyStatus.error }
    private lazy var hotKey = GlobalHotKey { [weak self] in self?.showChat() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        (try? mainSession.get())?.engine.logIconDirectory(icons)
        updateHotKey()
    }
    func updateHotKey() {
        hotKeyStatus.error = hotKey.register(modifier: settings.hotKeyModifier, key: settings.hotKeyKey)
        (try? mainSession.get())?.engine.logHotKeyRegistration(succeeded: hotKeyStatus.error == nil)
    }
    var reopenWindow: (() -> Void)?
    func showChat() {
        NSApp.activate(ignoringOtherApps: true)
        reopenWindow?()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showChat()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey.unregister()
        (try? mainSession.get())?.close()
    }
}

private struct ChatWindow: View {
    let delegate: AppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Group {
            switch delegate.mainSession {
            case .success(let session):
                ChatView(chat: session.chat, icons: delegate.icons)
                    .onChange(of: delegate.settings.systemPrompt) { Task { await session.chat.applySystemPromptIfIdle() } }
                    .onChange(of: delegate.settings.answerFormat) { Task { await session.chat.applySystemPromptIfIdle() } }
                    .onChange(of: delegate.settings.customAnswerPrompt) { Task { await session.chat.applySystemPromptIfIdle() } }
                    .onChange(of: session.chat.canChange) { if session.chat.canChange { Task { await session.chat.applySystemPromptIfIdle() } } }
                    .task { await session.start() }
                    .onDisappear { session.close() }
                    .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notification in
                        if let window = notification.object as? NSWindow, window.title == "LiteChat" {
                            session.close()
                        }
                    }
            case .failure(let error):
                Text(error.localizedDescription).foregroundStyle(.red).padding()
            }
        }
        .frame(minWidth: 480, minHeight: 400)
        .preferredColorScheme(delegate.settings.colorScheme)
        .environment(\.chatAccent, delegate.settings.tint)
        .environment(\.treeAnswerStyle, TreeAnswerStyle(colourEnabled: delegate.settings.colourTreeAnswers,
                                                        preset: TreeColourRules.resolve(delegate.settings.colourPreset)))
        .onAppear {
            delegate.reopenWindow = { [openWindow] in openWindow(id: "chat") }
        }
    }
}
