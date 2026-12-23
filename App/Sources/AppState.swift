import SwiftUI
import CleanerKit
import ServiceManagement

/// Global app state shared by every view.
@MainActor
@Observable
final class AppState {
    static let shared = AppState()

    var selection: Module? = .smartCare {
        didSet { if let selection { lastTool[selection.area] = selection } }
    }
    /// The tool each area showed last, so returning to an area brings back the same tab.
    private var lastTool: [Area: Module] = [:]
    /// Figures and attention dots next to the sidebar's areas, from the last checkup.
    private(set) var badges = AreaBadges.load()
    var settings: CleanerSettings = SettingsStore.load() {
        didSet { if settings != oldValue { SettingsStore.save(settings) } }
    }
    var hasFullDiskAccess = Permissions.hasFullDiskAccess
    var helperStatus: HelperClient.Status = HelperClient.shared.status
    var agentEnabled = false
    var pendingUninstall: URL?
    var toast: Toast?
    var undoAvailable = false
    /// Junk total shown in the menu bar popover, with the time it was measured.
    private(set) var menuBarJunk: (bytes: Int64, date: Date)?
    private var menuBarJunkTask: Task<Void, Never>?

    private init() {
        #if DEBUG
        // `-StartModule junk` opens a module at launch, for screenshots (docs/design/baseline/).
        if let raw = UserDefaults.standard.string(forKey: "StartModule"), let module = Module(rawValue: raw) {
            selection = module
        }
        #endif
    }

    /// Opens an area at the tool it showed last.
    func select(_ area: Area) {
        selection = lastTool[area] ?? area.defaultTool
    }

    /// What the last checkup in this app found. Scheduled background scans don't save their findings.
    var checkupStatus: CheckupStatus {
        CheckupStatus(hasResults: badges.date != nil,
                      toReview: Area.sidebarAreas.filter { badges[$0]?.isWorthALook == true }.map(\.title),
                      failed: badges.failedAreas.map(\.title),
                      hasFullDiskAccess: hasFullDiskAccess)
    }

    /// Updates the sidebar figures from a finished checkup.
    func recordCheckup(_ results: [CheckResult]) {
        badges = AreaBadges(results: results)
        badges.save()
    }

    /// Drops an area's figure once the user cleans there, so the sidebar never shows space that is already gone.
    /// The attention dot stays: it is only cleared by the next checkup.
    func clearBadgeFigure(for area: Area) {
        guard badges[area]?.text != nil else { return }
        badges[area]?.text = nil
        badges[area]?.detail = nil
        badges.save()
    }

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
            show("Could not install the helper: \(error.localizedDescription)", isError: true)
        }
        helperStatus = HelperClient.shared.status
    }

    func setAgentEnabled(_ enabled: Bool) {
        let service = SMAppService.loginItem(identifier: "app.cleaner.Cleaner.Agent")
        do {
            if enabled { try service.register() } else { try service.unregister() }
        } catch {
            show("Could not change the background agent: \(error.localizedDescription)", isError: true)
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

    /// Shows a transient message over the main window. Errors get a warning glyph instead of a checkmark.
    func show(_ message: String, isError: Bool = false) {
        let toast = Toast(message: message, isError: isError)
        self.toast = toast
        AccessibilityNotification.Announcement(message).post()
        Task {
            try? await Task.sleep(for: .seconds(isError ? 6 : 4))
            if self.toast == toast { self.toast = nil }
        }
    }

    /// Records a finished cleanup and shows a summary.
    func finished(_ report: CleanupReport, module: Module, summary: String) {
        if report.removedCount > 0 {
            HistoryStore.append(HistoryEvent(module: module, summary: summary, freedBytes: report.freedBytes,
                                             itemCount: report.removedCount, session: report.session))
            menuBarJunk = nil
            clearBadgeFigure(for: module.area)
        }
        refreshEnvironment()
    }
}

struct Toast: Equatable {
    let id = UUID()
    let message: String
    let isError: Bool
}
