import AppKit
import SwiftUI
import LiteChatCore

@main
struct LiteChatApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("LiteChat", id: "chat") {
            EngineStatusView(engine: delegate.engine, delegate: delegate)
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
    var reopenWindow: (() -> Void)?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { reopenWindow?() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.stop()
    }
}

private struct EngineStatusView: View {
    let engine: EngineClient
    let delegate: AppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 12) {
            switch engine.state {
            case .stopped:
                Text("Engine stopped")
            case .starting:
                ProgressView("Starting Pi…")
            case .ready(let count):
                Text("Engine ready").font(.headline)
                Text(count == 0 ? "No provider is logged in. Log in through Pi." : "\(count) models available")
            case .failed(let message):
                Text(message).foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            delegate.reopenWindow = { [openWindow] in openWindow(id: "chat") }
        }
        .task {
            do { try await engine.start() } catch { /* Engine state carries the error. */ }
        }
        .onDisappear { engine.stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notification in
            // The sole app window is the engine's lifetime boundary.
            if let window = notification.object as? NSWindow, window.title == "LiteChat" {
                engine.stop()
            }
        }
    }
}
