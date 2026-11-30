import Foundation

public enum AnswerBlock: Equatable, Sendable {
    case prose(String)
    case code(language: String?, text: String)
}

public enum AnswerSplitter {
    /// Recognizes Markdown backtick and tilde fences, including a still-open streaming fence.
    public static func split(_ answer: String) -> [AnswerBlock] {
        var blocks: [AnswerBlock] = []
        var prose = "", code = ""
        var fence: (character: Character, count: Int, language: String?)?
        let lines = answer.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        for (index, line) in lines.enumerated() {
            let suffix = index < lines.count - 1 ? "\n" : ""
            let trimmed = line.drop(while: { $0 == " " })
            let indent = line.count - trimmed.count
            let marker = trimmed.first
            let count = trimmed.prefix(while: { $0 == marker }).count
            let tail = trimmed.dropFirst(count).trimmingCharacters(in: .whitespaces)
            if let active = fence {
                if indent <= 3, marker == active.character, count >= active.count, tail.isEmpty {
                    blocks.append(.code(language: active.language, text: code))
                    code = ""
                    fence = nil
                } else { code += line + suffix }
            } else if indent <= 3, let marker, marker == "`" || marker == "~", count >= 3,
                      marker != "`" || !tail.contains("`") {
                if !prose.isEmpty { blocks.append(.prose(prose)); prose = "" }
                fence = (marker, count, tail.isEmpty ? nil : tail)
            } else { prose += line + suffix }
        }
        if let fence { blocks.append(.code(language: fence.language, text: code)) }
        if !prose.isEmpty { blocks.append(.prose(prose)) }
        return blocks
    }
}
