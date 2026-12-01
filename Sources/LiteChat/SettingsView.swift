import SwiftUI
import AppKit
import LiteChatCore

extension ChatSettings {
    var colorScheme: ColorScheme? {
        switch theme { case .system: nil; case .light: .light; case .dark: .dark }
    }
    var tint: Color? {
        guard let accent, let rgb = UInt32(accent, radix: 16) else { return nil }
        return Color(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

struct SettingsView: View {
    @Bindable var settings: ChatSettings
    let hotKeyError: String?
    @State private var prompt = ""

    var body: some View {
        Form {
            Section("System prompt") {
                TextEditor(text: $prompt).frame(height: 100).accessibilityLabel("System prompt")
                HStack {
                    Button("Reset") { prompt = ChatSettings.defaultPrompt }
                    Spacer()
                    Button("Apply") { settings.systemPrompt = prompt }.disabled(prompt == settings.systemPrompt)
                }
                Picker("Answer Format", selection: $settings.answerFormat) {
                    ForEach(AnswerFormat.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                if settings.answerFormat == .custom {
                    TextEditor(text: $settings.customAnswerPrompt).frame(height: 80).accessibilityLabel("Custom answer format")
                } else if settings.answerFormat == .piStyle {
                    Text("Uses ~/.pi/agent/APPEND_SYSTEM.md").font(.caption).foregroundStyle(.secondary)
                    if settings.appendSystemPrompt.missingPiStyle {
                        Text("APPEND_SYSTEM.md was not found. LiteChat uses Plain.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text("Changes apply when no answer is running.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Appearance") {
                Picker("Theme", selection: $settings.theme) {
                    ForEach(ChatTheme.allCases) { Text($0.rawValue).tag($0) }
                }
                ColorPicker("Accent colour", selection: Binding(get: { settings.tint ?? .accentColor }, set: { color in
                    guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
                    settings.accent = String(format: "%02X%02X%02X", Int((rgb.redComponent * 255).rounded()), Int((rgb.greenComponent * 255).rounded()), Int((rgb.blueComponent * 255).rounded()))
                }), supportsOpacity: false)
                Button("Use default accent") { settings.accent = nil }.disabled(settings.accent == nil)
                Toggle("Colour Tree Answers", isOn: $settings.colourTreeAnswers)
                Picker("Colour Preset", selection: $settings.colourPreset) {
                    ForEach(TreeColourPreset.allCases) { Text($0.rawValue).tag($0) }
                }
            }
            Section("Show Quick Bar") {
                Picker("Modifier", selection: $settings.hotKeyModifier) {
                    ForEach(HotKeyModifier.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("Key", selection: $settings.hotKeyKey) {
                    ForEach(HotKeyKey.allCases) { Text($0.rawValue).tag($0) }
                }
                if let hotKeyError { Text(hotKeyError).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 480)
        .onAppear { prompt = settings.systemPrompt }
        .preferredColorScheme(settings.colorScheme)
        .tint(settings.tint)
    }
}
