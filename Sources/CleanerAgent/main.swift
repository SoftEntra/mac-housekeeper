// CleanerAgent — background login item (SMAppService.agent).
// Runs scheduled Smart Care scans and system monitor alerts while the main app is closed.
// It never cleans anything unless the user enabled "Automatically clean safe junk".
import AppKit
import CleanerKit

final class Agent: @unchecked Sendable {
    private let scheduler = NSBackgroundActivityScheduler(identifier: "app.cleaner.Cleaner.Agent.smartcare")
    private let alerts = AlertEvaluator()
    private var monitorTimer: Timer?
    private var watchers: [DirectoryWatcher] = []
    /// App name → identifiers, captured while apps are installed so leftovers can be found after removal.
    private let appIndex = AppIndex()

    func start() {
        Task { _ = await Notifier.requestAuthorization() }
        scheduleSmartCare()
        startMonitor()
        startDownloadsWatcher()
        startUninstallSentinel()
    }

    /// Real-time check of new downloads against the security rules (notify only).
    private func startDownloadsWatcher() {
        let downloads = PathUtils.home.appendingPathComponent("Downloads")
        let watcher = DirectoryWatcher(url: downloads) { added, _ in
            let auditor = SecurityAuditor(level: .quick)
            for url in added {
                guard let finding = auditor.check(file: url) else { continue }
                Notifier.post(id: "download.\(url.lastPathComponent)",
                              title: finding.severity == .threat ? "Threat found in Downloads" : "Unsigned download",
                              body: "\(finding.title). Open Cleaner → Security Audit to quarantine it.")
            }
        }
        watcher.start()
        watchers.append(watcher)
    }

    /// Offers to clean leftovers when an app is removed from /Applications (docs/features/02 §10).
    private func startUninstallSentinel() {
        let index = appIndex
        Task { await index.refresh() }
        for folder in [URL(fileURLWithPath: "/Applications"), PathUtils.home.appendingPathComponent("Applications")] {
            let watcher = DirectoryWatcher(url: folder) { added, removed in
                Task {
                    for url in removed where url.pathExtension == "app" {
                        guard let ids = await index.identifiers(for: url) else { continue }
                        // Ignore moves/updates: the app still exists elsewhere.
                        if NSWorkspace.shared.urlForApplication(withBundleIdentifier: ids.bundleIDs.first ?? "") != nil { continue }
                        let files = RelatedFilesFinder.find(identifiers: ids, bundleURL: url).filter { $0.confidence == .strong }
                        let bytes = files.reduce(Int64(0)) { $0 + $1.item.size }
                        guard bytes > 1_000_000 else { continue }
                        Notifier.post(id: "leftovers.\(url.lastPathComponent)",
                                      title: "\(url.deletingPathExtension().lastPathComponent) left files behind",
                                      body: "\(ByteFormat.string(bytes)) of leftovers. Open Cleaner → Uninstaller → Leftovers to remove them.")
                    }
                    if !added.isEmpty { await index.refresh() }
                }
            }
            watcher.start()
            watchers.append(watcher)
        }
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

actor AppIndex {
    private var byPath: [String: AppIdentifiers] = [:]

    func refresh() async {
        let apps = await AppInventory.scan(measureSizes: false)
        for app in apps { byPath[app.url.path] = AppIdentifiers.of(app) }
    }

    func identifiers(for url: URL) -> AppIdentifiers? { byPath[url.path] }
}

let agent = Agent()
agent.start()
RunLoop.main.run()
