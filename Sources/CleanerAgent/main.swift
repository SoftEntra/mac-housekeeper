// CleanerAgent — background login item (SMAppService.agent).
// Runs scheduled Smart Care scans and system monitor alerts while the main app is closed.
// It never cleans anything unless the user enabled "Automatically clean safe junk".
import Foundation
import CleanerKit

final class Agent: @unchecked Sendable {
    private let scheduler = NSBackgroundActivityScheduler(identifier: "app.cleaner.Cleaner.Agent.smartcare")
    private let alerts = AlertEvaluator()
    private var monitorTimer: Timer?

    func start() {
        Task { _ = await Notifier.requestAuthorization() }
        scheduleSmartCare()
        startMonitor()
    }

    private func scheduleSmartCare() {
        let settings = SettingsStore.load()
        guard let interval = settings.smartCareSchedule.interval else { return }
        scheduler.repeats = true
        scheduler.interval = interval
        scheduler.tolerance = interval / 10
        scheduler.qualityOfService = .utility
        scheduler.schedule { completion in
            Task {
                await Self.runSmartCare()
                completion(.finished)
            }
        }
    }

    static func runSmartCare() async {
        let settings = SettingsStore.load()
        if let last = settings.lastSmartCare, let interval = settings.smartCareSchedule.interval,
           Date().timeIntervalSince(last) < interval * 0.9 { return }
        if ProcessInfo.processInfo.isLowPowerModeEnabled { return }

        let coordinator = SmartCareCoordinator()
        let results = await coordinator.scan()
        let bytes = results.reduce(0) { $0 + $1.reclaimableBytes }
        let issues = results.flatMap(\.recommendations).filter { $0.severity >= .warning }

        if settings.autoCleanSafeJunk && bytes > 0 {
            let report = await coordinator.applySafeActions(results)
            Notifier.post(id: "smartcare", title: "Cleaner freed \(ByteFormat.string(report.freedBytes))",
                          body: "Safe junk was moved to the Trash. Open Cleaner to undo.")
        } else if bytes > 500_000_000 || !issues.isEmpty {
            var body = bytes > 0 ? "\(ByteFormat.string(bytes)) can be freed." : ""
            if !issues.isEmpty { body += " \(issues.count) issue(s) need attention." }
            Notifier.post(id: "smartcare", title: "Smart Care finished", body: body.trimmingCharacters(in: .whitespaces))
            SettingsStore.update { $0.lastSmartCare = Date() }
        } else {
            SettingsStore.update { $0.lastSmartCare = Date() }
        }
    }

    private func startMonitor() {
        monitorTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [alerts] _ in
            Task {
                let snapshot = await SystemMonitor.shared.sample()
                for alert in await alerts.evaluate(snapshot, settings: SettingsStore.load()) {
                    Notifier.post(id: alert.id, title: alert.title, body: alert.body)
                }
            }
        }
    }
}

let agent = Agent()
agent.start()
RunLoop.main.run()
