import SwiftUI
import AppKit
import LiteChatCore

extension ChatSettings {
    var colorScheme: ColorScheme? {
        switch theme { case .system: nil; case .light: .light; case .dark: .dark }
    }
    var tint: Color? {
        guard let accent, let rgb = UInt32(accent, radix: 16) else { return nil }
        return ChatColours.rgb(rgb)
    }
}

struct SettingsView: View {
    @Bindable var settings: ChatSettings
    let hotKeyError: String?
    @State var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings(settings: settings).tabItem { Label("General", systemImage: "gearshape") }.tag(0)
            AppearanceSettings(settings: settings).tabItem { Label("Appearance", systemImage: "circle.lefthalf.filled") }.tag(1)
            ShortcutSettings(settings: settings, hotKeyError: hotKeyError).tabItem { Label("Shortcut", systemImage: "keyboard") }.tag(2)
        }.frame(minWidth: 460, idealWidth: 520, minHeight: 360, idealHeight: 440)
            .chatSettingsAppearance(settings)
    }
}

struct GeneralSettings: View {
    @Bindable var settings: ChatSettings
    @State private var prompt = ""
    @Environment(\.chatColours) private var colours
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("System prompt").font(.system(size: 12, weight: .semibold)).foregroundStyle(colours.secondary)
                TextEditor(text: $prompt).scrollContentBackground(.hidden).frame(minHeight: 80).padding(6)
                    .chatCard(radius: 6, fill: colours.surface, border: colours.border).accessibilityLabel("System prompt")
                Text("Answer Format").font(.system(size: 12, weight: .semibold)).foregroundStyle(colours.secondary)
                Picker("Answer Format", selection: $settings.answerFormat) {
                    ForEach(AnswerFormat.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: .infinity, alignment: .leading)
                if settings.answerFormat == .custom {
                    TextEditor(text: $settings.customAnswerPrompt).scrollContentBackground(.hidden).frame(minHeight: 64).padding(6)
                        .chatCard(radius: 6, fill: colours.surface, border: colours.border).accessibilityLabel("Custom answer format")
                } else if settings.answerFormat == .piStyle {
                    Text("Uses ~/.pi/agent/APPEND_SYSTEM.md").font(.caption).foregroundStyle(colours.secondary)
                    if settings.appendSystemPrompt.missingPiStyle {
                        Text("APPEND_SYSTEM.md was not found. LiteChat uses Plain.").font(.caption).foregroundStyle(colours.secondary)
                    }
                }
                HStack { Spacer(); Button("Reset") { prompt = ChatSettings.defaultPrompt }; Button("Apply") { settings.systemPrompt = prompt }.buttonStyle(.borderedProminent).disabled(prompt == settings.systemPrompt) }
                Text("Changes apply when no answer is running.").font(.caption).foregroundStyle(colours.secondary)
            }.padding(28)
        }.chatAppearance().onAppear { prompt = settings.systemPrompt }
    }
}

struct AppearanceSettings: View {
    @Bindable var settings: ChatSettings
    @Environment(\.chatColours) private var colours
    var body: some View {
        VStack {
            VStack(spacing: 20) {
                HStack {
                    Text("Theme"); Spacer()
                    Picker("Theme", selection: $settings.theme) {
                        ForEach(ChatTheme.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 190)
                }
                HStack {
                    Text("Accent Colour"); Spacer()
                    ColorPicker("Accent Colour", selection: Binding(get: { colours.accent }, set: { color in
                        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
                        settings.accent = String(format: "%02X%02X%02X", Int((rgb.redComponent * 255).rounded()), Int((rgb.greenComponent * 255).rounded()), Int((rgb.blueComponent * 255).rounded()))
                    }), supportsOpacity: false).labelsHidden()
                    Button("Use Default") { settings.accent = nil }.disabled(settings.accent == nil)
                }
                HStack { Text("Colour Tree Answers"); Spacer(); Toggle("Colour Tree Answers", isOn: $settings.colourTreeAnswers).labelsHidden().toggleStyle(.switch).controlSize(.small) }
                HStack {
                    Text("Colour Preset"); Spacer()
                    Picker("Colour Preset", selection: $settings.colourPreset) {
                        ForEach(TreeColourPreset.allCases) { Text($0.rawValue).tag($0) }
                    }.labelsHidden().fixedSize()
                }
            }.padding(14).chatCard(radius: 8, fill: colours.surface, border: colours.border)
            Spacer()
        }.padding(28).chatAppearance()
    }
}

struct ShortcutSettings: View {
    @Bindable var settings: ChatSettings
    let hotKeyError: String?
    @Environment(\.chatColours) private var colours
    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("Show Quick Bar"); Spacer()
                Picker("Modifier", selection: $settings.hotKeyModifier) { ForEach(HotKeyModifier.allCases) { Text($0.rawValue).tag($0) } }.labelsHidden().fixedSize()
                Picker("Key", selection: $settings.hotKeyKey) { ForEach(HotKeyKey.allCases) { Text($0.rawValue).tag($0) } }.labelsHidden().fixedSize()
            }.padding(14).chatCard(radius: 8, fill: colours.surface, border: colours.border)
            if let hotKeyError { Text(hotKeyError).foregroundStyle(colours.danger) }
            Spacer()
        }.padding(28).chatAppearance()
    }
}
