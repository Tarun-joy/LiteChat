import Foundation

public enum TreeAnswerSection: Equatable, Sendable {
    case markdown(String)
    case tree(TreeAnswer)
}

public struct TreeAnswer: Equatable, Sendable {
    public struct Code: Equatable, Sendable {
        public let language: String?
        public let text: String
        /// Only the fence's terminal line break is excluded from display, not from Copy.
        public var displayLines: [String] {
            var lines = text.components(separatedBy: "\n")
            if lines.count > 1 && lines.last == "" { lines.removeLast() }
            return lines
        }
    }

    public struct Row: Equatable, Sendable {
        public let depth: Int
        public let label: String
        public let isLast: Bool
        public fileprivate(set) var code: [Code] = []
    }

    public let original: String
    public let root: String?
    public let rows: [Row]
    public var visibleRoot: String? { root == "Answer" ? nil : root }

    /// A lone leaf beneath the hidden Answer root needs no tree presentation.
    /// Keep the parsed rows and original text intact for copying.
    public var plainMarkdown: String? {
        guard root == "Answer", rows.count == 1, rows[0].code.isEmpty else { return nil }
        return rows[0].label
    }

    public func isHeading(at index: Int) -> Bool {
        index + 1 < rows.count && rows[index + 1].depth > rows[index].depth
    }
}

public enum TreeAnswerParser {
    // Port of ui-tree-response-style/index.ts tryMatchTreeLine: three-column indent units,
    // optionally preceded by the terminal's one-column display padding.
    private struct Match {
        let row: TreeAnswer.Row
        let prefix: String
    }
    private static let units = ["│  ", "┃  ", "   "]
    private static let connectors = ["├─ ", "└─ ", "╰─ "]
    private static func match(_ line: String) -> Match? {
        for pad in line.hasPrefix(" ") ? [1, 0] : [0] {
            var rest = line.dropFirst(pad), depth = 0
            while let unit = units.first(where: { rest.hasPrefix($0) }) {
                rest = rest.dropFirst(unit.count); depth += 1
            }
            guard let connector = connectors.first(where: { rest.hasPrefix($0) }) else { continue }
            let label = rest.dropFirst(connector.count).trimmingCharacters(in: .whitespaces)
            guard !label.isEmpty else { continue }
            let last = connector != "├─ "
            return Match(row: .init(depth: depth, label: label, isLast: last),
                         prefix: String(line.prefix(pad + depth * 3)) + (last ? "   " : "│  "))
        }
        return nil
    }

    private struct Line {
        let raw: String
        var text: String { raw.last?.isNewline == true ? String(raw.dropLast()) : raw }
        var newline: String { raw.last?.isNewline == true ? String(raw.suffix(1)) : "" }
    }
    private struct Fence {
        let marker: Character
        let count: Int
        let language: String?
        init?(_ line: String) {
            let trimmed = line.drop(while: { $0 == " " })
            guard line.count - trimmed.count <= 3, let marker = trimmed.first, marker == "`" || marker == "~" else { return nil }
            let count = trimmed.prefix(while: { $0 == marker }).count
            guard count >= 3 else { return nil }
            let info = trimmed.dropFirst(count).trimmingCharacters(in: .whitespaces)
            guard marker != "`" || !info.contains("`") else { return nil }
            self.marker = marker; self.count = count; self.language = info.isEmpty ? nil : info
        }
        func closes(_ line: String) -> Bool {
            guard let other = Fence(line) else { return false }
            return other.marker == marker && other.count >= count && other.language == nil
        }
    }

    private static func sourceLines(_ source: String) -> [Line] {
        var lines: [Line] = [], start = source.startIndex
        for index in source.indices where source[index].isNewline {
            let end = source.index(after: index)
            lines.append(Line(raw: String(source[start..<end]))); start = end
        }
        if start < source.endIndex { lines.append(Line(raw: String(source[start...]))) }
        return lines
    }

    /// Tree sections are contiguous connector rows, with an optional immediately preceding
    /// standalone root line. Blank lines separate prose paragraphs from the tree.
    public static func split(_ source: String) -> [TreeAnswerSection] {
        let lines = sourceLines(source)
        var sections: [TreeAnswerSection] = [], prose = "", index = 0
        var outerFence: Fence?
        func flushProse() {
            if !prose.isEmpty { sections.append(.markdown(prose)); prose = "" }
        }
        while index < lines.count {
            let line = lines[index]
            if let fence = outerFence {
                prose += line.raw; index += 1
                if fence.closes(line.text) { outerFence = nil }
                continue
            }
            if let fence = Fence(line.text) {
                outerFence = fence; prose += line.raw; index += 1; continue
            }
            // Four-space or tab indentation starts Markdown code outside an established tree.
            if line.text.hasPrefix("    ") || line.text.hasPrefix("\t") {
                prose += line.raw; index += 1; continue
            }
            // A root is either Answer or a one-line paragraph immediately before a branch.
            let possibleRoot = line.text.trimmingCharacters(in: .whitespaces)
            let standalone = index == 0 || lines[index - 1].text.trimmingCharacters(in: .whitespaces).isEmpty
            let titleLike = standalone && possibleRoot.count <= 80 && !possibleRoot.hasPrefix("#") &&
                !(possibleRoot.last.map { ".!?;".contains($0) } ?? false)
            let root = !possibleRoot.isEmpty && match(line.text) == nil &&
                (possibleRoot == "Answer" || titleLike) && index + 1 < lines.count && match(lines[index + 1].text)?.row.depth == 0
            guard root || match(line.text) != nil else {
                prose += line.raw; index += 1; continue
            }
            flushProse()
            let start = index
            if root { index += 1 }
            var rows: [TreeAnswer.Row] = []
            while index < lines.count, let branch = match(lines[index].text) {
                rows.append(branch.row); index += 1
                // The nested fence carries the previous row's continuation prefix. Also
                // accept heavy verticals and whitespace-only continuation at closed branches.
                while index < lines.count {
                    let next = skipSpacers(lines, from: index)
                    guard next < lines.count, let prefix = fencePrefix(lines[next].text, after: branch),
                          let fence = Fence(String(lines[next].text.dropFirst(prefix.count))) else { break }
                    index = next + 1
                    var code = ""
                    while index < lines.count {
                        let current = lines[index]
                        guard let stripped = stripPrefix(current.text, matching: prefix) else { break }
                        index += 1
                        if fence.closes(stripped) { break }
                        code += stripped + (current.newline.isEmpty ? "" : "\n")
                    }
                    rows[rows.count - 1].code.append(.init(language: fence.language, text: code))
                }
                let next = skipSpacers(lines, from: index)
                // Preserve a separator before prose but absorb visual spacer lines
                // inside a tree; fixed row rhythm is a display concern.
                if next < lines.count, let following = match(lines[next].text),
                   next == index || following.row.depth > 0 || !branch.row.isLast ||
                    rows.last(where: { $0.depth == following.row.depth })?.isLast == false { index = next }
            }
            sections.append(.tree(.init(original: lines[start..<index].map(\.raw).joined(), root: root ? possibleRoot : nil, rows: rows)))
        }
        flushProse()
        return sections
    }

    private static func skipSpacers(_ lines: [Line], from index: Int) -> Int {
        var next = index
        while next < lines.count, lines[next].text.allSatisfy({ $0 == " " || $0 == "│" || $0 == "┃" || $0 == "\t" }) { next += 1 }
        return next
    }

    private static func fencePrefix(_ line: String, after branch: Match) -> String? {
        let count = branch.prefix.count
        guard line.count >= count else { return nil }
        let prefix = String(line.prefix(count))
        guard prefix.allSatisfy({ $0 == " " || $0 == "│" || $0 == "┃" }),
              Fence(String(line.dropFirst(count))) != nil else { return nil }
        return prefix
    }
    private static func stripPrefix(_ line: String, matching prefix: String) -> String? {
        if line.isEmpty { return "" }
        guard line.count >= prefix.count else { return nil }
        let actual = line.prefix(prefix.count)
        guard actual.allSatisfy({ $0 == " " || $0 == "│" || $0 == "┃" }) else { return nil }
        return String(line.dropFirst(prefix.count))
    }
}
