import SwiftUI
import AppKit
import LiteChatCore

/// Shared conversation layout; the composer stays centered until the first message.
struct ConversationView<Composer: View>: View {
    let messages: [ChatMessage]
    let running: Bool
    let streaming: String
    let canChange: Bool
    let greeting: String
    let startupError: PresentationError?
    let starting: Bool
    let edit: (ChatMessage, String) -> Void
    let regenerate: () -> Void
    @ViewBuilder let composer: Composer
    @Environment(\.chatColours) private var colours

    var body: some View {
        VStack(spacing: 0) {
            if let startupError {
                Spacer()
                VStack(alignment: .leading, spacing: 12) {
                    LiteChatMark(size: 25)
                    Text(startupError.title).font(.system(size: 16, weight: .semibold))
                    Text(startupError.body).foregroundStyle(colours.secondary).textSelection(.enabled)
                }.frame(maxWidth: 350, alignment: .leading).padding(22)
                Spacer()
            } else if messages.isEmpty && !running {
                Spacer(minLength: 20)
                VStack(spacing: 29) {
                    HStack(spacing: 13) {
                        LiteChatMark(size: 25)
                        Text(greeting).font(.system(size: 32, weight: .regular, design: .serif))
                    }
                    composer
                    if starting { ProgressView("Starting Pi…").controlSize(.small) }
                }.frame(maxWidth: 720).padding(.horizontal, 20).offset(y: -26)
                Spacer(minLength: 20)
            } else {
                ConversationTranscript(messages: messages, running: running, streaming: streaming,
                                       canChange: canChange, edit: edit, regenerate: regenerate)
                composer.frame(maxWidth: 720).padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ConversationTranscript: View {
    let messages: [ChatMessage]
    let running: Bool
    let streaming: String
    let canChange: Bool
    let edit: (ChatMessage, String) -> Void
    let regenerate: () -> Void
    @Environment(\.chatColours) private var colours
    @State private var awayFromBottom = false
    @State private var followingLatest = true
    @State private var userScrolling = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    ForEach(messages) { message in
                        MessageRow(message: message, canChange: canChange,
                                   canRegenerate: message.id == messages.last(where: { $0.role == .assistant })?.id,
                                   edit: { edit(message, $0) }, regenerate: regenerate)
                    }
                    if running {
                        if streaming.isEmpty { ShimmerText(text: "Thinking…") }
                        else { AnswerView(answer: streaming) }
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }.frame(maxWidth: 720).padding(.horizontal, 20).padding(.top, 20)
                    .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .onScrollGeometryChange(for: ScrollGeometry.self, of: { $0 }) { old, new in
                let away = transcriptIsAwayFromBottom(new)
                awayFromBottom = away
                // Growth during streaming is not a user decision to stop following.
                // An upward offset change also catches scrollbar/accessibility scrolling without a gesture phase.
                let scrolledUp = new.contentOffset.y < old.contentOffset.y
                    && new.contentSize.height >= old.contentSize.height && new.containerSize == old.containerSize
                if userScrolling || scrolledUp || !away { followingLatest = !away }
            }
            .onScrollPhaseChange { _, phase, context in
                let wasUserScrolling = userScrolling
                userScrolling = phase == .tracking || phase == .interacting || phase == .decelerating
                if wasUserScrolling && !userScrolling {
                    followingLatest = !transcriptIsAwayFromBottom(context.geometry)
                }
            }
            .onChange(of: messages.count) { followLatest(proxy) }
            .onChange(of: streaming) { followLatest(proxy) }
            .overlay(alignment: .bottom) {
                ZStack {
                    if awayFromBottom {
                        scrollToLatestButton {
                            followingLatest = true
                            withAnimation(.easeInOut(duration: 0.25)) {
                                proxy.scrollTo("bottom", anchor: .bottom)
                            }
                        }
                        .padding(.bottom, 6)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                    }
                }
                .animation(.easeInOut(duration: 0.18), value: awayFromBottom)
            }
        }
    }

    private func followLatest(_ proxy: ScrollViewProxy) {
        if followingLatest && !userScrolling { proxy.scrollTo("bottom", anchor: .bottom) }
    }

    @ViewBuilder private func scrollToLatestButton(action: @escaping () -> Void) -> some View {
        let button = Button(action: action) {
            Image(systemName: "chevron.down").foregroundStyle(colours.text)
        }
            .accessibilityLabel("Scroll to Latest")
            .help("Scroll to Latest")
            .buttonBorderShape(.circle)
            .controlSize(.large)
        if #available(macOS 26, *) {
            button.buttonStyle(.glass)
        } else {
            button.buttonStyle(.bordered)
        }
    }
}

func transcriptIsAwayFromBottom(_ geometry: ScrollGeometry) -> Bool {
    geometry.contentSize.height + geometry.contentInsets.bottom - geometry.visibleRect.maxY > 40
}

extension EnvironmentValues {
    @Entry var showMessageActions = false
}

/// Secondary text with a soft highlight sweeping left to right; static when Reduce Motion is on.
private struct ShimmerText: View {
    let text: String
    @Environment(\.chatColours) private var colours
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sweeping = false

    var body: some View {
        Text(text)
            .foregroundStyle(colours.secondary)
            .overlay {
                if !reduceMotion {
                    GeometryReader { geometry in
                        let band = geometry.size.width * 0.6
                        LinearGradient(colors: [.clear, colours.text, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: band)
                            .offset(x: sweeping ? geometry.size.width : -band)
                    }
                    .mask(Text(text))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .onAppear {
                withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) { sweeping = true }
            }
    }
}

private struct MessageRow: View {
    let message: ChatMessage
    let canChange: Bool
    let canRegenerate: Bool
    let edit: (String) -> Void
    let regenerate: () -> Void
    @Environment(\.chatColours) private var colours
    @Environment(\.showMessageActions) private var forceActions
    @State private var hovered = false
    private var actionsVisible: Bool { hovered || forceActions }
    @State private var editing = false
    @State private var editedText = ""

    var body: some View {
        Group {
            switch message.role {
            case .error:
                Text(verbatim: message.text).foregroundStyle(colours.danger).textSelection(.enabled)
            case .assistant:
                VStack(alignment: .leading, spacing: 12) {
                    AnswerView(answer: message.text)
                    HStack(spacing: 16) {
                        CopyButton(text: message.text).help("Copy")
                        if canRegenerate {
                            Button("Regenerate", systemImage: "arrow.clockwise", action: regenerate)
                                .buttonStyle(.plain).help("Regenerate").disabled(!canChange)
                        }
                    }.labelStyle(.iconOnly).font(.system(size: 12)).foregroundStyle(colours.secondary)
                        .opacity(actionsVisible ? 1 : 0).allowsHitTesting(actionsVisible).accessibilityHidden(!actionsVisible)
                }
            case .user:
                HStack(alignment: .top, spacing: 10) {
                    Spacer(minLength: 24)
                    VStack(alignment: .trailing, spacing: 8) {
                        userBubble
                        if !editing {
                            Button("Edit", systemImage: "square.and.pencil") { editedText = message.text; editing = true }
                                .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 12))
                                .foregroundStyle(colours.secondary).help("Edit").disabled(!canChange)
                                .opacity(actionsVisible ? 1 : 0).allowsHitTesting(actionsVisible).accessibilityHidden(!actionsVisible)
                        }
                    }
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).onHover { hovered = $0 }
    }

    private var userBubble: some View {
        VStack(alignment: .leading, spacing: 8) {
            if editing {
                TextEditor(text: $editedText).scrollContentBackground(.hidden)
                    .frame(minWidth: 220, minHeight: 45, maxHeight: 110)
                HStack {
                    Spacer()
                    Button("Cancel") { editing = false }
                    Button("Send") { editing = false; edit(editedText) }
                        .buttonStyle(.borderedProminent).disabled(!canChange || (editedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && message.images.isEmpty))
                }.controlSize(.small)
            } else {
                if !message.text.isEmpty { Text(verbatim: message.text).textSelection(.enabled) }
            }
            ForEach(Array(message.images.enumerated()), id: \.offset) { _, image in
                if let encoded = image["data"]?.string, let data = Data(base64Encoded: encoded), let picture = NSImage(data: data) {
                    Image(nsImage: picture).resizable().scaledToFit().frame(maxWidth: 160, maxHeight: 120)
                }
            }
        }.padding(.horizontal, 15).padding(.vertical, 12)
            .background(colours.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay { if editing { RoundedRectangle(cornerRadius: 14).strokeBorder(colours.accent) } }
    }
}

struct PresentationError {
    let title: String
    let body: String
    static func from(_ state: EngineState) -> Self? {
        switch state {
        case .failed(let error) where error == EngineError.missingPi.localizedDescription:
            return Self(title: "Pi is not installed", body: "Install Pi with npm install -g @earendil-works/pi-coding-agent, then reopen LiteChat.")
        case .failed(let error) where error == EngineError.missingNode.localizedDescription:
            return Self(title: "Node is not installed", body: "Install Node, then reopen LiteChat.")
        case .ready(let count) where count == 0:
            return Self(title: "No model is logged in", body: "Run pi in Terminal and log in to a provider, then reopen LiteChat.")
        case .failed(let error): return Self(title: "LiteChat could not start Pi", body: error)
        default: return nil
        }
    }
}
