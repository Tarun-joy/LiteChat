import AppKit
import SwiftUI
import LiteChatCore

struct AnswerView: View {
    let answer: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(AnswerSplitter.split(answer).enumerated()), id: \.offset) { _, block in
                switch block {
                case .prose(let text):
                    Text((try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text))
                        .textSelection(.enabled)
                case .code(let language, let text):
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(language ?? "Code").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            CopyButton(text: text, title: "Copy code")
                        }
                        ScrollView(.horizontal) {
                            Text(verbatim: text).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                        }
                    }
                    .padding(8).background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                }
            }
            CopyButton(text: answer, title: "Copy answer")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct CopyButton: View {
    let text: String
    let title: String
    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        } label: {
            Label(title, systemImage: "doc.on.doc").font(.caption)
        }
        .buttonStyle(.borderless)
    }
}
