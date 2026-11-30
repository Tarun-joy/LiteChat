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
        .defaultSize(width: 640, height: 480)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = EngineClient(configuration: EngineConfiguration(
        sessionDirectory: URL.applicationSupportDirectory.appending(path: "LiteChat/sessions", directoryHint: .isDirectory),
        logFile: URL.libraryDirectory.appending(path: "Logs/LiteChat/litechat.log")
    ))
    lazy var chat = ChatViewModel(engine: engine)
    let icons = ProviderIcons.directory()

    func applicationDidFinishLaunching(_ notification: Notification) {
        engine.logIconDirectory(icons)
    }
    var reopenWindow: (() -> Void)?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { reopenWindow?() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        chat.close()
    }
}

private struct ChatWindow: View {
    let delegate: AppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ChatView(chat: delegate.chat, icons: delegate.icons)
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
