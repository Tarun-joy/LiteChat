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
        .defaultSize(width: 800, height: 560)
        Settings {
            SettingsView(settings: delegate.settings, hotKeyError: delegate.hotKeyError)
                .onChange(of: delegate.settings.hotKeyModifier) { delegate.updateHotKey() }
                .onChange(of: delegate.settings.hotKeyKey) { delegate.updateHotKey() }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = EngineClient(configuration: EngineConfiguration(
        sessionDirectory: URL.applicationSupportDirectory.appending(path: "LiteChat/sessions", directoryHint: .isDirectory),
        logFile: URL.libraryDirectory.appending(path: "Logs/LiteChat/litechat.log")
    ))
    lazy var chat = ChatViewModel(engine: engine)
    let settings = ChatSettings()
    let icons = ProviderIcons.directory()
    @Observable @MainActor final class HotKeyStatus { var error: String? }
    let hotKeyStatus = HotKeyStatus()
    var hotKeyError: String? { hotKeyStatus.error }
    private lazy var hotKey = GlobalHotKey { [weak self] in self?.showChat() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        engine.logIconDirectory(icons)
        updateHotKey()
    }
    func updateHotKey() {
        hotKeyStatus.error = hotKey.register(modifier: settings.hotKeyModifier, key: settings.hotKeyKey)
        engine.logHotKeyRegistration(succeeded: hotKeyStatus.error == nil)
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
        chat.close()
    }
}

private struct ChatWindow: View {
    let delegate: AppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ChatView(chat: delegate.chat, icons: delegate.icons)
            .preferredColorScheme(delegate.settings.colorScheme)
            .tint(delegate.settings.tint)
            .onChange(of: delegate.settings.systemPrompt) { Task { await delegate.chat.applySystemPromptIfIdle() } }
            .onChange(of: delegate.chat.canChange) { if delegate.chat.canChange { Task { await delegate.chat.applySystemPromptIfIdle() } } }
            .onAppear {
                delegate.reopenWindow = { [openWindow] in openWindow(id: "chat") }
            }
            .task { await delegate.chat.start() }
            .onDisappear { delegate.chat.close() }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notification in
                if let window = notification.object as? NSWindow, window.title == "LiteChat" {
                    delegate.chat.close()
                }
            }
    }
}
