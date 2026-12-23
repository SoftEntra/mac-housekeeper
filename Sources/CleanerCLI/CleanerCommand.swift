import Foundation
import ArgumentParser
import CleanerKit

@main
struct CleanerCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "cleaner",
        abstract: "Free, open-source Mac cleaner. Scans are read-only; cleaning moves items to the Trash.",
        version: "0.6.0",
        subcommands: [Junk.self, Uninstall.self, Apps.self, DiskUsage.self, Large.self, Dupes.self, Care.self, Privacy.self,
                      LoginItems.self, Maintenance.self, Updates.self, Security.self, Cloud.self, Extensions.self,
                      Monitor.self, Undo.self, Rules.self]
    )
}

struct OutputOptions: ParsableArguments {
    @Flag(help: "Print machine-readable JSON.") var json = false
}

struct CleanOptions: ParsableArguments {
    @Flag(help: "Show what would be removed without removing anything.") var dryRun = false
    @Flag(help: "Actually remove the selected items (moves them to the Trash).") var clean = false
    @Flag(help: "Skip the confirmation prompt.") var yes = false
}

// MARK: Helpers

extension String {
    /// Left-aligns text in a fixed-width column.
    func padded(_ width: Int) -> String { padding(toLength: max(width, count), withPad: " ", startingAt: 0) }
}

func printJSON(_ value: Any) {
    if let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys]) {
        print(String(decoding: data, as: UTF8.self))
    }
}

func confirm(_ question: String, yes: Bool) -> Bool {
    if yes { return true }
    print("\(question) [y/N] ", terminator: "")
    return readLine()?.lowercased().hasPrefix("y") == true
}

func parseSize(_ text: String) -> Int64? {
    let upper = text.uppercased().replacingOccurrences(of: "B", with: "")
    let multipliers: [Character: Double] = ["K": 1e3, "M": 1e6, "G": 1e9, "T": 1e12]
    if let last = upper.last, let m = multipliers[last], let v = Double(upper.dropLast()) { return Int64(v * m) }
    return Int64(upper)
}

func parseDays(_ text: String) -> Int? {
    let lower = text.lowercased()
    if lower.hasSuffix("d"), let v = Int(lower.dropLast()) { return v }
    if lower.hasSuffix("w"), let v = Int(lower.dropLast()) { return v * 7 }
    if lower.hasSuffix("m"), let v = Int(lower.dropLast()) { return v * 30 }
    if lower.hasSuffix("y"), let v = Int(lower.dropLast()) { return v * 365 }
    return Int(lower)
}

func printReport(_ report: CleanupReport, dryRun: Bool) {
    print("\(dryRun ? "Would free" : "Freed") \(ByteFormat.string(report.freedBytes)) (\(Plural.count(report.removedCount, "item"))).")
    for failure in report.failures.prefix(20) { print("  ! \(failure.path): \(failure.reason)") }
    if !dryRun && report.removedCount > 0 { print("Undo with: cleaner undo") }
}

// MARK: Junk

struct Junk: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Scan (and optionally clean) system, user and developer junk.")
    @OptionGroup var output: OutputOptions
    @OptionGroup var options: CleanOptions
    @Flag(help: "Include items that need review (not only 'safe' rules).") var all = false
    @Flag(help: "Include expert rules.") var expert = false

    func run() async throws {
        var settings = SettingsStore.load()
        settings.expertMode = expert || settings.expertMode
        let results = await JunkScanner(settings: settings).scan()
        if output.json {
            printJSON(results.map { r in
                ["id": r.rule.id, "name": r.rule.name, "category": r.rule.category.rawValue, "safety": r.rule.safety.rawValue,
                 "bytes": r.totalSize, "items": r.items.map(\.path), "blocked": r.blockedReason as Any]
            })
        } else {
            for category in RuleCategory.allCases {
                let group = results.filter { $0.rule.category == category }
                guard !group.isEmpty else { continue }
                print("\n\(category.title)")
                for r in group {
                    let note = r.blockedReason.map { " — \($0)" } ?? ""
                    print(String(format: "  %-10@ %-12@ %@%@", r.rule.safety.rawValue as NSString,
                                 ByteFormat.string(r.totalSize) as NSString, r.rule.name as NSString, note as NSString))
                }
            }
            print("\nTotal: \(ByteFormat.string(results.reduce(0) { $0 + $1.totalSize }))")
        }
        guard options.clean || options.dryRun else { return }
        var selection = JunkScanner.defaultSelection(results)
        if all {
            for r in results where r.blockedReason == nil && r.rule.safety != .expert {
                if r.rule.action == .command { selection.insert(r.rule.id) } else { r.items.forEach { selection.insert($0.id) } }
            }
        }
        let size = results.reduce(Int64(0)) { sum, r in
            sum + (r.rule.action == .command ? (selection.contains(r.rule.id) ? r.totalSize : 0)
                                              : r.items.filter { selection.contains($0.id) }.totalSize)
        }
        if options.clean && !options.dryRun && !confirm("Move \(ByteFormat.string(size)) of junk to the Trash?", yes: options.yes) { return }
        let report = await CleanupExecutor(dryRun: options.dryRun).execute(results: results, selected: selection, label: "cli-junk")
        if !options.dryRun {
            HistoryStore.append(HistoryEvent(module: .junk, summary: "Junk cleanup (CLI)", freedBytes: report.freedBytes,
                                             itemCount: report.removedCount, session: report.session))
        }
        printReport(report, dryRun: options.dryRun)
    }
}

// MARK: Apps

struct Apps: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "List installed apps.")
    @OptionGroup var output: OutputOptions
    @Flag(help: "Only apps not opened recently.") var unused = false
    @Flag(help: "List leftovers of apps that are no longer installed.") var leftovers = false

    func run() async throws {
        let apps = await AppInventory.scan()
        if leftovers {
            let files = LeftoversScanner.scan(installed: apps)
            if output.json {
                printJSON(files.map { ["path": $0.item.path, "bytes": $0.item.size, "kind": $0.kind.rawValue, "strong": $0.confidence == .strong] })
            } else {
                files.forEach { print("\(ByteFormat.string($0.item.size).padded(10)) \($0.item.path)") }
            }
            return
        }
        let list = unused ? apps.filter(\.isUnused) : apps
        if output.json {
            printJSON(list.map { ["name": $0.name, "bundleID": $0.bundleID, "version": $0.version, "bytes": $0.bundleSize,
                                  "source": $0.source.rawValue, "path": $0.url.path,
                                  "lastUsed": $0.lastUsed.map { ISO8601DateFormatter().string(from: $0) } as Any] })
        } else {
            for app in list {
                print("\(app.name.padded(34)) \(app.version.padded(14)) \(ByteFormat.string(app.bundleSize).padded(10)) \(app.source.rawValue)")
            }
        }
    }
}

struct Uninstall: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Uninstall an app and its related files.")
    @Argument(help: "App name, bundle id or path.") var app: String
    @OptionGroup var output: OutputOptions
    @OptionGroup var options: CleanOptions
    @Flag(help: "Keep the app; remove only its data (reset).") var reset = false
    @Flag(help: "Include weak (name-only) matches.") var includeWeak = false

    func run() async throws {
        let url: URL
        let name = app.hasSuffix(".app") ? String(app.dropLast(4)) : app
        if app.hasSuffix(".app"), FileManager.default.fileExists(atPath: app), app.contains("/") {
            url = URL(fileURLWithPath: app)
        } else if let found = await AppInventory.scan(measureSizes: false).first(where: {
            $0.name.caseInsensitiveCompare(name) == .orderedSame || $0.bundleID == app
                || $0.url.deletingPathExtension().lastPathComponent.caseInsensitiveCompare(name) == .orderedSame
        }) {
            url = found.url
        } else if FileManager.default.fileExists(atPath: "/System/Applications/\(name).app")
                    || FileManager.default.fileExists(atPath: "/System/Applications/Utilities/\(name).app") {
            throw ValidationError("\(name) is part of macOS and can't be uninstalled.")
        } else {
            throw ValidationError("App not found: \(app)")
        }
        guard let info = AppInventory.load(url, casks: await AppInventory.homebrewCasks()) else { throw ValidationError("Not an app bundle") }
        let files = RelatedFilesFinder.find(for: info).filter { includeWeak || $0.confidence == .strong }
        if output.json {
            printJSON(["app": info.url.path, "bytes": info.bundleSize,
                       "files": files.map { ["path": $0.item.path, "bytes": $0.item.size, "kind": $0.kind.rawValue] }])
        } else {
            print("\(info.name) \(info.version) — \(ByteFormat.string(info.bundleSize))")
            for f in files { print("  \(f.kind.rawValue.padded(20)) \(ByteFormat.string(f.item.size).padded(10)) \(f.item.path)") }
        }
        guard options.clean || options.dryRun else { return }
        if options.dryRun {
            print("Would remove \(reset ? "" : "the app and ")\(files.count) related items.")
            return
        }
        guard confirm("\(reset ? "Reset" : "Uninstall") \(info.name)?", yes: options.yes) else { return }
        let report = try await Uninstaller().uninstall(info, files: files, includeBundle: !reset)
        printReport(report, dryRun: false)
    }
}

// MARK: Disk

struct DiskUsage: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "du", abstract: "Disk usage tree (Space Lens).")
    @Argument(help: "Folder or volume to analyze.") var path: String = NSHomeDirectory()
    @Option(help: "Depth to print.") var depth = 1
    @Option(help: "Entries per folder.") var top = 15
    @OptionGroup var output: OutputOptions

    func run() async throws {
        let root = await DiskAnalyzer().scan(URL(fileURLWithPath: (path as NSString).expandingTildeInPath))
        func dict(_ node: DiskNode, level: Int) -> [String: Any] {
            var d: [String: Any] = ["name": node.name, "path": node.path, "bytes": node.size, "files": node.fileCount]
            if level < depth { d["children"] = node.sortedChildren.prefix(top).map { dict($0, level: level + 1) } }
            return d
        }
        if output.json { printJSON(dict(root, level: 0)); return }
        func show(_ node: DiskNode, level: Int) {
            let indent = String(repeating: "  ", count: level)
            print("\(indent)\(ByteFormat.string(node.size).padded(10)) \(node.name)\(node.isDirectory ? "/" : "")")
            if level < depth { node.sortedChildren.prefix(top).forEach { show($0, level: level + 1) } }
        }
        show(root, level: 0)
    }
}

struct Large: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Find large and old files.")
    @Option(help: "Minimum size, e.g. 500MB, 2G.") var min = "100MB"
    @Option(help: "Not opened for, e.g. 180d, 6m, 1y.") var older: String?
    @Argument(help: "Folders to search (default: home).") var paths: [String] = []
    @OptionGroup var output: OutputOptions

    func run() async throws {
        let roots = paths.isEmpty ? [PathUtils.home] : paths.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
        let files = await LargeFilesScanner(roots: roots, minimumSize: parseSize(min) ?? 100_000_000,
                                            olderThanDays: older.flatMap(parseDays)).scan()
        if output.json {
            printJSON(files.map { ["path": $0.item.path, "bytes": $0.item.size, "kind": $0.kind.rawValue,
                                   "lastOpened": $0.lastOpened.map { ISO8601DateFormatter().string(from: $0) } as Any] })
        } else {
            files.forEach { print("\(ByteFormat.string($0.item.size).padded(10)) \($0.kind.rawValue.padded(12)) \($0.item.path)") }
            print("Total: \(ByteFormat.string(files.reduce(0) { $0 + $1.item.size }))")
        }
    }
}

struct Dupes: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Find duplicate files.")
    @Argument(help: "Folders to search.") var paths: [String] = []
    @Option(help: "Minimum file size.") var min = "1MB"
    @OptionGroup var output: OutputOptions

    func run() async throws {
        let roots = paths.isEmpty
            ? ["Downloads", "Documents", "Desktop", "Pictures"].map { PathUtils.home.appendingPathComponent($0) }
            : paths.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
        let groups = await DuplicateFinder(roots: roots, minimumSize: parseSize(min) ?? 1_000_000).scan()
        if output.json {
            printJSON(groups.map { ["hash": $0.id, "size": $0.size, "wasted": $0.wastedBytes, "files": $0.files.map(\.path)] })
            return
        }
        for g in groups {
            print("\(ByteFormat.string(g.size)) × \(g.files.count)")
            g.files.forEach { print("    \($0.path)") }
        }
        print("Wasted: \(ByteFormat.string(groups.reduce(0) { $0 + $1.wastedBytes }))")
    }
}

// MARK: Smart Care

struct Care: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Run Smart Care (all checks).")
    @OptionGroup var output: OutputOptions
    @Flag(help: "Clean safe junk after scanning.") var clean = false
    @Flag(help: "Skip confirmation.") var yes = false

    func run() async throws {
        let coordinator = SmartCareCoordinator()
        let results = await coordinator.scan()
        if output.json {
            printJSON(results.map { r in
                ["check": r.checkID, "headline": r.headline, "bytes": r.reclaimableBytes, "error": r.error as Any,
                 "recommendations": r.recommendations.map { ["title": $0.title, "detail": $0.detail, "module": $0.module.rawValue] }]
            })
        } else {
            for r in results {
                print("● \(r.title): \(r.headline)")
                r.recommendations.forEach { print("    – \($0.title)\($0.detail.isEmpty ? "" : ": \($0.detail)")") }
            }
        }
        if clean, confirm("Clean \(ByteFormat.string(results.reduce(0) { $0 + $1.reclaimableBytes })) of safe junk?", yes: yes) {
            printReport(await coordinator.applySafeActions(results), dryRun: false)
        }
    }
}

// MARK: Privacy

struct Privacy: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "List browser privacy data and app permissions.")
    @OptionGroup var output: OutputOptions
    @Flag(help: "Show TCC app permissions instead.") var permissions = false

    func run() async throws {
        if permissions {
            let grants = AppPermissionsReader.read()
            if grants.isEmpty { print("No data. Grant Full Disk Access to your terminal to read permissions.") }
            for g in grants.sorted(by: { ($0.service.title, $0.client) < ($1.service.title, $1.client) }) {
                print("\(g.service.title.padded(20)) \(g.allowed ? "allowed" : "denied ") \(g.client)")
            }
            return
        }
        let items = PrivacyScanner.scan()
        if !Permissions.hasFullDiskAccess {
            FileHandle.standardError.write(Data("Note: without Full Disk Access, browser data is hidden or incomplete. Grant it to your terminal for full results.\n".utf8))
        }
        if output.json {
            printJSON(items.map { ["browser": $0.profile.browser, "profile": $0.profile.name, "category": $0.category.rawValue,
                                   "count": $0.count, "bytes": $0.size] })
        } else {
            items.forEach { print("\($0.profile.browser) [\($0.profile.name)] \($0.category.rawValue): \(Plural.count($0.count, "item")), \(ByteFormat.string($0.size))") }
        }
    }
}

// MARK: Performance

struct LoginItems: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "login-items", abstract: "List login items, launch agents and daemons.")
    @OptionGroup var output: OutputOptions
    @Option(help: "Disable the item with this label.") var disable: String?
    @Option(help: "Enable the item with this label.") var enable: String?

    func run() async throws {
        let items = await LaunchItemsScanner.scan()
        if let label = disable ?? enable {
            guard let item = items.first(where: { $0.label == label }) else { throw ValidationError("No item \(label)") }
            let r = await LaunchItemsScanner.setEnabled(item, enabled: enable != nil)
            print(r.succeeded ? "Done." : "Failed: \(r.combined)")
            return
        }
        if output.json {
            printJSON(items.map { ["label": $0.label, "kind": $0.kind.rawValue, "program": $0.programPath as Any,
                                   "disabled": $0.isDisabled, "orphan": $0.isOrphan, "signature": $0.signature?.rawValue as Any] })
        } else {
            for i in items {
                let flags = [i.isDisabled ? "disabled" : nil, i.isOrphan ? "orphan" : nil, i.signature.map(\.rawValue)].compactMap { $0 }
                print("\(i.kind.rawValue.padded(26)) \(i.label) [\(flags.joined(separator: ", "))]")
            }
        }
    }
}

struct Maintenance: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "List or run maintenance tasks.")
    @Argument(help: "Task id to run.") var task: String?

    func run() async throws {
        guard let task else {
            for t in MaintenanceTask.all {
                print("\(t.id.padded(24)) \(t.name)\(t.requiresHelper ? " (admin)" : "") — \(t.detail)")
            }
            return
        }
        guard let t = MaintenanceTask.all.first(where: { $0.id == task }) else { throw ValidationError("Unknown task \(task)") }
        let result = await t.run()
        print(result.combined)
        print(result.succeeded ? "✓ \(t.name)" : "✗ \(t.name) failed (\(result.status))")
    }
}

struct Updates: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Check installed apps for updates (contacts update servers).")
    @OptionGroup var output: OutputOptions

    func run() async throws {
        // Status goes to stderr so `--json` output stays parseable.
        FileHandle.standardError.write(Data("Contacting: \(UpdateChecker.contactedHosts.joined(separator: ", "))\n".utf8))
        let updates = await UpdateChecker().check(await AppInventory.scan(measureSizes: false))
        if output.json {
            printJSON(updates.map { ["app": $0.app.name, "current": $0.app.version, "new": $0.newVersion, "source": $0.source.rawValue] })
        } else {
            if updates.isEmpty { print("All apps are up to date.") }
            updates.forEach { print("\($0.app.name): \($0.app.version) → \($0.newVersion) (\($0.source.rawValue))") }
        }
    }
}

struct Security: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Run the security audit.")
    @Option(help: "quick, normal or deep") var level = "normal"
    @OptionGroup var output: OutputOptions

    func run() async throws {
        let scanLevel = ScanLevel.allCases.first { $0.rawValue.lowercased() == level.lowercased() } ?? .normal
        let findings = await SecurityAuditor(level: scanLevel).scan()
        if output.json {
            printJSON(findings.map { ["severity": $0.severity.title, "category": $0.category.rawValue, "title": $0.title,
                                      "detail": $0.detail, "path": $0.path as Any] })
            return
        }
        for f in findings where f.severity > .info || f.category == .posture {
            print("[\(f.severity.title)] \(f.title)\n    \(f.detail.replacingOccurrences(of: "\n", with: "\n    "))")
        }
    }
}

struct Cloud: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show local space used by cloud storage.")
    func run() async throws {
        for provider in CloudCleanup.providers() {
            let (p, files) = await CloudCleanup.scan(provider, minimumSize: 50_000_000)
            print("\(p.name): \(ByteFormat.string(p.downloadedBytes)) stored locally (\(p.downloadedItems)/\(p.totalItems) files)")
            files.prefix(10).forEach { print("    \(ByteFormat.string($0.localSize).padded(10)) \($0.url.path)") }
        }
    }
}

struct Extensions: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "List extensions and plug-ins.")
    func run() async throws {
        let items = await ExtensionsScanner.scan()
        for category in SystemExtensionItem.Category.allCases {
            let group = items.filter { $0.category == category }
            guard !group.isEmpty else { continue }
            print("\n\(category.rawValue)")
            group.forEach { print("  \($0.isEnabled == false ? "○" : "●") \($0.name) \($0.owner.map { "(\($0))" } ?? "")") }
        }
    }
}

struct Monitor: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Print a system status snapshot.")
    @Flag(help: "Run an internet speed test.") var speedTest = false

    func run() async throws {
        let monitor = SystemMonitor.shared
        _ = await monitor.sample()
        try await Task.sleep(for: .seconds(1))
        let s = await monitor.sample()
        print(String(format: "CPU: %.0f%%", s.cpuTotal * 100))
        print("Memory: \(ByteFormat.memory(Int64(s.memoryUsed))) of \(ByteFormat.memory(Int64(s.memoryTotal))) — pressure \(s.memoryPressure.rawValue)")
        print("Disk: \(ByteFormat.string(s.diskAvailable)) free (\(ByteFormat.string(s.diskPurgeable)) purgeable)")
        if let b = s.battery {
            print("Battery: \(b.chargePercent)%\(b.healthPercent.map { ", health \($0)%" } ?? "")\(b.cycleCount.map { ", \($0) cycles" } ?? "")")
        }
        print("Top CPU: " + s.topCPU.map { String(format: "%@ %.0f%%", $0.name, $0.cpuPercent) }.joined(separator: ", "))
        for d in DevicesMonitor.devices() {
            print("Device: \(d.name)\(d.batteryPercent.map { " \($0)%" } ?? "")\(d.detail.map { " — \($0)" } ?? "")")
        }
        if speedTest {
            print("Running speed test…")
            let r = try await SpeedTest.run()
            print(String(format: "Download %.1f Mbps, upload %.1f Mbps", r.downloadMbps, r.uploadMbps)
                  + (r.responsivenessRPM.map { ", responsiveness \($0) RPM" } ?? ""))
        }
    }
}

struct Undo: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Restore items removed by the last cleanup.")
    @Option(help: "Session id (default: latest).") var session: String?
    @Flag(help: "List sessions.") var list = false

    func run() async throws {
        if list {
            let sessions = await Journal.shared.sessions()
            if sessions.isEmpty { print("No cleanup sessions yet.") }
            for s in sessions { print(s) }
            return
        }
        var target = session
        if target == nil { target = await Journal.shared.lastUndoableSession() }
        guard let id = target else { print("Nothing to undo."); return }
        let (restored, failed) = await Journal.shared.undo(session: id)
        print("Restored \(restored) items from \(id).")
        failed.forEach { print("  ! could not restore \($0)") }
    }
}

struct Rules: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Validate and list cleanup rules.")
    func run() async throws {
        var count = 0
        for folder in ["junk", "browsers"] {
            let rules = try RuleLoader.load(folder)
            count += rules.count
            for r in rules { print("\(r.id.padded(34)) \(r.safety.rawValue.padded(7)) \(r.isApplicable ? "" : "(n/a) ")\(r.name)") }
        }
        print("\(count) rules OK.")
    }
}
