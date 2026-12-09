import Foundation
import CleanerHelperProtocol

/// One maintenance task (docs/features/08-performance.md §B).
public struct MaintenanceTask: Identifiable, Sendable, Hashable {
    public enum Runner: Sendable, Hashable {
        case user(executable: String, arguments: [String])
        case helper(HelperTask)
    }
    public let id: String
    public let name: String
    public let detail: String
    public let symbol: String
    public let runner: Runner
    /// Recommended interval between runs (for Smart Care), nil = only on demand.
    public let recommendedEveryDays: Int?
    public let isRarelyNeeded: Bool

    public var requiresHelper: Bool { if case .helper = runner { true } else { false } }

    public var lastRun: Date? { SettingsStore.load().lastMaintenanceRuns[id] }

    public var isDue: Bool {
        guard let days = recommendedEveryDays, !requiresHelper || HelperClient.shared.isInstalled else { return false }
        guard let lastRun else { return true }
        return lastRun < Date().addingTimeInterval(-Double(days) * 86_400)
    }

    static let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

    public static let all: [MaintenanceTask] = {
        var tasks: [MaintenanceTask] = [
            MaintenanceTask(id: "flush-dns", name: "Flush DNS Cache", detail: "Fixes websites not loading after network or DNS changes.",
                            symbol: "network", runner: .helper(.flushDNS), recommendedEveryDays: nil, isRarelyNeeded: false),
            MaintenanceTask(id: "reindex-spotlight", name: "Reindex Spotlight",
                            detail: "Fixes missing search results. Re-indexing takes a while and uses CPU.",
                            symbol: "magnifyingglass", runner: .helper(.reindexSpotlight), recommendedEveryDays: nil, isRarelyNeeded: false),
            MaintenanceTask(id: "rebuild-launchservices", name: "Rebuild Launch Services",
                            detail: "Fixes duplicate entries in “Open With” menus.", symbol: "list.bullet.rectangle",
                            runner: .user(executable: lsregister, arguments: ["-kill", "-r", "-domain", "local", "-domain", "system", "-domain", "user"]),
                            recommendedEveryDays: 90, isRarelyNeeded: false),
            MaintenanceTask(id: "thin-snapshots", name: "Thin Time Machine Snapshots",
                            detail: "Frees purgeable space now instead of waiting for macOS.", symbol: "clock.arrow.circlepath",
                            runner: .user(executable: "tmutil", arguments: ["thinlocalsnapshots", "/", "999999999999", "4"]),
                            recommendedEveryDays: 30, isRarelyNeeded: false),
            MaintenanceTask(id: "verify-disk", name: "Verify Startup Disk",
                            detail: "Read-only health check of the file system. Shows any errors it finds.", symbol: "internaldrive",
                            runner: .user(executable: "diskutil", arguments: ["verifyVolume", "/"]),
                            recommendedEveryDays: 30, isRarelyNeeded: false),
            MaintenanceTask(id: "font-cache", name: "Clear Font Caches",
                            detail: "Fixes garbled or duplicate fonts. Log out to apply.", symbol: "textformat",
                            runner: .user(executable: "atsutil", arguments: ["databases", "-removeUser"]),
                            recommendedEveryDays: nil, isRarelyNeeded: false),
            MaintenanceTask(id: "free-ram", name: "Free Up RAM",
                            detail: "Clears the disk cache. Rarely needed: macOS manages memory well on its own.", symbol: "memorychip",
                            runner: .helper(.purgeMemory), recommendedEveryDays: nil, isRarelyNeeded: true),
        ]
        if FileManager.default.isExecutableFile(atPath: "/usr/sbin/periodic") {
            tasks.append(MaintenanceTask(id: "periodic", name: "Run Periodic Scripts", detail: "Legacy daily/weekly/monthly log rotation.",
                                         symbol: "calendar", runner: .helper(.runPeriodic), recommendedEveryDays: 30, isRarelyNeeded: false))
        }
        return tasks
    }()

    /// Runs the task and records its last run date.
    public func run() async -> ShellResult {
        let result: ShellResult
        switch runner {
        case let .user(executable, arguments):
            result = (try? await Shell.run(executable, arguments, timeout: 900))
                ?? ShellResult(status: -1, output: "", error: "\(executable) could not be run")
        case let .helper(task):
            result = await HelperClient.shared.runTask(task)
        }
        if result.succeeded {
            SettingsStore.update { $0.lastMaintenanceRuns[id] = Date() }
            HistoryStore.append(HistoryEvent(module: .maintenance, summary: name))
        }
        return result
    }
}
