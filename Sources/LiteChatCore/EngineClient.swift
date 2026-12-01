import Foundation
import Observation
import Darwin

public struct EngineConfiguration: Sendable {
    public let sessionDirectory: URL
    public var systemPrompt = "You are a helpful assistant."
    public var thinking = "off"
    public var model = "openai-codex/gpt-5.6-luna"
    public var logFile: URL?
    public var workspace = FileManager.default.homeDirectoryForCurrentUser.appending(path: "LiteChat Workspace")

    public init(sessionDirectory: URL, logFile: URL? = nil) {
        self.sessionDirectory = sessionDirectory
        self.logFile = logFile
    }
}

public enum EngineState: Equatable, Sendable {
    case stopped, starting, ready(modelCount: Int), failed(String)
}

/// One process and one FIFO stdout reader. All matching and state changes are main-actor isolated.
@MainActor @Observable
public final class EngineClient {
    public private(set) var state: EngineState = .stopped
    public private(set) var models: [JSONValue] = []
    public private(set) var events: AsyncStream<JSONValue> = AsyncStream { $0.finish() }

    @ObservationIgnored private var eventContinuation: AsyncStream<JSONValue>.Continuation?
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var input: FileHandle?
    @ObservationIgnored private var reader: Task<Void, Never>?
    @ObservationIgnored private var matcher = ResponseMatcher<CheckedContinuation<JSONValue, Error>>()
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private let writer = DispatchQueue(label: "LiteChat.rpc.stdin")
    @ObservationIgnored private var configuration: EngineConfiguration
    public var systemPrompt: String { configuration.systemPrompt }
    public private(set) var appendSystemPrompt: AppendSystemPrompt = .plain
    public private(set) var tools = ChatTools()
    @ObservationIgnored private let log: DiagnosticLog
    @ObservationIgnored private let resolveExecutables: () async throws -> EngineExecutables

    public convenience init(configuration: EngineConfiguration) {
        self.init(configuration: configuration, resolveExecutables: ExecutableResolver.resolve)
    }

    init(configuration: EngineConfiguration, resolveExecutables: @escaping () async throws -> EngineExecutables) {
        self.resolveExecutables = resolveExecutables
        self.configuration = configuration
        self.log = DiagnosticLog(url: configuration.logFile)
    }

    public var sessionDirectory: URL { configuration.sessionDirectory }
    var processIdentifier: Int32? { process?.processIdentifier }

    public func logIconDirectory(_ url: URL?) {
        log.write("Icon directory: \(url?.absoluteString ?? "missing")")
        if let url {
            let specs = ["openai-codex", "anthropic", "openrouter", "deepseek", "kimi-coding"].compactMap(ModelCatalog.icon(for:))
            let loaded = specs.filter { ProviderIcons.load(filename: $0.filename, from: url, template: $0.isTemplate) != nil }.count
            log.write("Provider icon load check: \(loaded)/\(specs.count)")
        }
    }

    public func logLogoResource() {
        let directory = LiteChatLogo.directory()
        let loaded = directory.flatMap { LiteChatLogo.load(from: $0) } != nil
        log.write("LiteChat glyph load check: \(loaded ? "loaded" : "missing"); \(directory?.appending(path: "glyph.svg").absoluteString ?? "missing")")
    }

    public func logHotKeyRegistration(succeeded: Bool) {
        log.write(succeeded ? "Global hotkey registered" : "Global hotkey registration failed")
    }

    public func start(systemPrompt: String? = nil, appendSystemPrompt: AppendSystemPrompt? = nil, tools: ChatTools = .init(), sessionPath: String? = nil) async throws {
        guard state != .starting, process == nil else { return }
        if let systemPrompt { configuration.systemPrompt = systemPrompt }
        self.appendSystemPrompt = appendSystemPrompt ?? AnswerFormat.piStyle.appendPrompt()
        self.tools = tools
        let started = ProcessInfo.processInfo.systemUptime
        let run = UUID()
        generation = run
        state = .starting
        log.write("Engine starting")
        let stream = AsyncStream<JSONValue>.makeStream()
        events = stream.stream
        eventContinuation = stream.continuation
        do {
            let executables = try await resolveExecutables()
            guard generation == run else { throw EngineError.stopped }
            try Task.checkCancellation()
            log.write("Pi path: \(executables.pi.path); Node path: \(executables.node.path)")
            try launch(executables, run: run, sessionPath: sessionPath)
            let response = try await command("get_available_models")
            guard generation == run else { throw EngineError.stopped }
            guard let available = response?["models"]?.array else { throw EngineError.invalidResponse }
            models = available
            log.write("Engine ready; model count: \(available.count); start seconds: \(ProcessInfo.processInfo.systemUptime - started)")
            state = .ready(modelCount: available.count)
        } catch {
            if generation == run {
                stop()
                state = .failed((error as? EngineError)?.localizedDescription ?? "Could not start Pi.")
                // Never log a command/provider error string: it could contain private data.
                log.write("Engine startup failed")
            }
            throw error
        }
    }

    // Only inspect session metadata, never the transcript. Pi's --fork copies the
    // full session to the current cwd with a fresh header and parentSession link.
    func needsWorkspaceFork(_ path: String) throws -> Bool {
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
        defer { try? handle.close() }
        let data = try handle.read(upToCount: 8192) ?? Data()
        guard let end = data.firstIndex(of: 10),
              let header = try? JSONDecoder().decode(JSONValue.self, from: data[..<end]),
              header["type"]?.string == "session", let cwd = header["cwd"]?.string else { throw EngineError.invalidResponse }
        return URL(fileURLWithPath: cwd).resolvingSymlinksInPath().path != configuration.workspace.resolvingSymlinksInPath().path
    }

    private func launch(_ executables: EngineExecutables, run: UUID, sessionPath: String?) throws {
        let child = Process()
        let stdin = Pipe(), stdout = Pipe()
        child.executableURL = executables.pi
        var arguments = ["--mode", "rpc", "--session-dir", configuration.sessionDirectory.path,
                         "--system-prompt", configuration.systemPrompt,
                         "--append-system-prompt", appendSystemPrompt.argument,
                         "--thinking", configuration.thinking, "--model", configuration.model]
        if !tools.enabled {
            arguments += ["--no-extensions", "--no-mcp", "--no-skills", "--no-prompt-templates",
                          "--no-themes", "--no-context-files", "--no-tools", "--offline"]
        } else if tools.permission == .readOnly {
            arguments += ["--tools", "read,grep,find,ls,web_search,fetch_content,get_search_content,source_check",
                          "--exclude-tools", "mcp__*"]
        } else {
            // Pi restores the transcript's old tool loadout if no --tools is given.
            // Its unrestricted wildcard activates all tools, including after lean/read-only turns.
            arguments += ["--tools", "*"]
        }
        if let sessionPath {
            arguments += [try needsWorkspaceFork(sessionPath) ? "--fork" : "--session", sessionPath]
        }
        child.arguments = arguments
        child.currentDirectoryURL = configuration.workspace
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = executables.path
        child.environment = environment
        child.standardInput = stdin
        child.standardOutput = stdout
        // Raw stderr may contain user text or account information. Do not persist it.
        child.standardError = FileHandle.nullDevice
        child.terminationHandler = { [weak self] child in
            let status = child.terminationStatus
            Task { @MainActor in self?.didExit(run: run, status: status) }
        }
        let writeHandle = stdin.fileHandleForWriting
        do {
            try FileManager.default.createDirectory(at: configuration.sessionDirectory, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: configuration.workspace, withIntermediateDirectories: true)
            guard fcntl(writeHandle.fileDescriptor, F_SETNOSIGPIPE, 1) != -1 else { throw EngineError.launchFailed }
            try child.run()
        } catch { throw EngineError.launchFailed }
        process = child
        input = writeHandle
        log.write("Pi started; pid: \(child.processIdentifier)")

        let handle = stdout.fileHandleForReading
        let chunks = AsyncStream<Data>.makeStream()
        DispatchQueue.global(qos: .userInitiated).async {
            defer { chunks.continuation.finish(); try? handle.close() }
            while true {
                let data = handle.availableData
                if data.isEmpty { break }
                chunks.continuation.yield(data)
            }
        }
        reader = Task { [weak self] in
            var framer = JSONLFramer()
            for await chunk in chunks.stream {
                guard let self, self.generation == run else { break }
                for line in framer.append(chunk) { self.receive(line) }
            }
        }
    }

    /// Returns the response's data field. Events are delivered independently in wire order.
    public func command(_ type: String, fields: [String: JSONValue] = [:], timeout: Duration = .seconds(30)) async throws -> JSONValue? {
        guard let input, process?.isRunning == true else { throw EngineError.stopped }
        let id = UUID().uuidString
        var object = fields
        object["id"] = .string(id)
        object["type"] = .string(type)
        var encoded = try JSONEncoder().encode(JSONValue.object(object))
        encoded.append(0x0A)
        let bytes = encoded
        let deadline = Task { [weak self] in
            do { try await Task.sleep(for: timeout) } catch { return }
            self?.failCommand(id, error: .timedOut)
        }
        defer { deadline.cancel() }
        let response: JSONValue = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<JSONValue, Error>) in
                guard !Task.isCancelled else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                matcher.insert(continuation, id: id)
                writer.async { [weak self] in
                    do { try input.write(contentsOf: bytes) }
                    catch { Task { @MainActor in self?.failCommand(id, error: .writeFailed) } }
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.failCommand(id, error: .stopped) }
        }
        guard response["success"] == .bool(true) else {
            log.write("RPC command failed")
            throw EngineError.commandFailed(response["error"]?.string ?? "Pi rejected the command.")
        }
        return response["data"]
    }

    private func receive(_ line: Data) {
        guard let record = try? JSONDecoder().decode(JSONValue.self, from: line), let type = record["type"]?.string else {
            log.write("Invalid RPC record")
            return
        }
        if type == "response" {
            matcher.match(record)?.resume(returning: record)
        } else {
            eventContinuation?.yield(record)
        }
    }

    private func failCommand(_ id: String, error: EngineError) {
        if let pending = matcher.remove(id: id) {
            log.write("RPC command interrupted")
            pending.resume(throwing: error)
        }
    }

    private func didExit(run: UUID, status: Int32) {
        guard generation == run else { return }
        log.write("Pi exited unexpectedly; status: \(status)")
        cleanUp(error: .exited(status))
        state = .failed(EngineError.exited(status).localizedDescription)
    }

    private func cleanUp(error: EngineError) {
        generation = UUID()
        reader?.cancel()
        reader = nil
        eventContinuation?.finish()
        eventContinuation = nil
        for pending in matcher.drain() { pending.resume(throwing: error) }
        if let input { writer.async { try? input.close() } }
        input = nil
        process = nil
        models = []
    }

    /// A bounded synchronous shutdown also works during applicationWillTerminate.
    public func stop() {
        if let child = process, child.isRunning {
            child.terminate()
            let deadline = ProcessInfo.processInfo.systemUptime + 0.4
            while child.isRunning && ProcessInfo.processInfo.systemUptime < deadline {
                Thread.sleep(forTimeInterval: 0.01)
            }
            if child.isRunning { kill(child.processIdentifier, SIGKILL) }
            child.waitUntilExit()
            log.write("Pi stopped; pid: \(child.processIdentifier)")
        }
        cleanUp(error: .stopped)
        state = .stopped
    }
}
