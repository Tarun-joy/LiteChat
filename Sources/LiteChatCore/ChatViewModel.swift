import Foundation
import Observation

public struct ChatMessage: Identifiable, Equatable, Sendable {
    public enum Role: String, Sendable { case user, assistant, error }
    public let id = UUID()
    public let role: Role
    public let text: String
    public var images: [JSONValue] = []
}

@MainActor @Observable
public final class ChatViewModel {
    public let engine: EngineClient
    public var draft = ""
    public var search = "" { didSet { refreshHistory() } }
    public private(set) var history: [HistoryChat] = []
    public var historySections: HistorySections { HistorySections(chats: history) }
    public private(set) var currentChat: HistoryChat?
    public private(set) var tools = ChatTools()
    public private(set) var draftAnswerFormat: AnswerFormat?
    public var answerFormatOverride: AnswerFormat? { currentChat?.answerFormat ?? draftAnswerFormat }
    public private(set) var attachments: [ChatAttachment] = []
    public var notice: String?
    public private(set) var messages: [ChatMessage] = []
    public private(set) var streamingText = ""
    public private(set) var isRunning = false
    public private(set) var isChangingModel = false
    public private(set) var isStopping = false
    public private(set) var selectedModel: ChatModel?
    public private(set) var thinkingLevel = "off"
    public private(set) var thinkingLevels: [String] = []
    public var models: [ChatModel] { engine.models.compactMap(ChatModel.init) }
    public private(set) var restorationFailed = false
    private var failedSwitch: HistoryChat?
    public private(set) var inputLocked = false
    public var canChange: Bool { isReady && !isRunning && !isChangingModel && !isStopping && !restorationFailed }
    public var canEditInput: Bool { !inputLocked && !isChangingModel && !restorationFailed }
    public var canSend: Bool { selectedModel != nil && canChange && !inputLocked && (!draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty) && (selectedModel?.supportsImages == true || !attachments.contains { $0.image != nil }) }
    public var isReady: Bool { if case .ready = engine.state { true } else { false } }
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let store: HistoryStore
    @ObservationIgnored private var eventTask: Task<Void, Never>?
    @ObservationIgnored private var lifetime = UUID()
    @ObservationIgnored private var turn: UUID?
    @ObservationIgnored private var finalError: String?
    @ObservationIgnored private var sessionPath: String?
    @ObservationIgnored private var pendingPrompt = false
    @ObservationIgnored private var promptAccepted = false
    @ObservationIgnored private var completedAnswer: String?

    public let windowID: UUID
    @ObservationIgnored private let registry: WindowRegistry

    public init(engine: EngineClient, store: HistoryStore, defaults: UserDefaults = .standard, registry: WindowRegistry = WindowRegistry(), windowID: UUID = UUID()) {
        self.windowID = windowID
        self.registry = registry
        self.engine = engine
        self.store = store
        self.defaults = defaults
    }

    public func start() async {
        guard eventTask == nil, !isChangingModel else { return }
        let token = UUID()
        lifetime = token
        isChangingModel = true
        defer { if lifetime == token { isChangingModel = false } }
        do {
            refreshHistory()
            try await connect(lifetime: token, answerFormat: answerFormatOverride)
        } catch { if lifetime == token { addError(error.localizedDescription) } }
    }

    private func connect(lifetime token: UUID, tools: ChatTools? = nil, sessionPath: String? = nil, answerFormat: AnswerFormat?) async throws {
        let settings = ChatSettings(defaults: defaults)
        if let sessionPath, !isPrivatePath(sessionPath) { throw EngineError.invalidResponse }
        try await engine.start(systemPrompt: settings.systemPrompt, appendSystemPrompt: settings.appendSystemPrompt(for: answerFormat),
                               tools: tools ?? self.tools, sessionPath: sessionPath)
        guard lifetime == token else { return }
        let events = engine.events
        eventTask = Task { [weak self] in
            for await event in events {
                guard let self, self.lifetime == token, !Task.isCancelled else { return }
                await self.receive(event)
            }
            guard let self, self.lifetime == token, !Task.isCancelled else { return }
            self.finishOffline()
        }
        try await applyDefault(lifetime: token)
    }

    /// Apply system-prompt and answer-format changes only when no turn or session command is outstanding.
    public func applySystemPromptIfIdle() async {
        let settings = ChatSettings(defaults: defaults)
        guard canChange, !inputLocked, settings.systemPrompt != engine.systemPrompt || settings.appendSystemPrompt(for: answerFormatOverride) != engine.appendSystemPrompt else { return }
        await restoreAfterRestart()
    }

    public func setAppearance(theme: ChatTheme?, accent: String?, cinema: Cinema?) {
        guard let id = currentChat?.id else { return }
        do { try store.setAppearance(id, theme: theme, accent: accent, cinema: cinema); refreshHistory() }
        catch { notice = error.localizedDescription }
    }

    public func selectAnswerFormat(_ format: AnswerFormat) async {
        guard canChange, !inputLocked else { return }
        do {
            if let id = currentChat?.id { try store.setAnswerFormat(id, format: format); refreshHistory() }
            else { draftAnswerFormat = format }
            await applySystemPromptIfIdle()
        } catch { notice = error.localizedDescription }
    }

    public func setTools(_ tools: ChatTools) async {
        guard canChange, !inputLocked, self.tools != tools else { return }
        do {
            if let id = currentChat?.id { try store.setTools(id, tools: tools); refreshHistory() }
            self.tools = tools
            await restoreAfterRestart()
        } catch { notice = error.localizedDescription }
    }

    private func disconnect() {
        eventTask?.cancel()
        eventTask = nil
        engine.stop()
    }

    public func retryRestoration() async {
        guard restorationFailed, !isChangingModel else { return }
        if let failedSwitch {
            await changeToChat(failedSwitch, retrying: true)
        } else {
            await restoreAfterRestart()
        }
    }

    private func restoreAfterRestart() async {
        let saved = currentChat
        let previousModel = selectedModel
        let previousThinking = thinkingLevel
        let token = UUID()
        lifetime = token
        isChangingModel = true
        defer { if lifetime == token { isChangingModel = false } }
        disconnect()
        do {
            try await connect(lifetime: token, sessionPath: tools.enabled ? saved?.sessionPath : nil, answerFormat: answerFormatOverride)
            guard lifetime == token else { return }
            if let saved, !tools.enabled {
                try await switchCommand("switch_session", fields: ["sessionPath": .string(saved.sessionPath)])
                guard lifetime == token else { return }
            }
            if let previousModel, models.contains(where: { $0.id == previousModel.id }) { try await applyModel(previousModel, lifetime: token) }
            else if let saved, let model = models.first(where: { $0.provider == saved.provider && $0.modelID == saved.modelID }) {
                try await applyModel(model, lifetime: token)
            } else { try await refreshThinking(lifetime: token) }
            guard lifetime == token else { return }
            if thinkingLevels.contains(previousThinking) {
                _ = try await engine.command("set_thinking_level", fields: ["level": .string(previousThinking)])
                guard lifetime == token else { return }
                thinkingLevel = previousThinking
            }
            if saved != nil {
                try await reloadMessages(lifetime: token)
                if lifetime == token, tools.enabled { try await persist(lifetime: token, allowEmpty: true) }
            }
            if lifetime == token { restorationFailed = false }
        } catch {
            if lifetime == token {
                selectedModel = nil; restorationFailed = true
                eventTask?.cancel(); eventTask = nil; engine.stop()
                addError(error.localizedDescription)
            }
        }
    }

    public func close() {
        lifetime = UUID()
        eventTask?.cancel()
        eventTask = nil
        engine.stop()
        // Pi creates its first file at the user message, even if the answer never finishes.
        // Cover closing before the prompt response or settlement reaches this actor.
        if pendingPrompt, let sessionPath, FileManager.default.fileExists(atPath: sessionPath), promptAccepted || currentChat == nil {
            do { try saveSnapshot(path: sessionPath) } catch { notice = error.localizedDescription }
        }
        pendingPrompt = false
        promptAccepted = false
        completedAnswer = nil
        sessionPath = nil
        turn = nil
        isRunning = false
        isStopping = false
        isChangingModel = false
        restorationFailed = false
        failedSwitch = nil
        inputLocked = false
        selectedModel = nil
        thinkingLevels = []
        streamingText = ""
        messages = []
        registry.releaseAll(by: windowID)
        currentChat = nil
        draftAnswerFormat = nil
        tools = ChatTools()
        attachments = []
        draft = ""
    }

    public func refreshHistory() {
        do {
            history = try store.chats(matching: search)
            if let id = currentChat?.id, let latest = try store.chat(id) {
                currentChat = latest
            }
        }
        catch { notice = error.localizedDescription }
    }

    private func applyDefault(lifetime token: UUID) async throws {
        guard !models.isEmpty else { selectedModel = nil; thinkingLevels = []; return }
        guard lifetime == token else { return }
        if let preferred = ChatSettings(defaults: defaults).defaultModel(in: models) {
            try await applyModel(preferred, lifetime: token)
        }
    }

    public func newChat() async {
        guard !inputLocked else { return }
        await changeToNewChat()
    }

    @discardableResult private func changeToNewChat(preserveInput: Bool = false) async -> Bool {
        guard canChange else { return false }
        let token = lifetime
        isChangingModel = true
        defer { if lifetime == token { isChangingModel = false } }
        // Pi's new_session inherits the active session's cwd, which can be '/' in old lean chats.
        let settings = ChatSettings(defaults: defaults)
        let restart = tools.enabled || settings.systemPrompt != engine.systemPrompt || settings.appendSystemPrompt != engine.appendSystemPrompt || (currentChat.map { (try? engine.needsWorkspaceFork($0.sessionPath)) == true } ?? false)
        do {
            if restart {
                disconnect()
                try await connect(lifetime: token, tools: ChatTools(), answerFormat: nil)
            } else {
                try await switchCommand("new_session", fields: [:])
            }
            guard lifetime == token else { return false }
            registry.releaseAll(by: windowID)
            currentChat = nil; messages = []; tools = ChatTools(); draftAnswerFormat = nil
            if !preserveInput { draft = ""; attachments = [] }
            try await applyDefault(lifetime: token)
            return lifetime == token
        } catch {
            if lifetime == token {
                addError(error.localizedDescription)
                if restart { restorationFailed = true; selectedModel = nil; disconnect() }
            }
            return false
        }
    }

    /// Keep the source input until the destination explicitly restores its chat.
    public func beginPopOutTransfer() async -> Bool {
        guard canChange, !inputLocked else { return false }
        inputLocked = true
        if await changeToNewChat(preserveInput: true) { return true }
        inputLocked = false
        return false
    }

    public func finishPopOutTransfer(to destination: ChatViewModel?) {
        guard inputLocked else { return }
        if let destination {
            destination.draft = draft; destination.attachments = attachments
            draft = ""; attachments = []
        } else if !draft.isEmpty || !attachments.isEmpty {
            notice = "Could not move the chat. Your draft and attachments remain here."
        }
        inputLocked = false
    }

    public func openChat(_ requested: HistoryChat) async {
        guard !inputLocked else { return }
        _ = await changeToChat(requested)
    }

    @discardableResult private func changeToChat(_ requested: HistoryChat, retrying: Bool = false) async -> Bool {
        guard canChange || retrying else { return false }
        if requested.id == currentChat?.id { return true }
        guard registry.claim(requested.id, by: windowID) else { notice = "This chat is open in another window."; return false }
        let token = lifetime
        isChangingModel = true
        defer {
            if lifetime == token {
                isChangingModel = false
                if currentChat?.id != requested.id { registry.release(requested.id, by: windowID) }
            }
        }
        do {
            guard let chat = try store.chat(requested.id), isPrivatePath(chat.sessionPath) else { throw EngineError.invalidResponse }
            let settings = ChatSettings(defaults: defaults)
            if retrying || tools.enabled || chat.tools.enabled || settings.systemPrompt != engine.systemPrompt || settings.appendSystemPrompt(for: chat.answerFormat) != engine.appendSystemPrompt {
                disconnect()
                try await connect(lifetime: token, tools: chat.tools, sessionPath: chat.tools.enabled ? chat.sessionPath : nil, answerFormat: chat.answerFormat)
                guard lifetime == token else { return false }
            }
            if !chat.tools.enabled { try await switchCommand("switch_session", fields: ["sessionPath": .string(chat.sessionPath)]) }
            guard lifetime == token else { return false }
            if let previous = currentChat { registry.release(previous.id, by: windowID) }
            currentChat = chat; tools = chat.tools; draftAnswerFormat = nil; messages = []; draft = ""; attachments = []; selectedModel = nil
            do {
                guard let model = models.first(where: { $0.provider == chat.provider && $0.modelID == chat.modelID }) else { throw EngineError.commandFailed("The saved model is no longer available. Choose another model.") }
                try await applyModel(model, lifetime: token)
            } catch { notice = error.localizedDescription }
            try await reloadMessages(lifetime: token)
            try await persist(lifetime: token, allowEmpty: true)
            guard lifetime == token else { return false }
            failedSwitch = nil
            restorationFailed = false
            return true
        } catch {
            if lifetime == token {
                addError(error.localizedDescription)
                // Before the handoff, currentChat is still the previous conversation.
                // Retry the requested ID instead of reopening that previous chat.
                failedSwitch = currentChat?.id == requested.id ? nil : requested
                restorationFailed = true; selectedModel = nil
                eventTask?.cancel(); eventTask = nil; engine.stop()
            }
            return false
        }
    }

    public func restoreChat(_ requested: HistoryChat) async -> Bool {
        if restorationFailed { await retryRestoration() }
        guard !restorationFailed else { return false }
        if eventTask == nil { await start() }
        return await changeToChat(requested)
    }

    public func renameChat(_ id: UUID, title: String) {
        do { try store.rename(id, title: title); refreshHistory() }
        catch { notice = error.localizedDescription }
    }

    public func setPinned(_ chat: HistoryChat, pinned: Bool) {
        do { try store.setPinned(chat.id, pinned: pinned); refreshHistory() }
        catch { notice = error.localizedDescription }
    }

    public func setColour(_ chat: HistoryChat, colour: ChatColour?) {
        do { try store.setColour(chat.id, colour: colour); refreshHistory() }
        catch { notice = error.localizedDescription }
    }

    public func deleteChat(_ chat: HistoryChat) async {
        guard canChange, !inputLocked else { return }
        if let owner = registry.owner(of: chat.id), owner != windowID { notice = "Close the other chat window before deleting this chat."; return }
        if currentChat?.id == chat.id {
            await newChat()
            guard currentChat == nil else { return }
        }
        do { try store.delete(chat.id); refreshHistory() } catch { notice = error.localizedDescription }
    }

    private func switchCommand(_ command: String, fields: [String: JSONValue]) async throws {
        let result = try await engine.command(command, fields: fields)
        guard result?["cancelled"] == .bool(false) else { throw EngineError.commandFailed("The session change was cancelled.") }
    }

    private func isPrivatePath(_ path: String) -> Bool {
        let root = engine.sessionDirectory.resolvingSymlinksInPath().standardizedFileURL.path
        return URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(root + "/")
    }

    public func addAttachment(_ attachment: ChatAttachment) {
        guard canEditInput else { return }
        guard attachment.image == nil || selectedModel?.supportsImages == true else { notice = "This model does not accept images."; return }
        attachments.append(attachment)
    }
    public func attachFile(_ url: URL) {
        do { addAttachment(try ChatAttachment.file(url)) } catch { notice = error.localizedDescription }
    }
    public func removeAttachment(_ id: UUID) { if canEditInput { attachments.removeAll { $0.id == id } } }

    /// Called by the quick bar after the main window is available. Never overwrite an unsent main draft.
    public func handOff(_ request: QuickChatRequest) async -> Bool {
        guard request.hasContent, canChange, !inputLocked, draft.isEmpty, attachments.isEmpty else { return false }
        inputLocked = true
        let token = lifetime
        defer { if lifetime == token { inputLocked = false } }
        if let id = request.targetID {
            guard let target = try? store.chat(id), registry.owner(of: id) == nil || registry.owner(of: id) == windowID else { return false }
            guard await changeToChat(target), lifetime == token else { return false }
        } else {
            guard await changeToNewChat(), lifetime == token else { return false }
        }
        if let modelID = request.modelID {
            guard let model = models.first(where: { $0.id == modelID }) else { return false }
            await changeModel(model)
            guard lifetime == token, selectedModel?.id == modelID else { return false }
        }
        guard canChange, selectedModel != nil, selectedModel?.supportsImages == true || !request.attachments.contains(where: { $0.image != nil }) else { return false }
        return await submit(draft: request.draft, attachments: request.attachments)
    }

    public func send() async {
        guard canSend, !inputLocked else { return }
        let request = QuickChatRequest(draft: draft, targetID: currentChat?.id, modelID: selectedModel?.id, attachments: attachments)
        draft = ""; attachments = []
        _ = await submit(draft: request.draft, attachments: request.attachments)
    }

    private func submit(draft: String, attachments: [ChatAttachment]) async -> Bool {
        let text = ([draft] + attachments.compactMap { attachment in attachment.text.map { "File: \(attachment.name)\n\($0)" } }).filter { !$0.isEmpty }.joined(separator: "\n\n")
        let images = attachments.compactMap(\.image)
        return await prompt(text, images: images)
    }

    @discardableResult private func prompt(_ text: String, images: [JSONValue]) async -> Bool {
        if currentChat == nil, draftAnswerFormat == nil {
            draftAnswerFormat = ChatSettings(defaults: defaults).answerFormat
        }
        messages.append(.init(role: .user, text: text, images: images))
        let id = UUID()
        turn = id
        pendingPrompt = true
        promptAccepted = false
        completedAnswer = nil
        isRunning = true
        streamingText = ""
        finalError = nil
        do {
            var fields: [String: JSONValue] = ["message": .string(text)]
            if !images.isEmpty { fields["images"] = .array(images) }
            let response = try await engine.command("prompt", fields: fields)
            if turn == id {
                if response?["disposition"]?.string == "handled" { await finishTurn() }
                else {
                    promptAccepted = true
                    indexAcceptedPrompt()
                }
            }
            return true
        } catch {
            let accepted = turn == id && promptAccepted
            if turn == id { finalError = error.localizedDescription; await finishTurn() }
            return accepted
        }
    }

    public func editAndResend(_ message: ChatMessage, text: String) async {
        guard canChange, !inputLocked, selectedModel != nil, message.role == .user, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !message.images.isEmpty else { return }
        guard message.images.isEmpty || selectedModel?.supportsImages == true else { notice = "This model does not accept images."; return }
        let token = lifetime
        isChangingModel = true
        defer { if lifetime == token { isChangingModel = false } }
        do {
            let users = messages.filter { $0.role == .user }
            guard let index = users.firstIndex(where: { $0.id == message.id }) else { return }
            let result = try await engine.command("get_fork_messages")
            guard let entries = result?["messages"]?.array, entries.count == users.count, let entryID = entries[index]["entryId"]?.string else { throw EngineError.commandFailed("Could not locate this message in the session.") }
            try await switchCommand("fork", fields: ["entryId": .string(entryID)])
            guard lifetime == token else { return }
            try await reloadMessages(lifetime: token)
            try await persist(lifetime: token, allowEmpty: true)
            guard lifetime == token else { return }
            await prompt(text, images: message.images)
        } catch { if lifetime == token { addError(error.localizedDescription) } }
    }

    public func regenerate() async {
        guard let answer = messages.lastIndex(where: { $0.role == .assistant }),
              let user = messages[..<answer].last(where: { $0.role == .user }) else { return }
        await editAndResend(user, text: user.text)
    }

    public func stop() async {
        guard isRunning, !isStopping else { return }
        let token = lifetime
        isStopping = true
        defer { if lifetime == token { isStopping = false } }
        do { _ = try await engine.command("abort") }
        catch { if lifetime == token { addError(error.localizedDescription) } }
    }

    public func selectModel(_ model: ChatModel) async {
        guard !inputLocked else { return }
        await changeModel(model)
    }

    private func changeModel(_ model: ChatModel) async {
        guard canChange else { return }
        let token = lifetime
        isChangingModel = true
        defer { if lifetime == token { isChangingModel = false } }
        do {
            try await applyModel(model, lifetime: token)
            guard lifetime == token else { return }
            if currentChat != nil { try await persist(lifetime: token, allowEmpty: true) }
            if !model.supportsImages, attachments.contains(where: { $0.image != nil }) { notice = "This model does not accept images. Remove the images or select another model." }
        } catch { if lifetime == token { addError(error.localizedDescription) } }
    }

    private func applyModel(_ model: ChatModel, lifetime token: UUID) async throws {
        let result = try await engine.command("set_model", fields: ["provider": .string(model.provider), "modelId": .string(model.modelID)])
        guard lifetime == token else { return }
        selectedModel = result.flatMap(ChatModel.init) ?? model
        thinkingLevels = []
        try await refreshThinking(lifetime: token)
    }

    private func refreshThinking(lifetime token: UUID) async throws {
        let levels = try await engine.command("get_available_thinking_levels")
        let state = try await engine.command("get_state")
        guard lifetime == token else { return }
        sessionPath = state?["sessionFile"]?.string
        thinkingLevels = levels?["levels"]?.array?.compactMap(\.string) ?? []
        thinkingLevel = state?["thinkingLevel"]?.string ?? "off"
    }

    public func selectThinking(_ level: String) async {
        guard canChange, !inputLocked, thinkingLevels.contains(level) else { return }
        let token = lifetime
        isChangingModel = true
        defer { if lifetime == token { isChangingModel = false } }
        do {
            _ = try await engine.command("set_thinking_level", fields: ["level": .string(level)])
            let state = try await engine.command("get_state")
            if lifetime == token { thinkingLevel = state?["thinkingLevel"]?.string ?? level }
        } catch { if lifetime == token { addError(error.localizedDescription) } }
    }

    private static func text(_ message: JSONValue) -> String {
        message["content"]?.string ?? message["content"]?.array?.filter { $0["type"]?.string == "text" }.compactMap { $0["text"]?.string }.joined(separator: "\n") ?? ""
    }
    private func reloadMessages(lifetime token: UUID) async throws {
        let response = try await engine.command("get_messages")
        guard lifetime == token else { return }
        guard let records = response?["messages"]?.array else { throw EngineError.invalidResponse }
        messages = records.flatMap { record -> [ChatMessage] in
            guard let role = record["role"]?.string.flatMap(ChatMessage.Role.init(rawValue:)), role != .error else { return [] }
            let text = Self.text(record)
            let images = record["content"]?.array?.filter { $0["type"]?.string == "image" } ?? []
            var rows: [ChatMessage] = []
            if !text.isEmpty || !images.isEmpty || role == .user { rows.append(.init(role: role, text: text, images: images)) }
            if role == .assistant, record["stopReason"]?.string != "aborted", let error = record["errorMessage"]?.string { rows.append(.init(role: .error, text: error)) }
            return rows
        }
    }
    private func persist(lifetime token: UUID, allowEmpty: Bool = false) async throws {
        let state = try await engine.command("get_state")
        guard lifetime == token else { return }
        sessionPath = state?["sessionFile"]?.string
        guard let path = sessionPath else { return }
        try saveSnapshot(path: path, allowEmpty: allowEmpty)
    }

    private func indexAcceptedPrompt() {
        guard let sessionPath, FileManager.default.fileExists(atPath: sessionPath) else { return }
        do { try saveSnapshot(path: sessionPath) } catch { notice = error.localizedDescription }
    }

    private func saveSnapshot(path: String, allowEmpty: Bool = false) throws {
        guard let model = selectedModel, isPrivatePath(path) else { return }
        let first = messages.first { $0.role == .user }
        guard first != nil || (allowEmpty && currentChat != nil) else { return }
        var chat = currentChat ?? HistoryChat(title: "New Chat", sessionPath: path, provider: model.provider, modelID: model.modelID, tools: tools, answerFormat: ChatSettings(defaults: defaults).effectiveAnswerFormat(draftAnswerFormat))
        if let first { chat.title = ChatTitle.from(firstUserMessage: first.text) }
        chat.sessionPath = path; chat.provider = model.provider; chat.modelID = model.modelID; chat.updated = Date()
        var texts = messages.filter { $0.role != .error }.map(\.text)
        if pendingPrompt, let completedAnswer, messages.last(where: { $0.role != .error })?.role == .user {
            texts.append(completedAnswer)
        }
        try store.save(chat, messageTexts: texts)
        registry.claim(chat.id, by: windowID)
        currentChat = chat
        draftAnswerFormat = nil
        refreshHistory()
    }

    private func receive(_ event: JSONValue) async {
        guard isRunning else { return }
        let message = event["message"]
        switch event["type"]?.string {
        case "message_end" where message?["role"]?.string == "user":
            promptAccepted = true
            indexAcceptedPrompt()
        case "message_start" where message?["role"]?.string == "assistant":
            indexAcceptedPrompt()
            streamingText = ""; finalError = nil; completedAnswer = nil
        case "message_update":
            let update = event["assistantMessageEvent"]
            if update?["type"]?.string == "text_delta" { streamingText += update?["delta"]?.string ?? "" }
        case "message_end" where message?["role"]?.string == "assistant":
            streamingText = message.map(Self.text) ?? ""
            finalError = message?["stopReason"]?.string == "aborted" ? nil : message?["errorMessage"]?.string
            completedAnswer = streamingText
            indexAcceptedPrompt()
        case "agent_settled": await finishTurn()
        default: break
        }
    }

    private func finishTurn() async {
        guard turn != nil else { return }
        turn = nil
        let token = lifetime
        let error = finalError
        do {
            try await reloadMessages(lifetime: token)
            guard lifetime == token else { return }
            completedAnswer = nil // get_messages is authoritative once the run settles.
            try await persist(lifetime: token)
            guard lifetime == token else { return }
            if let error, !messages.contains(where: { $0.role == .error && $0.text == error }) { addError(error) }
            streamingText = ""; finalError = nil; isRunning = false
            pendingPrompt = false; promptAccepted = false; completedAnswer = nil
        } catch {
            if lifetime == token { finalError = error.localizedDescription; finishOffline() }
        }
    }
    private func finishOffline() {
        if !streamingText.isEmpty { messages.append(.init(role: .assistant, text: streamingText)) }
        if let finalError { addError(finalError) }
        finalError = nil; streamingText = ""; turn = nil; isRunning = false
        pendingPrompt = false; promptAccepted = false; completedAnswer = nil
    }
    private func addError(_ text: String) { messages.append(.init(role: .error, text: text)) }
}
