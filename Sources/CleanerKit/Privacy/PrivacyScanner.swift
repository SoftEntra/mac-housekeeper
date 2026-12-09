import AppKit

/// A detected browser profile.
public struct BrowserProfile: Identifiable, Sendable, Hashable {
    public enum Engine: String, Sendable { case safari, chromium, firefox }
    public var id: String { "\(browser)|\(name)" }
    public let browser: String
    public let bundleID: String
    public let engine: Engine
    public let name: String
    public let directory: URL
    public let cacheDirectory: URL?
}

/// Kinds of browsing data that can be removed.
public enum PrivacyCategory: String, Sendable, CaseIterable, Identifiable {
    case history = "Browsing History", downloads = "Download History", cookies = "Cookies",
         cache = "Cache", autofill = "Autofill Form Data", localStorage = "Local Storage & IndexedDB",
         sessions = "Open Tabs (Session)", passwords = "Saved Passwords"
    public var id: String { rawValue }
    public var defaultSelected: Bool { ![.passwords, .sessions].contains(self) }
}

public struct PrivacyItem: Identifiable, Sendable, Hashable {
    public var id: String { "\(profile.id)|\(category.rawValue)" }
    public let profile: BrowserProfile
    public let category: PrivacyCategory
    /// Rows (history entries, cookies) or files.
    public let count: Int
    public let size: Int64
    public let files: [URL]
}

/// System-level traces.
public enum SystemTrace: String, Sendable, CaseIterable, Identifiable {
    case recentItems = "Recent Items", quickLook = "Quick Look Cache", terminalHistory = "Terminal History"
    public var id: String { rawValue }
    public var detail: String {
        switch self {
        case .recentItems: "Recently opened documents, apps and servers"
        case .quickLook: "Thumbnails of files you previewed"
        case .terminalHistory: "Commands typed in Terminal (zsh, bash)"
        }
    }
}

/// Browser and system privacy cleanup (docs/features/07-privacy.md).
public enum PrivacyScanner {
    struct ChromiumBrowser { let name: String; let bundleID: String; let dataPath: String; let cachePath: String }

    static let chromiumBrowsers: [ChromiumBrowser] = [
        .init(name: "Google Chrome", bundleID: "com.google.Chrome", dataPath: "Google/Chrome", cachePath: "Google/Chrome"),
        .init(name: "Microsoft Edge", bundleID: "com.microsoft.edgemac", dataPath: "Microsoft Edge", cachePath: "Microsoft Edge"),
        .init(name: "Brave", bundleID: "com.brave.Browser", dataPath: "BraveSoftware/Brave-Browser", cachePath: "BraveSoftware/Brave-Browser"),
        .init(name: "Arc", bundleID: "company.thebrowser.Browser", dataPath: "Arc/User Data", cachePath: "Arc/User Data"),
        .init(name: "Vivaldi", bundleID: "com.vivaldi.Vivaldi", dataPath: "Vivaldi", cachePath: "Vivaldi"),
        .init(name: "Opera", bundleID: "com.operasoftware.Opera", dataPath: "com.operasoftware.Opera", cachePath: "com.operasoftware.Opera"),
        .init(name: "Chromium", bundleID: "org.chromium.Chromium", dataPath: "Chromium", cachePath: "Chromium"),
    ]

    /// Finds installed browser profiles.
    public static func profiles() -> [BrowserProfile] {
        let lib = PathUtils.library
        var result: [BrowserProfile] = []
        let safariDir = lib.appendingPathComponent("Safari")
        if FileManager.default.fileExists(atPath: safariDir.path) {
            result.append(BrowserProfile(browser: "Safari", bundleID: "com.apple.Safari", engine: .safari, name: "Default",
                                         directory: safariDir, cacheDirectory: lib.appendingPathComponent("Caches/com.apple.Safari")))
        }
        for browser in chromiumBrowsers {
            let base = lib.appendingPathComponent("Application Support/\(browser.dataPath)")
            guard let entries = try? FileManager.default.contentsOfDirectory(atPath: base.path) else { continue }
            for entry in entries where entry == "Default" || entry.hasPrefix("Profile ") {
                result.append(BrowserProfile(browser: browser.name, bundleID: browser.bundleID, engine: .chromium, name: entry,
                                             directory: base.appendingPathComponent(entry),
                                             cacheDirectory: lib.appendingPathComponent("Caches/\(browser.cachePath)/\(entry)")))
            }
        }
        let firefox = lib.appendingPathComponent("Application Support/Firefox/Profiles")
        for entry in (try? FileManager.default.contentsOfDirectory(atPath: firefox.path)) ?? [] {
            result.append(BrowserProfile(browser: "Firefox", bundleID: "org.mozilla.firefox", engine: .firefox, name: entry,
                                         directory: firefox.appendingPathComponent(entry),
                                         cacheDirectory: lib.appendingPathComponent("Caches/Firefox/Profiles/\(entry)")))
        }
        return result
    }

    public static func isRunning(_ profile: BrowserProfile) -> Bool { RunningApps.isRunning(profile.bundleID) }

    /// Lists privacy items for every profile.
    public static func scan() -> [PrivacyItem] {
        profiles().flatMap(scan(profile:))
    }

    public static func scan(profile: BrowserProfile) -> [PrivacyItem] {
        var items: [PrivacyItem] = []
        func add(_ category: PrivacyCategory, count: Int, files: [URL]) {
            let existing = files.filter { FileManager.default.fileExists(atPath: $0.path) }
            let size = existing.reduce(Int64(0)) { $0 + FileSizer.allocatedSize(of: $1) }
            if count > 0 || size > 0 {
                items.append(PrivacyItem(profile: profile, category: category, count: count, size: size, files: existing))
            }
        }
        let dir = profile.directory
        switch profile.engine {
        case .safari:
            let history = dir.appendingPathComponent("History.db")
            add(.history, count: rowCount(history, table: "history_items"), files: [history])
            let cookies = PathUtils.library.appendingPathComponent("Containers/com.apple.Safari/Data/Library/Cookies")
            add(.cookies, count: fileCount(cookies), files: [cookies, PathUtils.library.appendingPathComponent("Cookies/Cookies.binarycookies")])
            add(.downloads, count: 0, files: [dir.appendingPathComponent("Downloads.plist")])
            add(.localStorage, count: 0, files: [dir.appendingPathComponent("LocalStorage"), dir.appendingPathComponent("Databases"),
                                               PathUtils.library.appendingPathComponent("Containers/com.apple.Safari/Data/Library/WebKit")])
            add(.sessions, count: 0, files: [dir.appendingPathComponent("LastSession.plist")])
            if let cache = profile.cacheDirectory { add(.cache, count: 0, files: [cache]) }
        case .chromium:
            let history = dir.appendingPathComponent("History")
            add(.history, count: rowCount(history, table: "urls"), files: [history])
            add(.downloads, count: rowCount(history, table: "downloads"), files: [])
            let cookies = dir.appendingPathComponent("Cookies")
            let networkCookies = dir.appendingPathComponent("Network/Cookies")
            add(.cookies, count: rowCount(networkCookies, table: "cookies") + rowCount(cookies, table: "cookies"), files: [cookies, networkCookies])
            add(.autofill, count: rowCount(dir.appendingPathComponent("Web Data"), table: "autofill"), files: [])
            add(.localStorage, count: 0, files: [dir.appendingPathComponent("Local Storage"), dir.appendingPathComponent("IndexedDB"),
                                               dir.appendingPathComponent("Session Storage")])
            add(.sessions, count: 0, files: [dir.appendingPathComponent("Sessions")])
            add(.passwords, count: rowCount(dir.appendingPathComponent("Login Data"), table: "logins"), files: [])
            var caches = [dir.appendingPathComponent("Cache"), dir.appendingPathComponent("Code Cache"), dir.appendingPathComponent("GPUCache")]
            if let cache = profile.cacheDirectory { caches.append(cache) }
            add(.cache, count: 0, files: caches)
        case .firefox:
            let places = dir.appendingPathComponent("places.sqlite")
            add(.history, count: rowCount(places, table: "moz_historyvisits"), files: [])
            add(.cookies, count: rowCount(dir.appendingPathComponent("cookies.sqlite"), table: "moz_cookies"),
                files: [dir.appendingPathComponent("cookies.sqlite")])
            add(.autofill, count: rowCount(dir.appendingPathComponent("formhistory.sqlite"), table: "moz_formhistory"),
                files: [dir.appendingPathComponent("formhistory.sqlite")])
            add(.localStorage, count: 0, files: [dir.appendingPathComponent("storage"), dir.appendingPathComponent("webappsstore.sqlite")])
            add(.sessions, count: 0, files: [dir.appendingPathComponent("sessionstore.jsonlz4"),
                                           dir.appendingPathComponent("sessionstore-backups")])
            add(.passwords, count: 0, files: [dir.appendingPathComponent("logins.json")])
            if let cache = profile.cacheDirectory { add(.cache, count: 0, files: [cache.appendingPathComponent("cache2")]) }
        }
        return items
    }

    static func rowCount(_ db: URL, table: String) -> Int {
        guard FileManager.default.fileExists(atPath: db.path), let sql = try? SQLiteDB(db, readOnly: true),
              sql.tableExists(table) else { return 0 }
        return sql.scalarInt("SELECT count(*) FROM \(table)")
    }

    static func fileCount(_ dir: URL) -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: dir.path).count) ?? 0
    }

    // MARK: Cleaning

    public enum PrivacyError: Error, LocalizedError {
        case browserRunning(String)
        public var errorDescription: String? {
            if case let .browserRunning(name) = self { return "Quit \(name) first." }
            return nil
        }
    }

    /// Cleans the given items. SQLite databases are backed up to the journal session folder first.
    public static func clean(_ items: [PrivacyItem], allowlist: [String] = []) async throws -> CleanupReport {
        for item in items where isRunning(item.profile) { throw PrivacyError.browserRunning(item.profile.browser) }
        let executor = CleanupExecutor()
        let session = await Journal.shared.newSession(label: "privacy")
        var report = CleanupReport(session: session)
        var fileRemovals: [FileItem] = []

        for item in items {
            let dir = item.profile.directory
            switch (item.profile.engine, item.category) {
            case (.safari, .history):
                try sqlDelete(dir.appendingPathComponent("History.db"), session: session,
                              statements: ["DELETE FROM history_visits", "DELETE FROM history_items", "DELETE FROM history_tombstones"])
            case (.chromium, .history):
                try sqlDelete(dir.appendingPathComponent("History"), session: session,
                              statements: ["DELETE FROM visits", "DELETE FROM urls", "DELETE FROM keyword_search_terms", "DELETE FROM segments"])
            case (.chromium, .downloads):
                try sqlDelete(dir.appendingPathComponent("History"), session: session,
                              statements: ["DELETE FROM downloads", "DELETE FROM downloads_url_chains"])
            case (.chromium, .cookies) where !allowlist.isEmpty:
                let keep = allowlist.map { "host_key NOT LIKE '%\($0.replacingOccurrences(of: "'", with: ""))'" }.joined(separator: " AND ")
                for db in ["Network/Cookies", "Cookies"] {
                    try sqlDelete(dir.appendingPathComponent(db), session: session, statements: ["DELETE FROM cookies WHERE \(keep)"])
                }
            case (.chromium, .autofill):
                try sqlDelete(dir.appendingPathComponent("Web Data"), session: session, statements: ["DELETE FROM autofill"])
            case (.chromium, .passwords):
                try sqlDelete(dir.appendingPathComponent("Login Data"), session: session, statements: ["DELETE FROM logins"])
            case (.firefox, .history):
                try sqlDelete(dir.appendingPathComponent("places.sqlite"), session: session,
                              statements: ["DELETE FROM moz_historyvisits",
                                           "UPDATE moz_places SET visit_count = 0, last_visit_date = NULL"])
            case (.firefox, .cookies) where !allowlist.isEmpty:
                let keep = allowlist.map { "host NOT LIKE '%\($0.replacingOccurrences(of: "'", with: ""))'" }.joined(separator: " AND ")
                try sqlDelete(dir.appendingPathComponent("cookies.sqlite"), session: session, statements: ["DELETE FROM moz_cookies WHERE \(keep)"])
            default:
                fileRemovals += item.files.compactMap(FileItem.make)
            }
            report.removedCount += max(item.count, 1)
            report.freedBytes += item.files.isEmpty ? 0 : item.size
        }
        if !fileRemovals.isEmpty {
            let fileReport = await executor.execute([CleanupRequest(items: fileRemovals, ruleID: "privacy")], label: "privacy-files")
            report.failures += fileReport.failures
        }
        HistoryStore.append(HistoryEvent(module: .privacy, summary: "Cleaned \(Plural.count(items.count, "privacy item"))",
                                         freedBytes: report.freedBytes, itemCount: report.removedCount, session: session))
        return report
    }

    /// Backs up a database into the journal folder, then runs delete statements in a transaction.
    static func sqlDelete(_ db: URL, session: String, statements: [String]) throws {
        guard FileManager.default.fileExists(atPath: db.path) else { return }
        let backup = AppPaths.journalDirectory.appendingPathComponent("\(session)-backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true)
        let name = db.deletingLastPathComponent().lastPathComponent + "-" + db.lastPathComponent
        try? FileManager.default.copyItem(at: db, to: backup.appendingPathComponent(name))
        let sql = try SQLiteDB(db, readOnly: false)
        try sql.execute("BEGIN")
        for statement in statements {
            // Tables differ between versions; ignore missing tables.
            try? sql.execute(statement)
        }
        try sql.execute("COMMIT")
        try? sql.execute("VACUUM")
    }

    // MARK: System traces

    public static func traceSize(_ trace: SystemTrace) -> Int64 {
        traceFiles(trace).reduce(0) { $0 + FileSizer.allocatedSize(of: $1) }
    }

    static func traceFiles(_ trace: SystemTrace) -> [URL] {
        switch trace {
        case .recentItems:
            let dir = PathUtils.library.appendingPathComponent("Application Support/com.apple.sharedfilelist")
            let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil)
            return (e?.compactMap { $0 as? URL } ?? []).filter {
                ["sfl2", "sfl3"].contains($0.pathExtension) && ($0.lastPathComponent.contains("Recent") || $0.deletingLastPathComponent().lastPathComponent.contains("ApplicationRecentDocuments"))
            }
        case .quickLook:
            return []
        case .terminalHistory:
            return [".zsh_history", ".bash_history", ".zsh_sessions"].map { PathUtils.home.appendingPathComponent($0) }
                .filter { FileManager.default.fileExists(atPath: $0.path) }
        }
    }

    public static func clean(_ traces: [SystemTrace]) async -> CleanupReport {
        var report = CleanupReport(session: await Journal.shared.newSession(label: "traces"))
        for trace in traces {
            switch trace {
            case .quickLook:
                _ = try? await Shell.run("qlmanage", ["-r", "cache"])
                report.removedCount += 1
            default:
                let items = traceFiles(trace).compactMap(FileItem.make)
                report.merge(await CleanupExecutor().execute([CleanupRequest(items: items, ruleID: "privacy.\(trace)")], label: "traces"))
            }
        }
        if traces.contains(.recentItems) { _ = try? await Shell.run("killall", ["sharedfilelistd"]) }
        return report
    }

    // MARK: Wi-Fi

    public static func wifiInterface() async -> String? {
        guard let out = try? await Shell.run("networksetup", ["-listallhardwareports"]) else { return nil }
        let lines = out.output.components(separatedBy: "\n")
        for (i, line) in lines.enumerated() where line.contains("Wi-Fi") || line.contains("AirPort") {
            if i + 1 < lines.count, lines[i + 1].hasPrefix("Device: ") {
                return String(lines[i + 1].dropFirst("Device: ".count))
            }
        }
        return nil
    }

    public static func savedWiFiNetworks() async -> [String] {
        guard let interface = await wifiInterface(),
              let out = try? await Shell.run("networksetup", ["-listpreferredwirelessnetworks", interface]) else { return [] }
        return out.output.components(separatedBy: "\n").dropFirst().map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}
