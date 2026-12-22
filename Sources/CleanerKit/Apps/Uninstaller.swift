import AppKit

/// Uninstall, reset, leftovers, unused apps and installers (docs/features/02-app-uninstaller.md).
public struct Uninstaller: Sendable {
    public var executor: CleanupExecutor

    public init(executor: CleanupExecutor = CleanupExecutor()) {
        self.executor = executor
    }

    public enum UninstallError: Error, LocalizedError {
        case runningFromDiskImage, couldNotQuit(String), systemApp
        public var errorDescription: String? {
            switch self {
            case .runningFromDiskImage: "This app runs from a disk image. Eject the image instead."
            case let .couldNotQuit(name): "\(name) could not be quit."
            case .systemApp: "Apps that are part of macOS cannot be removed."
            }
        }
    }

    /// Removes the selected files of an app. When `includeBundle` is false this is a "reset".
    public func uninstall(_ app: AppInfo, files: [RelatedFile], includeBundle: Bool) async throws -> CleanupReport {
        if app.url.path.hasPrefix("/System/") { throw UninstallError.systemApp }
        if app.url.path.hasPrefix("/Volumes/") { throw UninstallError.runningFromDiskImage }

        if !NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty {
            guard await RunningApps.quit(app.bundleID) else { throw UninstallError.couldNotQuit(app.name) }
        }

        // Unload launch agents/daemons before removing their plists.
        for file in files where [.launchAgents, .launchDaemons].contains(file.kind) {
            guard let label = LaunchPlist.label(file.item.url) else { continue }
            if file.kind == .launchAgents && !file.requiresRoot {
                _ = try? await Shell.run("launchctl", ["bootout", "gui/\(getuid())/\(label)"])
            } else {
                _ = await executor.helper.launchctl("bootout", label: label)
            }
        }

        var requests: [CleanupRequest] = []
        if includeBundle, let bundle = FileItem.make(app.url) {
            requests.append(CleanupRequest(items: [bundle], ruleID: "uninstall.\(app.bundleID)",
                                           requiresRoot: !FileManager.default.isWritableFile(atPath: app.url.deletingLastPathComponent().path)))
        }
        let user = files.filter { !$0.requiresRoot && $0.kind != .receipts }.map(\.item)
        let root = files.filter { $0.requiresRoot || $0.kind == .receipts }.map(\.item)
        if !user.isEmpty { requests.append(CleanupRequest(items: user, ruleID: "uninstall.\(app.bundleID)")) }
        if !root.isEmpty { requests.append(CleanupRequest(items: root, ruleID: "uninstall.\(app.bundleID)", requiresRoot: true)) }

        let report = await executor.execute(requests, label: includeBundle ? "uninstall" : "reset")
        HistoryStore.append(HistoryEvent(module: .uninstaller,
                                         summary: includeBundle ? "Uninstalled \(app.name)" : "Reset \(app.name)",
                                         freedBytes: report.freedBytes, itemCount: report.removedCount, session: report.session))
        return report
    }

    /// Uninstall via `brew uninstall --cask --zap` for Homebrew apps.
    public func uninstallWithHomebrew(_ app: AppInfo) async throws -> ShellResult {
        guard let cask = app.homebrewCask else { throw ShellError.notFound("cask") }
        let result = try await Shell.run("brew", ["uninstall", "--cask", "--zap", cask], timeout: 600)
        HistoryStore.append(HistoryEvent(module: .uninstaller, summary: "Uninstalled \(app.name) with Homebrew",
                                         freedBytes: result.succeeded ? app.bundleSize : 0, itemCount: 1))
        return result
    }
}

/// Orphaned files of apps that are no longer installed.
public enum LeftoversScanner {
    public static func scan(installed: [AppInfo]) -> [RelatedFile] {
        var known = Set<String>()
        for app in installed { AppIdentifiers.of(app).bundleIDs.forEach { known.insert($0) } }
        // Running processes and system apps also count as installed.
        NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier).forEach { known.insert($0.lowercased()) }
        for dir in ["/System/Applications", "/System/Applications/Utilities", "/System/Library/CoreServices"] {
            for url in AppInventory.appBundles(in: URL(fileURLWithPath: dir)) {
                if let id = Bundle(url: url)?.bundleIdentifier { known.insert(id.lowercased()) }
            }
        }
        // Every dot-prefix of the known ids ("com.foo", "com.foo.bar", …) so each entry is checked with a
        // few set lookups instead of comparing it against every known id.
        var knownPrefixes = Set<String>()
        for id in known {
            var prefix = ""
            for part in id.split(separator: ".") {
                prefix = prefix.isEmpty ? String(part) : prefix + "." + part
                knownPrefixes.insert(prefix)
            }
        }
        let knownTeams = Set(installed.compactMap { $0.teamID?.lowercased() })

        var results: [RelatedFile] = []
        let fm = FileManager.default
        // Constant, known-valid pattern.
        // swiftlint:disable:next force_try
        let bundleIDPattern = try! NSRegularExpression(pattern: #"^(?:group\.|[a-z0-9]{10}\.)?((?:[a-z0-9-]+\.){2,}[a-z0-9-]+)"#)

        for location in RelatedFilesFinder.locations where location.kind != .receipts {
            guard let entries = try? fm.contentsOfDirectory(atPath: location.path) else { continue }
            for entry in entries where !entry.hasPrefix(".") {
                let lower = entry.lowercased()
                if lower.hasPrefix("com.apple.") || lower.hasPrefix("group.com.apple.") || lower.contains(".apple.") { continue }
                let range = NSRange(lower.startIndex..., in: lower)
                guard let match = bundleIDPattern.firstMatch(in: lower, range: range),
                      let idRange = Range(match.range(at: 1), in: lower) else { continue }
                var candidate = String(lower[idRange])
                for ext in [".plist", ".savedstate", ".binarycookies", ".helper"] where candidate.hasSuffix(ext) {
                    candidate = String(candidate.dropLast(ext.count))
                }
                // Installed if any known id equals or is a prefix of the candidate (or vice versa).
                // Known id equal to or a dot-prefix of the candidate:
                var installedMatch = false
                var prefix = ""
                for part in candidate.split(separator: ".") {
                    prefix = prefix.isEmpty ? String(part) : prefix + "." + part
                    if known.contains(prefix) { installedMatch = true; break }
                }
                // …or the candidate is a dot-prefix of a known id.
                if !installedMatch, knownPrefixes.contains(candidate) { installedMatch = true }
                if installedMatch { continue }
                // Team-prefixed group containers of installed vendors are kept.
                if location.kind == .groupContainers, let team = lower.split(separator: ".").first, knownTeams.contains(String(team)) { continue }
                // Launch items whose program still exists are not leftovers.
                if [.launchAgents, .launchDaemons].contains(location.kind),
                   let program = LaunchPlist.programPath(URL(fileURLWithPath: location.path).appendingPathComponent(entry)),
                   fm.fileExists(atPath: program) { continue }

                let url = URL(fileURLWithPath: location.path).appendingPathComponent(entry)
                guard SafetyGuard.isAllowed(url), let item = FileItem.make(url) else { continue }
                let confidence: RelatedFile.Confidence = candidate.split(separator: ".").count >= 3 ? .strong : .weak
                results.append(RelatedFile(item: item, kind: location.kind, confidence: confidence,
                                           requiresRoot: location.root && !fm.isWritableFile(atPath: url.path)))
            }
        }
        return results.sorted { $0.item.size > $1.item.size }
    }
}

/// Installer files left in Downloads and on the Desktop.
public enum InstallersScanner {
    public struct Installer: Identifiable, Sendable, Hashable {
        public var id: String { item.id }
        public let item: FileItem
        public let matchingInstalledApp: String?
    }

    public static func scan(installed: [AppInfo]) -> [Installer] {
        let folders = [PathUtils.home.appendingPathComponent("Downloads"), PathUtils.home.appendingPathComponent("Desktop")]
        let names = installed.map { $0.name.lowercased().replacingOccurrences(of: " ", with: "") }
        var results: [Installer] = []
        for folder in folders {
            guard let e = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil,
                                                         options: [.skipsPackageDescendants, .skipsHiddenFiles]) else { continue }
            for case let url as URL in e where ["dmg", "pkg", "mpkg", "iso", "xip"].contains(url.pathExtension.lowercased()) {
                guard let item = FileItem.make(url) else { continue }
                let base = url.deletingPathExtension().lastPathComponent.lowercased().replacingOccurrences(of: " ", with: "")
                let match = names.firstIndex { !$0.isEmpty && base.hasPrefix($0) }.map { installed[$0].name }
                results.append(Installer(item: item, matchingInstalledApp: match))
            }
        }
        return results.sorted { $0.item.size > $1.item.size }
    }
}

/// Smart Care check for applications (unused apps + leftovers).
public struct ApplicationsHealthCheck: HealthCheck {
    public let id = "apps"
    public let title = "Applications"
    public init() {}

    public func run(progress: @escaping ProgressHandler) async -> CheckResult {
        let apps = await AppInventory.scan(progress: progress)
        let unused = apps.filter { $0.isUnused && $0.source != .apple }
        let leftovers = LeftoversScanner.scan(installed: apps).filter { $0.confidence == .strong }
        var recs: [Recommendation] = []
        if !unused.isEmpty {
            let bytes = unused.reduce(0) { $0 + $1.bundleSize }
            recs.append(Recommendation(id: "apps.unused", title: "\(Plural.count(unused.count, "app")) not used in \(SettingsStore.load().unusedAppDays) days",
                                       detail: unused.prefix(4).map(\.name).joined(separator: ", "), module: .uninstaller, bytes: bytes))
        }
        if !leftovers.isEmpty {
            let bytes = leftovers.reduce(0) { $0 + $1.item.size }
            recs.append(Recommendation(id: "apps.leftovers", title: "Leftovers of removed apps",
                                       detail: "\(Plural.count(leftovers.count, "item")), \(ByteFormat.string(bytes))", module: .uninstaller, bytes: bytes))
        }
        if SettingsStore.load().updateChecksEnabled {
            let updates = await UpdateChecker().check(apps)
            if !updates.isEmpty {
                recs.append(Recommendation(id: "apps.updates", title: "\(Plural.count(updates.count, "app update")) available",
                                           detail: updates.prefix(4).map(\.app.name).joined(separator: ", "),
                                           severity: .warning, module: .updater, count: updates.count))
            }
        }
        return CheckResult(checkID: id, title: title,
                           headline: recs.isEmpty ? "Apps look good" : Plural.count(recs.count, "suggestion"),
                           recommendations: recs)
    }
}
