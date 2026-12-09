import Foundation
import UserNotifications

/// Evaluates monitor alert conditions with per-condition rate limiting (max once per hour).
public actor AlertEvaluator {
    public struct Alert: Sendable, Hashable {
        public let id: String
        public let title: String
        public let body: String
    }

    private var lastFired: [String: Date] = [:]
    private var pressureSince: Date?
    private var hotProcessSince: [Int32: Date] = [:]
    private var knownLaunchItems: Set<String>?
    private var lastLaunchItemsCheck = Date.distantPast

    public init() {}

    public func evaluate(_ s: SystemSnapshot, settings: CleanerSettings) async -> [Alert] {
        guard settings.monitorAlertsEnabled else { return [] }
        var alerts: [Alert] = []
        let now = Date()

        if s.diskAvailable > 0, s.diskAvailable < Int64(settings.lowDiskThresholdGB) * 1_000_000_000 {
            alerts.append(Alert(id: "disk", title: "Your startup disk is almost full",
                                body: "Only \(ByteFormat.string(s.diskAvailable)) free. Open Cleaner to free up space."))
        }
        if s.memoryPressure == .critical {
            let since = pressureSince ?? now
            pressureSince = since
            if now.timeIntervalSince(since) > 120 {
                let top = s.topMemory.first.map { " \($0.name) uses \(ByteFormat.string(Int64($0.memoryBytes)))." } ?? ""
                alerts.append(Alert(id: "memory", title: "Memory pressure is critical", body: "Consider quitting unused apps.\(top)"))
            }
        } else { pressureSince = nil }

        let hot = s.topCPU.filter { $0.cpuPercent > 90 }
        for p in hot {
            let since = hotProcessSince[p.pid] ?? now
            hotProcessSince[p.pid] = since
            if now.timeIntervalSince(since) > 300 {
                alerts.append(Alert(id: "cpu.\(p.name)", title: "\(p.name) is using a lot of CPU",
                                    body: "It has used over 90% CPU for more than 5 minutes."))
            }
        }
        hotProcessSince = hotProcessSince.filter { pid, _ in hot.contains { $0.pid == pid } }

        if let health = s.battery?.healthPercent, health < 80 {
            alerts.append(Alert(id: "battery", title: "Battery health is \(health)%", body: "Your battery may need service soon."))
        }

        // New launch agents/daemons: a cheap directory listing, at most every 5 minutes.
        if now.timeIntervalSince(lastLaunchItemsCheck) >= 300 {
            lastLaunchItemsCheck = now
            let items = LaunchItemsScanner.plistIdentifiers()
            if let known = knownLaunchItems {
                let added = items.subtracting(known)
                if !added.isEmpty {
                    alerts.append(Alert(id: "launch.\(added.sorted().joined())", title: "New background item added",
                                        body: "\(Plural.count(added.count, "new item")) will start automatically. Review them in Login Items."))
                }
            }
            knownLaunchItems = items
        }

        return alerts.filter { alert in
            if let last = lastFired[alert.id], now.timeIntervalSince(last) < 3600 { return false }
            lastFired[alert.id] = now
            return true
        }
    }
}

public enum Notifier {
    public static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    public static func post(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
