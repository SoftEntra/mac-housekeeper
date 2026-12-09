import AppKit
import Security

/// An installed application.
public struct AppInfo: Identifiable, Sendable, Hashable {
    public enum Source: String, Sendable, CaseIterable {
        case appStore = "App Store", homebrew = "Homebrew", setapp = "Setapp", apple = "Apple", direct = "Direct"
    }
    public enum Architecture: String, Sendable { case appleSilicon = "Apple Silicon", intel = "Intel", universal = "Universal", unknown = "Unknown" }

    public var id: String { url.path }
    public let url: URL
    public let name: String
    public let bundleID: String
    public let version: String
    public let build: String
    public let teamID: String?
    public let source: Source
    public let bundleSize: Int64
    public let lastUsed: Date?
    public let architecture: Architecture
    public let homebrewCask: String?
    public let sparkleFeed: URL?
    public let minimumSystemVersion: String?

    public var isUnused: Bool {
        guard let lastUsed else { return false }
        return lastUsed < Date().addingTimeInterval(-Double(SettingsStore.load().unusedAppDays) * 86_400)
    }

    @MainActor public var icon: NSImage { NSWorkspace.shared.icon(forFile: url.path) }
}

/// Discovers installed apps (docs/features/02-app-uninstaller.md).
public enum AppInventory {
    public static var searchFolders: [URL] {
        [URL(fileURLWithPath: "/Applications"), URL(fileURLWithPath: "/Applications/Utilities"),
         PathUtils.home.appendingPathComponent("Applications"),
         URL(fileURLWithPath: "/Applications/Setapp")]
    }

    /// `measureSizes: false` skips walking every bundle (bundleSize is then 0) for callers that only need identifiers.
    public static func scan(measureSizes: Bool = true, progress: ProgressHandler? = nil) async -> [AppInfo] {
        let bundles = searchFolders.flatMap(appBundles(in:))
        let casks = await homebrewCasks()
        let total = Double(max(bundles.count, 1))
        let counter = Counter()
        return await withTaskGroup(of: AppInfo?.self) { group in
            for url in bundles {
                group.addTask {
                    let info = load(url, casks: casks, measureSize: measureSizes)
                    let done = await counter.increment()
                    progress?(Double(done) / total, url.lastPathComponent)
                    return info
                }
            }
            var apps: [AppInfo] = []
            for await app in group { if let app { apps.append(app) } }
            return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    static func appBundles(in folder: URL) -> [URL] {
        guard let contents = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return [] }
        var result: [URL] = []
        for url in contents {
            if url.pathExtension == "app" { result.append(url) } else if url.hasDirectoryPath || (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                    url.lastPathComponent != "Utilities", folder.path == "/Applications" {
                // One level of sub-folders (e.g. /Applications/Microsoft Office/…)
                let nested = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
                result += nested.filter { $0.pathExtension == "app" }
            }
        }
        return result
    }

    /// Loads one app bundle.
    public static func load(_ url: URL, casks: [String: String] = [:], measureSize: Bool = true) -> AppInfo? {
        guard let bundle = Bundle(url: url), let info = bundle.infoDictionary,
              let bundleID = bundle.bundleIdentifier else { return nil }
        let name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let teamID = CodeSignature.teamID(of: url)
        let source: AppInfo.Source
        if bundleID.hasPrefix("com.apple.") && teamID == nil {
            source = .apple
        } else if FileManager.default.fileExists(atPath: url.appendingPathComponent("Contents/_MASReceipt/receipt").path) {
            source = .appStore
        } else if casks[url.lastPathComponent] != nil {
            source = .homebrew
        } else if url.path.hasPrefix("/Applications/Setapp/") {
            source = .setapp
        } else {
            source = .direct
        }

        var feed: URL?
        if let feedString = info["SUFeedURL"] as? String { feed = URL(string: feedString) }

        return AppInfo(url: url, name: name, bundleID: bundleID,
                       version: (info["CFBundleShortVersionString"] as? String) ?? "",
                       build: (info["CFBundleVersion"] as? String) ?? "",
                       teamID: teamID, source: source,
                       bundleSize: measureSize ? FileSizer.allocatedSize(of: url) : 0,
                       lastUsed: lastUsedDate(url),
                       architecture: architecture(bundle),
                       homebrewCask: casks[url.lastPathComponent],
                       sparkleFeed: feed,
                       minimumSystemVersion: info["LSMinimumSystemVersion"] as? String)
    }

    /// Spotlight's last-used date. An app that was never opened counts from the day it was added.
    /// The access date is not used: scanning a bundle (including our own scans) updates it.
    public static func lastUsedDate(_ url: URL) -> Date? {
        if let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) {
            if let date = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date { return date }
            if let date = MDItemCopyAttribute(item, kMDItemDateAdded) as? Date { return date }
        }
        return (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate
    }

    static func architecture(_ bundle: Bundle) -> AppInfo.Architecture {
        guard let archs = bundle.executableArchitectures?.map(\.intValue) else { return .unknown }
        let arm = archs.contains(NSBundleExecutableArchitectureARM64)
        let intel = archs.contains(NSBundleExecutableArchitectureX86_64)
        switch (arm, intel) {
        case (true, true): return .universal
        case (true, false): return .appleSilicon
        case (false, true): return .intel
        default: return .unknown
        }
    }

    /// Maps "Foo.app" → cask token for Homebrew-installed apps.
    public static func homebrewCasks() async -> [String: String] {
        var map: [String: String] = [:]
        let roots = ["/opt/homebrew/Caskroom", "/usr/local/Caskroom"]
        for root in roots {
            guard let tokens = try? FileManager.default.contentsOfDirectory(atPath: root) else { continue }
            for token in tokens {
                let tokenDir = (root as NSString).appendingPathComponent(token)
                guard let versions = try? FileManager.default.contentsOfDirectory(atPath: tokenDir) else { continue }
                for version in versions where !version.hasPrefix(".") {
                    let vDir = (tokenDir as NSString).appendingPathComponent(version)
                    for file in (try? FileManager.default.contentsOfDirectory(atPath: vDir)) ?? [] where file.hasSuffix(".app") {
                        map[file] = token
                    }
                }
            }
        }
        return map
    }
}

/// Code signature helpers built on Security.framework.
public enum CodeSignature {
    public enum Status: String, Sendable {
        case apple = "Apple", notarized = "Notarized", developerID = "Developer ID", appStore = "App Store",
             adHoc = "Ad-hoc", unsigned = "Unsigned", invalid = "Invalid"
        public var isTrusted: Bool { [.apple, .notarized, .developerID, .appStore].contains(self) }
    }

    static func staticCode(_ url: URL) -> SecStaticCode? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess else { return nil }
        return code
    }

    public static func teamID(of url: URL) -> String? {
        guard let code = staticCode(url) else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dict = info as? [String: Any] else { return nil }
        return dict[kSecCodeInfoTeamIdentifier as String] as? String
    }

    public static func signingIdentifier(of url: URL) -> String? {
        guard let code = staticCode(url) else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dict = info as? [String: Any] else { return nil }
        return dict[kSecCodeInfoIdentifier as String] as? String
    }

    public static func status(of url: URL) -> Status {
        guard let code = staticCode(url) else { return .unsigned }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures)
        let validity = SecStaticCodeCheckValidityWithErrors(code, flags, nil, nil)
        if validity == errSecCSUnsigned { return .unsigned }
        guard validity == errSecSuccess else { return .invalid }

        if satisfies(code, "anchor apple") { return .apple }
        if satisfies(code, "anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.9] exists") { return .appStore }
        if satisfies(code, "notarized") { return .notarized }
        if satisfies(code, "anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists") {
            return .developerID
        }
        return .adHoc
    }

    static func satisfies(_ code: SecStaticCode, _ requirementText: String) -> Bool {
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(requirementText as CFString, [], &requirement) == errSecSuccess,
              let requirement else { return false }
        return SecStaticCodeCheckValidity(code, [], requirement) == errSecSuccess
    }
}
