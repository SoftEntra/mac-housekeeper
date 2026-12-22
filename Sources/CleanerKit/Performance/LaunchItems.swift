import AppKit

/// Something that runs automatically (docs/features/08-performance.md).
public struct LaunchItem: Identifiable, Sendable, Hashable {
    public enum Kind: String, Sendable, CaseIterable {
        case loginItem = "Login Item", userAgent = "Launch Agent (User)", globalAgent = "Launch Agent (All Users)",
             daemon = "Launch Daemon", helper = "Privileged Helper"
    }
    public var id: String { "\(kind.rawValue)|\(label)|\(plistURL?.path ?? "")" }
    public let label: String
    public let kind: Kind
    public let plistURL: URL?
    public let programPath: String?
    public let ownerApp: URL?
    public let signature: CodeSignature.Status?
    public let isLoaded: Bool
    public let isDisabled: Bool
    public let isOrphan: Bool
    public let runAtLoad: Bool
    public let added: Date?

    public var displayName: String {
        if let ownerApp { return ownerApp.deletingPathExtension().lastPathComponent }
        return label
    }
    public var requiresRoot: Bool { kind != .userAgent && kind != .loginItem }
}

public enum LaunchItemsScanner {
    /// Lists launch agents, daemons, helpers and legacy login items.
    public static func scan() async -> [LaunchItem] {
        let uid = getuid()
        let disabledUser = await disabledLabels(domain: "gui/\(uid)")
        let disabledSystem = await disabledLabels(domain: "system")
        let loadedUser = await loadedLabels()

        var items: [LaunchItem] = []
        let dirs: [(String, LaunchItem.Kind)] = [
            (PathUtils.library.appendingPathComponent("LaunchAgents").path, .userAgent),
            ("/Library/LaunchAgents", .globalAgent),
            ("/Library/LaunchDaemons", .daemon),
        ]
        for (dir, kind) in dirs {
            for file in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where file.hasSuffix(".plist") {
                let url = URL(fileURLWithPath: dir).appendingPathComponent(file)
                let dict = LaunchPlist.dictionary(url) ?? [:]
                let label = (dict["Label"] as? String) ?? url.deletingPathExtension().lastPathComponent
                let program = LaunchPlist.programPath(url)
                let disabled = (kind == .daemon ? disabledSystem : disabledUser).contains(label) || (dict["Disabled"] as? Bool ?? false)
                items.append(LaunchItem(
                    label: label, kind: kind, plistURL: url, programPath: program,
                    ownerApp: program.flatMap(owningApp(of:)),
                    signature: program.flatMap { FileManager.default.fileExists(atPath: $0) ? CodeSignature.status(of: URL(fileURLWithPath: $0)) : nil },
                    isLoaded: kind == .daemon ? false : loadedUser.contains(label),
                    isDisabled: disabled,
                    isOrphan: program.map { !FileManager.default.fileExists(atPath: $0) } ?? false,
                    runAtLoad: dict["RunAtLoad"] as? Bool ?? false,
                    added: (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate))
            }
        }
        for file in (try? FileManager.default.contentsOfDirectory(atPath: "/Library/PrivilegedHelperTools")) ?? [] {
            let path = "/Library/PrivilegedHelperTools/\(file)"
            let daemonExists = items.contains { $0.programPath == path }
            items.append(LaunchItem(label: file, kind: .helper, plistURL: nil, programPath: path, ownerApp: nil,
                                    signature: CodeSignature.status(of: URL(fileURLWithPath: path)),
                                    isLoaded: false, isDisabled: false, isOrphan: !daemonExists, runAtLoad: false,
                                    added: (try? URL(fileURLWithPath: path).resourceValues(forKeys: [.creationDateKey]))?.creationDate))
        }
        items += await legacyLoginItems()
        return items.sorted { ($0.kind.rawValue, $0.displayName) < ($1.kind.rawValue, $1.displayName) }
    }

    /// Identifiers of the launch agent and daemon plists, read from disk only. Used to notice new
    /// background items cheaply; unlike `scan()` it runs no tools and validates no signatures.
    public static func plistIdentifiers() -> Set<String> {
        let dirs = [PathUtils.library.appendingPathComponent("LaunchAgents").path, "/Library/LaunchAgents", "/Library/LaunchDaemons"]
        var ids = Set<String>()
        for dir in dirs {
            for file in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where file.hasSuffix(".plist") {
                ids.insert("\(dir)/\(file)")
            }
        }
        return ids
    }

    static func owningApp(of program: String) -> URL? {
        guard let range = program.range(of: ".app/") else { return nil }
        return URL(fileURLWithPath: String(program[..<range.lowerBound]) + ".app")
    }

    static func disabledLabels(domain: String) async -> Set<String> {
        guard let out = try? await Shell.run("launchctl", ["print-disabled", domain]) else { return [] }
        var result = Set<String>()
        for line in out.output.components(separatedBy: "\n") where line.contains("=> disabled") || line.contains("=> true") {
            let parts = line.trimmingCharacters(in: .whitespaces).components(separatedBy: "\"")
            if parts.count >= 2 { result.insert(parts[1]) }
        }
        return result
    }

    static func loadedLabels() async -> Set<String> {
        guard let out = try? await Shell.run("launchctl", ["list"]) else { return [] }
        return Set(out.output.components(separatedBy: "\n").dropFirst().compactMap {
            $0.split(separator: "\t").last.map(String.init)
        })
    }

    /// Legacy login items through System Events (needs the Automation permission).
    static func legacyLoginItems() async -> [LaunchItem] {
        let script = "tell application \"System Events\" to get the path of every login item"
        guard let out = try? await Shell.run("osascript", ["-e", script], timeout: 10), out.succeeded else { return [] }
        // Items whose target was deleted report "missing value" instead of a path.
        return out.output.components(separatedBy: ", ")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.hasPrefix("/") }
            .map { path in
            LaunchItem(label: URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent, kind: .loginItem,
                       plistURL: nil, programPath: path, ownerApp: path.hasSuffix(".app") ? URL(fileURLWithPath: path) : nil,
                       signature: CodeSignature.status(of: URL(fileURLWithPath: path)), isLoaded: true, isDisabled: false,
                       isOrphan: !FileManager.default.fileExists(atPath: path), runAtLoad: true, added: nil)
        }
    }

    // MARK: Actions

    public static func setEnabled(_ item: LaunchItem, enabled: Bool) async -> ShellResult {
        let fail = ShellResult(status: -1, output: "", error: "Not supported for this item")
        switch item.kind {
        case .userAgent, .globalAgent:
            let domain = "gui/\(getuid())"
            let result = (try? await Shell.run("launchctl", [enabled ? "enable" : "disable", "\(domain)/\(item.label)"])) ?? fail
            if enabled, let plist = item.plistURL {
                _ = try? await Shell.run("launchctl", ["bootstrap", domain, plist.path])
            } else if !enabled {
                _ = try? await Shell.run("launchctl", ["bootout", "\(domain)/\(item.label)"])
            }
            return result
        case .daemon:
            let result = await HelperClient.shared.launchctl(enabled ? "enable" : "disable", label: item.label)
            if !enabled { _ = await HelperClient.shared.launchctl("bootout", label: item.label) }
            return result
        case .loginItem:
            guard !enabled else { return fail }
            let name = item.label.replacingOccurrences(of: "\"", with: "")
            return (try? await Shell.run("osascript", ["-e", "tell application \"System Events\" to delete login item \"\(name)\""])) ?? fail
        case .helper:
            return fail
        }
    }

    /// Disables and removes an item (plist to Trash; helpers via the privileged helper).
    public static func remove(_ item: LaunchItem) async -> CleanupReport {
        _ = await setEnabled(item, enabled: false)
        var files: [FileItem] = []
        if let plist = item.plistURL, let f = FileItem.make(plist) { files.append(f) }
        if item.kind == .helper, let program = item.programPath, let f = FileItem.make(URL(fileURLWithPath: program)) { files.append(f) }
        return await CleanupExecutor().execute([CleanupRequest(items: files, ruleID: "launch.\(item.label)",
                                                               requiresRoot: item.requiresRoot)], label: "launch-item")
    }
}

/// Smart Care check for performance.
public struct PerformanceHealthCheck: HealthCheck {
    public let id = "performance"
    public let title = "Performance"
    public init() {}

    public func run(progress: @escaping ProgressHandler) async -> CheckResult {
        progress(0.2, "Checking login items…")
        let items = await LaunchItemsScanner.scan()
        let active = items.filter { !$0.isDisabled && $0.kind != .helper }
        let orphans = items.filter(\.isOrphan)
        var recs: [Recommendation] = []
        if !orphans.isEmpty {
            recs.append(Recommendation(id: "perf.orphans", title: Plural.count(orphans.count, "broken launch item"),
                                       detail: "They point to programs that no longer exist.", severity: .warning, module: .loginItems,
                                       count: orphans.count))
        }
        let unsigned = active.filter { $0.signature == .unsigned || $0.signature == .invalid }
        if !unsigned.isEmpty {
            recs.append(Recommendation(id: "perf.unsigned", title: Plural.count(unsigned.count, "unsigned background item"),
                                       detail: unsigned.prefix(3).map(\.displayName).joined(separator: ", "),
                                       severity: .warning, module: .loginItems, count: unsigned.count))
        }
        let due = MaintenanceTask.all.filter(\.isDue)
        if !due.isEmpty {
            recs.append(Recommendation(id: "perf.maintenance", title: "\(Plural.count(due.count, "maintenance task")) due",
                                       detail: due.map(\.name).joined(separator: ", "), module: .maintenance, count: due.count))
        }
        progress(1, "Done")
        return CheckResult(checkID: id, title: title, headline: "\(Plural.count(active.count, "item")) \(active.count == 1 ? "starts" : "start") automatically", recommendations: recs)
    }
}
