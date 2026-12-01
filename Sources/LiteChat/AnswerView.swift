import AppKit
import SwiftUI
import MarkdownUI
import LiteChatCore

struct AnswerView: View {
    let answer: String
    @Environment(\.chatColours) private var colours

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(TreeAnswerParser.split(answer).enumerated()), id: \.offset) { _, section in
                switch section {
                case .markdown(let text):
                    if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Markdown(text).markdownTheme(theme).textSelection(.enabled)
                    }
                case .tree(let tree):
                    if let text = tree.plainMarkdown {
                        Markdown(text).markdownTheme(theme).textSelection(.enabled)
                    } else {
                        TreeAnswerView(tree: tree)
                    }
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var theme: Theme {
        Theme.gitHub
            .text {
                FontSize(14)
                FontWeight(.regular)
                ForegroundColor(colours.text)
                BackgroundColor(nil)
            }
            .code {
                FontSize(13)
                FontFamilyVariant(.monospaced)
                BackgroundColor(colours.surface)
            }
            .link { ForegroundColor(.blue); UnderlineStyle(.single) }
            .heading1 { heading($0.label, size: 22) }
            .heading2 { heading($0.label, size: 20) }
            .heading3 { heading($0.label, size: 17) }
            .paragraph { configuration in
                configuration.label.relativeLineSpacing(.em(0.15)).markdownMargin(top: 0, bottom: 14)
            }
            .listItem { configuration in
                configuration.label.markdownMargin(top: 8)
            }
            .codeBlock { configuration in
                CodeBlockView(language: configuration.language, text: configuration.content)
                    .markdownMargin(top: 0, bottom: 12)
            }
            .table { configuration in
                ScrollView(.horizontal) {
                    configuration.label.markdownTableBorderStyle(.init(color: colours.border))
                        .markdownTableBackgroundStyle(.alternatingRows(colours.window, colours.surface))
                }.markdownMargin(top: 0, bottom: 12)
            }
    }

    private func heading(_ label: some View, size: CGFloat) -> some View {
        label.markdownTextStyle { FontSize(size); FontWeight(.semibold) }
            .markdownMargin(top: 12, bottom: 12)
    }
}

struct CodeBlockView: View {
    let language: String?
    let text: String
    @Environment(\.chatColours) private var colours
    @Environment(\.treeAnswerStyle) private var treeStyle
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(language.map { $0 == "sh" || $0 == "bash" ? "Shell" : $0 } ?? "Code")
                    .fontWeight(.medium)
                Spacer()
                CopyButton(text: text)
            }.font(.system(size: 12)).foregroundStyle(colours.secondary)
            ScrollView(.horizontal) {
                Text(visualCodeText(text, enabled: treeStyle.colourEnabled && VisualCodeColours.isVisual(text, language: language), preset: treeStyle.preset, textColour: colours.text))
                    .font(.system(size: 13, design: .monospaced))
                    .textSelection(.enabled).fixedSize(horizontal: true, vertical: false)
            }.defaultScrollAnchor(.leading)
        }
        .padding(14).chatCard(radius: 8, fill: colours.surface, border: colours.border)
    }
}

func copyToPasteboard(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

struct CopyButton: View {
    let text: String
    @Environment(\.chatColours) private var colours
    var body: some View {
        CopyFeedbackButton(title: "Copy", systemImage: "doc.on.doc") { copyToPasteboard(text) }
            .buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(colours.secondary)
    }
}

struct HeaderCopyLink: View {
    let action: () -> Void
    var body: some View {
        CopyFeedbackButton(title: "Copy Link", systemImage: "link", action: action)
            .labelStyle(.iconOnly).buttonStyle(.plain).help("Copy Link")
    }
}

struct CopyFeedbackButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void
    @State private var copied = false
    @State private var reset: Task<Void, Never>?

    var body: some View {
        Button {
            action()
            reset?.cancel()
            copied = true
            reset = Task {
                do { try await Task.sleep(for: .milliseconds(1500)) } catch { return }
                copied = false
            }
        } label: {
            Label(copied ? "Copied" : title, systemImage: copied ? "checkmark" : systemImage)
        }
        .onDisappear { reset?.cancel(); copied = false }
    }
}
