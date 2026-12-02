import AppKit
import LiteChatCore

@MainActor @Observable final class UpdateController: NSObject {
    /// Version of the newest published release, once a check has succeeded.
    private(set) var latestVersion: String?
    @ObservationIgnored private let settings: ChatSettings
    private let updater: AppUpdate
    private var checkTask: Task<Void, Never>?
    private var checking = false
    private var manualResult = false
    private var staged: StagedUpdate?
    private var readyPanel: NSPanel?
    private var restart = false

    init(settings: ChatSettings) {
        self.settings = settings
        // Local fixtures only; the normal feed is always the public HTTPS endpoint.
        let fixture = ProcessInfo.processInfo.environment["LITECHAT_UPDATE_FEED"].flatMap(URL.init(string:)).flatMap { $0.isFileURL ? $0 : nil }
        updater = AppUpdate(feed: fixture ?? AppUpdate.latestReleaseURL, logFile: URL.libraryDirectory.appending(path: "Logs/LiteChat/litechat.log"))
    }

    private var enabled: Bool {
        Bundle.main.bundleIdentifier == "dev.litechat.LiteChat" && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
    }

    func start() {
        guard enabled, checkTask == nil else { return }
        checkTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            while !Task.isCancelled {
                if self?.settings.checkForUpdatesAutomatically == true { await self?.check(manual: false) }
                try? await Task.sleep(for: .seconds(24 * 60 * 60))
            }
        }
    }

    func checkManually() { Task { await check(manual: true) } }
    /// Quiet check so Settings can show the latest release version.
    func refreshLatest() { if latestVersion == nil { Task { await check(manual: false) } } }

    private func check(manual: Bool) async {
        guard enabled else { return }
        if staged != nil {
            if manual { showReady() }
            return
        }
        manualResult = manualResult || manual
        guard !checking else { return }
        checking = true
        defer { checking = false; manualResult = false }
        updater.record("Checking for updates")
        do {
            guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                  let identifier = Bundle.main.bundleIdentifier else { throw UpdateError("Could not read the current app version.") }
            let release = try await updater.latestRelease()
            latestVersion = release.version
            switch release.decision(currentVersion: version) {
            case .upToDate:
                updater.record("Up to date (\(version))")
                if manualResult { showResult("You’re up to date") }
            case .missingAsset:
                throw UpdateError("This release has no LiteChat.dmg.")
            case .download(let asset):
                guard AppUpdate.canInstall(at: Bundle.main.bundleURL) else { throw UpdateError("LiteChat is not writable at its current location.") }
                updater.record("Downloading \(release.version)")
                staged = try await updater.stage(version: release.version, asset: asset, bundleIdentifier: identifier)
                updater.record("Verified \(release.version); staged bundle has no quarantine attribute")
                showReady()
            }
        } catch {
            updater.record("Check failed: \(error.localizedDescription)")
            if manualResult { showResult("Could not check for updates", detail: error.localizedDescription) }
        }
    }

    private func showResult(_ title: String, detail: String = "") {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func showReady() {
        guard let staged else { return }
        if let readyPanel { readyPanel.makeKeyAndOrderFront(nil); return }
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 350, height: 132), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = "LiteChat"
        panel.isReleasedWhenClosed = false
        let message = NSTextField(labelWithString: "LiteChat \(staged.version) is ready")
        message.font = .systemFont(ofSize: 15, weight: .semibold)
        let later = NSButton(title: "Later", target: self, action: #selector(installLater))
        let now = NSButton(title: "Restart Now", target: self, action: #selector(restartNow))
        now.keyEquivalent = "\r"
        let buttons = NSStackView(views: [later, now])
        buttons.spacing = 8
        let stack = NSStackView(views: [message, buttons])
        stack.orientation = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([stack.centerXAnchor.constraint(equalTo: content.centerXAnchor), stack.centerYAnchor.constraint(equalTo: content.centerYAnchor)])
        panel.contentView = content
        panel.center()
        readyPanel = panel
        // A modeless panel does not interrupt the conversation or activate the app from the background.
        if NSApp.isActive { panel.makeKeyAndOrderFront(nil) } else { panel.orderFront(nil) }
    }

    @objc private func installLater() { readyPanel?.close() }
    @objc private func restartNow() {
        restart = true
        readyPanel?.close()
        NSApp.terminate(nil)
    }

    func applicationWillTerminate() {
        checkTask?.cancel()
        guard let staged else { return }
        do {
            try updater.installOnExit(staged, at: Bundle.main.bundleURL, relaunch: restart)
        } catch {
            updater.record("Install skipped: \(error.localizedDescription)")
            try? FileManager.default.removeItem(at: staged.directory)
        }
    }
}
