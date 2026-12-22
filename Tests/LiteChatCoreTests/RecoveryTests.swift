import XCTest
@testable import LiteChatCore

final class RecoveryTests: XCTestCase {
    @MainActor func testLaunchArgumentsAndRejectedPromptAndRestore() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let executable = root.appending(path: "fixture")
        let script = #"""
        #!/usr/bin/python3
        import sys, json, pathlib
        root = pathlib.Path(__file__).parent
        (root / 'arguments').write_text(json.dumps(sys.argv[1:]))
        (root / 'cwd').write_text(str(pathlib.Path.cwd()))
        model = {'provider':'openai-codex','id':'gpt-5.6-luna','name':'Luna'}
        alternate = {'provider':'anthropic','id':'claude-fable','name':'Fable'}
        models = [alternate, model]
        path = str(root / 'sessions' / 'saved.jsonl')
        for line in sys.stdin:
            request = json.loads(line)
            command = request['type']
            result = {'id': request['id'], 'type':'response', 'success':True}
            if command == 'get_available_models': result['data'] = {'models':models}
            elif command == 'get_state': result['data'] = {'model':model,'sessionFile':path,'thinkingLevel':'off'}
            elif command == 'set_model': result['data'] = next(m for m in models if m['provider'] == request['provider'] and m['id'] == request['modelId'])
            elif command == 'get_available_thinking_levels': result['data'] = {'levels':['off']}
            elif command == 'get_messages': result['data'] = {'messages':[]}
            elif command == 'switch_session':
                if (root / 'fail-switch').exists(): result.update(success=False,error='fixture switch rejected')
                else:
                    path = request['sessionPath']
                    result['data'] = {'cancelled':False}
            elif command == 'new_session': result['data'] = {'cancelled':False}
            elif command == 'prompt': result.update(success=False,error='fixture prompt rejected')
            print(json.dumps(result), flush=True)
        """#
        try Data(script.utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        var configuration = EngineConfiguration(sessionDirectory: root.appending(path: "sessions"))
        configuration.workspace = root.appending(path: "workspace")
        let engine = EngineClient(configuration: configuration, resolveExecutables: {
            .init(pi: executable, node: executable, path: "/usr/bin:/bin")
        })
        defer { engine.stop() }
        let styleFile = root.appending(path: ".pi/agent/APPEND_SYSTEM.md")
        try FileManager.default.createDirectory(at: styleFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("fixture style".utf8).write(to: styleFile)
        let leanFlags = ["--no-extensions", "--no-mcp", "--no-skills", "--no-prompt-templates", "--no-themes", "--no-context-files", "--no-tools", "--offline"]
        func args() throws -> [String] {
            try JSONDecoder().decode([String].self, from: Data(contentsOf: root.appending(path: "arguments")))
        }
        for choice in [AnswerFormat.piStyle.appendPrompt(home: root), .plain] {
            try await engine.start(appendSystemPrompt: choice)
            let args = try JSONDecoder().decode([String].self, from: Data(contentsOf: root.appending(path: "arguments")))
            let index = try XCTUnwrap(args.firstIndex(of: "--append-system-prompt"))
            XCTAssertEqual(args[index + 1], choice.argument)
            XCTAssertEqual(Array(args.suffix(leanFlags.count)), leanFlags)
            let cwd = try String(contentsOf: root.appending(path: "cwd"), encoding: .utf8)
            XCTAssertEqual(URL(fileURLWithPath: cwd).resolvingSymlinksInPath().path, configuration.workspace.resolvingSymlinksInPath().path)
            engine.stop()
        }
        for permission in ToolPermission.allCases {
            try await engine.start(appendSystemPrompt: .plain, tools: .init(enabled: true, permission: permission))
            let arguments = try args()
            XCTAssertTrue(leanFlags.allSatisfy { !arguments.contains($0) })
            if permission == .readOnly {
                let index = try XCTUnwrap(arguments.firstIndex(of: "--tools"))
                XCTAssertEqual(arguments[index + 1], "read,grep,find,ls,web_search,fetch_content,get_search_content,source_check")
            } else {
                let index = try XCTUnwrap(arguments.firstIndex(of: "--tools"))
                XCTAssertEqual(arguments[index + 1], "*")
                XCTAssertFalse(arguments.contains("--exclude-tools"))
            }
            engine.stop()
        }
        let suite = "RecoveryTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("anthropic/claude-fable", forKey: "defaultModel") // Legacy last-chat selection.
        let settings = ChatSettings(defaults: defaults); settings.answerFormat = .plain
        let store = try HistoryStore(url: root.appending(path: "index.sqlite"))
        let saved = HistoryChat(title: "Saved", sessionPath: root.appending(path: "sessions/saved.jsonl").path, provider: "openai-codex", modelID: "gpt-5.6-luna")
        try store.save(saved, messageTexts: [])
        let chat = ChatViewModel(engine: engine, store: store, defaults: defaults)
        defer { chat.close() }
        await chat.start()
        XCTAssertEqual(chat.selectedModel?.id, ChatSettings.initialModelID)
        let quick = QuickBarDraft()
        quick.prepare(models: chat.models, settings: settings)
        XCTAssertEqual(quick.modelID, chat.selectedModel?.id)
        let alternate = try XCTUnwrap(chat.models.first { $0.id == "anthropic/claude-fable" })
        await chat.selectModel(alternate)
        XCTAssertEqual(ChatSettings(defaults: defaults).defaultModelID, ChatSettings.initialModelID)
        await chat.newChat()
        XCTAssertEqual(chat.selectedModel?.id, ChatSettings.initialModelID)
        settings.defaultModelID = alternate.id
        quick.prepare(models: chat.models, settings: settings)
        await chat.newChat()
        XCTAssertEqual(chat.selectedModel?.id, alternate.id)
        XCTAssertEqual(quick.modelID, chat.selectedModel?.id)
        XCTAssertEqual(ChatSettings(defaults: defaults).defaultModelID, alternate.id)
        settings.defaultModelID = "unavailable/model"
        quick.prepare(models: chat.models, settings: settings)
        await chat.newChat()
        XCTAssertEqual(chat.selectedModel?.id, chat.models.first?.id)
        XCTAssertEqual(quick.modelID, chat.selectedModel?.id)
        settings.defaultModelID = ChatSettings.initialModelID
        await chat.openChat(saved)
        XCTAssertEqual(chat.currentChat?.id, saved.id)
        let accepted = await chat.handOff(.init(draft: "Fixture", targetID: saved.id, modelID: "openai-codex/gpt-5.6-luna"))
        XCTAssertFalse(accepted)
        let failure = root.appending(path: "fail-switch")
        try Data().write(to: failure)
        settings.systemPrompt = "Fixture changed"
        await chat.applySystemPromptIfIdle()
        XCTAssertTrue(chat.restorationFailed); XCTAssertFalse(chat.canChange)
        XCTAssertEqual(try store.chat(saved.id)?.sessionPath, saved.sessionPath)
        try FileManager.default.removeItem(at: failure)
        await chat.retryRestoration()
        XCTAssertTrue(chat.canChange); XCTAssertEqual(chat.currentChat?.id, saved.id)
        // A failed navigation must retry the requested chat, not restart the previous one.
        let target = HistoryChat(title: "Target", sessionPath: root.appending(path: "sessions/target.jsonl").path,
                                 provider: saved.provider, modelID: saved.modelID)
        try store.save(target, messageTexts: [])
        try Data().write(to: failure)
        await chat.openChat(target)
        XCTAssertTrue(chat.restorationFailed)
        try FileManager.default.removeItem(at: failure)
        await chat.retryRestoration()
        XCTAssertTrue(chat.canChange)
        XCTAssertEqual(chat.currentChat?.id, target.id)
        XCTAssertEqual(chat.currentChat?.sessionPath, target.sessionPath)
        chat.draft = "Retained draft"
        let began = await chat.beginPopOutTransfer()
        XCTAssertTrue(began); XCTAssertFalse(chat.canEditInput)
        chat.finishPopOutTransfer(to: nil)
        XCTAssertEqual(chat.draft, "Retained draft"); XCTAssertTrue(chat.canEditInput)

        // An existing session is launched in the workspace and every transition
        // involving a tools chat starts a fresh process, even between tools chats.
        let header = ["type": "session", "cwd": configuration.workspace.path]
        try (JSONEncoder().encode(header) + Data([10])).write(to: URL(fileURLWithPath: saved.sessionPath))
        let lean = HistoryChat(title: "Lean", sessionPath: saved.sessionPath, provider: saved.provider, modelID: saved.modelID)
        try store.save(lean, messageTexts: [])
        await chat.openChat(saved)
        let leanPID = engine.processIdentifier
        await chat.setTools(.init(enabled: true))
        XCTAssertEqual(chat.tools, .init(enabled: true))
        XCTAssertNotEqual(engine.processIdentifier, leanPID)
        XCTAssertTrue(try args().contains("--tools"))
        XCTAssertTrue(try args().contains("--session"))
        let readPID = engine.processIdentifier
        await chat.setTools(.init(enabled: true, permission: .readWrite))
        XCTAssertNotEqual(engine.processIdentifier, readPID)
        XCTAssertTrue(try args().contains("*"))
        let writePID = engine.processIdentifier
        await chat.openChat(lean)
        XCTAssertNotEqual(engine.processIdentifier, writePID)
        XCTAssertTrue(try args().contains("--no-tools"))
        XCTAssertFalse(chat.tools.enabled)
        await chat.openChat(saved)
        XCTAssertEqual(chat.tools, .init(enabled: true, permission: .readWrite))
        XCTAssertFalse(try args().contains("--no-tools"))
        let reopenedPID = engine.processIdentifier
        await chat.setTools(.init(enabled: false, permission: .readWrite))
        XCTAssertNotEqual(engine.processIdentifier, reopenedPID)
        XCTAssertTrue(try args().contains("--no-tools"))
        await chat.setTools(.init(enabled: true, permission: .readWrite))
        let previousPID = engine.processIdentifier
        await chat.newChat()
        XCTAssertNotEqual(engine.processIdentifier, previousPID)
        XCTAssertEqual(chat.tools, .init())
        XCTAssertNil(chat.currentChat)
        XCTAssertTrue(try args().contains("--no-tools"))
    }
}
