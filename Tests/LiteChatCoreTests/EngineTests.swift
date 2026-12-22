import Foundation
import XCTest
import AppKit
@testable import LiteChatCore

final class EngineTests: XCTestCase {
    func testFramingSplitsOnlyLFAndPreservesSplitUTF8() throws {
        let first = Data("{\"text\":\"a\u{2028}b\u{2029}c雪\"}\r\n".utf8)
        let second = Data("{\"type\":\"event\"}\n".utf8)
        var framer = JSONLFramer()
        var records: [Data] = []
        for byte in first { records += framer.append(Data([byte])) }
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(try JSONDecoder().decode(JSONValue.self, from: records[0])["text"], .string("a\u{2028}b\u{2029}c雪"))
        XCTAssertEqual(framer.append(second + second + Data("partial".utf8)), [Data(second.dropLast()), Data(second.dropLast())])
        XCTAssertEqual(framer.append(Data("\n".utf8)), [Data("partial".utf8)])
    }

    func testResponseMatchingOutOfOrderAndEventsDoNotConsumeCommands() {
        var matcher = ResponseMatcher<Int>()
        matcher.insert(1, id: "first")
        matcher.insert(2, id: "second")
        XCTAssertNil(matcher.match(.object(["type": .string("event"), "id": .string("first")])))
        XCTAssertNil(matcher.match(.object(["type": .string("response")])))
        XCTAssertNil(matcher.match(.object(["type": .string("response"), "id": .string("unknown")])))
        let second = JSONValue.object(["type": .string("response"), "id": .string("second")])
        XCTAssertEqual(matcher.match(second), 2)
        XCTAssertNil(matcher.match(second))
        XCTAssertEqual(matcher.match(.object(["type": .string("response"), "id": .string("first")])), 1)
        matcher.insert(3, id: "pending")
        XCTAssertEqual(matcher.drain(), [3])
        XCTAssertTrue(matcher.drain().isEmpty)
    }

    func testPathResolutionUsesLoginAndCommonDirectories() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let login = root.appending(path: "login"), common = root.appending(path: "common")
        for directory in [login, common] { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
        func makeExecutable(_ url: URL) throws {
            try Data("#!/bin/sh\n".utf8).write(to: url)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
        let pi = common.appending(path: "pi"), node = login.appending(path: "node")
        try makeExecutable(pi)
        XCTAssertThrowsError(try ExecutableResolver.resolve(loginPath: login.path, inheritedPath: "", common: [common.path])) { error in
            guard case EngineError.missingNode = error else { return XCTFail("Expected missing Node") }
        }
        try makeExecutable(node)
        let resolved = try ExecutableResolver.resolve(loginPath: login.path, inheritedPath: login.path, common: [common.path])
        XCTAssertEqual(resolved.pi.path, pi.path)
        XCTAssertEqual(resolved.node.path, node.path)
        XCTAssertEqual(resolved.path, "\(login.path):\(common.path)")
        let finder = try ExecutableResolver.resolve(loginPath: login.path, inheritedPath: common.path)
        XCTAssertEqual(finder.pi, pi)
        XCTAssertEqual(finder.node, node)
        let localBin = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".local/bin").path
        XCTAssertTrue(finder.path.components(separatedBy: ":").contains(localBin))
        XCTAssertThrowsError(try ExecutableResolver.resolve(loginPath: login.path, inheritedPath: "", common: [])) { error in
            guard case EngineError.missingPi = error else { return XCTFail("Expected missing Pi") }
        }
    }

    @MainActor func testLiveChat() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LITECHAT_LIVE"] == "1", "Set LITECHAT_LIVE=1 to run against Pi")
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let suite = "LiteChatTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        ChatSettings(defaults: defaults).answerFormat = .plain
        let store = try HistoryStore(url: root.appending(path: "index.sqlite"))
        let session = WindowSession(configuration: .init(sessionDirectory: root.appending(path: "sessions")), store: store, defaults: defaults)
        let client = session.engine
        let chat = session.chat
        defer { chat.close(); defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: root) }
        await chat.start()
        XCTAssertGreaterThan(chat.models.count, 0)
        XCTAssertEqual(client.state, .ready(modelCount: client.models.count))
        let luna = try XCTUnwrap(chat.models.first { $0.id == "openai-codex/gpt-5.6-luna" })
        await chat.selectModel(luna)
        await chat.selectThinking("off")
        chat.draft = "Reply with the numbers one through ten in words."
        await chat.send()
        var sawStream = false
        try await waitUntil {
            if chat.isRunning && !chat.streamingText.isEmpty { sawStream = true }
            return !chat.isRunning
        }
        XCTAssertTrue(sawStream, "Expected streamed text before settlement")
        XCTAssertTrue(chat.messages.contains { $0.role == .assistant && !$0.text.isEmpty })
        XCTAssertFalse(chat.messages.contains { $0.role == .error })

        let alternate = try XCTUnwrap(chat.models.first { $0.provider == luna.provider && $0.id != luna.id })
        await chat.selectModel(alternate)
        XCTAssertEqual(chat.selectedModel?.id, alternate.id)
        XCTAssertEqual(ChatSettings(defaults: defaults).defaultModelID, luna.id)
        await chat.selectModel(luna)
        XCTAssertTrue(chat.thinkingLevels.contains("low"))
        await chat.selectThinking("low")
        XCTAssertEqual(chat.thinkingLevel, "low")
        await chat.selectThinking("off")
        chat.draft = "Reply with ten animal names."
        await chat.send()
        XCTAssertTrue(chat.isRunning)
        await chat.stop()
        try await waitUntil { !chat.isRunning }
        let state = try await client.command("get_state")
        XCTAssertEqual(state?["isStreaming"], .bool(false))
        XCTAssertFalse(chat.messages.contains { $0.role == .error })
        await chat.newChat()
        try await send("Remember the word apple. Reply OK.", chat)
        try await send("Remember the second word river. Reply OK.", chat)
        let first = try XCTUnwrap(chat.currentChat)
        await chat.newChat()
        try await send("Remember the word banana. Reply OK.", chat)
        let second = try XCTUnwrap(chat.currentChat)
        XCTAssertNotEqual(first.id, second.id)
        await chat.openChat(first)
        try await send("What was my first word? One word only.", chat)
        XCTAssertTrue(lastAnswer(chat).contains("apple"))
        await chat.openChat(second)
        try await send("What word did I ask you to remember? One word only.", chat)
        XCTAssertTrue(lastAnswer(chat).contains("banana"))
        await chat.openChat(first)
        let replace = try XCTUnwrap(chat.messages.first { $0.role == .user && $0.text.contains("river") })
        await chat.editAndResend(replace, text: "My second word is stone. Reply with the first word from my previous message followed by the second word, stone. Both words only.")
        try await waitUntil { !chat.isRunning }
        XCTAssertTrue(chat.messages.filter { $0.role == .user }.first?.text.contains("apple") == true)
        XCTAssertEqual(chat.messages.filter { $0.role == .user }.count, 2)
        XCTAssertTrue(lastAnswer(chat).contains("apple"))
        XCTAssertTrue(lastAnswer(chat).contains("stone"))
        XCTAssertFalse(lastAnswer(chat).contains("river"))
        XCTAssertEqual(chat.currentChat?.id, first.id)
        XCTAssertNotEqual(chat.currentChat?.sessionPath, first.sessionPath)
        XCTAssertEqual(chat.history.filter { $0.id == first.id }.count, 1)
        chat.search = "river"
        XCTAssertFalse(chat.history.contains { $0.id == first.id })
        chat.search = ""
        await chat.regenerate()
        try await waitUntil { !chat.isRunning }
        XCTAssertTrue(lastAnswer(chat).contains("stone"))
        await chat.newChat()
        XCTAssertTrue(luna.supportsImages)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 32, bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        var red = [255, 0, 0]
        for y in 0..<32 { for x in 0..<32 { bitmap.setPixel(&red, atX: x, y: y) } }
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        let imageURL = root.appending(path: "red.png")
        try png.write(to: imageURL)
        chat.attachFile(imageURL)
        XCTAssertEqual(chat.attachments.count, 1)
        try await send("What color is this image? One word.", chat)
        XCTAssertTrue(lastAnswer(chat).contains("red"))
        let textURL = root.appending(path: "sample.txt")
        try Data("The animal is a zebra.".utf8).write(to: textURL)
        chat.attachFile(textURL)
        try await send("Which animal is named in sample.txt? One word.", chat)
        XCTAssertTrue(lastAnswer(chat).contains("zebra"))
        let savedChat = try XCTUnwrap(chat.currentChat)
        let settings = ChatSettings(defaults: defaults)
        settings.systemPrompt = "Answer concisely."
        await chat.applySystemPromptIfIdle()
        XCTAssertEqual(client.systemPrompt, settings.systemPrompt)
        XCTAssertEqual(chat.currentChat?.id, savedChat.id)
        XCTAssertEqual(chat.selectedModel?.id, luna.id)
        XCTAssertTrue(chat.messages.contains { $0.role == .user && $0.text.contains("zebra") })
        try await send("What animal was in the attached text? One word.", chat)
        XCTAssertTrue(lastAnswer(chat).contains("zebra"))
        await chat.newChat()
        chat.draft = "Remember the word kumquat. Reply OK."
        await chat.send()
        XCTAssertTrue(chat.isRunning)
        chat.close()
        XCTAssertEqual(client.state, .stopped)
        await chat.start()
        let interrupted = try XCTUnwrap(chat.history.first { $0.title.contains("kumquat") })
        await chat.openChat(interrupted)
        XCTAssertTrue(chat.messages.contains { $0.role == .user && $0.text.contains("kumquat") })
        chat.draft = "Remember persimmon too. Reply OK."
        await chat.send()
        XCTAssertTrue(chat.isRunning)
        chat.close()
        await chat.start()
        chat.search = "kumquat persimmon"
        XCTAssertEqual(chat.history.map(\.id), [interrupted.id])
        await chat.openChat(try XCTUnwrap(chat.history.first))
        XCTAssertTrue(chat.messages.contains { $0.role == .user && $0.text.contains("persimmon") })
        chat.close()
        XCTAssertEqual(client.state, .stopped)
    }

    @MainActor func testLiveAnswerFormats() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LITECHAT_LIVE"] == "1", "Set LITECHAT_LIVE=1 to run against Pi")
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let suite = "LiteChatFormats.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let store = try HistoryStore(url: root.appending(path: "index.sqlite"))
        let session = WindowSession(configuration: .init(sessionDirectory: root.appending(path: "sessions")), store: store, defaults: defaults)
        defer { session.close(); defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: root) }
        let settings = ChatSettings(defaults: defaults)
        let chat = session.chat
        await session.start()
        XCTAssertEqual(settings.answerFormat, .piStyle)
        XCTAssertFalse(session.engine.appendSystemPrompt.missingPiStyle, "Live Pi style check requires APPEND_SYSTEM.md")
        XCTAssertEqual(session.engine.appendSystemPrompt, settings.appendSystemPrompt)
        let luna = try XCTUnwrap(chat.models.first { $0.id == "openai-codex/gpt-5.6-luna" })
        await chat.selectModel(luna)
        await chat.selectThinking("off")
        chat.draft = "Name two colours."
        await chat.send()
        XCTAssertTrue(chat.isRunning)
        let runningStyle = session.engine.appendSystemPrompt
        settings.answerFormat = .plain
        await chat.applySystemPromptIfIdle()
        XCTAssertEqual(session.engine.appendSystemPrompt, runningStyle, "Do not restart while answering")
        try await waitUntil { !chat.isRunning }
        XCTAssertFalse(chat.messages.contains { $0.role == .error })
        XCTAssertFalse(lastAnswer(chat).isEmpty)
        let saved = try XCTUnwrap(chat.currentChat)
        XCTAssertEqual(saved.answerFormat, .piStyle)
        await chat.applySystemPromptIfIdle()
        XCTAssertEqual(session.engine.appendSystemPrompt, runningStyle, "Changing the default must not change the saved chat")
        await chat.selectAnswerFormat(.plain)
        XCTAssertEqual(session.engine.appendSystemPrompt, .plain)
        XCTAssertEqual(chat.currentChat?.answerFormat, .plain)
        XCTAssertEqual(chat.currentChat?.id, saved.id)
        XCTAssertEqual(chat.selectedModel?.id, luna.id)
        XCTAssertEqual(chat.thinkingLevel, "off")
        try await send("Name one fruit.", chat)
        XCTAssertFalse(lastAnswer(chat).isEmpty)
        XCTAssertEqual(chat.messages.filter { $0.role == .assistant }.count, 2)
        await chat.newChat()
        XCTAssertEqual(session.engine.appendSystemPrompt, .plain)
        await chat.selectAnswerFormat(.piStyle)
        XCTAssertEqual(session.engine.appendSystemPrompt, runningStyle)
        try await send("Name one vegetable.", chat)
        let styled = try XCTUnwrap(chat.currentChat)
        XCTAssertEqual(styled.answerFormat, .piStyle)
        await chat.openChat(saved)
        XCTAssertEqual(session.engine.appendSystemPrompt, .plain)
        XCTAssertEqual(chat.currentChat?.id, saved.id)
        await chat.openChat(styled)
        XCTAssertEqual(session.engine.appendSystemPrompt, runningStyle)
        XCTAssertEqual(chat.currentChat?.id, styled.id)
    }

    @MainActor func testLiveToolsModes() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LITECHAT_LIVE"] == "1", "Set LITECHAT_LIVE=1")
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let suite = "LiteChatTools.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        ChatSettings(defaults: defaults).answerFormat = .plain
        let store = try HistoryStore(url: root.appending(path: "index.sqlite"))
        let configuration = EngineConfiguration(sessionDirectory: root.appending(path: "sessions"))
        let session = WindowSession(configuration: configuration, store: store, defaults: defaults)
        let chat = session.chat, engine = session.engine
        defer { session.close(); defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: root) }
        func measure(_ label: String, since start: TimeInterval) throws {
            let pid = try XCTUnwrap(engine.processIdentifier)
            let ps = Process(), pipe = Pipe()
            ps.executableURL = URL(fileURLWithPath: "/bin/ps")
            ps.arguments = ["-o", "rss=", "-p", String(pid)]
            ps.standardOutput = pipe
            try ps.run(); ps.waitUntilExit()
            let rss = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            print("Tools measurement \(label): \(ProcessInfo.processInfo.systemUptime - start)s to restored/ready, RSS \(rss) KiB")
        }
        var started = ProcessInfo.processInfo.systemUptime
        await chat.start()
        try measure("lean", since: started)
        try await send("Remember the word apple. Reply OK.", chat)
        let old = try XCTUnwrap(chat.currentChat)
        session.close()
        // Simulate a pre-workspace session in this test's own temporary store.
        let oldURL = URL(fileURLWithPath: old.sessionPath)
        var lines = try String(contentsOf: oldURL, encoding: .utf8).components(separatedBy: "\n")
        var header = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(lines[0].utf8)) as? [String: Any])
        XCTAssertEqual(header["cwd"] as? String, configuration.workspace.path)
        header["cwd"] = "/"
        lines[0] = String(decoding: try JSONSerialization.data(withJSONObject: header), as: UTF8.self)
        try lines.joined(separator: "\n").write(to: oldURL, atomically: true, encoding: .utf8)
        await chat.start(); await chat.openChat(old)
        let leanPID = engine.processIdentifier
        started = ProcessInfo.processInfo.systemUptime
        await chat.setTools(.init(enabled: true))
        try measure("read only", since: started)
        XCTAssertNotEqual(engine.processIdentifier, leanPID)
        XCTAssertTrue(chat.canChange)
        let migrated = try XCTUnwrap(chat.currentChat)
        XCTAssertEqual(migrated.id, old.id)
        XCTAssertNotEqual(migrated.sessionPath, old.sessionPath)
        XCTAssertEqual(try store.chats().count, 1)
        XCTAssertTrue(chat.messages.contains { $0.role == .user && $0.text.contains("apple") })
        let firstLine = try XCTUnwrap(String(contentsOfFile: migrated.sessionPath, encoding: .utf8).components(separatedBy: "\n").first)
        let newHeader = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(firstLine.utf8)) as? [String: Any])
        XCTAssertEqual(newHeader["cwd"] as? String, configuration.workspace.path)
        try await send("List the exact tool names available to you. If bash is available run pwd, otherwise include BASH_UNAVAILABLE. Do not use any other tools.", chat)
        let listing = lastAnswer(chat)
        print("Read only RPC tool listing: \(listing)")
        XCTAssertTrue(listing.contains("bash_unavailable"))
        for name in ["read", "grep", "find", "ls", "web_search", "fetch_content", "get_search_content", "source_check"] { XCTAssertTrue(listing.contains(name), name) }
        for name in ["functions.bash", "functions.edit", "functions.write", "codemode"] { XCTAssertFalse(listing.contains(name), name) }
        started = ProcessInfo.processInfo.systemUptime
        await chat.setTools(.init(enabled: true, permission: .readWrite))
        try measure("read & write", since: started)
        try await send("Tools mode has changed since the previous message. Use the now-available bash tool to run exactly pwd and report its output.", chat)
        let messages = try await engine.command("get_messages")
        let results = messages?["messages"]?.array?.filter { $0["role"]?.string == "toolResult" && $0["toolName"]?.string == "bash" } ?? []
        print("Read & write pwd answer: \(lastAnswer(chat)); bash tool results: \(results.count)")
        XCTAssertTrue(results.contains { result in
            result["content"]?.array?.contains { $0["text"]?.string?.contains(configuration.workspace.path) == true } == true
        }, "Expected actual bash pwd tool output")
        let writePID = engine.processIdentifier
        started = ProcessInfo.processInfo.systemUptime
        await chat.setTools(.init(enabled: false, permission: .readWrite))
        try measure("lean again", since: started)
        XCTAssertNotEqual(engine.processIdentifier, writePID)
        XCTAssertFalse(engine.tools.enabled)
        XCTAssertTrue(chat.canChange)
        XCTAssertEqual(chat.currentChat?.id, old.id)
        XCTAssertEqual(chat.currentChat?.sessionPath, migrated.sessionPath)
    }

    @MainActor private func send(_ text: String, _ chat: ChatViewModel) async throws {
        chat.draft = text
        XCTAssertTrue(chat.canSend)
        await chat.send()
        try await waitUntil { !chat.isRunning }
        XCTAssertFalse(chat.messages.contains { $0.role == .error })
    }

    @MainActor private func lastAnswer(_ chat: ChatViewModel) -> String {
        chat.messages.last(where: { $0.role == .assistant })?.text.lowercased() ?? ""
    }

    @MainActor private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(30)
        while !condition() {
            guard ContinuousClock.now < deadline else { throw EngineError.timedOut }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
}
