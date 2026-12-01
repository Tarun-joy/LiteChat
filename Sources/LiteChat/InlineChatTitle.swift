import SwiftUI
import AppKit

extension EnvironmentValues {
    @Entry var showTitleActions = false
}

/// Shared by the native toolbar titles and the unselected sidebar row.
struct InlineChatTitle: View {
    let title: String
    @Binding var editing: Bool
    var showPencil = true
    var rename: (String) -> Void
    @State private var hovered = false
    @Environment(\.showTitleActions) private var forceActions

    var body: some View {
        if editing {
            TitleTextField(title: title) { text in
                editing = false
                if let text, !text.isEmpty, text != title { rename(text) }
            }.frame(minWidth: 80, idealWidth: 200, maxWidth: 220, minHeight: 22)
        } else {
            HStack(spacing: 4) {
                Text(title).lineLimit(1)
                    .onTapGesture(count: 2) { editing = true }
                if showPencil {
                    Button { editing = true } label: {
                        Image(systemName: "pencil.line").font(.system(size: 12))
                    }.buttonStyle(.plain).foregroundStyle(.secondary)
                        .help("Rename").accessibilityLabel("Rename")
                        .opacity(hovered || forceActions ? 1 : 0)
                        .allowsHitTesting(hovered || forceActions)
                        .accessibilityHidden(!hovered && !forceActions)
                }
            }.fixedSize(horizontal: false, vertical: true)
                .onHover { hovered = $0 }
        }
    }
}

/// An AppKit field commits even when the click is on a non-focusable view.
private struct TitleTextField: NSViewRepresentable {
    let title: String
    let finish: (String?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }
    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: title)
        field.font = .systemFont(ofSize: 13)
        field.setAccessibilityLabel("Chat title")
        field.delegate = context.coordinator
        context.coordinator.field = field
        context.coordinator.start()
        return field
    }
    func updateNSView(_ nsView: NSTextField, context: Context) { context.coordinator.finish = finish }
    static func dismantleNSView(_ nsView: NSTextField, coordinator: Coordinator) { coordinator.stop() }

    @MainActor final class Coordinator: NSObject, NSTextFieldDelegate {
        weak var field: NSTextField?
        var finish: (String?) -> Void
        private var monitor: Any?
        private var completed = false
        private var beganEditing = false
        init(finish: @escaping (String?) -> Void) { self.finish = finish }
        func start() {
            Task { @MainActor [weak self] in
                // A rename requested from a menu must wait for AppKit to
                // restore the previous responder after dismissing that menu.
                try? await Task.sleep(for: .milliseconds(120))
                guard let self, !completed, let field, let window = field.window else { return }
                window.makeFirstResponder(field)
                field.selectText(nil)
            }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                guard let self, let field = self.field, let window = field.window else { return event }
                if event.window !== window || !field.bounds.contains(field.convert(event.locationInWindow, from: nil)) { self.complete(save: true) }
                return event
            }
        }
        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        }
        func complete(save: Bool) {
            guard !completed else { return }
            completed = true; stop()
            let value = field?.currentEditor()?.string ?? field?.stringValue ?? ""
            finish(save ? value.trimmingCharacters(in: .whitespacesAndNewlines) : nil)
        }
        func controlTextDidBeginEditing(_ obj: Notification) { beganEditing = true }
        func controlTextDidEndEditing(_ obj: Notification) { if beganEditing { complete(save: true) } }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) { complete(save: false); return true }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) { complete(save: true); return true }
            return false
        }
    }
}
