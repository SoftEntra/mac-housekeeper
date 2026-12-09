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

    /// Returns `body`'s result, or a "Timed out" result once `timeout` passes. The work runs in its own
    /// task so the caller is not held up: a task group would wait for the slow child to finish even
    /// after being cancelled, because the file scanners do not check for cancellation mid-walk.
    static func withTimeout(_ timeout: Duration, id: String, title: String,
                            _ body: @escaping @Sendable () async -> CheckResult) async -> CheckResult {
        let timedOut = CheckResult(checkID: id, title: title, headline: "Timed out", error: "The check took too long.")
        let work = Task { await body() }
        let once = ResumeOnce()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<CheckResult, Never>) in
                let timer = Task {
                    try? await Task.sleep(for: timeout)
                    guard !Task.isCancelled, once.claim() else { return }
                    work.cancel()
                    continuation.resume(returning: timedOut)
                }
                Task {
                    let result = await work.value
                    timer.cancel()
                    if once.claim() { continuation.resume(returning: result) }
                }
            }
        } onCancel: {
            work.cancel()
        }
    }
}
