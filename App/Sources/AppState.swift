import SwiftUI
import CleanerKit
import ServiceManagement

/// Global app state shared by every view.
@MainActor
@Observable
final class AppState {
    static let shared = AppState()

    var selection: Module? = .smartCare
    var settings: CleanerSettings = SettingsStore.load() {
        didSet { if settings != oldValue { SettingsStore.save(settings) } }
    }
    var hasFullDiskAccess = Permissions.hasFullDiskAccess
    var helperStatus: HelperClient.Status = HelperClient.shared.status
    var agentEnabled = false
    var pendingUninstall: URL?
    var toast: String?
    var undoAvailable = false
    /// Junk total shown in the menu bar popover, with the time it was measured.
    private(set) var menuBarJunk: (bytes: Int64, date: Date)?
    private var menuBarJunkTask: Task<Void, Never>?

    private init() {}

    /// Measures junk for the menu bar popover at most every 10 minutes. A junk scan walks many
    /// folders, so running one each time the popover opens wastes CPU, disk and battery.
    func refreshMenuBarJunk() {
        if let last = menuBarJunk, Date().timeIntervalSince(last.date) < 600 { return }
        guard menuBarJunkTask == nil else { return }
        menuBarJunkTask = Task.detached(priority: .utility) {
            let bytes = await JunkHealthCheck().run { _, _ in }.reclaimableBytes
            await MainActor.run {
                AppState.shared.menuBarJunk = (bytes, Date())
                AppState.shared.menuBarJunkTask = nil
            }
        }
    }

    func refreshEnvironment() {
        hasFullDiskAccess = Permissions.hasFullDiskAccess
        helperStatus = HelperClient.shared.status
        agentEnabled = SMAppService.loginItem(identifier: "app.cleaner.Cleaner.Agent").status == .enabled
        Task { undoAvailable = await Journal.shared.lastUndoableSession() != nil }
    }

    func installHelper() {
        do {
            try HelperClient.shared.install()
        } catch {
            show("Could not install the helper: \(error.localizedDescription)")
        }
        helperStatus = HelperClient.shared.status
    }

    func setAgentEnabled(_ enabled: Bool) {
        let service = SMAppService.loginItem(identifier: "app.cleaner.Cleaner.Agent")
        do {
            if enabled { try service.register() } else { try service.unregister() }
        } catch {
            show("Could not change the background agent: \(error.localizedDescription)")
        }
        agentEnabled = service.status == .enabled
    }

    func undoLastCleanup() async {
        guard let session = await Journal.shared.lastUndoableSession() else {
            show("Nothing to undo.")
            return
        }
        let result = await Journal.shared.undo(session: session)
        show(result.failed.isEmpty ? "Restored \(Plural.count(result.restored, "item"))." : "Restored \(Plural.count(result.restored, "item")); \(result.failed.count) could not be restored.")
        refreshEnvironment()
    }

    func show(_ message: String) {
        toast = message
        AccessibilityNotification.Announcement(message).post()
        Task {
            try? await Task.sleep(for: .seconds(4))
            if toast == message { toast = nil }
        }
    }

    /// Records a finished cleanup and shows a summary.
    func finished(_ report: CleanupReport, module: Module, summary: String) {
        if report.removedCount > 0 {
            HistoryStore.append(HistoryEvent(module: module, summary: summary, freedBytes: report.freedBytes,
                                             itemCount: report.removedCount, session: report.session))
            menuBarJunk = nil
        }
        refreshEnvironment()
    }
}
