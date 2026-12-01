import SwiftUI
import AppKit
import UniformTypeIdentifiers
import LiteChatCore

struct QuickBarView: View {
    @Bindable var draft: QuickBarDraft
    let icons: URL?
    let send: () -> Void
    let pickFiles: () -> Void
    @Environment(\.chatColours) private var colours
    @State private var search = ""
    @State private var modelsOpen = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "bubble.left.fill").font(.system(size: 21)).foregroundStyle(colours.accent)
            VStack(alignment: .leading, spacing: 4) {
                ZStack(alignment: .leading) {
                    if draft.text.isEmpty { Text("Ask anything").foregroundStyle(colours.secondary).allowsHitTesting(false) }
                    MessageInput(text: $draft.text, textColour: NSColor(colours.text), send: send, pasteImage: addImage)
                        .frame(height: 22).accessibilityLabel("Ask anything")
                }
                if !draft.attachments.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 5) {
                            ForEach(draft.attachments) { item in
                                HStack(spacing: 4) {
                                    if let encoded = item.image?["data"]?.string, let data = Data(base64Encoded: encoded), let image = NSImage(data: data) {
                                        Image(nsImage: image).resizable().scaledToFit().frame(width: 44, height: 29)
                                    } else { Label(item.name, systemImage: "doc.text").lineLimit(1) }
                                    Button("Remove", systemImage: "xmark") { draft.attachments.removeAll { $0.id == item.id } }.labelStyle(.iconOnly).buttonStyle(.plain)
                                }.font(.system(size: 12)).padding(3).background(colours.selection, in: RoundedRectangle(cornerRadius: 5))
                            }
                        }
                    }.frame(height: 35).scrollIndicators(.hidden)
                }
            }.frame(maxWidth: .infinity)
            Menu {
                Button { draft.targetID = nil } label: { choice("New Chat", selected: draft.targetID == nil) }
                Divider()
                ForEach(draft.recents) { row in
                    Button { draft.targetID = row.id } label: { choice(row.title, selected: row.id == draft.targetID) }
                }
            } label: { Text(draft.recents.first { $0.id == draft.targetID }?.title ?? "New Chat").lineLimit(1).foregroundStyle(colours.secondary) }
                .menuStyle(.borderlessButton).frame(maxWidth: 125).fixedSize(horizontal: true, vertical: false)
            Button { search = ""; modelsOpen.toggle() } label: {
                HStack(spacing: 5) {
                    if let model = draft.selectedModel { ProviderIcon(provider: model.provider, icons: icons) }
                    Text(draft.selectedModel?.name ?? "Select model").lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 8)).foregroundStyle(colours.secondary)
                }
            }.buttonStyle(.plain).frame(maxWidth: 155).disabled(draft.models.isEmpty)
                .popover(isPresented: $modelsOpen) {
                    ModelPicker(models: draft.models, selected: draft.selectedModel, search: $search, icons: icons) { model in
                        draft.modelID = model.id; modelsOpen = false
                    }
                }
            Button("Attach", systemImage: "plus", action: pickFiles).labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(colours.secondary)
            Button(action: send) {
                Image(systemName: "arrow.up").font(.system(size: 16, weight: .semibold)).foregroundStyle(colours.dark ? colours.window : .white)
                    .frame(width: 32, height: 32).background(colours.accent, in: Circle())
            }.buttonStyle(.plain).disabled(!draft.canSend).accessibilityLabel("Send")
        }.font(.system(size: 12)).padding(.horizontal, 20).padding(.vertical, 14)
            .frame(height: draft.attachments.isEmpty ? 64 : 100)
            .chatCard(radius: 14, fill: colours.surface, border: colours.border)
            .foregroundStyle(colours.text).tint(colours.accent)
            .dropDestination(for: URL.self) { urls, _ in urls.forEach(attach); return !urls.isEmpty }
            .dropDestination(for: DroppedImage.self) { images, _ in images.forEach { addImage($0.data) }; return !images.isEmpty }
    }
    private func choice(_ label: String, selected: Bool) -> some View {
        Label(label, systemImage: selected ? "checkmark" : "")
    }
    private func attach(_ url: URL) {
        do { draft.attachments.append(try .file(url)) } catch { draft.notice = error.localizedDescription }
    }
    private func addImage(_ data: Data) {
        do {
            guard let image = NSImage(data: data), let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff), let png = bitmap.representation(using: .png, properties: [:]) else { return }
            draft.attachments.append(try .image(name: "Pasted image.png", data: png, mimeType: "image/png"))
        } catch { draft.notice = error.localizedDescription }
    }
}

@MainActor final class QuickEntryPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && event.keyCode == 53 { orderOut(nil); return }
        super.sendEvent(event)
    }
}

@MainActor final class QuickBarController: NSObject, NSWindowDelegate {
    let draft = QuickBarDraft()
    private let settings: ChatSettings
    private let icons: URL?
    private let submit: (QuickChatRequest) async -> Bool
    private var picking = false
    private var submitting = false
    private lazy var panel: QuickEntryPanel = {
        let panel = QuickEntryPanel(contentRect: NSRect(x: 0, y: 0, width: 760, height: 64), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.level = .floating; panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = true; panel.isReleasedWhenClosed = false; panel.delegate = self
        panel.contentView = NSHostingView(rootView: QuickBarHost(controller: self, settings: settings, icons: icons))
        return panel
    }()
    init(settings: ChatSettings, icons: URL?, submit: @escaping (QuickChatRequest) async -> Bool) {
        self.settings = settings; self.icons = icons; self.submit = submit
    }
    func toggle() {
        if panel.isVisible { panel.orderOut(nil); return }
        guard !submitting else { return }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let frame = screen?.visibleFrame {
            let width = min(760, frame.width - 32)
            panel.setFrame(NSRect(x: frame.midX - width / 2, y: frame.maxY - 100, width: width, height: draft.attachments.isEmpty ? 64 : 100), display: true)
        }
        panel.makeKeyAndOrderFront(nil)
        panel.contentView?.layoutSubtreeIfNeeded()
        if let editor = editor(in: panel.contentView) { panel.makeFirstResponder(editor) }
    }
    private func editor(in view: NSView?) -> NSTextView? {
        guard let view else { return nil }
        if let editor = view as? NSTextView { return editor }
        for child in view.subviews { if let editor = editor(in: child) { return editor } }
        return nil
    }
    func resize() {
        var frame = panel.frame
        let height: CGFloat = draft.attachments.isEmpty ? 64 : 100
        frame.origin.y += frame.height - height; frame.size.height = height
        panel.setFrame(frame, display: true)
    }
    func windowDidResignKey(_ notification: Notification) { if !picking { panel.orderOut(nil) } }
    func pickFiles() {
        picking = true
        let picker = NSOpenPanel(); picker.allowsMultipleSelection = true
        picker.begin { [weak self] response in
            guard let self else { return }
            if response == .OK {
                for url in picker.urls { do { self.draft.attachments.append(try .file(url)) } catch { self.draft.notice = error.localizedDescription } }
            }
            self.picking = false; self.panel.makeKeyAndOrderFront(nil)
        }
    }
    func send() {
        guard draft.canSend, !submitting else { return }
        submitting = true; let request = draft.request
        panel.orderOut(nil)
        Task {
            if await submit(request) { draft.clear() }
            else { draft.notice = "Could not send to the main window. Your quick bar draft is kept." }
            submitting = false
        }
    }
    func hide() { panel.orderOut(nil) }
}

private struct QuickBarHost: View {
    let controller: QuickBarController
    let settings: ChatSettings
    let icons: URL?
    var body: some View {
        QuickBarView(draft: controller.draft, icons: icons, send: controller.send, pickFiles: controller.pickFiles)
            .preferredColorScheme(settings.colorScheme).environment(\.chatAccent, settings.tint)
            .onChange(of: controller.draft.attachments.count) { controller.resize() }
            .onExitCommand { controller.hide() }
            .alert("LiteChat", isPresented: Binding(get: { controller.draft.notice != nil }, set: { if !$0 { controller.draft.notice = nil } })) {
                Button("OK") { controller.draft.notice = nil }
            } message: { Text(controller.draft.notice ?? "") }
    }
}
