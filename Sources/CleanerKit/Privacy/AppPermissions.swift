import Foundation

/// A TCC permission granted (or denied) to an app.
public struct PermissionGrant: Identifiable, Sendable, Hashable {
    public var id: String { "\(client)|\(service.rawValue)" }
    public let client: String           // bundle id or path
    public let service: PermissionService
    public let allowed: Bool
    public let lastModified: Date?
    public let isSystemWide: Bool
}

public enum PermissionService: String, Sendable, CaseIterable, Identifiable {
    case camera = "kTCCServiceCamera"
    case microphone = "kTCCServiceMicrophone"
    case screenRecording = "kTCCServiceScreenCapture"
    case accessibility = "kTCCServiceAccessibility"
    case fullDiskAccess = "kTCCServiceSystemPolicyAllFiles"
    case inputMonitoring = "kTCCServiceListenEvent"
    case contacts = "kTCCServiceAddressBook"
    case calendars = "kTCCServiceCalendar"
    case reminders = "kTCCServiceReminders"
    case photos = "kTCCServicePhotos"
    case automation = "kTCCServiceAppleEvents"
    case desktop = "kTCCServiceSystemPolicyDesktopFolder"
    case documents = "kTCCServiceSystemPolicyDocumentsFolder"
    case downloads = "kTCCServiceSystemPolicyDownloadsFolder"
    case removableVolumes = "kTCCServiceSystemPolicyRemovableVolumes"
    case appManagement = "kTCCServiceSystemPolicyAppBundles"
    case bluetooth = "kTCCServiceBluetoothAlways"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .camera: "Camera"; case .microphone: "Microphone"; case .screenRecording: "Screen Recording"
        case .accessibility: "Accessibility"; case .fullDiskAccess: "Full Disk Access"; case .inputMonitoring: "Input Monitoring"
        case .contacts: "Contacts"; case .calendars: "Calendars"; case .reminders: "Reminders"; case .photos: "Photos"
        case .automation: "Automation"; case .desktop: "Desktop Folder"; case .documents: "Documents Folder"
        case .downloads: "Downloads Folder"; case .removableVolumes: "Removable Volumes"; case .appManagement: "App Management"
        case .bluetooth: "Bluetooth"
        }
    }

    /// Service name used by `tccutil reset`.
    public var tccutilName: String { String(rawValue.dropFirst("kTCCService".count)) }

    public var pane: Permissions.Pane {
        switch self {
        case .camera: .camera; case .microphone: .microphone; case .screenRecording: .screenRecording
        case .accessibility: .accessibility; case .fullDiskAccess: .fullDiskAccess; case .automation: .automation
        case .appManagement: .appManagement
        default: .privacy
        }
    }

    public var isSensitive: Bool { [.camera, .microphone, .screenRecording, .accessibility, .fullDiskAccess, .inputMonitoring].contains(self) }
}

/// Reads TCC databases (read-only; requires Full Disk Access). Never writes to TCC.db.
public enum AppPermissionsReader {
    static var userDB: URL { PathUtils.library.appendingPathComponent("Application Support/com.apple.TCC/TCC.db") }
    static let systemDB = URL(fileURLWithPath: "/Library/Application Support/com.apple.TCC/TCC.db")

    public static func read() -> [PermissionGrant] {
        read(userDB, systemWide: false) + read(systemDB, systemWide: true)
    }

    static func read(_ url: URL, systemWide: Bool) -> [PermissionGrant] {
        guard let db = try? SQLiteDB(url, readOnly: true), db.tableExists("access") else { return [] }
        let columns = db.columns(of: "access")
        // Schema changed over time: auth_value (macOS 11+) vs allowed (older).
        let allowedExpr = columns.contains("auth_value") ? "auth_value" : (columns.contains("allowed") ? "allowed" : "0")
        let modifiedExpr = columns.contains("last_modified") ? "last_modified" : "0"
        let rows = (try? db.query("SELECT service, client, \(allowedExpr) AS allowed, \(modifiedExpr) AS modified FROM access")) ?? []
        return rows.compactMap { row in
            guard let serviceName = row["service"] as? String, let service = PermissionService(rawValue: serviceName),
                  let client = row["client"] as? String else { return nil }
            let value = (row["allowed"] as? Int64) ?? 0
            let allowed = columns.contains("auth_value") ? value == 2 || value == 3 : value == 1
            let modified = (row["modified"] as? Int64).flatMap { $0 > 0 ? Date(timeIntervalSince1970: TimeInterval($0)) : nil }
            return PermissionGrant(client: client, service: service, allowed: allowed, lastModified: modified, isSystemWide: systemWide)
        }
    }

    /// Resets one permission for one app (the app will ask again next time).
    public static func reset(_ service: PermissionService, bundleID: String) async -> ShellResult {
        (try? await Shell.run("tccutil", ["reset", service.tccutilName, bundleID]))
            ?? ShellResult(status: -1, output: "", error: "tccutil failed")
    }
}
