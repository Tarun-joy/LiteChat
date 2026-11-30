import Foundation
import Observation

public struct ChatMessage: Identifiable, Equatable, Sendable {
    public enum Role: String, Sendable { case user, assistant, error }
    public let id = UUID()
    public let role: Role
    public let text: String
}

@MainActor @Observable
public final class ChatViewModel {
    public let engine: EngineClient
    public var draft = ""
    public private(set) var messages: [ChatMessage] = []
    public private(set) var streamingText = ""
    public private(set) var isRunning = false
    public private(set) var isChangingModel = false
    public private(set) var isStopping = false
    public private(set) var selectedModel: ChatModel?
    public private(set) var thinkingLevel = "off"
    public private(set) var thinkingLevels: [String] = []
    public var models: [ChatModel] { engine.models.compactMap(ChatModel.init) }
    public var canSend: Bool { selectedModel != nil && !isRunning && !isChangingModel && !isStopping && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && isReady }
    public var isReady: Bool { if case .ready = engine.state { true } else { false } }
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var eventTask: Task<Void, Never>?
    @ObservationIgnored private var lifetime = UUID()
    @ObservationIgnored private var turn: UUID?
    @ObservationIgnored private var finalError: String?

    public init(engine: EngineClient, defaults: UserDefaults = .standard) {
        self.engine = engine
        self.defaults = defaults
    }

    public func start() async {
        guard eventTask == nil, !isChangingModel else { return }
        let token = UUID()
        lifetime = token
        isChangingModel = true
        defer { if lifetime == token { isChangingModel = false } }
        do {
            try await engine.start()
            guard lifetime == token else { return }
            let events = engine.events
            eventTask = Task { [weak self] in
                for await event in events {
                    guard let self, self.lifetime == token else { return }
                    self.receive(event)
                }
                guard let self, self.lifetime == token else { return }
                self.finishTurn()
            }
            let state = try await engine.command("get_state")
            guard lifetime == token else { return }
            let current = state?["model"].flatMap(ChatModel.init)
            selectedModel = models.first { $0.id == current?.id }
            thinkingLevel = state?["thinkingLevel"]?.string ?? "off"
            if let preferred = models.first(where: { $0.id == defaults.string(forKey: "defaultModel") }), preferred != selectedModel {
                try await applyModel(preferred, lifetime: token)
            } else if selectedModel == nil, let first = models.first {
                try await applyModel(first, lifetime: token)
            } else if selectedModel != nil { try await refreshThinking(lifetime: token) }
        } catch { if lifetime == token, isReady { addError(error.localizedDescription) } }
    }

    public func close() {
        lifetime = UUID()
        eventTask?.cancel()
        eventTask = nil
        engine.stop()
        turn = nil
        isRunning = false
        isStopping = false
        isChangingModel = false
        selectedModel = nil
        thinkingLevels = []
        streamingText = ""
        messages = []
    }

    public func send() async {
        guard canSend else { return }
        let text = draft
        draft = ""
        messages.append(.init(role: .user, text: text))
        let id = UUID()
        turn = id
        isRunning = true
        streamingText = ""
        finalError = nil
        do {
            let response = try await engine.command("prompt", fields: ["message": .string(text)])
            if turn == id, response?["disposition"]?.string == "handled" { finishTurn() }
        } catch {
            if turn == id { finalError = error.localizedDescription; finishTurn() }
        }
    }

    public func stop() async {
        guard isRunning, !isStopping else { return }
        let token = lifetime
        isStopping = true
        defer { if lifetime == token { isStopping = false } }
        do { _ = try await engine.command("abort") }
        catch { if lifetime == token { addError(error.localizedDescription) } }
        // agent_settled, not the abort response, completes the turn.
    }

    public func selectModel(_ model: ChatModel) async {
        guard isReady, !isRunning, !isChangingModel, !isStopping else { return }
        let token = lifetime
        isChangingModel = true
        defer { if lifetime == token { isChangingModel = false } }
        do {
            try await applyModel(model, lifetime: token)
            if lifetime == token { defaults.set(model.id, forKey: "defaultModel") }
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
        thinkingLevels = levels?["levels"]?.array?.compactMap(\.string) ?? []
        thinkingLevel = state?["thinkingLevel"]?.string ?? "off"
    }

    public func selectThinking(_ level: String) async {
        guard isReady, !isRunning, !isChangingModel, !isStopping, thinkingLevels.contains(level) else { return }
        let token = lifetime
        isChangingModel = true
        defer { if lifetime == token { isChangingModel = false } }
        do {
            _ = try await engine.command("set_thinking_level", fields: ["level": .string(level)])
            let state = try await engine.command("get_state")
            if lifetime == token { thinkingLevel = state?["thinkingLevel"]?.string ?? level }
        } catch { if lifetime == token { addError(error.localizedDescription) } }
    }

    private func receive(_ event: JSONValue) {
        guard isRunning else { return }
        let message = event["message"]
        switch event["type"]?.string {
        case "message_start" where message?["role"]?.string == "assistant":
            streamingText = ""
            finalError = nil
        case "message_update":
            let update = event["assistantMessageEvent"]
            if update?["type"]?.string == "text_delta" { streamingText += update?["delta"]?.string ?? "" }
        case "message_end" where message?["role"]?.string == "assistant":
            streamingText = message?["content"]?.array?.filter { $0["type"]?.string == "text" }.compactMap { $0["text"]?.string }.joined(separator: "\n") ?? ""
            finalError = message?["stopReason"]?.string == "aborted" ? nil : message?["errorMessage"]?.string
        case "agent_settled":
            finishTurn()
        default: break
        }
    }

    private func finishTurn() {
        if !streamingText.isEmpty { messages.append(.init(role: .assistant, text: streamingText)) }
        if let finalError { addError(finalError) }
        finalError = nil
        streamingText = ""
        turn = nil
        isRunning = false
    }

    private func addError(_ text: String) { messages.append(.init(role: .error, text: text)) }
}
