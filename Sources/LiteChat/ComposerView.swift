import SwiftUI
import AppKit
import UniformTypeIdentifiers
import LiteChatCore

struct ComposerView: View {
    @Binding var draft: String
    let attachments: [ChatAttachment]
    let model: ChatModel?
    let models: [ChatModel]
    let thinking: String
    let thinkingLevels: [String]
    let running: Bool
    let stopping: Bool
    let canSend: Bool
    let canChange: Bool
    let icons: URL?
    let send: () -> Void
    let stop: () -> Void
    let attachFile: (URL) -> Void
    let addImage: (Data) -> Void
    let removeAttachment: (UUID) -> Void
    let selectModel: (ChatModel) -> Void
    let selectThinking: (String) -> Void
    @Environment(\.chatColours) private var colours
    @State private var pickingFiles = false
    @State private var showModels = false
    @State private var modelSearch = ""

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                if !attachments.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(attachments) { attachment in
                                HStack(spacing: 5) {
                                    Image(systemName: attachment.image == nil ? "doc.text" : "photo").foregroundStyle(colours.secondary)
                                    Text(attachment.name).lineLimit(1)
                                    Button("Remove", systemImage: "xmark") { removeAttachment(attachment.id) }
                                        .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(colours.secondary)
                                }.font(.system(size: 12)).padding(7)
                                    .background(colours.selection, in: RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    }.scrollIndicators(.hidden)
                }
                ZStack(alignment: .topLeading) {
                    if draft.isEmpty {
                        Text("Ask anything").foregroundStyle(colours.secondary).padding(.top, 1).allowsHitTesting(false)
                    }
                    MessageInput(text: $draft, textColour: NSColor(colours.text), send: send, pasteImage: addImage)
                        .frame(height: max(38, min(100, CGFloat(draft.split(separator: "\n", omittingEmptySubsequences: false).count) * 19 + 8)))
                        .accessibilityLabel("Ask anything")
                }
                HStack {
                    Button("Attach", systemImage: "plus") { pickingFiles = true }
                        .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 17)).foregroundStyle(colours.secondary)
                        .help("Attach files")
                    Spacer()
                    Button(action: running ? stop : send) {
                        Image(systemName: running ? "stop.fill" : "arrow.up")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(colours.dark ? colours.window : .white)
                            .frame(width: 26, height: 26).background(colours.accent, in: Circle())
                    }.buttonStyle(.plain).accessibilityLabel(running ? "Stop" : "Send")
                        .disabled(running ? stopping : !canSend)
                }
            }.padding(14).chatCard(radius: 14, fill: colours.surface, border: colours.border)
            HStack(spacing: 10) {
                Button { modelSearch = ""; showModels.toggle() } label: {
                    HStack(spacing: 6) {
                        if let model { ProviderIcon(provider: model.provider, icons: icons) }
                        Text(model?.name ?? "Select model").lineLimit(1)
                        Image(systemName: "chevron.down").font(.system(size: 8)).foregroundStyle(colours.secondary)
                    }
                }.buttonStyle(.plain).disabled(!canChange)
                    .popover(isPresented: $showModels, arrowEdge: .bottom) {
                        ModelPicker(models: models, selected: model, search: $modelSearch, icons: icons) { selected in
                            showModels = false; selectModel(selected)
                        }
                    }
                if model?.reasoning == true {
                    Menu {
                        ForEach(thinkingLevels, id: \.self) { level in
                            Button { selectThinking(level) } label: {
                                if level == thinking { Label(level.capitalized, systemImage: "checkmark") }
                                else { Text(level.capitalized) }
                            }
                        }
                    } label: { Text(thinking.capitalized).foregroundStyle(colours.secondary) }
                        .menuStyle(.borderlessButton).fixedSize().disabled(!canChange || thinkingLevels.count <= 1)
                }
            }.font(.system(size: 12)).padding(.trailing, 5)
        }
        .fileImporter(isPresented: $pickingFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if let urls = try? result.get() { urls.forEach(attachFile) }
        }
        .dropDestination(for: URL.self) { urls, _ in urls.forEach(attachFile); return !urls.isEmpty }
        .dropDestination(for: DroppedImage.self) { images, _ in images.forEach { addImage($0.data) }; return !images.isEmpty }
    }
}

struct DroppedImage: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { DroppedImage(data: $0) }
    }
}

struct ProviderIcon: View {
    let provider: String
    let icons: URL?
    var body: some View {
        if let spec = ModelCatalog.icon(for: provider), let icons,
           let image = ProviderIcons.load(filename: spec.filename, from: icons, template: spec.isTemplate) {
            Image(nsImage: image).renderingMode(spec.isTemplate ? .template : .original).resizable().scaledToFit().frame(width: 15, height: 15)
        } else { Image(systemName: "bubble.left").frame(width: 15, height: 15) }
    }
}

struct ModelPicker: View {
    let models: [ChatModel]
    let selected: ChatModel?
    @Binding var search: String
    let icons: URL?
    let select: (ChatModel) -> Void
    @Environment(\.chatColours) private var colours
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(colours.secondary)
                TextField("Search models", text: $search).textFieldStyle(.plain)
            }.padding(7).chatCard(radius: 6, fill: colours.window, border: colours.border)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(ModelSection.sections(models: models, search: search)) { section in
                        Text(section.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(colours.secondary)
                            .padding(.leading, 7).padding(.top, 5)
                        ForEach(section.models) { model in
                            Button { select(model) } label: {
                                HStack(spacing: 8) {
                                    ProviderIcon(provider: model.provider, icons: icons)
                                    Text(model.name).lineLimit(1)
                                    Spacer()
                                    if selected == model { Image(systemName: "checkmark").font(.system(size: 11)) }
                                }.padding(7).contentShape(Rectangle())
                                    .background(selected == model ? colours.selection : .clear, in: RoundedRectangle(cornerRadius: 6))
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }.frame(maxHeight: 320)
        }.padding(8).frame(width: 244).background(colours.surface).foregroundStyle(colours.text)
            .font(.system(size: 14, weight: .regular))
    }
}

/// NSTextView supplies native multiline editing, IME, and pasteboard handling; Return alone is a send action.
struct MessageInput: NSViewRepresentable {
    @Environment(\.isEnabled) private var isEnabled
    @Binding var text: String
    let textColour: NSColor
    let send: () -> Void
    let pasteImage: (Data) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let editor = InputTextView(frame: NSRect(x: 0, y: 0, width: 100, height: 38))
        editor.isRichText = false
        editor.drawsBackground = false
        editor.font = .systemFont(ofSize: 14)
        editor.textContainerInset = .zero
        editor.textContainer?.lineFragmentPadding = 0
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = false
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.textContainer?.containerSize = NSSize(width: 100, height: CGFloat.greatestFiniteMagnitude)
        editor.delegate = context.coordinator
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = editor
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let editor = scroll.documentView as? InputTextView else { return }
        if editor.string != text { editor.string = text }
        editor.isEditable = isEnabled
        editor.textColor = textColour
        editor.insertionPointColor = textColour
        editor.send = send
        editor.pasteImage = pasteImage
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MessageInput
        init(_ parent: MessageInput) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            if let editor = notification.object as? NSTextView { parent.text = editor.string }
        }
    }
}

private final class InputTextView: NSTextView {
    var send: (() -> Void)?
    var pasteImage: ((Data) -> Void)?
    override func keyDown(with event: NSEvent) {
        guard isEditable else { super.keyDown(with: event); return }
        if !hasMarkedText(), [36, 76].contains(event.keyCode), !event.modifierFlags.contains(.shift) {
            send?()
        } else { super.keyDown(with: event) }
    }
    override func paste(_ sender: Any?) {
        guard isEditable else { return }
        if let image = NSImage(pasteboard: .general), let tiff = image.tiffRepresentation,
           let bitmap = NSBitmapImageRep(data: tiff), let png = bitmap.representation(using: .png, properties: [:]) {
            pasteImage?(png)
        } else { super.paste(sender) }
    }
}
