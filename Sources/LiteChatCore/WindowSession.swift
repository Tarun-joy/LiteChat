import Foundation

/// A chat window owns one RPC process and its conversation state. The app supplies its shared store.
@MainActor public final class WindowSession {
    public let engine: EngineClient
    public let chat: ChatViewModel

    public init(configuration: EngineConfiguration, store: HistoryStore, defaults: UserDefaults = .standard) {
        let engine = EngineClient(configuration: configuration)
        self.engine = engine
        self.chat = ChatViewModel(engine: engine, store: store, defaults: defaults)
    }

    public func start() async { await chat.start() }
    public func close() { chat.close() }
}
