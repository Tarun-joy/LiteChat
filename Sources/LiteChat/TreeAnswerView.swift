import AppKit
import SwiftUI
import LiteChatCore

struct TreeAnswerStyle {
    var colourEnabled = true
    var preset: TreeColourPreset = .semantic
}

extension EnvironmentValues {
    @Entry var treeAnswerStyle = TreeAnswerStyle()
}

struct TreeAnswerView: View {
    let tree: TreeAnswer
    @Environment(\.chatColours) private var colours
    @Environment(\.treeAnswerStyle) private var style

    var body: some View {
        let geometry = TreeGeometry(tree: tree)
        GeometryReader { proxy in
            let width = max(proxy.size.width, intrinsicWidth)
            ScrollView(.horizontal) {
                ZStack(alignment: .topLeading) {
                    Canvas { context, _ in
                        var path = Path()
                        for segment in geometry.segments {
                            path.move(to: segment.from)
                            path.addLine(to: segment.to)
                        }
                        context.stroke(path, with: .color(colours.secondary), style: StrokeStyle(lineWidth: 1, lineCap: .square))
                    }.accessibilityHidden(true).allowsHitTesting(false)
                    VStack(alignment: .leading, spacing: 0) {
                        if let root = tree.visibleRoot {
                            label(root, kind: .root)
                        }
                        let kinds = TreeColourRules.headingKinds(in: tree)
                        ForEach(tree.rows.indices, id: \.self) { index in
                            let row = tree.rows[index]
                            label(row.label, kind: kinds[index]).padding(.leading, TreeGeometry.labelX(depth: row.depth))
                            ForEach(row.code.indices, id: \.self) { block in
                                NestedTreeCodeView(code: row.code[block])
                                    .padding(.leading, TreeGeometry.labelX(depth: row.depth))
                                    .padding(.vertical, TreeGeometry.blockGap)
                            }
                        }
                    }.frame(width: width, alignment: .leading)
                }.frame(width: width, height: geometry.height, alignment: .topLeading)
            }.scrollIndicators(.hidden)
        }.frame(height: geometry.height)
            .overlay(alignment: .topTrailing) {
                CopyButton(text: tree.original)
                    .padding(.leading, 8).frame(height: TreeGeometry.rowHeight)
                    .background(colours.surface)
            }
            .padding(12)
            .chatCard(radius: 8, fill: colours.surface, border: colours.border)
    }

    private var intrinsicWidth: CGFloat {
        let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        func width(_ text: String) -> CGFloat { ceil((text as NSString).size(withAttributes: [.font: font]).width) }
        var result: CGFloat = 0
        if let root = tree.visibleRoot { result = width(root) + 64 }
        for (index, row) in tree.rows.enumerated() {
            let leading = TreeGeometry.labelX(depth: row.depth)
            result = max(result, leading + width(row.label) + (index == 0 && tree.visibleRoot == nil ? 64 : 4))
            for block in row.code {
                let codeWidth = block.displayLines.map(width).max() ?? 0
                result = max(result, leading + max(140, codeWidth + 28))
            }
        }
        return result
    }

    private func label(_ text: String, kind: TreeLabelKind?) -> some View {
        Text(inline(text, kind: kind))
            .font(.system(size: 13, weight: .regular, design: .monospaced))
            .fixedSize(horizontal: true, vertical: false)
            .frame(height: TreeGeometry.rowHeight, alignment: .center)
            .textSelection(.enabled)
    }

    private func inline(_ text: String, kind: TreeLabelKind?) -> AttributedString {
        var value = (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
        if style.colourEnabled, let kind {
            value.foregroundColor = ChatColours.rgb(TreeColourRules.rgb(kind, preset: style.preset))
        } else { value.foregroundColor = colours.text }
        let runs = Array(value.runs)
        for run in runs {
            if run.link != nil {
                value[run.range].foregroundColor = linkColour
                value[run.range].underlineStyle = .single
            } else if run.inlinePresentationIntent?.contains(.code) == true {
                value[run.range].foregroundColor = ChatColours.rgb(colours.dark ? 0xE8B676 : 0x925516)
            }
        }
        // Plain URLs in a tree are not always Markdown links.
        let plain = String(value.characters)
        for match in plain.matches(of: /https?:\/\/[^\s<>]+/) {
            let urlText = String(match.output).trimmingCharacters(in: CharacterSet(charactersIn: ".,;!?)]"))
            guard let url = URL(string: urlText), let range = value.range(of: urlText) else { continue }
            if value[range].link == nil {
                value[range].link = url; value[range].foregroundColor = linkColour; value[range].underlineStyle = .single
            }
        }
        return value
    }

    private var linkColour: Color { ChatColours.rgb(colours.dark ? 0x60A5FA : 0x2563B5) }
}

private struct NestedTreeCodeView: View {
    let code: TreeAnswer.Code
    @Environment(\.treeAnswerStyle) private var style
    @Environment(\.chatColours) private var colours

    var body: some View {
        let visual = style.colourEnabled && VisualCodeColours.isVisual(code.text, language: code.language)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(code.language ?? "Code").fontWeight(.medium)
                Spacer()
                CopyButton(text: code.text)
            }.font(.system(size: 12)).foregroundStyle(colours.secondary).frame(height: 14)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(code.displayLines.enumerated()), id: \.offset) { _, line in
                    Text(visualCodeText(line, enabled: visual, preset: style.preset, textColour: colours.text))
                        .font(.system(size: 13, weight: .regular, design: .monospaced))
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(height: TreeGeometry.rowHeight)
                        .textSelection(.enabled)
                }
            }
        }.padding(14).frame(height: TreeGeometry.codeHeight(code), alignment: .topLeading)
            .chatCard(radius: 8, fill: colours.window, border: colours.border)
    }

}

func visualCodeText(_ text: String, enabled: Bool, preset: TreeColourPreset, textColour: Color) -> AttributedString {
    var result = AttributedString(text)
    result.foregroundColor = textColour
    guard enabled else { return result }
    for marker in VisualCodeColours.markers(in: text) {
        if let range = Range(marker.range, in: result) {
            result[range].foregroundColor = ChatColours.rgb(TreeColourRules.rgb(marker.kind, preset: preset))
        }
    }
    return result
}
