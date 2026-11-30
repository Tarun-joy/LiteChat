import SwiftUI
import AppKit
import UniformTypeIdentifiers
import LiteChatCore

struct ChatView: View {
    @Bindable var chat: ChatViewModel
    @State private var showModels = false
    @State private var search = ""
    @State private var pickingFiles = false
    @State private var editing: ChatMessage?
    @State private var editedText = ""
    let icons: URL?

    var body: some View {
        NavigationSplitView {
            List {
                Button("New Chat", systemImage: "plus") { Task { await chat.newChat() } }.disabled(!chat.canChange)
                ForEach(chat.history) { row in
                    Button {
                        Task { await chat.openChat(row) }
                    } label: {
                        HStack { Text(row.title).lineLimit(1); Spacer(); if row.id == chat.currentChat?.id { Image(systemName: "checkmark") } }
                    }.buttonStyle(.plain).disabled(!chat.canChange)
                    .contextMenu { Button("Delete", role: .destructive) { Task { await chat.deleteChat(row) } }.disabled(!chat.canChange) }
                }
            }.searchable(text: $chat.search, placement: .sidebar, prompt: "Search chats")
                .navigationSplitViewColumnWidth(min: 150, ideal: 220)
        } detail: { conversation }
        .alert("LiteChat", isPresented: Binding(get: { chat.notice != nil }, set: { if !$0 { chat.notice = nil } })) { Button("OK") { chat.notice = nil } } message: { Text(chat.notice ?? "") }
        .sheet(item: $editing) { message in
            VStack(alignment: .leading) {
                Text("Edit message").font(.headline)
                TextEditor(text: $editedText).frame(minHeight: 120)
                HStack { Button("Cancel") { editing = nil }; Spacer(); Button("Resend") { let text = editedText; editing = nil; Task { await chat.editAndResend(message, text: text) } }.keyboardShortcut(.defaultAction) }
            }.padding().frame(width: 450)
        }
    }

    private var conversation: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        status
                        ForEach(chat.messages) { message in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(message.role == .user ? "You" : message.role == .assistant ? "Assistant" : "Error")
                                    .font(.headline)
                                if message.role == .assistant { AnswerView(answer: message.text) }
                                else { Text(verbatim: message.text).textSelection(.enabled).foregroundStyle(message.role == .error ? Color.red : Color.primary) }
                                ForEach(Array(message.images.enumerated()), id: \.offset) { _, image in
                                    if let encoded = image["data"]?.string, let data = Data(base64Encoded: encoded), let picture = NSImage(data: data) {
                                        Image(nsImage: picture).resizable().scaledToFit().frame(maxWidth: 160, maxHeight: 120)
                                    }
                                }
                                if message.role == .user {
                                    Button("Edit and resend", systemImage: "pencil") { editedText = message.text; editing = message }.disabled(!chat.canChange)
                                } else if message.role == .assistant, message.id == chat.messages.last(where: { $0.role != .error })?.id {
                                    Button("Regenerate", systemImage: "arrow.clockwise") { Task { await chat.regenerate() } }.disabled(!chat.canChange)
                                }
                            }
                        }
                        if chat.isRunning {
                            if !chat.streamingText.isEmpty { AnswerView(answer: chat.streamingText) }
                            ProgressView(chat.streamingText.isEmpty ? "Thinking…" : "Responding…").controlSize(.small)
                        }
                        Color.clear.frame(height: 1).id("bottom")
                    }.padding()
                }
                .onChange(of: chat.messages.count) { proxy.scrollTo("bottom", anchor: .bottom) }
                .onChange(of: chat.streamingText) { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            Divider()
            ForEach(chat.attachments) { attachment in
                HStack { Text(attachment.name); Spacer(); Button("Remove", systemImage: "xmark") { chat.removeAttachment(attachment.id) } }.padding(.horizontal)
            }
            HStack(alignment: .bottom) {
                Button("Attach", systemImage: "paperclip") { pickingFiles = true }
                Button("Paste image", systemImage: "clipboard") {
                    guard chat.selectedModel?.supportsImages == true else { chat.notice = "This model does not accept images."; return }
                    guard let image = NSImage(pasteboard: .general), let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff), let png = bitmap.representation(using: .png, properties: [:]) else {
                        chat.notice = "The clipboard does not contain an image."; return
                    }
                    do { chat.addAttachment(try .image(name: "Pasted image.png", data: png, mimeType: "image/png")) } catch { chat.notice = error.localizedDescription }
                }.labelStyle(.iconOnly).help("Paste image")
                TextEditor(text: $chat.draft).font(.body).frame(minHeight: 65, idealHeight: 85, maxHeight: 130)
                    .accessibilityLabel("Message")
                if chat.isRunning || chat.isStopping {
                    Button("Stop", systemImage: "stop.fill") { Task { await chat.stop() } }.disabled(chat.isStopping)
                } else {
                    Button("Send", systemImage: "arrow.up.circle.fill") { Task { await chat.send() } }
                        .keyboardShortcut(.return, modifiers: .command).disabled(!chat.canSend)
                }
            }.padding()
        }
        .fileImporter(isPresented: $pickingFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            do { for url in try result.get() { chat.attachFile(url) } } catch { chat.notice = error.localizedDescription }
        }
        .dropDestination(for: URL.self) { urls, _ in
            for url in urls { chat.attachFile(url) }; return !urls.isEmpty
        }
        .toolbar {
            ToolbarItem {
                Button("Copy link", systemImage: "link") {
                    if let path = chat.currentChat?.sessionPath { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(path, forType: .string) }
                }.disabled(chat.currentChat == nil)
            }
            ToolbarItem {
                Button { showModels.toggle() } label: {
                    HStack {
                        if let model = chat.selectedModel { providerIcon(model.provider) }
                        Text(chat.selectedModel?.name ?? "Select model").lineLimit(1)
                    }
                }
                .disabled(!chat.isReady || chat.isRunning || chat.isChangingModel || chat.isStopping)
                .popover(isPresented: $showModels) { modelPicker }
            }
            ToolbarItem {
                Picker("Thinking", selection: Binding(get: { chat.thinkingLevel }, set: { level in Task { await chat.selectThinking(level) } })) {
                    ForEach(chat.thinkingLevels, id: \.self) { Text($0.capitalized).tag($0) }
                }.disabled(chat.thinkingLevels.count <= 1 || chat.isRunning || chat.isChangingModel || chat.isStopping)
            }
        }
    }

    @ViewBuilder private var status: some View {
        switch chat.engine.state {
        case .starting: ProgressView("Starting Pi…")
        case .failed(let error): Text(error).foregroundStyle(.red)
        case .ready(let count) where count == 0: Text("No provider is logged in. Run pi in Terminal and log in, then reopen LiteChat.")
        default: EmptyView()
        }
    }

    private var modelPicker: some View {
        VStack {
            TextField("Search models", text: $search).textFieldStyle(.roundedBorder).padding([.top, .horizontal])
            List {
                ForEach(chat.models.filter { search.isEmpty || $0.id.localizedCaseInsensitiveContains(search) || $0.name.localizedCaseInsensitiveContains(search) }) { model in
                    Button {
                        showModels = false
                        Task { await chat.selectModel(model) }
                    } label: {
                        HStack {
                            providerIcon(model.provider)
                            VStack(alignment: .leading) {
                                Text(model.name)
                                Text(model.provider + " / " + model.modelID).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if model == chat.selectedModel { Image(systemName: "checkmark") }
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }.frame(width: 420, height: 380)
    }

    @ViewBuilder private func providerIcon(_ provider: String) -> some View {
        if let spec = ModelCatalog.icon(for: provider), let icons,
           let image = ProviderIcons.load(filename: spec.filename, from: icons, template: spec.isTemplate) {
            Image(nsImage: image).renderingMode(spec.isTemplate ? .template : .original).resizable().scaledToFit().frame(width: 18, height: 18)
        } else { Image(systemName: "sparkle").frame(width: 18, height: 18) }
    }
}
