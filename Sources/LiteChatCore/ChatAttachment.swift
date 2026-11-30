import Foundation
import UniformTypeIdentifiers

public struct ChatAttachment: Identifiable, Sendable {
    public let id = UUID()
    public let name: String
    public let text: String?
    public let image: JSONValue?
    public struct Failure: LocalizedError {
        public let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }
    public static func image(name: String, data: Data, mimeType: String) throws -> Self {
        guard data.count <= 10 * 1024 * 1024 else { throw Failure("Images must be at most 10 MB.") }
        return .init(name: name, text: nil, image: .object(["type": .string("image"), "data": .string(data.base64EncodedString()), "mimeType": .string(mimeType)]))
    }
    public static func file(_ url: URL) throws -> Self {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentTypeKey])
        guard values.isRegularFile == true, let size = values.fileSize else { throw Failure("Choose a regular file.") }
        let mime = values.contentType?.preferredMIMEType ?? ""
        if ["image/png", "image/jpeg", "image/gif", "image/webp"].contains(mime) {
            guard size <= 10 * 1024 * 1024 else { throw Failure("Images must be at most 10 MB.") }
            return try image(name: url.lastPathComponent, data: Data(contentsOf: url), mimeType: mime)
        }
        let ext = url.pathExtension.lowercased()
        guard !["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "rtf", "odt", "ods", "odp", "pages", "numbers", "key"].contains(ext), size <= 256 * 1024 else { throw Failure("Choose a UTF-8 text or code file of at most 256 KB.") }
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8), !text.unicodeScalars.contains(where: { $0.value < 32 && ![9, 10, 13].contains($0.value) }) else { throw Failure("Only UTF-8 text and supported images are accepted.") }
        return .init(name: url.lastPathComponent, text: text, image: nil)
    }
}
