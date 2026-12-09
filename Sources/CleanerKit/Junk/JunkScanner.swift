import AppKit

/// System Junk module (docs/features/01-system-junk.md).
public struct JunkScanner: Sendable {
    public var settings: CleanerSettings

    public init(settings: CleanerSettings = SettingsStore.load()) {
        self.settings = settings
    }

    /// All junk rules: user, system, trash, downloads, developer and browser caches.
    public static func rules() -> [Rule] {
        let junk = (try? RuleLoader.load("junk")) ?? []
        let browsers = (try? RuleLoader.load("browsers")) ?? []
        return junk + browsers
    }

    public func scan(progress: ProgressHandler? = nil) async -> [RuleScanResult] {
        let engine = RuleEngine(includeExpert: settings.expertMode, userExclusions: settings.excludedPaths)
        let scanner = self
        async let broken = Task.detached(priority: .userInitiated) { scanner.brokenPreferences() }.value
        var results = await engine.scan(Self.rules(), progress: progress)
        let running = Self.runningBundleIDs()
        // Running-app guard for per-app cache folders named after bundle ids.
        for index in results.indices where results[index].rule.id.hasPrefix("user.") {
            results[index].items.removeAll { item in
                running.contains { item.name == $0 || item.path.contains("/Containers/\($0)/") }
            }
        }
        results.append(await broken)
        return results.filter { !$0.isEmpty || $0.blockedReason != nil }
    }

    /// Preference files that fail to parse.
    func brokenPreferences() -> RuleScanResult {
        let rule = Rule(id: "user.broken-preferences", name: "Broken Preferences", category: .user,
                        description: "Preference files that are damaged and cannot be read. Apps recreate them with default settings.",
                        safety: .review)
        let dir = PathUtils.library.appendingPathComponent("Preferences")
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        let broken = files.filter { $0.pathExtension == "plist" }.filter { url in
            guard let data = try? Data(contentsOf: url) else { return false }
            if data.isEmpty { return true }
            return (try? PropertyListSerialization.propertyList(from: data, format: nil)) == nil
        }.compactMap(FileItem.make)
        return RuleScanResult(rule: rule, items: broken, blockedReason: nil, estimatedCommandSize: 0)
    }

    static func runningBundleIDs() -> [String] {
        NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
    }

    /// Default selection: every item of `safe` rules that is not blocked.
    public static func defaultSelection(_ results: [RuleScanResult]) -> Set<String> {
        var selected = Set<String>()
        for result in results where result.rule.safety == .safe && result.blockedReason == nil {
            if result.rule.action == .command { selected.insert(result.rule.id) }
            else { result.items.forEach { selected.insert($0.id) } }
        }
        return selected
    }
}

/// Smart Care check for junk.
public struct JunkHealthCheck: HealthCheck {
    public let id = "junk"
    public let title = "Cleanup"
    public init() {}

    public func run(progress: @escaping ProgressHandler) async -> CheckResult {
        let results = await JunkScanner().scan(progress: progress)
        let safe = results.filter { $0.rule.safety == .safe && $0.blockedReason == nil && $0.rule.action != .command }
        let safeBytes = safe.reduce(0) { $0 + $1.totalSize }
        let reviewBytes = results.filter { $0.rule.safety != .safe }.reduce(0) { $0 + $1.totalSize }
        var recs: [Recommendation] = []
        if reviewBytes > 100_000_000 {
            recs.append(Recommendation(id: "junk.review", title: "\(ByteFormat.string(reviewBytes)) more to review",
                                       detail: "Trash, installers, system caches and developer data need your review.",
                                       module: .junk, bytes: reviewBytes))
        }
        return CheckResult(checkID: id, title: title,
                           headline: safeBytes > 0 ? "\(ByteFormat.string(safeBytes)) of junk" : "No junk found",
                           reclaimableBytes: safeBytes, recommendations: recs, safeJunk: safe)
    }
}
