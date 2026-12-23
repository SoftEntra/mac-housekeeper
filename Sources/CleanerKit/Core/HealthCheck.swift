import Foundation

/// Progress callback: fraction 0...1 and a short status message.
public typealias ProgressHandler = @Sendable (Double, String) -> Void

/// A recommendation produced by a health check.
public struct Recommendation: Identifiable, Sendable, Hashable {
    public enum Severity: Int, Sendable, Comparable {
        case info, suggestion, warning, critical
        public static func < (l: Self, r: Self) -> Bool { l.rawValue < r.rawValue }
    }
    public let id: String
    public let title: String
    public let detail: String
    public let severity: Severity
    /// Sidebar destination that resolves the recommendation.
    public let module: Module
    public let bytes: Int64
    /// How many items the recommendation covers (apps, login items, updates…), or 0 when it has no count.
    public let count: Int

    public init(id: String, title: String, detail: String, severity: Severity = .suggestion, module: Module, bytes: Int64 = 0,
                count: Int = 0) {
        self.id = id; self.title = title; self.detail = detail; self.severity = severity; self.module = module; self.bytes = bytes
        self.count = count
    }
}

/// Result of one Smart Care check.
public struct CheckResult: Sendable {
    public let checkID: String
    public let title: String
    public let headline: String
    public var reclaimableBytes: Int64
    public var recommendations: [Recommendation]
    /// Rule results whose `safe` items may be cleaned automatically.
    public var safeJunk: [RuleScanResult]
    public var error: String?

    public init(checkID: String, title: String, headline: String, reclaimableBytes: Int64 = 0,
                recommendations: [Recommendation] = [], safeJunk: [RuleScanResult] = [], error: String? = nil) {
        self.checkID = checkID; self.title = title; self.headline = headline; self.reclaimableBytes = reclaimableBytes
        self.recommendations = recommendations; self.safeJunk = safeJunk; self.error = error
    }
}

extension CheckResult {
    /// Whether the check found anything to clean or review, however minor.
    public var hasFindings: Bool { reclaimableBytes > 0 || !recommendations.isEmpty }
}

/// A Smart Care check implemented by a feature module.
public protocol HealthCheck: Sendable {
    var id: String { get }
    var title: String { get }
    func run(progress: @escaping ProgressHandler) async -> CheckResult
}

/// App modules (sidebar destinations).
public enum Module: String, CaseIterable, Sendable, Identifiable, Codable {
    case smartCare, junk, uninstaller, updater, spaceLens, largeFiles, duplicates, similarPhotos,
         cloud, privacy, permissions, security, loginItems, maintenance, extensions, monitor, history

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .smartCare: "Checkup"
        case .junk: "System Junk"
        case .uninstaller: "Uninstaller"
        case .updater: "Updater"
        case .spaceLens: "Storage Map"
        case .largeFiles: "Large & Old Files"
        case .duplicates: "Duplicates"
        case .similarPhotos: "Similar Photos"
        case .cloud: "Cloud Space"
        case .privacy: "Privacy"
        case .permissions: "App Permissions"
        case .security: "Security Audit"
        case .loginItems: "Login Items"
        case .maintenance: "Maintenance"
        case .extensions: "Extensions"
        case .monitor: "System Monitor"
        case .history: "History"
        }
    }

    public var symbol: String {
        switch self {
        case .smartCare: "sparkles"
        case .junk: "trash.circle"
        case .uninstaller: "xmark.bin"
        case .updater: "arrow.triangle.2.circlepath"
        case .spaceLens: "circle.hexagongrid"
        case .largeFiles: "doc.zipper"
        case .duplicates: "doc.on.doc"
        case .similarPhotos: "photo.on.rectangle.angled"
        case .cloud: "icloud"
        case .privacy: "hand.raised"
        case .permissions: "lock.shield"
        case .security: "checkmark.shield"
        case .loginItems: "power"
        case .maintenance: "wrench.and.screwdriver"
        case .extensions: "puzzlepiece.extension"
        case .monitor: "gauge.with.dots.needle.33percent"
        case .history: "clock.arrow.circlepath"
        }
    }

    public var section: String {
        switch self {
        case .smartCare, .history: ""
        case .junk: "Cleanup"
        case .uninstaller, .updater, .extensions: "Applications"
        case .spaceLens, .largeFiles, .duplicates, .similarPhotos, .cloud: "Files"
        case .privacy, .permissions, .security: "Protection"
        case .loginItems, .maintenance, .monitor: "Performance"
        }
    }
}
