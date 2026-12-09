import Foundation

/// Constants shared by the app, the CLI and the privileged helper.
public enum HelperConstants {
    /// Mach service name of the privileged helper (must match the launchd plist).
    public static let machServiceName = "app.cleaner.Cleaner.Helper"
    /// launchd plist file name inside `Contents/Library/LaunchDaemons`.
    public static let daemonPlistName = "app.cleaner.Cleaner.Helper.plist"
    /// Bundle identifier prefix every legitimate client must have.
    public static let clientIdentifierPrefix = "app.cleaner.Cleaner"
    /// Protocol version; bump when the XPC interface changes.
    public static let version = 1
}

/// Maintenance and system tasks the helper may run. The helper maps every id to a
/// fixed executable + argument list; it never runs arbitrary command strings.
public enum HelperTask: String, CaseIterable, Sendable, Codable {
    case flushDNS
    case reindexSpotlight
    case purgeMemory
    case runPeriodic
    case dumpBackgroundTasks
}

/// XPC interface exposed by `CleanerHelper` (runs as root).
@objc(CleanerHelperXPC)
public protocol CleanerHelperXPC {
    /// Returns the helper protocol version.
    func version(reply: @escaping (Int) -> Void)

    /// Moves the given paths to `/var/root/.Trash` or removes them. Every path is re-validated
    /// by the helper against its own protected-path denylist and allowed prefixes.
    /// Reply: array of paths that failed, and an optional error message.
    func removeItems(_ paths: [String], permanently: Bool, reply: @escaping ([String], String?) -> Void)

    /// Runs an allowlisted task (`HelperTask.rawValue`). Reply: exit status and combined output.
    func runTask(_ taskID: String, reply: @escaping (Int32, String) -> Void)

    /// `launchctl bootout|enable|disable system/<label>` for a daemon label.
    func launchctl(_ action: String, label: String, reply: @escaping (Int32, String) -> Void)

    /// Removes a preferred Wi-Fi network on the given interface.
    func removeWiFiNetwork(_ ssid: String, interface: String, reply: @escaping (Int32, String) -> Void)
}

/// Path policy shared by the helper and the client so both enforce the same rules.
public enum HelperPathPolicy {
    /// Prefixes the helper is allowed to remove from (system-wide junk, launch items, receipts).
    public static let allowedPrefixes: [String] = [
        "/Library/Caches/",
        "/Library/Logs/",
        "/private/var/log/",
        "/Library/LaunchAgents/",
        "/Library/LaunchDaemons/",
        "/Library/PrivilegedHelperTools/",
        "/Library/Application Support/",
        "/Library/Preferences/",
        "/Library/Internet Plug-Ins/",
        "/Library/PreferencePanes/",
        "/Library/Spotlight/",
        "/Library/QuickLook/",
        "/Library/Audio/Plug-Ins/",
        "/Applications/",
        "/Users/Shared/",
        "/private/var/db/receipts/",
    ]

    /// Exact directories that must never be removed even though they match an allowed prefix.
    public static let forbiddenExact: Set<String> = [
        "/Library/Caches", "/Library/Logs", "/private/var/log", "/Library/LaunchAgents",
        "/Library/LaunchDaemons", "/Library/Application Support", "/Library/Preferences",
        "/Applications", "/Users/Shared", "/private/var/db/receipts", "/Library/Application Support/Apple",
        "/Library/Preferences/SystemConfiguration",
    ]

    /// Foundation's standardization strips the `/private` prefix of `/var`, `/tmp` and `/etc`.
    /// Restore it so policy checks always see the canonical path.
    public static func canonical(_ path: String) -> String {
        let standardized = (path as NSString).standardizingPath
        for prefix in ["/var", "/tmp", "/etc"] where standardized == prefix || standardized.hasPrefix(prefix + "/") {
            return "/private" + standardized
        }
        return standardized
    }

    /// Returns true when the helper may remove `path`.
    public static func isAllowed(_ path: String) -> Bool {
        guard !path.split(separator: "/").contains("..") else { return false }
        let standardized = canonical(path)
        guard standardized.hasPrefix("/"), !standardized.contains("/../") else { return false }
        if forbiddenExact.contains(standardized) { return false }
        if standardized.hasPrefix("/Library/Application Support/Apple") { return false }
        if standardized.hasPrefix("/Library/Preferences/SystemConfiguration") { return false }
        if standardized.hasPrefix("/Applications/") {
            // Only whole app bundles directly inside /Applications (or one folder deep).
            let rest = standardized.dropFirst("/Applications/".count)
            let parts = rest.split(separator: "/")
            guard (1...2).contains(parts.count), parts.last?.hasSuffix(".app") == true else { return false }
            return true
        }
        return allowedPrefixes.contains { standardized.hasPrefix($0) }
    }
}
