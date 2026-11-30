import SwiftUI
import LiteChatCore

struct ChatView: View {
    @Bindable var chat: ChatViewModel
    @State private var showModels = false
    @State private var search = ""
    let icons: URL?

    var body: some View {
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
            HStack(alignment: .bottom) {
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
        .toolbar {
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
        case .ready(let count) where count == 0: Text("No provider is logged in. Log in through Pi.")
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
