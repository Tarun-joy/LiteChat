import Foundation

/// Layout in points, shared by the tree rows, nested blocks and connector canvas.
public struct TreeGeometry: Equatable, Sendable {
    public static let rowHeight: CGFloat = 18
    public static let indent: CGFloat = 24
    public static let firstTrunk: CGFloat = 3
    public static let firstLabel: CGFloat = 23
    public static let blockGap: CGFloat = 6
    public static let codeChrome: CGFloat = 48 // 14 pt padding twice, 14 pt header, 6 pt spacing

    public struct Row: Equatable, Sendable {
        public let top: CGFloat
        public let codeTops: [CGFloat]
        public var middle: CGFloat { top + TreeGeometry.rowHeight / 2 }
    }
    public struct Segment: Equatable, Sendable {
        public let from: CGPoint
        public let to: CGPoint
    }
    public let rows: [Row]
    public let segments: [Segment]
    public let height: CGFloat

    public static func trunkX(depth: Int) -> CGFloat { firstTrunk + CGFloat(depth) * indent }
    public static func labelX(depth: Int) -> CGFloat { firstLabel + CGFloat(depth) * indent }
    public static func codeHeight(_ code: TreeAnswer.Code) -> CGFloat { codeChrome + CGFloat(code.displayLines.count) * rowHeight }

    public init(tree: TreeAnswer) {
        let visibleRoot = tree.visibleRoot != nil
        var y = visibleRoot ? Self.rowHeight : 0
        var positions: [Row] = []
        for row in tree.rows {
            let top = y
            y += Self.rowHeight
            var codeTops: [CGFloat] = []
            for code in row.code {
                y += Self.blockGap
                codeTops.append(y)
                y += Self.codeHeight(code) + Self.blockGap
            }
            positions.append(Row(top: top, codeTops: codeTops))
        }
        rows = positions; height = y

        // A sibling group owns one uninterrupted vertical segment. A closed group is
        // flushed at its last child, even when that child's descendants have more rows.
        struct Group { var start: CGFloat; var end: CGFloat }
        var groups: [Int: Group] = [:], parents: [Int: Int] = [:]
        var lines: [Segment] = []
        func close(_ depth: Int) {
            guard let group = groups.removeValue(forKey: depth), group.end > group.start else { return }
            let x = Self.trunkX(depth: depth)
            lines.append(.init(from: CGPoint(x: x, y: group.start), to: CGPoint(x: x, y: group.end)))
        }
        for (i, row) in tree.rows.enumerated() {
            let position = positions[i]
            for deeper in groups.keys.sorted() where deeper > row.depth { close(deeper) }
            let x = Self.trunkX(depth: row.depth)
            if groups[row.depth] == nil {
                let start: CGFloat
                if row.depth == 0 { start = visibleRoot ? Self.rowHeight : position.middle }
                else if let parent = parents[row.depth - 1] { start = positions[parent].top + Self.rowHeight }
                else { start = position.middle }
                groups[row.depth] = Group(start: start, end: position.middle)
            } else { groups[row.depth]?.end = position.middle }
            lines.append(.init(from: CGPoint(x: x, y: position.middle), to: CGPoint(x: x + 12, y: position.middle)))
            if row.isLast { close(row.depth) }
            for deeper in parents.keys.sorted() where deeper >= row.depth { parents.removeValue(forKey: deeper) }
            parents[row.depth] = i
        }
        for depth in groups.keys.sorted() { close(depth) }
        segments = lines
    }
}
