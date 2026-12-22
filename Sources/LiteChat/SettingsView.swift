import SwiftUI
import AppKit
import LiteChatCore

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

/// Choose an edge on the gear's display, not the main display or the window's largest screen.
struct AppearancePlacement {
    let edge: NSRectEdge
    let height: CGFloat

    init(anchor: CGRect, visible: CGRect, flipped: Bool, size: CGSize) {
        // Leave space for the arrow, window chrome and a margin inside the visible frame.
        let inset: CGFloat = 54
        let above = visible.maxY - anchor.maxY
        let below = anchor.minY - visible.minY
        let right = visible.maxX - anchor.maxX
        let left = anchor.minX - visible.minX
        if max(above, below) < size.height + inset && max(left, right) >= size.width + inset {
            edge = right >= left ? .maxX : .minX
            height = visible.height - inset
        } else {
            edge = (above >= below) == flipped ? .minY : .maxY
            height = max(above, below) - inset
        }
    }
}

/// Use actual NSMenuItems to preserve original-colour artwork and native checkmarks.
struct AppearanceMenuButton: NSViewRepresentable {
    let settings: ChatSettings
    let dark: Bool
    var openSettings: () -> Void = {}
    var chat: HistoryChat? = nil
    var changeChat: (ChatTheme?, String?, Cinema?) -> Void = { _, _, _ in }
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

    @MainActor final class Coordinator: NSObject, NSMenuDelegate, NSPopoverDelegate {
        private weak var preview: NSHostingView<ThemeSample>?
        private weak var anchor: NSButton?
        private var browser: NSPopover?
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
            let search = NSMenuItem(title: "Search Themes…", action: #selector(searchThemes), keyEquivalent: "")
            search.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
            search.target = self
            container.insertItem(search, at: 1)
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
            let value = item?.representedObject as? String
            let settings = parent.settings
            if item?.action == #selector(selectAccent(_:)) {
                settings.preview = (parent.chat?.id, .accent(value))
            } else if let value, let theme = ChatTheme(rawValue: value) {
                settings.preview = (parent.chat?.id, .theme(theme))
            } else {
                settings.preview = nil
            }
            preview?.rootView = ThemeSample(theme: settings.appearance(for: parent.chat).theme)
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
            accentMenu.delegate = self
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
            let cinema = NSMenuItem(title: "Cinematic…", action: #selector(showCinema), keyEquivalent: "")
            cinema.image = NSImage(systemSymbolName: "film", accessibilityDescription: nil)
            cinema.target = self
            menu.addItem(cinema)
            menu.addItem(.separator())
            if let chat = parent.chat {
                let item = NSMenuItem(title: "Use App Default", action: #selector(resetChat), keyEquivalent: "")
                item.target = self
                item.state = chat.theme == nil && chat.accent == nil && chat.cinema == nil ? .on : .off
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
            anchor = sender
            PiThemes.shared.refresh()
            defer { parent.settings.preview = nil }
            menu().popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height), in: sender)
        }
        @objc private func searchThemes() {
            let chatID = parent.chat?.id
            guard let layout = placement(size: CGSize(width: 344, height: 380)) else { return }
            present(ThemeBrowser(settings: parent.settings, chat: parent.chat, expanded: true,
                                 resultsHeight: max(64, min(308, layout.height - 72)),
                                 cancel: { [weak self] in self?.browser?.close() }) { [weak self] theme in
                if let self, self.parent.chat?.id == chatID { self.apply(theme) }
                self?.browser?.close()
            }.padding(12).frame(width: 344), edge: layout.edge)
        }
        @objc private func showCinema() {
            let chat = parent.chat
            let settings = parent.settings
            let initial = settings.appearance(for: chat)
            guard let layout = placement(size: CinemaPicker.preferredSize) else { return }
            present(CinemaPicker(settings: settings, chat: chat, initial: initial, maximumHeight: layout.height) { [weak self] look in
                guard let self else { return }
                defer { self.browser?.close() }
                guard self.parent.chat?.id == chat?.id, let look else { return }
                settings.preview = nil
                if let chat {
                    // Editing only the effect must not pin an inherited theme or accent.
                    self.parent.changeChat(look.theme == initial.theme ? chat.theme : look.theme,
                                           look.accent == initial.accent ? chat.accent : look.accent, look.cinema)
                } else {
                    settings.theme = look.theme
                    settings.accent = look.accent
                    settings.cinema = look.cinema
                }
            }, edge: layout.edge)
        }

        private func placement(size: CGSize) -> AppearancePlacement? {
            guard let anchor, let window = anchor.window else { return nil }
            let rect = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
            let centre = CGPoint(x: rect.midX, y: rect.midY)
            guard let screen = NSScreen.screens.first(where: { $0.frame.contains(centre) }) ?? window.screen else { return nil }
            return AppearancePlacement(anchor: rect, visible: screen.visibleFrame, flipped: anchor.isFlipped, size: size)
        }

        private func present<Content: View>(_ content: Content, edge: NSRectEdge) {
            guard let anchor else { return }
            let popover = NSPopover()
            popover.behavior = .transient
            popover.delegate = self
            let controller = NSHostingController(rootView: content)
            popover.contentViewController = controller
            // AppKit must know the real size before choosing a side for the arrow.
            popover.contentSize = controller.view.fittingSize
            browser = popover
            popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: edge)
        }
        func popoverDidClose(_ notification: Notification) {
            parent.settings.preview = nil
            browser = nil
        }
        @objc func selectTheme(_ item: NSMenuItem) {
            guard let name = item.representedObject as? String, let theme = ChatTheme(rawValue: name) else { return }
            apply(theme)
        }
        private func apply(_ theme: ChatTheme) {
            parent.settings.preview = nil
            if let chat = parent.chat { parent.changeChat(theme, chat.accent, chat.cinema) }
            else { parent.settings.theme = theme }
        }
        @objc func selectAccent(_ item: NSMenuItem) {
            parent.settings.preview = nil
            let accent = item.representedObject as? String
            if let chat = parent.chat { parent.changeChat(chat.theme, accent, chat.cinema) }
            else { parent.settings.accent = accent }
        }
        @objc func resetChat() { parent.changeChat(nil, nil, nil) }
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
                ThemeBrowser(settings: settings) { settings.theme = $0 }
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
