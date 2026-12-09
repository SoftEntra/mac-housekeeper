import Foundation
import Darwin

public enum PathUtils {
    /// The real home directory of the current user (not a sandbox container).
    /// Resolved once: it is read for nearly every path the app checks, and it cannot change while running.
    public static let home: URL = {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }()

    /// `home.path`, cached.
    public static let homePath: String = home.path
    private static let uidString = String(getuid())

    public static var library: URL { home.appendingPathComponent("Library", isDirectory: true) }

    /// Expands `~` and `$UID` placeholders.
    public static func expand(_ pattern: String) -> String {
        var result = pattern
        if result == "~" { result = homePath } else if result.hasPrefix("~/") { result = homePath + result.dropFirst(1) }
        if result.contains("$UID") { result = result.replacingOccurrences(of: "$UID", with: uidString) }
        return result
    }

    /// Expands a glob pattern (supports `*`, `?`, `[...]`, `{a,b}` and `~`).
    public static func glob(_ pattern: String) -> [URL] {
        let expanded = expand(pattern)
        var gt = glob_t()
        defer { globfree(&gt) }
        let flags = GLOB_BRACE | GLOB_TILDE | GLOB_NOSORT
        guard Darwin.glob(expanded, flags, nil, &gt) == 0 else { return [] }
        var urls: [URL] = []
        for i in 0..<Int(gt.gl_pathc) {
            if let cPath = gt.gl_pathv[i] {
                urls.append(URL(fileURLWithPath: String(cString: cPath)))
            }
        }
        return urls
    }

    /// Shell-style wildcard match on a full path (supports `{a,b}` like `glob`).
    public static func matches(_ path: String, pattern: String) -> Bool {
        expandBraces(expand(pattern)).contains { fnmatch($0, path, 0) == 0 }
    }

    /// Expands `{a,b}` alternatives (nested braces supported).
    static func expandBraces(_ pattern: String) -> [String] {
        guard let open = pattern.firstIndex(of: "{") else { return [pattern] }
        var depth = 0
        var close: String.Index?
        var commas: [String.Index] = []
        var i = open
        while i < pattern.endIndex {
            switch pattern[i] {
            case "{": depth += 1
            case "}": depth -= 1; if depth == 0 { close = i }
            case "," where depth == 1: commas.append(i)
            default: break
            }
            if close != nil { break }
            i = pattern.index(after: i)
        }
        guard let close else { return [pattern] }
        let prefix = String(pattern[..<open])
        let suffix = String(pattern[pattern.index(after: close)...])
        var parts: [String] = []
        var start = pattern.index(after: open)
        for comma in commas + [close] {
            parts.append(String(pattern[start..<comma]))
            start = pattern.index(after: comma)
        }
        return parts.flatMap { expandBraces(prefix + $0 + suffix) }
    }

    /// Finds an executable by name in common locations and `PATH`.
    public static func which(_ tool: String) -> String? {
        if tool.hasPrefix("/") { return FileManager.default.isExecutableFile(atPath: tool) ? tool : nil }
        var dirs = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin",
                    home.appendingPathComponent(".cargo/bin").path,
                    "/Applications/Docker.app/Contents/Resources/bin"]
        if let envPath = ProcessInfo.processInfo.environment["PATH"] {
            dirs.append(contentsOf: envPath.split(separator: ":").map(String.init))
        }
        for dir in dirs {
            let candidate = (dir as NSString).appendingPathComponent(tool)
            if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
        }
        return nil
    }
}

/// Locations the app writes its own data to.
public enum AppPaths {
    public static let bundleIdentifier = "app.cleaner.Cleaner"

    /// Path of `supportDirectory`, without the directory-creation side effect (for fast checks).
    public static let supportPath: String = PathUtils.library.appendingPathComponent("Application Support/Cleaner").path

    public static var supportDirectory: URL {
        let url = PathUtils.library.appendingPathComponent("Application Support/Cleaner", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    public static var journalDirectory: URL { subdir("Journal") }
    public static var userRulesDirectory: URL { subdir("Rules") }
    public static var cacheDirectory: URL { subdir("Cache") }
    public static var quarantineDirectory: URL {
        let url = subdir("Quarantine")
        chmod(url.path, 0o700)
        return url
    }
    public static var historyFile: URL { supportDirectory.appendingPathComponent("history.json") }

    private static func subdir(_ name: String) -> URL {
        let url = supportDirectory.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
