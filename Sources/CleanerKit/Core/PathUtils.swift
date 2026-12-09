import Foundation
import Darwin

public enum PathUtils {
    /// The real home directory of the current user (not a sandbox container).
    public static var home: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    public static var library: URL { home.appendingPathComponent("Library", isDirectory: true) }

    /// Expands `~` and `$UID` placeholders.
    public static func expand(_ pattern: String) -> String {
        var result = pattern
        if result == "~" { result = home.path }
        else if result.hasPrefix("~/") { result = home.path + result.dropFirst(1) }
        result = result.replacingOccurrences(of: "$UID", with: String(getuid()))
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

    /// Shell-style wildcard match on a full path.
    public static func matches(_ path: String, pattern: String) -> Bool {
        fnmatch(expand(pattern), path, 0) == 0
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
