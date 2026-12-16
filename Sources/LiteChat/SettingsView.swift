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
    static func theme(_ theme: ChatTheme, side: CGFloat = 14) -> NSImage {
        image(background: ThemePalette.resolve(theme, systemDark: false).window, side: side)
    }

    static func image(background: UInt32, side: CGFloat = 14) -> NSImage {
        let size = NSSize(width: side, height: side)
        let image = NSImage(size: size)
        image.lockFocus()
        let outline = NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 3, yRadius: 3)
        NSColor(ChatColours.rgb(background)).setFill()
        outline.fill()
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

    @MainActor final class Coordinator: NSObject {
        private weak var owner: NSWindow?
        var parent: AppearanceMenuButton
        init(_ parent: AppearanceMenuButton) { self.parent = parent }
        private let accents = [("Orange", "D97757"), ("Blue", "007AFF"), ("Purple", "AF52DE"), ("Pink", "FF2D55"), ("Green", "34C759"), ("Graphite", "8E8E93")]
        /// AppKit draws a palette inline in its parent menu, so each palette sits one level
        /// down. The theme browser sits below the built-in tile row.
        static func holding(_ palette: NSMenu) -> NSMenu {
            let container = NSMenu(title: palette.title)
            let holder = NSMenuItem(title: palette.title, action: nil, keyEquivalent: "")
            holder.submenu = palette
            container.addItem(holder)
            return container
        }

        func menu() -> NSMenu {
            let menu = NSMenu()
            menu.autoenablesItems = false
            let themeItem = NSMenuItem(title: "Theme", action: nil, keyEquivalent: "")
            themeItem.image = NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: nil)
            let themeMenu = NSMenu(title: "Theme")
            themeMenu.autoenablesItems = false
            themeMenu.presentationStyle = .palette
            themeMenu.selectionMode = .selectOne
            for theme in ChatTheme.builtIns {
                let item = NSMenuItem(title: theme.rawValue, action: #selector(selectTheme(_:)), keyEquivalent: "")
                item.target = self; item.representedObject = theme.rawValue
                item.image = AppearanceTile.theme(theme, side: 16)
                item.toolTip = theme.rawValue
                item.state = (parent.chat == nil ? parent.settings.theme : parent.chat?.theme) == theme ? .on : .off
                themeMenu.addItem(item)
            }
            let holder = Self.holding(themeMenu)
            let current = parent.chat?.theme ?? parent.settings.theme
            let browse = NSMenuItem(title: "Browse Themes…", action: #selector(browseThemes), keyEquivalent: "")
            browse.target = self
            if current.isPi { browse.subtitle = current.name }
            holder.addItem(browse)
            themeItem.submenu = holder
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
                let rgb = (hex ?? defaultAccent).flatMap { UInt32($0, radix: 16) } ?? PiThemes.shared.palettes[current]?.accent ?? ThemePalette.resolve(current, systemDark: parent.dark).accent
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
            owner = sender.window
            menu().popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height), in: sender)
        }
        @objc func browseThemes() {
            guard let window = owner ?? NSApp.keyWindow else { return }
            let source = parent
            let sheet = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: true)
            sheet.isReleasedWhenClosed = false
            let browser = ThemeBrowser(current: source.chat?.theme ?? source.settings.theme,
                accent: (source.chat?.accent ?? source.settings.accent).flatMap { UInt32($0, radix: 16) },
                systemDark: NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ) { [weak sheet] choice in
                guard let sheet else { return }
                sheet.sheetParent?.endSheet(sheet)
                guard let choice else { return }
                if let chat = source.chat { source.changeChat(choice, chat.accent) }
                else { source.settings.theme = choice }
            }
            let host = NSHostingController(rootView: browser)
            sheet.contentViewController = host
            sheet.setContentSize(host.view.fittingSize)
            window.beginSheet(sheet)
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
    @State private var browsing = false
    @Bindable var settings: ChatSettings
    @Environment(\.chatColours) private var colours
    var body: some View {
        VStack {
            VStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Theme")
                        Spacer()
                        Text(settings.theme.name).foregroundStyle(colours.secondary).lineLimit(1)
                        Button("Browse Themes…") { browsing = true }
                    }.sheet(isPresented: $browsing) {
                        ThemeBrowser(current: settings.theme, accent: settings.accent.flatMap { UInt32($0, radix: 16) },
                            systemDark: NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua) { choice in
                            if let choice { settings.theme = choice }
                            browsing = false
                        }
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), spacing: 8) {
                        ForEach(ChatTheme.builtIns) { theme in
                            Button { settings.theme = theme } label: {
                                HStack(spacing: 5) {
                                    Image(nsImage: AppearanceTile.theme(theme))
                                    Text(theme.rawValue)
                                    Image(systemName: "checkmark").opacity(settings.theme == theme ? 1 : 0)
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.buttonStyle(.plain)
                                .accessibilityAddTraits(settings.theme == theme ? .isSelected : [])
                        }
                    }
                }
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
