import Foundation

/// Callers supply only diagnostic metadata, never RPC payloads or provider errors.
struct DiagnosticLog {
    let url: URL?

    func write(_ message: String) {
        guard let url else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: url.path) {
                FileManager.default.createFile(atPath: url.path, contents: nil)
            }
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data("\(Date().ISO8601Format()) \(message)\n".utf8))
        } catch {
            // Logging is best-effort, and must not prevent a chat from opening.
        }
    }
}
