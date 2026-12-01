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
        model = {'provider':'openai-codex','id':'gpt-5.6-luna','name':'Luna'}
        path = str(root / 'sessions' / 'saved.jsonl')
        for line in sys.stdin:
            request = json.loads(line)
            command = request['type']
            result = {'id': request['id'], 'type':'response', 'success':True}
            if command == 'get_available_models': result['data'] = {'models':[model]}
            elif command == 'get_state': result['data'] = {'model':model,'sessionFile':path,'thinkingLevel':'off'}
            elif command == 'set_model': result['data'] = model
            elif command == 'get_available_thinking_levels': result['data'] = {'levels':['off']}
            elif command == 'get_messages': result['data'] = {'messages':[]}
            elif command == 'switch_session':
                if (root / 'fail-switch').exists(): result.update(success=False,error='fixture switch rejected')
                else: result['data'] = {'cancelled':False}
            elif command == 'new_session': result['data'] = {'cancelled':False}
            elif command == 'prompt': result.update(success=False,error='fixture prompt rejected')
            print(json.dumps(result), flush=True)
        """#
        try Data(script.utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        let engine = EngineClient(configuration: .init(sessionDirectory: root.appending(path: "sessions")), resolveExecutables: {
            .init(pi: executable, node: executable, path: "/usr/bin:/bin")
        })
        defer { engine.stop() }
        let styleFile = root.appending(path: ".pi/agent/APPEND_SYSTEM.md")
        try FileManager.default.createDirectory(at: styleFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("fixture style".utf8).write(to: styleFile)
        for choice in [AnswerFormat.piStyle.appendPrompt(home: root), .plain] {
            try await engine.start(appendSystemPrompt: choice)
            let args = try JSONDecoder().decode([String].self, from: Data(contentsOf: root.appending(path: "arguments")))
            let index = try XCTUnwrap(args.firstIndex(of: "--append-system-prompt"))
            XCTAssertEqual(args[index + 1], choice.argument)
            engine.stop()
        }
        let suite = "RecoveryTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = ChatSettings(defaults: defaults); settings.answerFormat = .plain
        let store = try HistoryStore(url: root.appending(path: "index.sqlite"))
        let saved = HistoryChat(title: "Saved", sessionPath: root.appending(path: "sessions/saved.jsonl").path, provider: "openai-codex", modelID: "gpt-5.6-luna")
        try store.save(saved, messageTexts: [])
        let chat = ChatViewModel(engine: engine, store: store, defaults: defaults)
        defer { chat.close() }
        await chat.start(); await chat.openChat(saved)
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
        chat.draft = "Retained draft"
        let began = await chat.beginPopOutTransfer()
        XCTAssertTrue(began); XCTAssertFalse(chat.canEditInput)
        chat.finishPopOutTransfer(to: nil)
        XCTAssertEqual(chat.draft, "Retained draft"); XCTAssertTrue(chat.canEditInput)
    }
}
