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
    var tools = ChatTools()
    var selectTools: (ChatTools) -> Void = { _ in }
    var answerFormat: AnswerFormat = .piStyle
    var selectAnswerFormat: (AnswerFormat) -> Void = { _ in }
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
                HStack(alignment: .bottom, spacing: 10) {
                    ComposerToolsMenu(tools: tools, canChange: canChange, attach: { pickingFiles = true }, selectTools: selectTools)
                        .frame(width: 26, height: 26)
                    MessageInput(text: $draft, send: send, pasteImage: addImage)
                    sendButton.frame(width: 26, height: 26)
                }
            }.padding(14).chatCard(radius: 14, fill: colours.surface, border: colours.border)
            HStack(spacing: 10) {
                if tools.enabled {
                    Image(systemName: "wrench").foregroundStyle(colours.secondary).accessibilityLabel("Tools on")
                }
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
                Menu {
                    ForEach(AnswerFormat.allCases) { format in
                        Button { selectAnswerFormat(format) } label: {
                            if format == answerFormat { Label(format.rawValue, systemImage: "checkmark") }
                            else { Text(format.rawValue) }
                        }
                    }
                } label: { Text(answerFormat.rawValue).foregroundStyle(colours.secondary) }
                    .menuStyle(.borderlessButton).fixedSize().disabled(!canChange)
                    .accessibilityLabel("Answer Format").help("Answer Format")
            }.font(.system(size: 12)).padding(.trailing, 5)
        }
        .fileImporter(isPresented: $pickingFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if let urls = try? result.get() { urls.forEach(attachFile) }
        }
        .dropDestination(for: URL.self) { urls, _ in urls.forEach(attachFile); return !urls.isEmpty }
        .dropDestination(for: DroppedImage.self) { images, _ in images.forEach { addImage($0.data) }; return !images.isEmpty }
    }

    @ViewBuilder private var sendButton: some View {
        let prominent = running || canSend
        let title = running ? "Stop" : "Send"
        let button = Button(action: running ? stop : send) {
            Image(systemName: running ? "stop.fill" : "arrow.up")
                .font(.system(size: 13, weight: .semibold))
        }
            .accessibilityLabel(title)
            .help(title)
            .buttonBorderShape(.circle)
            .controlSize(.regular)
            .disabled(running ? stopping : !canSend)
        if #available(macOS 26, *) {
            if prominent { button.buttonStyle(.glassProminent).tint(colours.accent) }
            else { button.buttonStyle(.glass) }
        } else {
            if prominent { button.buttonStyle(.borderedProminent).tint(colours.accent) }
            else { button.buttonStyle(.bordered) }
        }
    }
}

/// AppKit preserves menu item artwork and allows a real switch in the Tools row.
struct ComposerToolsMenu: NSViewRepresentable {
    let tools: ChatTools
    let canChange: Bool
    let attach: () -> Void
    let selectTools: (ChatTools) -> Void

    @Environment(\.chatColours) private var colours

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSButton {
        let button = AttachmentMenuButton()
        button.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 17, weight: .regular))
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.target = context.coordinator
        button.action = #selector(Coordinator.show(_:))
        button.setAccessibilityLabel("Attach files and tools")
        return button
    }
    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.parent = self
        button.contentTintColor = NSColor(colours.secondary)
        (button as? AttachmentMenuButton)?.attach = attach
    }

    @MainActor final class Coordinator: NSObject {
        var parent: ComposerToolsMenu
        init(_ parent: ComposerToolsMenu) { self.parent = parent }

        func menu() -> NSMenu {
            let menu = NSMenu()
            menu.autoenablesItems = false
            let attach = NSMenuItem(title: "Attach Files…", action: #selector(attachFiles), keyEquivalent: "u")
            attach.target = self
            attach.keyEquivalentModifierMask = .command
            attach.image = NSImage(systemSymbolName: "paperclip", accessibilityDescription: nil)
            menu.addItem(attach)
            menu.addItem(.separator())

            let tools = NSMenuItem(title: "Tools", action: nil, keyEquivalent: "")
            tools.image = NSImage(systemSymbolName: "wrench.and.screwdriver", accessibilityDescription: nil)
            tools.isEnabled = parent.canChange
            tools.view = ToolsMenuRow(image: tools.image!, enabled: parent.canChange, isOn: parent.tools.enabled) { [weak self, weak menu] isOn in
                menu?.cancelTracking()
                guard let self, parent.canChange else { return }
                parent.selectTools(ChatTools(enabled: isOn, permission: parent.tools.permission))
            }
            menu.addItem(tools)

            let permission = NSMenuItem(title: "Permission", action: nil, keyEquivalent: "")
            permission.image = NSImage(systemSymbolName: "lock", accessibilityDescription: nil)
            let enabled = parent.canChange && parent.tools.enabled
            let submenu = NSMenu(title: "Permission")
            submenu.autoenablesItems = false
            for (title, choice) in [("Read only", ToolPermission.readOnly), ("Read & write", .readWrite)] {
                let item = NSMenuItem(title: title, action: #selector(selectPermission(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = choice.rawValue
                item.state = parent.tools.permission == choice ? .on : .off
                item.isEnabled = enabled
                submenu.addItem(item)
            }
            permission.submenu = submenu
            permission.isEnabled = enabled
            menu.addItem(permission)
            return menu
        }
        @objc func show(_ sender: NSButton) { menu().popUp(positioning: nil, at: .zero, in: sender) }
        @objc func attachFiles() { parent.attach() }
        @objc func selectPermission(_ item: NSMenuItem) {
            guard parent.canChange, parent.tools.enabled, let raw = item.representedObject as? String,
                  let choice = ToolPermission(rawValue: raw) else { return }
            parent.selectTools(ChatTools(enabled: parent.tools.enabled, permission: choice))
        }
    }
}

/// The menu is built on demand, so route Cmd+U to Attach even when it is closed.
private final class AttachmentMenuButton: NSButton {
    var attach: (() -> Void)?
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.isKeyWindow == true, event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "u", let attach {
            attach()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

private final class ToolsMenuRow: NSView {
    let changed: (Bool) -> Void

    init(image: NSImage, enabled: Bool, isOn: Bool, changed: @escaping (Bool) -> Void) {
        self.changed = changed
        super.init(frame: NSRect(x: 0, y: 0, width: 184, height: 26))
        let icon = NSImageView(image: image)
        icon.frame = NSRect(x: 22, y: 4, width: 18, height: 18)
        icon.contentTintColor = enabled ? .labelColor : .disabledControlTextColor
        addSubview(icon)
        let label = NSTextField(labelWithString: "Tools")
        label.font = .menuFont(ofSize: 0)
        label.textColor = enabled ? .labelColor : .disabledControlTextColor
        label.sizeToFit()
        label.frame.origin = NSPoint(x: 46, y: (bounds.height - label.frame.height) / 2)
        addSubview(label)
        let toggle = NSSwitch()
        toggle.controlSize = .small
        toggle.sizeToFit()
        toggle.frame.origin = NSPoint(x: bounds.width - toggle.frame.width - 12, y: (bounds.height - toggle.frame.height) / 2)
        toggle.autoresizingMask = [.minXMargin]
        toggle.state = isOn ? .on : .off
        toggle.isEnabled = enabled
        toggle.setAccessibilityLabel("Tools")
        toggle.target = self
        toggle.action = #selector(toggleChanged(_:))
        addSubview(toggle)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    @objc private func toggleChanged(_ sender: NSSwitch) { changed(sender.state == .on) }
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

/// Measure visual lines with the same TextKit settings as the editor, including wrapping and trailing newlines.
@MainActor enum ComposerHeight {
    static let font = NSFont.systemFont(ofSize: 14)
    static let lineHeight = ceil(NSLayoutManager().defaultLineHeight(for: font))
    static let maximumLines = 8

    static func lineCount(text: String, width: CGFloat) -> Int {
        let storage = NSTextStorage(string: text, attributes: [.font: font])
        let layout = NSLayoutManager()
        let container = NSTextContainer(containerSize: NSSize(width: max(1, width), height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        layout.ensureLayout(for: container)
        var count = 0
        layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) { _, _, _, _, _ in count += 1 }
        if layout.extraLineFragmentTextContainer != nil { count += 1 }
        return max(1, count)
    }

    static func height(lines: Int, rowHeight: CGFloat = 26) -> CGFloat {
        rowHeight + CGFloat(min(max(1, lines), maximumLines) - 1) * lineHeight
    }
}

struct MessageInput: View {
    @Binding var text: String
    var rowHeight: CGFloat = 26
    let send: () -> Void
    let pasteImage: (Data) -> Void
    @Environment(\.chatColours) private var colours
    @State private var width: CGFloat = 300

    var body: some View {
        let lines = ComposerHeight.lineCount(text: text, width: width)
        let inset = (rowHeight - ComposerHeight.lineHeight) / 2
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text("Ask anything").font(.system(size: 14)).foregroundStyle(colours.secondary)
                    .padding(.top, inset).allowsHitTesting(false)
            }
            NativeMessageInput(text: $text, textColour: NSColor(colours.text), inset: inset,
                               scrolls: lines > ComposerHeight.maximumLines, send: send, pasteImage: pasteImage)
                // Leave the bottom inset outside the viewport when scrolling so a
                // ninth line cannot peek through beneath the eighth.
                .padding(.bottom, lines > ComposerHeight.maximumLines ? inset : 0)
                .accessibilityLabel("Ask anything")
        }
        .frame(maxWidth: .infinity)
        .frame(height: ComposerHeight.height(lines: lines, rowHeight: rowHeight))
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { if $0 > 0 { width = $0 } }
    }
}

/// NSTextView supplies native multiline editing, IME, and pasteboard handling; Return alone is a send action.
private struct NativeMessageInput: NSViewRepresentable {
    @Environment(\.isEnabled) private var isEnabled
    @Binding var text: String
    let textColour: NSColor
    let inset: CGFloat
    let scrolls: Bool
    let send: () -> Void
    let pasteImage: (Data) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let editor = InputTextView(frame: NSRect(x: 0, y: 0, width: 100, height: 38))
        editor.isRichText = false
        editor.drawsBackground = false
        editor.font = ComposerHeight.font
        editor.textContainerInset = NSSize(width: 0, height: inset)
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
        scroll.scrollerStyle = .legacy
        scroll.hasVerticalScroller = scrolls
        scroll.autohidesScrollers = false
        scroll.documentView = editor
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let editor = scroll.documentView as? InputTextView else { return }
        if editor.string != text { editor.string = text }
        scroll.hasVerticalScroller = scrolls
        editor.isEditable = isEnabled
        editor.textColor = textColour
        editor.insertionPointColor = textColour
        editor.send = send
        editor.pasteImage = pasteImage
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NativeMessageInput
        init(_ parent: NativeMessageInput) { self.parent = parent }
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
