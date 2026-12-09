import Foundation
import CleanerHelperProtocol

/// Hard-coded protection that no rule, setting or user selection can override.
/// See docs/features/README.md §S1.
public enum SafetyGuard {
    /// System locations that must never be modified (prefix match).
    static let protectedPrefixes: [String] = [
        "/System", "/bin", "/sbin", "/usr/bin", "/usr/sbin", "/usr/lib", "/usr/libexec", "/usr/share",
        "/private/var/db", "/Library/Apple", "/private/etc", "/etc", "/dev", "/cores",
        "/Library/Application Support/Apple", "/Library/Preferences/SystemConfiguration",
    ]

    /// Home-relative locations that must never be modified (prefix match).
    static let protectedHomePrefixes: [String] = [
        "Library/Keychains", "Library/Mobile Documents", "Library/Mail", "Library/Messages",
        "Library/Group Containers/group.com.apple.notes", "Library/Photos", "Library/CloudStorage",
        ".ssh", ".gnupg",
    ]

    /// Exact folders that may be cleaned *inside* but never removed themselves.
    static let protectedExact: Set<String> = {
        let home = PathUtils.homePath
        var set: Set<String> = ["/", "/Applications", "/Library", "/Users", "/Volumes", "/private", "/usr", "/usr/local",
                                "/opt", "/opt/homebrew", "/private/var", "/private/tmp", "/tmp"]
        for sub in ["", "/Library", "/Library/Caches", "/Library/Logs", "/Library/Application Support",
                    "/Library/Preferences", "/Library/Containers", "/Library/Group Containers",
                    "/Library/LaunchAgents", "/Library/Developer", "/Desktop", "/Documents", "/Downloads",
                    "/Pictures", "/Movies", "/Music", "/Public", "/.Trash", "/Applications"] {
            set.insert(home + sub)
        }
        return set
    }()

    /// Home-relative protected prefixes resolved to absolute paths once.
    private static let protectedHomeAbsolute: [String] = protectedHomePrefixes.map { PathUtils.homePath + "/" + $0 }

    /// Path prefixes of the app's own data, which scanners must leave alone.
    static let ownDataPrefixes: [String] = [AppPaths.supportPath]

    public enum Verdict: Equatable, Sendable {
        case allowed
        case denied(String)
        public var isAllowed: Bool { self == .allowed }
    }

    /// Checks whether `url` may be moved to the Trash or deleted.
    public static func check(_ url: URL) -> Verdict {
        let path = HelperPathPolicy.canonical(url.standardizedFileURL.resolvingSymlinksInParentPath().path)
        if path.isEmpty || !path.hasPrefix("/") { return .denied("Not an absolute path") }
        if protectedExact.contains(path) { return .denied("Protected folder") }

        let isReceipt = path.hasPrefix("/private/var/db/receipts/")
        for prefix in protectedPrefixes where !isReceipt && (path == prefix || path.hasPrefix(prefix + "/")) {
            return .denied("System location")
        }
        for prefix in protectedHomeAbsolute {
            if path == prefix || path.hasPrefix(prefix + "/") {
                return .denied("Protected user data")
            }
        }
        for prefix in ownDataPrefixes where path == prefix || path.hasPrefix(prefix + "/") {
            return .denied("Cleaner's own data")
        }
        // Volume roots
        let comps = url.standardizedFileURL.pathComponents
        if comps.count <= 3, comps.first == "/", comps.count > 1, comps[1] == "Volumes" {
            return .denied("Volume root")
        }
        // Never remove items *inside* an application bundle; whole bundles are fine.
        if let range = path.range(of: ".app/") {
            let afterApp = path[range.upperBound...]
            if !afterApp.isEmpty { return .denied("Inside an application bundle") }
        }
        return .allowed
    }

    public static func isAllowed(_ url: URL) -> Bool { check(url).isAllowed }
}

private extension URL {
    /// Resolves symlinks in the parent path only (so a symlink itself is treated as the item).
    func resolvingSymlinksInParentPath() -> URL {
        let parent = deletingLastPathComponent().resolvingSymlinksInPath()
        return parent.appendingPathComponent(lastPathComponent)
    }
}
