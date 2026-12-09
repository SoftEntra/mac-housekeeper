import Foundation
import CleanerHelperProtocol

/// What to remove and how.
public struct CleanupRequest: Sendable {
    public var items: [FileItem]
    public var ruleID: String?
    public var permanently: Bool
    public var requiresRoot: Bool

    public init(items: [FileItem], ruleID: String? = nil, permanently: Bool = false, requiresRoot: Bool = false) {
        self.items = items; self.ruleID = ruleID; self.permanently = permanently; self.requiresRoot = requiresRoot
    }
}

public struct CleanupFailure: Sendable, Hashable, Identifiable {
    public var id: String { path }
    public let path: String
    public let reason: String
}

public struct CleanupReport: Sendable {
    public var session: String
    public var freedBytes: Int64 = 0
    public var removedCount: Int = 0
    public var failures: [CleanupFailure] = []
    public var commandOutputs: [String: String] = [:]

    public mutating func merge(_ other: CleanupReport) {
        freedBytes += other.freedBytes
        removedCount += other.removedCount
        failures += other.failures
        commandOutputs.merge(other.commandOutputs) { $1 }
    }
}

/// Performs removals. Every path is re-checked by `SafetyGuard` immediately before acting,
/// and every action is written to the `Journal`.
public struct CleanupExecutor: Sendable {
    public var journal: Journal
    public var helper: HelperClient
    public var dryRun: Bool

    public init(journal: Journal = .shared, helper: HelperClient = .shared, dryRun: Bool = false) {
        self.journal = journal; self.helper = helper; self.dryRun = dryRun
    }

    public func execute(_ requests: [CleanupRequest], label: String) async -> CleanupReport {
        let session = await journal.newSession(label: label)
        var report = CleanupReport(session: session)
        let openFiles = OpenFiles.Snapshot()
        for request in requests {
            if Task.isCancelled { break }
            report.merge(await execute(request, session: session, openFiles: openFiles))
        }
        return report
    }

    /// Executes the selected items of scanned rules (files and commands).
    public func execute(results: [RuleScanResult], selected: Set<String>, label: String) async -> CleanupReport {
        let session = await journal.newSession(label: label)
        var report = CleanupReport(session: session)
        // One snapshot of open files for the whole cleanup; taking one per rule walks every process again.
        var openFiles: OpenFiles.Snapshot?
        for result in results where result.blockedReason == nil {
            if Task.isCancelled { break }
            switch result.rule.action {
            case .command:
                guard selected.contains(result.rule.id) else { continue }
                report.merge(await runCommand(result, session: session))
            case .trash, .delete:
                let items = result.items.filter { selected.contains($0.id) }
                guard !items.isEmpty else { continue }
                let request = CleanupRequest(items: items, ruleID: result.rule.id,
                                             permanently: result.rule.action == .delete,
                                             requiresRoot: result.rule.requiresRoot)
                if openFiles == nil { openFiles = OpenFiles.Snapshot() }
                report.merge(await execute(request, session: session, openFiles: openFiles ?? OpenFiles.Snapshot()))
            }
        }
        return report
    }

    private func execute(_ request: CleanupRequest, session: String, openFiles: OpenFiles.Snapshot) async -> CleanupReport {
        var report = CleanupReport(session: session)
        var rootItems: [FileItem] = []
        let fm = FileManager.default

        for item in request.items {
            let verdict = SafetyGuard.check(item.url)
            guard verdict.isAllowed else {
                report.failures.append(CleanupFailure(path: item.path, reason: "\(verdict)"))
                continue
            }
            if !item.isDirectory, let process = openFiles.holder(of: item.url) {
                report.failures.append(CleanupFailure(path: item.path, reason: "In use by \(process)"))
                continue
            }
            if dryRun {
                report.freedBytes += item.size; report.removedCount += 1
                continue
            }
            do {
                if request.permanently {
                    try fm.removeItem(at: item.url)
                    await journal.record(.init(date: Date(), session: session, kind: .deleted, ruleID: request.ruleID,
                                               originalPath: item.path, newPath: nil, size: item.size))
                } else {
                    var resulting: NSURL?
                    try fm.trashItem(at: item.url, resultingItemURL: &resulting)
                    await journal.record(.init(date: Date(), session: session, kind: .trashed, ruleID: request.ruleID,
                                               originalPath: item.path, newPath: (resulting as URL?)?.path, size: item.size))
                }
                report.freedBytes += item.size
                report.removedCount += 1
            } catch {
                if (error as NSError).code == NSFileWriteNoPermissionError || request.requiresRoot {
                    rootItems.append(item)
                } else {
                    report.failures.append(CleanupFailure(path: item.path, reason: error.localizedDescription))
                }
            }
        }

        if !rootItems.isEmpty {
            guard helper.isInstalled else {
                report.failures += rootItems.map { CleanupFailure(path: $0.path, reason: "Needs the Cleaner helper (admin)") }
                return report
            }
            let paths = rootItems.map(\.path).filter(HelperPathPolicy.isAllowed)
            let failed = await helper.removeItems(paths, permanently: request.permanently)
            for item in rootItems {
                if failed.contains(item.path) || !paths.contains(item.path) {
                    report.failures.append(CleanupFailure(path: item.path, reason: "Helper could not remove item"))
                } else {
                    report.freedBytes += item.size
                    report.removedCount += 1
                    await journal.record(.init(date: Date(), session: session, kind: .deleted, ruleID: request.ruleID,
                                               originalPath: item.path, newPath: nil, size: item.size))
                }
            }
        }
        return report
    }

    private func runCommand(_ result: RuleScanResult, session: String) async -> CleanupReport {
        var report = CleanupReport(session: session)
        guard let command = result.rule.command else { return report }
        if dryRun {
            report.commandOutputs[result.rule.id] = "[dry run] \(command.executable) \(command.arguments.joined(separator: " "))"
            report.freedBytes += result.estimatedCommandSize
            return report
        }
        do {
            let arguments = command.arguments.map(PathUtils.expand)
            let output = try await Shell.run(command.executable, arguments, timeout: command.timeoutSeconds ?? 600)
            report.commandOutputs[result.rule.id] = output.combined
            if output.succeeded {
                let sizePaths = command.sizePaths ?? result.rule.targets.map(\.path)
                let after = sizePaths.flatMap(PathUtils.glob).reduce(Int64(0)) { $0 + FileSizer.allocatedSize(of: $1) }
                report.freedBytes += max(0, result.estimatedCommandSize - after)
                report.removedCount += 1
            } else {
                report.failures.append(CleanupFailure(path: result.rule.name, reason: "Exit \(output.status): \(output.error.prefix(300))"))
            }
            await journal.record(.init(date: Date(), session: session, kind: .command, ruleID: result.rule.id,
                                       originalPath: "\(command.executable) \(arguments.joined(separator: " "))",
                                       newPath: nil, size: result.estimatedCommandSize))
        } catch {
            report.failures.append(CleanupFailure(path: result.rule.name, reason: error.localizedDescription))
        }
        return report
    }
}
