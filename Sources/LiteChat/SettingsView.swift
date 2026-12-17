import SwiftUI
import AppKit
import LiteChatCore

extension ChatSettings {
    var tint: Color? {
        guard let accent, let rgb = UInt32(accent, radix: 16) else { return nil }
        return ChatColours.rgb(rgb)
    }
}

/// Raster artwork, not a symbol configuration: native menus otherwise tint swatches.
@MainActor enum AppearanceTile {
    static func theme(_ theme: ChatTheme, side: CGFloat = 14, palette: ThemePalette? = nil) -> NSImage {
        image(background: palette?.window ?? ThemePalette.resolve(theme, systemDark: false).window,
              accent: palette?.accent, side: side)
    }

    static func image(background: UInt32, accent: UInt32? = nil, side: CGFloat = 14) -> NSImage {
        let size = NSSize(width: side, height: side)
        let image = NSImage(size: size)
        image.lockFocus()
        let outline = NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 3, yRadius: 3)
        NSColor(ChatColours.rgb(background)).setFill()
        outline.fill()
        // Many Pi themes share nearly black backgrounds. Show the accent along the lower edge.
        if let accent {
            outline.addClip()
            NSColor(ChatColours.rgb(accent)).setFill()
            NSRect(x: 0, y: 0, width: side, height: side / 4).fill()
        }
        image.unlockFocus()
        image.isTemplate = false
        return image
    }
}

struct SidebarSettingsMenu: View {
    @Bindable var settings: ChatSettings
    @Environment(\.chatColours) private var colours
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        AppearanceMenuButton(settings: settings, dark: colours.dark, openSettings: { openSettings() })
            .frame(width: 24, height: 24)
    }
}

/// Use actual NSMenuItems to preserve original-colour artwork and native checkmarks.
struct AppearanceMenuButton: NSViewRepresentable {
    let settings: ChatSettings
    let dark: Bool
    var openSettings: () -> Void = {}
    var chat: HistoryChat? = nil
    var changeChat: (ChatTheme?, String?) -> Void = { _, _ in }
    private var label: String { chat == nil ? "Settings" : "Chat Appearance" }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(image: NSImage(systemSymbolName: "gearshape", accessibilityDescription: label)!, target: context.coordinator, action: #selector(Coordinator.show(_:)))
        button.isBordered = false
        button.contentTintColor = .secondaryLabelColor
        button.toolTip = label
        button.setAccessibilityLabel(label)
        return button
    }
    func updateNSView(_ button: NSButton, context: Context) { context.coordinator.parent = self }

    @MainActor final class Coordinator: NSObject, NSMenuDelegate {
        private weak var preview: NSHostingView<ThemeSample>?
        var parent: AppearanceMenuButton
        init(_ parent: AppearanceMenuButton) { self.parent = parent }
        private let accents = [("Orange", "D97757"), ("Blue", "007AFF"), ("Purple", "AF52DE"), ("Pink", "FF2D55"), ("Green", "34C759"), ("Graphite", "8E8E93")]
        /// AppKit draws a palette inline in its parent menu, so each palette sits one level
        /// down. Each group of theme swatches gets its own inline row.
        static func holding(_ palette: NSMenu) -> NSMenu {
            let container = NSMenu(title: palette.title)
            append(palette, to: container)
            return container
        }

        private static func append(_ palette: NSMenu, to container: NSMenu) {
            let holder = NSMenuItem(title: palette.title, action: nil, keyEquivalent: "")
            holder.submenu = palette
            container.addItem(holder)
        }

        private func themeRows(_ palettes: [ChatTheme: ThemePalette], current: ChatTheme) -> NSMenu {
            let container = NSMenu(title: "Theme")
            let selected = parent.chat == nil ? parent.settings.theme : parent.chat?.theme
            let columns = ChatTheme.builtIns.count
            let themes = ChatTheme.builtIns + PiThemes.ordered(palettes)
            for start in stride(from: 0, to: themes.count, by: columns) {
                if start == columns { container.addItem(.sectionHeader(title: "Pi Themes")) }
                let row = NSMenu(title: start == 0 ? "Theme" : "Pi Themes")
                row.autoenablesItems = false
                row.presentationStyle = .palette
                row.selectionMode = .selectOne
                row.delegate = self
                for theme in themes[start...].prefix(columns) {
                    let item = NSMenuItem(title: theme.name, action: #selector(selectTheme(_:)), keyEquivalent: "")
                    item.target = self
                    item.representedObject = theme.rawValue
                    item.image = AppearanceTile.theme(theme, side: 16, palette: palettes[theme])
                    item.toolTip = theme.name
                    item.state = theme == selected ? .on : .off
                    row.addItem(item)
                }
                Self.append(row, to: container)
            }
            let sample = NSHostingView(rootView: ThemeSample(theme: current))
            sample.frame = NSRect(x: 0, y: 0, width: 230, height: 44)
            sample.autoresizingMask = [.width]
            let footer = NSMenuItem()
            footer.view = sample
            container.addItem(footer)
            preview = sample
            return container
        }

        func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
            let theme = (item?.representedObject as? String).flatMap(ChatTheme.init(rawValue:))
            preview?.rootView = ThemeSample(theme: theme ?? parent.chat?.theme ?? parent.settings.theme)
        }

        func menu(palettes: [ChatTheme: ThemePalette] = PiThemes.shared.palettes) -> NSMenu {
            let menu = NSMenu()
            menu.autoenablesItems = false
            let themeItem = NSMenuItem(title: "Theme", action: nil, keyEquivalent: "")
            themeItem.image = NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: nil)
            let current = parent.chat?.theme ?? parent.settings.theme
            themeItem.submenu = themeRows(palettes, current: current)
            menu.addItem(themeItem)

            let accentItem = NSMenuItem(title: "Accent Colour", action: nil, keyEquivalent: "")
            accentItem.image = NSImage(systemSymbolName: "paintpalette", accessibilityDescription: nil)
            let accentMenu = NSMenu(title: "Accent Colour")
            accentMenu.autoenablesItems = false
            accentMenu.presentationStyle = .palette
            accentMenu.selectionMode = .selectOne
            var choices: [(String, String?)] = [("Default", nil)] + accents.map { ($0.0, Optional($0.1)) }
            let override = parent.chat == nil ? parent.settings.accent : parent.chat?.accent
            if let hex = override ?? parent.settings.accent, !accents.contains(where: { $0.1 == hex }) { choices.append(("Custom", hex)) }
            for (name, hex) in choices {
                let item = NSMenuItem(title: name, action: #selector(selectAccent(_:)), keyEquivalent: "")
                item.target = self; item.representedObject = hex
                let defaultAccent = parent.chat == nil ? nil : parent.settings.accent
                let rgb = (hex ?? defaultAccent).flatMap { UInt32($0, radix: 16) } ?? palettes[current]?.accent ?? ThemePalette.resolve(current, systemDark: parent.dark).accent
                item.image = AppearanceTile.image(background: rgb, side: 16)
                item.toolTip = name
                item.state = override == hex ? .on : .off
                accentMenu.addItem(item)
            }
            accentItem.submenu = Self.holding(accentMenu)
            menu.addItem(accentItem)
            menu.addItem(.separator())
            if let chat = parent.chat {
                let item = NSMenuItem(title: "Use App Default", action: #selector(resetChat), keyEquivalent: "")
                item.target = self
                item.state = chat.theme == nil && chat.accent == nil ? .on : .off
                menu.addItem(item)
                return menu
            }
            // Nil target: the app delegate handles it through the responder chain.
            let updates = NSMenuItem(title: "Check for Updates…", action: #selector(AppDelegate.checkForUpdates(_:)), keyEquivalent: "")
            updates.image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: nil)
            menu.addItem(updates)
            let item = NSMenuItem(title: "Settings…", action: #selector(settings), keyEquivalent: "")
            item.target = self
            item.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
            menu.addItem(item)
            return menu
        }
        @objc func show(_ sender: NSButton) {
            PiThemes.shared.refresh()
            menu().popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height), in: sender)
        }
        @objc func selectTheme(_ item: NSMenuItem) {
            guard let name = item.representedObject as? String, let theme = ChatTheme(rawValue: name) else { return }
            if let chat = parent.chat { parent.changeChat(theme, chat.accent) }
            else { parent.settings.theme = theme }
        }
        @objc func selectAccent(_ item: NSMenuItem) {
            let accent = item.representedObject as? String
            if let chat = parent.chat { parent.changeChat(chat.theme, accent) }
            else { parent.settings.accent = accent }
        }
        @objc func resetChat() { parent.changeChat(nil, nil) }
        @objc func settings() { parent.openSettings() }
    }
}

struct SettingsView: View {
    @Bindable var settings: ChatSettings
    let hotKeyError: String?
    let models: [ChatModel]
    let icons: URL?
    var updates: UpdateController? = nil
    @State var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings(settings: settings, models: models, icons: icons, latestVersion: updates?.latestVersion, refreshLatest: { updates?.refreshLatest() }).tabItem { Label("General", systemImage: "gearshape") }.tag(0)
            AppearanceSettings(settings: settings).tabItem { Label("Appearance", systemImage: "circle.lefthalf.filled") }.tag(1)
            ShortcutSettings(settings: settings, hotKeyError: hotKeyError).tabItem { Label("Shortcut", systemImage: "keyboard") }.tag(2)
        }.frame(minWidth: 460, idealWidth: 520, minHeight: 360, idealHeight: 440)
            .chatSettingsAppearance(settings)
    }
}

struct GeneralSettings: View {
    @Bindable var settings: ChatSettings
    var models: [ChatModel] = []
    var icons: URL? = nil
    var latestVersion: String? = nil
    var refreshLatest: () -> Void = {}
    @State private var prompt = ""
    @State private var showModels = false
    @State private var modelSearch = ""
    @Environment(\.chatColours) private var colours
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Default Model").font(.system(size: 12, weight: .semibold)).foregroundStyle(colours.secondary)
                    Spacer()
                    Button { modelSearch = ""; showModels.toggle() } label: {
                        HStack(spacing: 6) {
                            if let model = settings.defaultModel(in: models) {
                                ProviderIcon(provider: model.provider, icons: icons)
                                Text(model.name).lineLimit(1)
                            } else { Text("Select model") }
                            Image(systemName: "chevron.down").font(.system(size: 8))
                        }
                    }.disabled(models.isEmpty).accessibilityLabel("Default Model")
                        .popover(isPresented: $showModels) {
                            ModelPicker(models: models, selected: settings.defaultModel(in: models), search: $modelSearch, icons: icons) { model in
                                settings.defaultModelID = model.id; showModels = false
                            }
                        }
                }
                HStack {
                    Toggle("Check for updates automatically", isOn: $settings.checkForUpdatesAutomatically)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Current \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")")
                        Text("Latest \(latestVersion ?? "—")")
                    }.font(.caption).foregroundStyle(colours.secondary).monospacedDigit()
                    Button("Check Now") { NSApp.sendAction(#selector(AppDelegate.checkForUpdates(_:)), to: nil, from: nil) }
                }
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
        }.chatAppearance().onAppear { prompt = settings.systemPrompt; refreshLatest() }
    }
}

struct AppearanceSettings: View {
    @Bindable var settings: ChatSettings
    @Environment(\.chatColours) private var colours
    var body: some View {
        VStack {
            VStack(spacing: 20) {
                ThemeBrowser(current: settings.theme) { settings.theme = $0 }
                HStack {
                    Text("Accent Colour"); Spacer()
                    ColorPicker("Accent Colour", selection: Binding(get: { colours.accent }, set: { color in
                        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
                        settings.accent = String(format: "%02X%02X%02X", Int((rgb.redComponent * 255).rounded()), Int((rgb.greenComponent * 255).rounded()), Int((rgb.blueComponent * 255).rounded()))
                    }), supportsOpacity: false).labelsHidden()
                        // Keep the native colour picker and replace only its circular artwork.
                        .overlay {
                            ZStack {
                                colours.surface
                                Image(nsImage: AppearanceTile.image(background: settings.accent.flatMap { UInt32($0, radix: 16) } ?? colours.palette.accent))
                            }.allowsHitTesting(false).accessibilityHidden(true)
                        }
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
