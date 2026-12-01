import Foundation

public struct UpdateRelease: Decodable, Sendable {
    public struct Asset: Decodable, Sendable {
        public let name: String
        public let browserDownloadURL: URL
        enum CodingKeys: String, CodingKey {
            case name, browserDownloadURL = "browser_download_url"
        }
    }

    public let tagName: String
    public let draft: Bool
    public let prerelease: Bool
    public let assets: [Asset]
    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name", draft, prerelease, assets
    }

    public var version: String { tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName }
    public var dmg: Asset? { assets.first { $0.name == "LiteChat.dmg" } }

    public enum Decision: Equatable, Sendable {
        case upToDate, missingAsset, download(URL)
    }

    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        candidate.compare(current, options: .numeric) == .orderedDescending
    }

    public func decision(currentVersion: String) -> Decision {
        guard !draft, !prerelease, Self.isNewer(version, than: currentVersion) else { return .upToDate }
        guard let dmg else { return .missingAsset }
        return .download(dmg.browserDownloadURL)
    }
}

public struct StagedUpdate: Sendable {
    public let version: String
    public let directory: URL
    public var bundle: URL { directory.appending(path: "LiteChat.app") }
}

public struct AppUpdate: Sendable {
    public static let latestReleaseURL = URL(string: "https://api.github.com/repos/Tarun-joy/LiteChat/releases/latest")!
    public let feed: URL
    private let log: DiagnosticLog

    public init(feed: URL = Self.latestReleaseURL, logFile: URL? = nil) {
        self.feed = feed
        self.log = DiagnosticLog(url: logFile)
    }

    public func record(_ message: String) { log.write("Updater: \(message)") }

    private func session(timeout: TimeInterval) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = timeout
        return URLSession(configuration: configuration)
    }

    public func latestRelease() async throws -> UpdateRelease {
        let data: Data
        if feed.isFileURL {
            data = try Data(contentsOf: feed)
        } else {
            let session = session(timeout: 15)
            defer { session.finishTasksAndInvalidate() }
            var request = URLRequest(url: feed)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (body, response) = try await session.data(for: request)
            try Self.checkResponse(response)
            data = body
        }
        return try JSONDecoder().decode(UpdateRelease.self, from: data)
    }

    private static func checkResponse(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw UpdateError("The update server returned an error.")
        }
    }

    public func stage(version: String, asset: URL, bundleIdentifier: String) async throws -> StagedUpdate {
        let files = FileManager.default
        let directory = files.temporaryDirectory.appending(path: "LiteChat-update-\(UUID().uuidString)")
        try files.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let staged = StagedUpdate(version: version, directory: directory)
        do {
            let dmg = directory.appending(path: "LiteChat.dmg")
            if feed.isFileURL && asset.isFileURL {
                try files.copyItem(at: asset, to: dmg)
            } else {
                guard asset.scheme == "https" else { throw UpdateError("Invalid update download URL.") }
                let session = session(timeout: 300)
                defer { session.finishTasksAndInvalidate() }
                let (download, response) = try await session.download(from: asset)
                try Self.checkResponse(response)
                try files.moveItem(at: download, to: dmg)
            }
            let mount = directory.appending(path: "mount")
            try files.createDirectory(at: mount, withIntermediateDirectories: false)
            try Self.run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-mountpoint", mount.path, dmg.path])
            do {
                try Self.run("/usr/bin/ditto", [mount.appending(path: "LiteChat.app").path, staged.bundle.path])
            } catch {
                try? Self.run("/usr/bin/hdiutil", ["detach", mount.path])
                throw error
            }
            try Self.run("/usr/bin/hdiutil", ["detach", mount.path])
            try files.removeItem(at: dmg)
            try Self.run("/usr/bin/codesign", ["--verify", "--deep", staged.bundle.path])
            guard let bundle = Bundle(url: staged.bundle), bundle.bundleIdentifier == bundleIdentifier,
                  bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version else {
                throw UpdateError("The downloaded app does not match this release.")
            }
            let attributes = try Self.run("/usr/bin/xattr", ["-r", staged.bundle.path])
            if attributes.contains("com.apple.quarantine") {
                try Self.run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", staged.bundle.path])
            }
            guard try !Self.run("/usr/bin/xattr", ["-r", staged.bundle.path]).contains("com.apple.quarantine") else {
                throw UpdateError("The downloaded app is still quarantined.")
            }
            return staged
        } catch {
            // A failed detach may leave a mounted image; don't remove a live mount.
            if (try? directory.appending(path: "mount").resourceValues(forKeys: [.isVolumeKey]).isVolume) != true {
                try? files.removeItem(at: directory)
            }
            throw error
        }
    }

    @discardableResult private static func run(_ executable: String, _ arguments: [String]) throws -> String {
        let process = Process(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw UpdateError("\(URL(fileURLWithPath: executable).lastPathComponent) failed (\(process.terminationStatus)).")
        }
        return String(decoding: data, as: UTF8.self)
    }

    public static func canInstall(at bundle: URL) -> Bool {
        let files = FileManager.default
        return files.isWritableFile(atPath: bundle.path) && files.isWritableFile(atPath: bundle.deletingLastPathComponent().path)
    }

    public func installOnExit(_ staged: StagedUpdate, at bundle: URL, relaunch: Bool) throws {
        guard Self.canInstall(at: bundle) else { throw UpdateError("LiteChat is not writable at its current location.") }
        record("Installing \(staged.version) on quit; relaunch: \(relaunch)")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", Self.installScript, "LiteChat-update", String(ProcessInfo.processInfo.processIdentifier), bundle.path, staged.directory.path, relaunch ? "yes" : "no"]
        process.standardInput = FileHandle.nullDevice
        let output = log.url.flatMap { try? FileHandle(forWritingTo: $0) }
        try output?.seekToEnd()
        process.standardOutput = output ?? FileHandle.nullDevice
        process.standardError = output ?? FileHandle.nullDevice
        try process.run()
    }

    // Keep both rename operations on the destination volume and restore the old app if the second fails.
    private static let installScript = """
    pid=$1
    app=$2
    stage=$3
    relaunch=$4
    while kill -0 "$pid" 2>/dev/null; do sleep 1; done
    parent=$(/usr/bin/dirname "$app")
    log() { printf '%s Updater: %s\\n' "$(/bin/date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"; }
    backup=$(/usr/bin/mktemp -d "$parent/.LiteChat-update.XXXXXX") || { log 'Cannot create install directory'; exit 1; }
    if /usr/bin/ditto "$stage/LiteChat.app" "$backup/new.app" && /bin/mv "$app" "$backup/old.app"; then
        if /bin/mv "$backup/new.app" "$app"; then
            log 'Installed update'
            /bin/rm -r "$backup" "$stage"
        else
            log 'Install failed; restoring old app'
            /bin/mv "$backup/old.app" "$app" || exit 1
            /bin/rm -r "$backup" "$stage"
        fi
    else
        log 'Install failed; old app unchanged'
        /bin/rm -r "$backup" "$stage"
    fi
    if [ "$relaunch" = yes ]; then /usr/bin/open "$app"; fi
    """
}

public struct UpdateError: LocalizedError {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}
