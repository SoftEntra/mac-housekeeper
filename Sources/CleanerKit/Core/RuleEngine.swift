import Foundation

/// Result of evaluating one rule.
public struct RuleScanResult: Identifiable, Sendable, Hashable {
    public var id: String { rule.id }
    public let rule: Rule
    public var items: [FileItem]
    /// Set when the rule could not run (e.g. app is open, needs helper).
    public var blockedReason: String?
    /// Estimated bytes freed by a command rule.
    public var estimatedCommandSize: Int64

    public var totalSize: Int64 { rule.action == .command ? estimatedCommandSize : items.totalSize }
    public var isEmpty: Bool { rule.action == .command ? false : items.isEmpty }
}

/// Evaluates rules against the file system. Never modifies anything.
public struct RuleEngine: Sendable {
    public var includeExpert: Bool
    public var userExclusions: [String]
    public var isAppRunning: @Sendable (String) -> Bool

    public init(includeExpert: Bool = false, userExclusions: [String] = [],
                isAppRunning: @escaping @Sendable (String) -> Bool = RunningApps.isRunning) {
        self.includeExpert = includeExpert
        self.userExclusions = userExclusions
        self.isAppRunning = isAppRunning
    }

    /// Scans many rules concurrently.
    public func scan(_ rules: [Rule], progress: (@Sendable (Double, String) -> Void)? = nil) async -> [RuleScanResult] {
        let applicable = rules.filter { $0.isApplicable && (includeExpert || $0.safety != .expert) }
        let total = Double(max(applicable.count, 1))
        let counter = Counter()
        return await withTaskGroup(of: (Int, RuleScanResult).self) { group in
            for (index, rule) in applicable.enumerated() {
                group.addTask {
                    let result = self.scan(rule)
                    let done = await counter.increment()
                    progress?(Double(done) / total, rule.name)
                    return (index, result)
                }
            }
            var results: [(Int, RuleScanResult)] = []
            for await r in group where !Task.isCancelled { results.append(r) }
            return results.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    /// Scans a single rule synchronously.
    public func scan(_ rule: Rule) -> RuleScanResult {
        var result = RuleScanResult(rule: rule, items: [], blockedReason: nil, estimatedCommandSize: 0)
        if let running = rule.requiresAppClosed.first(where: isAppRunning) {
            result.blockedReason = "Quit \(RunningApps.displayName(for: running)) to clean this"
        }

        if rule.action == .command {
            let paths = rule.command?.sizePaths ?? rule.targets.map(\.path)
            result.estimatedCommandSize = paths.flatMap(PathUtils.glob).reduce(0) { $0 + FileSizer.allocatedSize(of: $1) }
            return result
        }

        // Collect candidate paths first, then measure them concurrently.
        var candidates: [(URL, RuleTarget)] = []
        var seen = Set<String>()
        let exclusions = Exclusions(rule.exclude + userExclusions)
        for target in rule.targets {
            for url in PathUtils.glob(target.path) {
                let expanded: [URL] = (target.recursive ?? false) ? Self.filesUnder(url) : [url]
                for candidate in expanded where seen.insert(candidate.path).inserted {
                    guard !exclusions.contains(candidate.path), SafetyGuard.isAllowed(candidate) else { continue }
                    candidates.append((candidate, target))
                }
            }
        }
        let measured = UnsafeMutableBufferPointer<FileItem?>.allocate(capacity: candidates.count)
        measured.initialize(repeating: nil)
        defer { measured.deallocate() }
        nonisolated(unsafe) let out = measured.baseAddress
        let isPrivacy = rule.category == .privacy
        let frozen = candidates
        DispatchQueue.concurrentPerform(iterations: frozen.count) { i in
            let (candidate, target) = frozen[i]
            guard let item = FileItem.make(candidate) else { return }
            if let days = target.minAgeDays, days > 0 {
                let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
                guard let modified = item.modified, modified < cutoff else { return }
            }
            if let minSize = target.minSize, item.size < minSize { return }
            if item.size == 0 && !item.isDirectory && !isPrivacy { return }
            out?[i] = item
        }
        let items = measured.compactMap { $0 }
        result.items = items.sorted { $0.size > $1.size }
        return result
    }

    /// Exclusion patterns expanded once per rule scan instead of once per candidate path.
    struct Exclusions {
        private let globs: [String]
        private let folderPrefixes: [String]

        init(_ patterns: [String]) {
            globs = patterns.flatMap { PathUtils.expandBraces(PathUtils.expand($0)) }
            folderPrefixes = patterns.map { PathUtils.expand($0) + "/" }
        }

        func contains(_ path: String) -> Bool {
            if globs.isEmpty { return false }
            return globs.contains { fnmatch($0, path, 0) == 0 } || folderPrefixes.contains { path.hasPrefix($0) }
        }
    }

    private static func filesUnder(_ url: URL) -> [URL] {
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey],
                                                     options: [.skipsPackageDescendants]) else { return [] }
        var files: [URL] = []
        for case let file as URL in e where (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
            files.append(file)
        }
        return files
    }
}

/// Small actor used to count finished tasks for progress reporting.
actor Counter {
    private var value = 0
    func increment() -> Int { value += 1; return value }
}
