import Foundation
import CryptoKit

/// An available update for an installed app (docs/features/10-app-updater.md).
public struct AppUpdate: Identifiable, Sendable, Hashable {
    public enum Source: String, Sendable { case sparkle = "Sparkle", appStore = "App Store", homebrew = "Homebrew", github = "GitHub" }
    public var id: String { app.id }
    public let app: AppInfo
    public let source: Source
    public let newVersion: String
    public let releaseNotesURL: URL?
    public let releaseNotes: String?
    public let downloadURL: URL?
    public let downloadSize: Int64?
    public let edSignature: String?
    public let caskToken: String?
}

/// Semantic-ish version comparison tolerant of "1.2.3 (456)", "v2", "2024.10" etc.
public enum VersionCompare {
    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        compare(candidate, current) == .orderedDescending
    }

    public static func compare(_ a: String, _ b: String) -> ComparisonResult {
        let pa = parts(a), pb = parts(b)
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x < y ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }

    static func parts(_ version: String) -> [Int] {
        let cleaned = version.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        let main = cleaned.split(separator: " ").first.map(String.init) ?? cleaned
        return main.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    }
}

/// Mapping of bundle ids to GitHub repositories for apps without another update source.
struct UpdaterMap: Decodable {
    struct Entry: Decodable { let bundleID: String; let github: String; let assetPattern: String? }
    let apps: [Entry]
}

public struct UpdateChecker: Sendable {
    public var session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// Hosts contacted by update checks (shown in the UI for transparency).
    public static let contactedHosts = ["Each app's own Sparkle feed", "itunes.apple.com", "formulae.brew.sh (via brew)", "api.github.com"]

    public func check(_ apps: [AppInfo], progress: ProgressHandler? = nil) async -> [AppUpdate] {
        let ignored = SettingsStore.load().ignoredUpdates
        let outdatedCasks = await homebrewOutdated()
        let map = RuleLoader.loadData(UpdaterMap.self, file: "updaters/github.yml")?.apps ?? []
        let total = Double(max(apps.count, 1))
        let counter = Counter()
        let updates = await withTaskGroup(of: AppUpdate?.self) { group in
            for app in apps where app.source != .apple {
                group.addTask {
                    defer { Task { let n = await counter.increment(); progress?(Double(n) / total, app.name) } }
                    if let cask = app.homebrewCask, let newVersion = outdatedCasks[cask] {
                        return AppUpdate(app: app, source: .homebrew, newVersion: newVersion, releaseNotesURL: nil, releaseNotes: nil,
                                         downloadURL: nil, downloadSize: nil, edSignature: nil, caskToken: cask)
                    }
                    switch app.source {
                    case .appStore: return await checkAppStore(app)
                    default:
                        if let feed = app.sparkleFeed { return await checkSparkle(app, feed: feed) }
                        if let entry = map.first(where: { $0.bundleID == app.bundleID }) { return await checkGitHub(app, repo: entry.github) }
                        return nil
                    }
                }
            }
            var result: [AppUpdate] = []
            for await u in group { if let u { result.append(u) } }
            return result
        }
        return updates.filter { ignored[$0.app.bundleID] != $0.newVersion && ignored[$0.app.bundleID] != "*" }
            .sorted { $0.app.name < $1.app.name }
    }

    // MARK: Sources

    func checkAppStore(_ app: AppInfo) async -> AppUpdate? {
        guard var components = URLComponents(string: "https://itunes.apple.com/lookup") else { return nil }
        components.queryItems = [URLQueryItem(name: "bundleId", value: app.bundleID), URLQueryItem(name: "entity", value: "desktopSoftware")]
        guard let url = components.url, let (data, _) = try? await session.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = (json["results"] as? [[String: Any]])?.first,
              let version = result["version"] as? String,
              VersionCompare.isNewer(version, than: app.version) else { return nil }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        if let minOS = result["minimumOsVersion"] as? String,
           VersionCompare.isNewer(minOS, than: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)") {
            return nil
        }
        return AppUpdate(app: app, source: .appStore, newVersion: version,
                         releaseNotesURL: (result["trackViewUrl"] as? String).flatMap(URL.init(string:)),
                         releaseNotes: result["releaseNotes"] as? String, downloadURL: nil,
                         downloadSize: (result["fileSizeBytes"] as? String).flatMap { Int64($0) }, edSignature: nil, caskToken: nil)
    }

    func checkSparkle(_ app: AppInfo, feed: URL) async -> AppUpdate? {
        guard feed.scheme == "https", let (data, _) = try? await session.data(from: feed) else { return nil }
        let items = AppcastParser.parse(data)
        let osVersion = ProcessInfo.processInfo.operatingSystemVersion
        let os = "\(osVersion.majorVersion).\(osVersion.minorVersion).\(osVersion.patchVersion)"
        let compatible = items.filter { item in
            guard let min = item.minimumSystemVersion else { return true }
            return !VersionCompare.isNewer(min, than: os)
        }
        guard let newest = compatible.max(by: { VersionCompare.compare($0.version, $1.version) == .orderedAscending }) else { return nil }
        // Sparkle compares CFBundleVersion (build) first.
        let isNewer = VersionCompare.isNewer(newest.version, than: app.build.isEmpty ? app.version : app.build)
            && (newest.shortVersion.map { VersionCompare.compare($0, app.version) != .orderedAscending } ?? true)
        guard isNewer else { return nil }
        return AppUpdate(app: app, source: .sparkle, newVersion: newest.shortVersion ?? newest.version,
                         releaseNotesURL: newest.releaseNotesURL, releaseNotes: newest.descriptionHTML,
                         downloadURL: newest.enclosureURL, downloadSize: newest.length, edSignature: newest.edSignature, caskToken: nil)
    }

    func checkGitHub(_ app: AppInfo, repo: String) async -> AppUpdate? {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else { return nil }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await session.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String, VersionCompare.isNewer(tag, than: app.version) else { return nil }
        return AppUpdate(app: app, source: .github, newVersion: tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV")),
                         releaseNotesURL: (json["html_url"] as? String).flatMap(URL.init(string:)), releaseNotes: json["body"] as? String,
                         downloadURL: nil, downloadSize: nil, edSignature: nil, caskToken: nil)
    }

    /// cask token → newest version, from `brew outdated --cask --greedy --json=v2`.
    func homebrewOutdated() async -> [String: String] {
        guard PathUtils.which("brew") != nil,
              let out = try? await Shell.run("brew", ["outdated", "--cask", "--greedy", "--json=v2"], timeout: 120),
              let data = out.output.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let casks = json["casks"] as? [[String: Any]] else { return [:] }
        var map: [String: String] = [:]
        for cask in casks {
            if let name = cask["name"] as? String, let version = cask["current_version"] as? String { map[name] = version }
        }
        return map
    }
}

/// Parses Sparkle appcast RSS feeds.
public final class AppcastParser: NSObject, XMLParserDelegate {
    public struct Item: Sendable {
        public var version = ""
        public var shortVersion: String?
        public var minimumSystemVersion: String?
        public var enclosureURL: URL?
        public var length: Int64?
        public var edSignature: String?
        public var releaseNotesURL: URL?
        public var descriptionHTML: String?
    }

    private var items: [Item] = []
    private var current: Item?
    private var text = ""

    public static func parse(_ data: Data) -> [Item] {
        let delegate = AppcastParser()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = false
        parser.delegate = delegate
        parser.parse()
        return delegate.items.filter { !$0.version.isEmpty }
    }

    public func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                       attributes: [String: String] = [:]) {
        text = ""
        if name == "item" { current = Item() }
        if name == "enclosure", current != nil {
            current?.enclosureURL = attributes["url"].flatMap(URL.init(string:))
            current?.length = attributes["length"].flatMap { Int64($0) }
            current?.edSignature = attributes["sparkle:edSignature"]
            if let v = attributes["sparkle:version"] { current?.version = v }
            if let v = attributes["sparkle:shortVersionString"] { current?.shortVersion = v }
        }
    }

    public func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    public func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) { text += String(decoding: CDATABlock, as: UTF8.self) }

    public func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "sparkle:version": current?.version = value
        case "sparkle:shortVersionString": current?.shortVersion = value
        case "sparkle:minimumSystemVersion": current?.minimumSystemVersion = value
        case "sparkle:releaseNotesLink": current?.releaseNotesURL = URL(string: value)
        case "description": current?.descriptionHTML = value
        case "item":
            if let item = current { items.append(item) }
            current = nil
        default: break
        }
    }
}

/// Installs updates. Sparkle downloads are verified (EdDSA + same Team ID) before installation.
public struct UpdateInstaller: Sendable {
    public enum InstallError: Error, LocalizedError {
        case noDownload, signatureInvalid, teamMismatch, unsupportedArchive, noAppInArchive, appStore
        public var errorDescription: String? {
            switch self {
            case .noDownload: "No download is available for this update."
            case .signatureInvalid: "The update's signature is invalid. It was not installed."
            case .teamMismatch: "The update is signed by a different developer. It was not installed."
            case .unsupportedArchive: "This update format is not supported. Open the app to update it."
            case .noAppInArchive: "The download did not contain the app."
            case .appStore: "App Store apps are updated by the App Store."
            }
        }
    }

    public init() {}

    public func install(_ update: AppUpdate, progress: ProgressHandler? = nil) async throws -> String {
        switch update.source {
        case .homebrew:
            guard let token = update.caskToken else { throw InstallError.noDownload }
            let result = try await Shell.run("brew", ["upgrade", "--cask", token], timeout: 1800)
            if !result.succeeded { throw ShellError.failed(result.error.isEmpty ? "brew upgrade failed" : result.error) }
            record(update)
            return result.combined
        case .appStore, .github:
            throw InstallError.appStore
        case .sparkle:
            return try await installSparkle(update, progress: progress)
        }
    }

    private func installSparkle(_ update: AppUpdate, progress: ProgressHandler?) async throws -> String {
        guard let url = update.downloadURL, url.scheme == "https" else { throw InstallError.noDownload }
        progress?(0.1, "Downloading…")
        let (temp, _) = try await URLSession.shared.download(from: url)
        let data = try Data(contentsOf: temp, options: .mappedIfSafe)

        // 1. EdDSA signature against the installed app's SUPublicEDKey.
        if let keyString = Bundle(url: update.app.url)?.infoDictionary?["SUPublicEDKey"] as? String {
            guard let sigString = update.edSignature, let sig = Data(base64Encoded: sigString),
                  let keyData = Data(base64Encoded: keyString),
                  let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData),
                  key.isValidSignature(sig, for: data) else { throw InstallError.signatureInvalid }
        }

        // 2. Extract.
        progress?(0.5, "Verifying…")
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("cleaner-update-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let ext = url.pathExtension.lowercased()
        var newApp: URL?
        if ext == "zip" || ext == "" {
            let archive = work.appendingPathComponent("update.zip")
            try FileManager.default.moveItem(at: temp, to: archive)
            let unzip = try await Shell.run("ditto", ["-x", "-k", archive.path, work.path])
            guard unzip.succeeded else { throw ShellError.failed("Could not extract the update: \(unzip.error)") }
            newApp = findApp(in: work)
        } else if ext == "dmg" {
            let dmg = work.appendingPathComponent("update.dmg")
            try FileManager.default.moveItem(at: temp, to: dmg)
            let mount = work.appendingPathComponent("mnt")
            let attach = try await Shell.run("hdiutil", ["attach", "-nobrowse", "-readonly", "-mountpoint", mount.path, dmg.path])
            guard attach.succeeded else { throw ShellError.failed("Could not open the update disk image: \(attach.error)") }
            defer { _ = try? Shell.runSync("hdiutil", ["detach", mount.path, "-force"]) }
            if let app = findApp(in: mount) {
                let copy = work.appendingPathComponent(app.lastPathComponent)
                let copied = try await Shell.run("ditto", [app.path, copy.path])
                guard copied.succeeded else { throw ShellError.failed("Could not copy the update: \(copied.error)") }
                newApp = copy
            }
        } else {
            throw InstallError.unsupportedArchive
        }
        guard let newApp else { throw InstallError.noAppInArchive }

        // 3. Code signature must be valid and from the same team.
        let status = CodeSignature.status(of: newApp)
        guard status.isTrusted else { throw InstallError.signatureInvalid }
        guard CodeSignature.teamID(of: newApp) == update.app.teamID else { throw InstallError.teamMismatch }

        // 4. Replace (old bundle to Trash for undo) and relaunch if it was running.
        progress?(0.8, "Installing…")
        let wasRunning = RunningApps.isRunning(update.app.bundleID)
        if wasRunning { await RunningApps.quit(update.app.bundleID) }
        var trashed: NSURL?
        try FileManager.default.trashItem(at: update.app.url, resultingItemURL: &trashed)
        let installed = try? await Shell.run("ditto", [newApp.path, update.app.url.path])
        guard installed?.succeeded == true else {
            // Put the old version back so a failed copy never leaves the user without the app.
            try? FileManager.default.removeItem(at: update.app.url)
            if let trashed = trashed as URL? { try? FileManager.default.moveItem(at: trashed, to: update.app.url) }
            throw ShellError.failed("Could not install the update: \(installed?.error ?? "copy failed")")
        }
        if wasRunning { _ = try? await Shell.run("open", [update.app.url.path]) }
        record(update)
        progress?(1, "Updated")
        return "Updated \(update.app.name) to \(update.newVersion)"
    }

    private func findApp(in dir: URL) -> URL? {
        let contents = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        if let app = contents.first(where: { $0.pathExtension == "app" }) { return app }
        for sub in contents where sub.hasDirectoryPath { if let app = findApp(in: sub) { return app } }
        return nil
    }

    private func record(_ update: AppUpdate) {
        HistoryStore.append(HistoryEvent(module: .updater, summary: "Updated \(update.app.name) to \(update.newVersion)"))
    }
}
