import Foundation

/// User preferences shared by the app, the agent and the CLI.
public struct CleanerSettings: Codable, Sendable, Equatable {
    public enum Schedule: String, Codable, Sendable, CaseIterable {
        case off, daily, weekly, monthly
        public var interval: TimeInterval? {
            switch self {
            case .off: nil
            case .daily: 86_400
            case .weekly: 7 * 86_400
            case .monthly: 30 * 86_400
            }
        }
    }

    public var expertMode = false
    public var permanentlyDelete = false
    public var excludedPaths: [String] = []
    public var largeFileMinimumMB = 100
    public var largeFileMinimumAgeDays = 180
    public var unusedAppDays = 90
    public var smartCareSchedule: Schedule = .weekly
    public var autoCleanSafeJunk = false
    public var updateChecksEnabled = false
    public var securityRuleUpdatesEnabled = false
    public var menuBarEnabled = true
    public var monitorAlertsEnabled = true
    public var lowDiskThresholdGB = 10
    public var duplicateMinimumSizeKB = 1024
    public var cookieAllowlist: [String] = []
    public var ignoredUpdates: [String: String] = [:]
    public var lastMaintenanceRuns: [String: Date] = [:]
    public var lastSmartCare: Date?
    public var hasCompletedOnboarding = false
    /// Short interface sounds for scans and cleanups. They also follow the system's interface sound setting.
    public var playSounds = true

    public init() {}

    public init(from decoder: Decoder) throws {
        // Decode leniently so new settings never wipe existing ones.
        let defaults = CleanerSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        expertMode = (try? c.decode(Bool.self, forKey: .expertMode)) ?? defaults.expertMode
        permanentlyDelete = (try? c.decode(Bool.self, forKey: .permanentlyDelete)) ?? defaults.permanentlyDelete
        excludedPaths = (try? c.decode([String].self, forKey: .excludedPaths)) ?? defaults.excludedPaths
        largeFileMinimumMB = (try? c.decode(Int.self, forKey: .largeFileMinimumMB)) ?? defaults.largeFileMinimumMB
        largeFileMinimumAgeDays = (try? c.decode(Int.self, forKey: .largeFileMinimumAgeDays)) ?? defaults.largeFileMinimumAgeDays
        unusedAppDays = (try? c.decode(Int.self, forKey: .unusedAppDays)) ?? defaults.unusedAppDays
        smartCareSchedule = (try? c.decode(Schedule.self, forKey: .smartCareSchedule)) ?? defaults.smartCareSchedule
        autoCleanSafeJunk = (try? c.decode(Bool.self, forKey: .autoCleanSafeJunk)) ?? defaults.autoCleanSafeJunk
        updateChecksEnabled = (try? c.decode(Bool.self, forKey: .updateChecksEnabled)) ?? defaults.updateChecksEnabled
        securityRuleUpdatesEnabled = (try? c.decode(Bool.self, forKey: .securityRuleUpdatesEnabled)) ?? defaults.securityRuleUpdatesEnabled
        menuBarEnabled = (try? c.decode(Bool.self, forKey: .menuBarEnabled)) ?? defaults.menuBarEnabled
        monitorAlertsEnabled = (try? c.decode(Bool.self, forKey: .monitorAlertsEnabled)) ?? defaults.monitorAlertsEnabled
        lowDiskThresholdGB = (try? c.decode(Int.self, forKey: .lowDiskThresholdGB)) ?? defaults.lowDiskThresholdGB
        duplicateMinimumSizeKB = (try? c.decode(Int.self, forKey: .duplicateMinimumSizeKB)) ?? defaults.duplicateMinimumSizeKB
        cookieAllowlist = (try? c.decode([String].self, forKey: .cookieAllowlist)) ?? defaults.cookieAllowlist
        ignoredUpdates = (try? c.decode([String: String].self, forKey: .ignoredUpdates)) ?? defaults.ignoredUpdates
        lastMaintenanceRuns = (try? c.decode([String: Date].self, forKey: .lastMaintenanceRuns)) ?? defaults.lastMaintenanceRuns
        lastSmartCare = try? c.decode(Date.self, forKey: .lastSmartCare)
        hasCompletedOnboarding = (try? c.decode(Bool.self, forKey: .hasCompletedOnboarding)) ?? false
        playSounds = (try? c.decode(Bool.self, forKey: .playSounds)) ?? defaults.playSounds
    }
}

/// Persists settings as JSON in Application Support so every Cleaner process sees the same values.
public enum SettingsStore {
    private static var url: URL { AppPaths.supportDirectory.appendingPathComponent("settings.json") }
    private static let lock = NSLock()
    /// Last decoded settings and the file's modification time when they were read. Views and scanners
    /// call `load()` often (for example once per app row); re-reading and decoding the file each time
    /// is wasted work when another process has not changed it.
    nonisolated(unsafe) private static var cached: (stamp: timespec, settings: CleanerSettings)?

    public static func load() -> CleanerSettings {
        lock.lock(); defer { lock.unlock() }
        return loadLocked()
    }

    public static func save(_ settings: CleanerSettings) {
        lock.lock(); defer { lock.unlock() }
        saveLocked(settings)
    }

    /// Reads, changes and writes the settings as one step, so concurrent updates are not lost.
    public static func update(_ change: (inout CleanerSettings) -> Void) {
        lock.lock(); defer { lock.unlock() }
        var settings = loadLocked()
        change(&settings)
        saveLocked(settings)
    }

    private static func stamp(_ path: String) -> timespec? {
        var st = stat()
        return stat(path, &st) == 0 ? st.st_mtimespec : nil
    }

    private static func loadLocked() -> CleanerSettings {
        let file = url
        guard let current = stamp(file.path) else { cached = nil; return CleanerSettings() }
        if let cached, cached.stamp.tv_sec == current.tv_sec, cached.stamp.tv_nsec == current.tv_nsec {
            return cached.settings
        }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: file),
              let settings = try? decoder.decode(CleanerSettings.self, from: data) else { return CleanerSettings() }
        cached = (current, settings)
        return settings
    }

    private static func saveLocked(_ settings: CleanerSettings) {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let file = url
        guard let data = try? encoder.encode(settings), (try? data.write(to: file, options: .atomic)) != nil else { return }
        if let current = stamp(file.path) { cached = (current, settings) } else { cached = nil }
    }
}
