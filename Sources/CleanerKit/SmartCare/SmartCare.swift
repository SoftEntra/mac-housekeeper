import Foundation

/// Runs every health check in parallel and applies only automatically-safe actions
/// (docs/features/05-smart-care.md).
public struct SmartCareCoordinator: Sendable {
    public var checks: [any HealthCheck]
    public var perCheckTimeout: Duration

    public init(checks: [any HealthCheck] = SmartCareCoordinator.defaultChecks, perCheckTimeout: Duration = .seconds(90)) {
        self.checks = checks
        self.perCheckTimeout = perCheckTimeout
    }

    public static var defaultChecks: [any HealthCheck] {
        [JunkHealthCheck(), SecurityHealthCheck(quick: true), PerformanceHealthCheck(), ApplicationsHealthCheck(), ClutterHealthCheck()]
    }

    /// Progress per check id.
    public typealias CheckProgress = @Sendable (String, Double, String) -> Void

    public func scan(progress: CheckProgress? = nil) async -> [CheckResult] {
        let timeout = perCheckTimeout
        return await withTaskGroup(of: (Int, CheckResult).self) { group in
            for (index, check) in checks.enumerated() {
                group.addTask {
                    let result = await Self.withTimeout(timeout, id: check.id, title: check.title) {
                        await check.run { fraction, message in progress?(check.id, fraction, message) }
                    }
                    progress?(check.id, 1, "Done")
                    return (index, result)
                }
            }
            var results: [(Int, CheckResult)] = []
            for await r in group { results.append(r) }
            return results.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    /// Cleans only `safe` junk rule items from the results. Never performs anything else.
    public func applySafeActions(_ results: [CheckResult]) async -> CleanupReport {
        let safe = results.flatMap(\.safeJunk).filter { $0.rule.safety == .safe && $0.blockedReason == nil && $0.rule.action == .trash }
        let selection = Set(safe.flatMap { $0.items.map(\.id) })
        let report = await CleanupExecutor().execute(results: safe, selected: selection, label: "smart-care")
        SettingsStore.update { $0.lastSmartCare = Date() }
        HistoryStore.append(HistoryEvent(module: .smartCare, summary: "Smart Care", freedBytes: report.freedBytes,
                                         itemCount: report.removedCount, session: report.session))
        return report
    }

    static func withTimeout(_ timeout: Duration, id: String, title: String,
                            _ body: @escaping @Sendable () async -> CheckResult) async -> CheckResult {
        await withTaskGroup(of: CheckResult?.self) { group in
            group.addTask { await body() }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next().flatMap { $0 }   // next() is CheckResult?? — flatten it
            group.cancelAll()
            return first ?? CheckResult(checkID: id, title: title, headline: "Timed out", error: "The check took too long.")
        }
    }
}
