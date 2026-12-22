import Foundation
import Darwin

public struct EngineExecutables: Sendable {
    public let pi: URL
    public let node: URL
    public let path: String
}

public enum EngineError: LocalizedError, Sendable {
    case missingPi, missingNode, stopped, exited(Int32), launchFailed, timedOut, writeFailed, invalidResponse
    case commandFailed(String)

    public var errorDescription: String? {
        switch self {
        case .missingPi: "Pi is missing. Install it with npm install -g @earendil-works/pi-coding-agent."
        case .missingNode: "Node.js is missing. Install Node.js and make it available on your login shell PATH."
        case .stopped: "The engine stopped."
        case .exited(let status): "Pi exited unexpectedly (status \(status))."
        case .launchFailed: "Could not start Pi or prepare the session folder."
        case .timedOut: "Pi did not respond in time."
        case .writeFailed: "Could not send a command to Pi."
        case .invalidResponse: "Pi returned an invalid response."
        case .commandFailed(let message): message
        }
    }
}

public enum ExecutableResolver {
    // Finder launches don't include interactive shell paths. Keep existing Pi and Node
    // precedence, but also let Pi extensions find user-installed tools such as Claude.
    static let commonPaths = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin",
                              FileManager.default.homeDirectoryForCurrentUser.appending(path: ".local/bin").path]

    public static func resolve() async throws -> EngineExecutables {
        try await Task.detached(priority: .userInitiated) {
            let environment = ProcessInfo.processInfo.environment
            let shell = getpwuid(getuid()).map { String(cString: $0.pointee.pw_shell) } ?? "/bin/zsh"
            return try resolve(loginPath: loginPath(shell: shell), inheritedPath: environment["PATH"] ?? "")
        }.value
    }

    static func resolve(loginPath: String?, inheritedPath: String, common: [String] = commonPaths) throws -> EngineExecutables {
        var seen = Set<String>()
        let directories = ([loginPath ?? "", inheritedPath].flatMap { $0.split(separator: ":").map(String.init) } + common)
            .filter { $0.hasPrefix("/") && seen.insert($0).inserted }
        func find(_ name: String) -> URL? {
            directories.lazy.map { URL(fileURLWithPath: $0).appendingPathComponent(name) }
                .first { FileManager.default.isExecutableFile(atPath: $0.path) && (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true }
        }
        guard let pi = find("pi") else { throw EngineError.missingPi }
        guard let node = find("node") else { throw EngineError.missingNode }
        return EngineExecutables(pi: pi, node: node, path: directories.joined(separator: ":"))
    }

    /// Shell startup can print banners or hang; capture only the marked PATH, with a deadline.
    static func loginPath(shell: String, timeout: TimeInterval = 3) -> String? {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: shell)
        process.arguments = ["-l", "-c", "printf '\\nLITECHAT_PATH\\n'; /usr/bin/printenv PATH"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let handle = output.fileHandleForReading
        let fd = handle.fileDescriptor
        guard fcntl(fd, F_SETFL, O_NONBLOCK) != -1 else { return nil }
        do { try process.run() } catch { return nil }
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while ProcessInfo.processInfo.systemUptime < deadline {
            let count = read(fd, &buffer, buffer.count)
            if count > 0 {
                data.append(contentsOf: buffer.prefix(count))
                if data.count > 1_048_576 { break }
            } else if count == 0 || (!process.isRunning && count < 0) { break }
            else { Thread.sleep(forTimeInterval: 0.01) }
        }
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
            process.waitUntilExit()
            return nil
        }
        guard process.terminationStatus == 0, let text = String(data: data, encoding: .utf8),
              let marker = text.range(of: "\nLITECHAT_PATH\n", options: .backwards) else { return nil }
        return text[marker.upperBound...].split(separator: "\n").first.map(String.init)
    }
}
