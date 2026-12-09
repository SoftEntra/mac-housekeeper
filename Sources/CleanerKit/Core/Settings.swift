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
    }
}

/// Persists settings as JSON in Application Support so every Cleaner process sees the same values.
public enum SettingsStore {
    private static var url: URL { AppPaths.supportDirectory.appendingPathComponent("settings.json") }
    private static let lock = NSLock()

    public static func load() -> CleanerSettings {
        lock.lock(); defer { lock.unlock() }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: url),
              let settings = try? decoder.decode(CleanerSettings.self, from: data) else { return CleanerSettings() }
        return settings
    }

    public static func save(_ settings: CleanerSettings) {
        lock.lock(); defer { lock.unlock() }
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(settings) { try? data.write(to: url, options: .atomic) }
    }

    public static func update(_ change: (inout CleanerSettings) -> Void) {
        var settings = load()
        change(&settings)
        save(settings)
    }
}
