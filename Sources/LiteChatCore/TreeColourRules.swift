import Foundation

// Port of LABEL_KEYWORDS, FALLBACK_CONTEXTS, classifyLabel and PRESETS from
// ~/.pi/agent/extensions/ui-tree-response-style/index.ts.
public enum TreeLabelKind: Int, CaseIterable, Sendable {
    case root, success, action, validation, file, commit, next, warning, error, info, detail
}

public enum TreeColourRules {
    private static let keywords: [(TreeLabelKind, [String])] = [
        (.error, ["abort", "aborted", "blocked", "blocker", "broken", "bug", "crash", "crashed", "denied", "error", "failed", "failure", "fatal", "invalid", "missing", "regression", "rejected", "stuck", "unmet"]),
        (.warning, ["caution", "caveat", "conflict", "constraint", "excluded", "ignored", "important", "omitted", "risk", "risky", "skipped", "warning"]),
        (.next, ["afterward", "continue", "follow up", "future", "later", "next", "remaining", "reload", "restart", "resume", "revisit", "revisiting", "todo", "up next"]),
        (.validation, ["assertion", "build", "check", "ci", "compile", "confirmed", "green", "lint", "passed", "proof", "resource load", "test", "typecheck", "validated", "validation", "verification", "verified", "verify"]),
        (.commit, ["ahead", "behind", "branch", "cherry pick", "commit", "committed", "diff", "diverged", "fetch", "fetched", "git", "head", "local state", "origin", "pull", "pulled", "push", "pushed", "remote", "revert", "staged", "stash", "sync", "synced", "unpushed", "unstaged", "worktree"]),
        (.file, ["added", "artifact", "changed", "copied", "created", "deleted", "directory", "edited", "file", "frame", "frames", "generated", "loaded", "modified", "moved", "path", "persisted", "removed", "renamed", "saved", "touched", "updated", "wrote", "written"]),
        (.success, ["achieved", "complete", "completed", "done", "enabled", "fixed", "kept", "ready", "resolved", "success", "successful", "working"]),
        (.action, ["action", "actionable", "approach", "behavior", "command", "configure", "flow", "implemented", "install", "method", "option", "plan", "process", "setup", "step", "strategy", "takeaway", "workflow"]),
        (.info, ["answer", "audio", "channel", "context", "core thesis", "current", "detail", "duration", "explanation", "impact", "info", "key point", "ledger", "local", "main point", "moment", "note", "overview", "recommendation", "recommended", "remote advanced", "result", "short version", "state", "summary", "thesis", "timeline", "video", "visual", "timestamp", "transcript", "unique"])
    ]
    private static let fallback: [TreeLabelKind] = [.info, .action, .file, .validation, .commit]

    public static func classify(_ label: String, depth: Int, headingOrdinal: Int) -> TreeLabelKind {
        let normalized = label.replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
            .lowercased().replacingOccurrences(of: "[^\\p{L}\\p{N}]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        let padded = " \(normalized) "
        for (kind, words) in keywords {
            for word in words {
                var variants = [word]
                if !word.contains(" ") {
                    variants.append(word + "s")
                    if word.hasSuffix("y") { variants.append(String(word.dropLast()) + "ies") }
                    if ["s", "x", "z", "ch", "sh"].contains(where: word.hasSuffix) { variants.append(word + "es") }
                }
                if variants.contains(where: { padded.contains(" \($0) ") }) { return kind }
            }
        }
        return depth > 0 ? .detail : fallback[max(0, headingOrdinal) % fallback.count]
    }

    public static func headingKinds(in tree: TreeAnswer) -> [TreeLabelKind?] {
        var ordinal = 0
        return tree.rows.indices.map { index in
            guard tree.isHeading(at: index) else { return nil }
            let row = tree.rows[index]
            defer { ordinal += 1 }
            return classify(row.label, depth: row.depth, headingOrdinal: ordinal)
        }
    }

    public static func resolve(_ preset: TreeColourPreset, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> TreeColourPreset {
        guard preset == .sameAsPi else { return preset }
        struct Config: Decodable { let preset: String }
        let url = home.appending(path: ".pi/agent/state/ui-tree-response-style/config.json")
        guard let data = try? Data(contentsOf: url), let value = try? JSONDecoder().decode(Config.self, from: data),
              let result = TreeColourPreset.allCases.first(where: { $0 != .sameAsPi && $0.rawValue.lowercased() == value.preset }) else { return .semantic }
        return result
    }

    /// Palette entries are in TreeLabelKind declaration order, with exact Pi RGB values.
    public static func rgb(_ kind: TreeLabelKind, preset: TreeColourPreset) -> UInt32 {
        let palette: [UInt32] = switch preset {
        case .sameAsPi, .semantic: [0x38BDF8, 0x22C55E, 0xA855F7, 0x14B8A6, 0x60A5FA, 0xEC4899, 0xFB923C, 0xF59E0B, 0xF87171, 0x818CF8, 0x94A3B8]
        case .vivid: [0x00FFFF, 0x00FF87, 0xBE50FF, 0x00DCFF, 0x50A0FF, 0xFF50C8, 0xFFAA00, 0xFFD700, 0xFF5555, 0x8C8CFF, 0xB4C8DC]
        case .soft: [0x7DD3FC, 0x86EFAC, 0xD8B4FE, 0x99F6E4, 0x93C5FD, 0xF9A8D4, 0xFDBA74, 0xFCD34D, 0xFCA5A5, 0xC7D2FE, 0xCBD5E1]
        case .accessible: [0x56B4E9, 0x009E73, 0xCC79A7, 0x0072B2, 0x56B4E9, 0xD55E00, 0xE69F00, 0xF0E442, 0xD55E00, 0x0072B2, 0xBBBBBB]
        case .mono: Array(repeating: 0xE2E8F0, count: TreeLabelKind.allCases.count)
        }
        return palette[kind.rawValue]
    }
}

// Port of visual diagram detection and semantic marker roles from visual-code.ts,
// with the role-to-label-kind mapping from ui-tree-response-style/index.ts.
public enum VisualCodeColours {
    public struct Marker: Equatable, Sendable {
        public let range: Range<String.Index>
        public let kind: TreeLabelKind
    }
    private static let aliases: [String: TreeLabelKind] = [
        "I": .file, "IN": .file, "INPUT": .file, "REQUEST": .file, "SOURCE": .file,
        "P": .action, "PROCESS": .action, "STEP": .action, "ACTION": .action, "TRANSFORM": .action,
        "M": .commit, "MODEL": .commit,
        "S": .validation, "STORE": .validation, "STORAGE": .validation, "DB": .validation, "STATE": .validation, "CACHE": .validation,
        "O": .success, "OUT": .success, "OUTPUT": .success, "RESULT": .success, "RESPONSE": .success,
        "!": .error, "RISK": .error, "WARN": .error, "WARNING": .error, "GAP": .error, "ERROR": .error
    ]
    private static var pattern: Regex<(Substring, Substring)> { /\[([A-Za-z!][A-Za-z0-9_-]{0,15})\]/ }
    private static var structure: Regex<Substring> { /[┌┐└┘├┤┬┴┼─│┃╭╮╰╯━┏┓┗┛┣┫┳┻╋→←↑↓↔↕▶◀▲▼]/ }

    public static func isVisual(_ text: String, language: String?) -> Bool {
        guard let lang = language?.split(whereSeparator: \.isWhitespace).first?.lowercased(),
              ["txt", "text", "ascii", "markdown", "md", "mermaid", "rendered"].contains(lang) else { return false }
        let names = text.matches(of: pattern).map { $0.1.uppercased() }
        let known = names.contains { aliases[$0] != nil }
        let structured = text.split(whereSeparator: \.isNewline).filter { $0.contains(structure) }.count
        if lang == "rendered" { return text.contains(/[┌┐╭╮┏┓]/) && text.contains(/[└┘╰╯┗┛]/) && structured >= 2 && known }
        let header = text.range(of: "\\b(?:CHAT[- ]SAFE\\s+)?VISUAL\\s+CODE\\b", options: [.regularExpression, .caseInsensitive]) != nil
        return header || (structured >= 2 && (known || Set(names).count >= 2)) || (lang == "mermaid" && known && structured > 0)
    }

    public static func markers(in line: String) -> [Marker] {
        line.matches(of: pattern).map { match in
            let name = match.1.uppercased()
            let kind: TreeLabelKind
            if let known = aliases[name] { kind = known }
            else {
                let hash = name.unicodeScalars.reduce(UInt32(2166136261)) { ($0 ^ $1.value) &* 16777619 }
                kind = [TreeLabelKind.file, .action, .commit, .validation, .success][Int(hash % 5)]
            }
            return Marker(range: match.range, kind: kind)
        }
    }
}
