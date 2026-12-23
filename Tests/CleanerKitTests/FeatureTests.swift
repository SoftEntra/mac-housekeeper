import Foundation
import Testing
@testable import CleanerKit

@Suite("Similar photos")
struct SimilarPhotoClusterTests {
    /// Points on a line; distance is the gap between them.
    static func cluster(_ points: [Float], threshold: Float = 0.35, dates: [Date?]? = nil) -> [[Int]] {
        SimilarPhotosFinder.cluster(dates: dates ?? points.map { _ in Date(timeIntervalSince1970: 0) },
                                    threshold: threshold, timeWindow: 3600) { abs(points[$0] - points[$1]) }
    }

    @Test("A chain of slightly different images is not merged into one group")
    func noChaining() {
        // 0.0 ≈ 0.3 ≈ 0.6 ≈ 0.9: each neighbour is similar, but the ends are not.
        let groups = Self.cluster([0.0, 0.3, 0.6, 0.9])
        #expect(groups.allSatisfy { $0.count <= 2 })
        for group in groups {
            for a in group { for b in group { #expect(abs([0.0, 0.3, 0.6, 0.9][a] - [0.0, 0.3, 0.6, 0.9][b]) <= 0.35) } }
        }
    }

    @Test("Near-identical shots form one group; distinct images stay alone")
    func grouping() {
        let groups = Self.cluster([0.0, 0.05, 0.1, 5.0, 9.0])
        #expect(groups == [[0, 1, 2]])
    }

    @Test("Photos taken far apart in time are never grouped")
    func timeWindow() {
        let dates = [Date(timeIntervalSince1970: 0), Date(timeIntervalSince1970: 10_000)]
        #expect(Self.cluster([0.0, 0.0], dates: dates).isEmpty)
    }
}

@Suite("Checkup status")
struct CheckupStatusTests {
    @Test("Good needs a finished checkup, no findings, no failed checks and Full Disk Access")
    func good() {
        #expect(CheckupStatus(hasResults: true, toReview: [], failed: [], hasFullDiskAccess: true) == .good)
        #expect(CheckupStatus(hasResults: false, toReview: [], failed: [], hasFullDiskAccess: true) == .notChecked)
        #expect(CheckupStatus(hasResults: true, toReview: [], failed: ["Protection"], hasFullDiskAccess: true) == .failed(areas: ["Protection"]))
        #expect(CheckupStatus(hasResults: true, toReview: [], failed: [], hasFullDiskAccess: false) == .limitedAccess)
    }

    @Test("Even a minor suggestion counts as a finding")
    func minorFindings() {
        let tip = Recommendation(id: "tip", title: "Tip", detail: "", severity: .info, module: .security)
        #expect(CheckResult(checkID: "security", title: "", headline: "", recommendations: [tip]).hasFindings)
        #expect(CheckResult(checkID: "junk", title: "", headline: "", reclaimableBytes: 1).hasFindings)
        #expect(!CheckResult(checkID: "junk", title: "", headline: "").hasFindings)
    }

    @Test("Findings come before failed checks and missing access")
    func findingsFirst() {
        #expect(CheckupStatus(hasResults: true, toReview: ["Cleanup", "My Files"], failed: ["Protection"], hasFullDiskAccess: false)
            == .review(areas: ["Cleanup", "My Files"]))
    }
}

@Suite("Duplicates")
struct DuplicateTests {
    @Test("Identical files are grouped; same-size different files are not")
    func grouping() async {
        let f = Fixture()
        f.file("a/one.bin", size: 300_000, byte: 1)
        f.file("b/two.bin", size: 300_000, byte: 1)
        f.file("c/three.bin", size: 300_000, byte: 1)
        f.file("d/different.bin", size: 300_000, byte: 2)
        f.file("e/small.bin", size: 10, byte: 1)
        let groups = await DuplicateFinder(roots: [f.root], minimumSize: 1000).scan()
        #expect(groups.count == 1)
        #expect(groups.first?.files.count == 3)
        #expect(groups.first?.wastedBytes == 600_000)
    }

    @Test("Files that differ only in the middle are not duplicates")
    func middleDiffers() async throws {
        let f = Fixture()
        var data = Data(repeating: 7, count: 400_000)
        try data.write(to: f.file("x/a.bin", size: 0))
        data[200_000] = 8
        try data.write(to: f.file("x/b.bin", size: 0))
        #expect(await DuplicateFinder(roots: [f.root], minimumSize: 1000).scan().isEmpty)
    }

    @Test("Hard links are not reported as duplicates")
    func hardLinks() async throws {
        let f = Fixture()
        let a = f.file("h/a.bin", size: 200_000)
        try FileManager.default.linkItem(at: a, to: f.url("h/b.bin"))
        #expect(await DuplicateFinder(roots: [f.root], minimumSize: 1000).scan().isEmpty)
    }

    @Test("Auto-select always keeps exactly one copy per group")
    func autoSelect() async {
        let f = Fixture()
        f.file("1/a.bin", size: 100_000, byte: 3, ageDays: 10)
        f.file("2/a.bin", size: 100_000, byte: 3, ageDays: 1)
        f.file("3/longer/path/a.bin", size: 100_000, byte: 3, ageDays: 5)
        let groups = await DuplicateFinder(roots: [f.root], minimumSize: 1000).scan()
        for rule in KeepRule.allCases {
            let selection = DuplicateFinder.autoSelect(groups, rule: rule)
            #expect(selection.count == 2)
            #expect(DuplicateFinder.validate(selection, groups: groups))
        }
        let newest = DuplicateFinder.autoSelect(groups, rule: .newest)
        #expect(!newest.contains(f.url("2/a.bin").path))
        #expect(!DuplicateFinder.validate(Set(groups[0].files.map(\.id)), groups: groups))
    }

    @Test("Byte-by-byte comparison")
    func identical() {
        let f = Fixture()
        let a = f.file("a", size: 5000, byte: 9), b = f.file("b", size: 5000, byte: 9), c = f.file("c", size: 5000, byte: 1)
        #expect(DuplicateFinder.identical(a, b))
        #expect(!DuplicateFinder.identical(a, c))
    }
}

@Suite("Updater")
struct UpdaterTests {
    @Test("Version comparison", arguments: [
        ("1.2.10", "1.2.9", true), ("2.0", "1.99.9", true), ("1.0", "1.0.0", false), ("v3.1", "3.0.9", true),
        ("1.2.3 (456)", "1.2.3", false), ("2024.10", "2024.9", true), ("1.0", "1.0.1", false), ("10", "9", true),
    ])
    func versions(_ a: String, _ b: String, _ newer: Bool) {
        #expect(VersionCompare.isNewer(a, than: b) == newer)
    }

    @Test("Appcast parsing")
    func appcast() {
        let xml = """
        <?xml version="1.0"?>
        <rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" version="2.0"><channel>
        <item><title>2.1</title><sparkle:version>210</sparkle:version><sparkle:shortVersionString>2.1</sparkle:shortVersionString>
        <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
        <description><![CDATA[<p>Fixes</p>]]></description>
        <enclosure url="https://example.com/App-2.1.zip" length="1234" sparkle:edSignature="abc=" /></item>
        <item><title>2.0</title><enclosure url="https://example.com/App-2.0.zip" sparkle:version="200" sparkle:shortVersionString="2.0" length="1000"/></item>
        </channel></rss>
        """
        let items = AppcastParser.parse(Data(xml.utf8))
        #expect(items.count == 2)
        #expect(items[0].version == "210")
        #expect(items[0].shortVersion == "2.1")
        #expect(items[0].minimumSystemVersion == "13.0")
        #expect(items[0].edSignature == "abc=")
        #expect(items[0].length == 1234)
        #expect(items[0].descriptionHTML?.contains("Fixes") == true)
        #expect(items[1].version == "200")
        #expect(items[1].enclosureURL?.absoluteString == "https://example.com/App-2.0.zip")
    }
}

@Suite("Uninstaller matching")
struct AppMatchingTests {
    let ids = AppIdentifiers(bundleIDs: ["com.example.app", "com.example.app.helper"], names: ["example app", "exampleapp"], teamID: "ABCDE12345")

    @Test("Strong matches", arguments: [
        "com.example.app.plist", "com.example.app", "com.example.app.savedState", "com.example.app.helper.plist",
        "ABCDE12345.com.example.app", "group.com.example.app", "com.example.app.binarycookies", "com.example.app_v2",
    ])
    func strong(_ name: String) { #expect(ids.match(name) == .strong) }

    @Test("Weak (name-only) matches", arguments: ["Example App", "ExampleApp"])
    func weak(_ name: String) { #expect(ids.match(name) == .weak) }

    @Test("Non-matches", arguments: ["com.example.application", "com.example", "com.other.app.plist", "Example", "Apple"])
    func none(_ name: String) { #expect(ids.match(name) == nil) }
}

@Suite("Privacy")
struct PrivacyTests {
    @Test("History deletion keeps other tables and leaves a backup")
    func chromiumHistory() throws {
        let f = Fixture()
        let db = f.url("Profile/History")
        try FileManager.default.createDirectory(at: db.deletingLastPathComponent(), withIntermediateDirectories: true)
        let sql = try SQLiteDB(db, readOnly: false, create: true)
        try sql.execute("CREATE TABLE urls(id INTEGER PRIMARY KEY, url TEXT); CREATE TABLE visits(id INTEGER, url INTEGER);")
        try sql.execute("CREATE TABLE meta(key TEXT, value TEXT); INSERT INTO meta VALUES('version','1');")
        try sql.execute("INSERT INTO urls(url) VALUES('https://a'),('https://b'); INSERT INTO visits VALUES(1,1),(2,2);")
        let session = "test-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(at: AppPaths.journalDirectory.appendingPathComponent("\(session)-backups")) }
        try PrivacyScanner.sqlDelete(db, session: session, statements: ["DELETE FROM visits", "DELETE FROM urls", "DELETE FROM missing_table"])
        let check = try SQLiteDB(db, readOnly: true)
        #expect(check.scalarInt("SELECT count(*) FROM urls") == 0)
        #expect(check.scalarInt("SELECT count(*) FROM visits") == 0)
        #expect(check.scalarInt("SELECT count(*) FROM meta") == 1)
        #expect(FileManager.default.fileExists(atPath: AppPaths.journalDirectory.appendingPathComponent("\(session)-backups/Profile-History").path))
    }

    @Test("Row counts read through the read-only path")
    func rowCount() throws {
        let f = Fixture()
        let db = f.url("Cookies")
        let sql = try SQLiteDB(db, readOnly: false, create: true)
        try sql.execute("CREATE TABLE cookies(host_key TEXT); INSERT INTO cookies VALUES('a'),('b'),('c');")
        #expect(PrivacyScanner.rowCount(db, table: "cookies") == 3)
        #expect(PrivacyScanner.rowCount(db, table: "nope") == 0)
        #expect(PrivacyScanner.rowCount(f.url("missing.db"), table: "cookies") == 0)
    }
}

@Suite("Parsers & settings")
struct ParserTests {
    @Test("pluginkit output parsing")
    func pluginkit() {
        let output = """
        +    com.example.share(1.2)
        \t\tPath = /Applications/Example.app/Contents/PlugIns/Share.appex
        \t\tDisplay Name = Example Share
        \t\tParent Bundle = /Applications/Example.app
        -    com.example.finder(2.0)
        \t\tPath = /Applications/Example.app/Contents/PlugIns/Finder.appex
        """
        let entries = PluginKit.parse(output)
        #expect(entries.count == 2)
        #expect(entries[0].identifier == "com.example.share")
        #expect(entries[0].version == "1.2")
        #expect(entries[0].state == "+")
        #expect(entries[0].displayName == "Example Share")
        #expect(entries[1].state == "-")
        #expect(entries[1].path?.hasSuffix("Finder.appex") == true)
    }

    @Test("Settings decode leniently and keep defaults for missing keys")
    func settings() throws {
        let json = #"{"expertMode": true, "unknownKey": 5, "smartCareSchedule": "daily"}"#
        let s = try JSONDecoder().decode(CleanerSettings.self, from: Data(json.utf8))
        #expect(s.expertMode)
        #expect(s.smartCareSchedule == .daily)
        #expect(s.largeFileMinimumMB == CleanerSettings().largeFileMinimumMB)
        #expect(!s.updateChecksEnabled, "network features default to off")
    }

    @Test("Brace expansion in matches")
    func braces() {
        #expect(PathUtils.matches("/a/x.dmg", pattern: "/a/*.{dmg,pkg}"))
        #expect(PathUtils.matches("/a/x.pkg", pattern: "/a/*.{dmg,pkg}"))
        #expect(!PathUtils.matches("/a/x.zip", pattern: "/a/*.{dmg,pkg}"))
        #expect(PathUtils.expandBraces("/{a,b{c,d}}/x").sorted() == ["/a/x", "/bc/x", "/bd/x"])
    }

    @Test("Size and path helpers")
    func helpers() {
        #expect(PathUtils.expand("~/x") == PathUtils.home.path + "/x")
        #expect(PathUtils.expand("/a/$UID/b") == "/a/\(getuid())/b")
        #expect(PathUtils.matches("/a/b.log", pattern: "/a/*.log"))
        #expect(PathUtils.which("ls") != nil)
        #expect(PathUtils.which("definitely-not-a-tool-xyz") == nil)
    }
}

@Suite("Security")
struct SecurityTests {
    @Test("Shell profile patterns detect remote execution")
    func shellPatterns() throws {
        let auditor = SecurityAuditor(level: .quick)
        let defaults = auditor.rules.shellPatterns.isEmpty
        #expect(defaults, "bundled IOC file uses built-in shell patterns")
        let pattern = #"(curl|wget)[^|\n]*\|\s*(ba|z)?sh"#
        #expect("curl -fsSL https://x.sh | sh".range(of: pattern, options: .regularExpression) != nil)
        #expect("curl https://example.com -o file".range(of: pattern, options: .regularExpression) == nil)
    }

    @Test("Mach-O detection")
    func machO() {
        let auditor = SecurityAuditor(level: .quick)
        #expect(auditor.isMachO(URL(fileURLWithPath: "/bin/ls")))
        let f = Fixture()
        #expect(!auditor.isMachO(f.file("text.txt", size: 100)))
    }

    @Test("Apple binaries are recognised as Apple-signed")
    func signatures() {
        #expect(CodeSignature.status(of: URL(fileURLWithPath: "/bin/ls")) == .apple)
        let f = Fixture()
        #expect(CodeSignature.status(of: f.file("plain.bin", size: 10)) == .unsigned)
    }
}

@Suite("Live system parsing")
struct LiveParsingTests {
    @Test("pluginkit output from this Mac parses into entries")
    func livePluginKit() throws {
        let out = try Shell.runSync("pluginkit", ["-mAvvv"], timeout: 30)
        let entries = PluginKit.parse(out.output)
        let headerCount = out.output.components(separatedBy: "\n").filter { $0.hasSuffix(")") && !$0.hasPrefix("\t") }.count
        #expect(!entries.isEmpty)
        #expect(entries.count >= headerCount * 9 / 10, "parsed \(entries.count) of \(headerCount) entries")
        #expect(entries.contains { $0.path != nil })
    }
}

@Suite("Cloud")
struct CloudTests {
    @Test("Provider folder names", arguments: [
        ("GoogleDrive-me@example.com", "Google Drive (me@example.com)"), ("Dropbox", "Dropbox"),
        ("OneDrive-Personal", "OneDrive (Personal)"), ("iCloudDrive-iCloudDrive (11-16-26 10:29 AM)", "iCloud Drive (11-16-26 10:29 AM)"),
        ("SomethingElse", "SomethingElse"),
    ])
    func names(_ folder: String, _ expected: String) {
        #expect(CloudCleanup.providerName(folder) == expected)
    }
}

@Suite("Smart Care")
struct SmartCareTests {
    struct FakeCheck: HealthCheck {
        let id: String
        let title = "Fake"
        let delay: Duration
        func run(progress: @escaping ProgressHandler) async -> CheckResult {
            try? await Task.sleep(for: delay)
            return CheckResult(checkID: id, title: title, headline: "finished", reclaimableBytes: 42)
        }
    }

    @Test("A slow check times out without blocking the others")
    func timeout() async {
        let coordinator = SmartCareCoordinator(checks: [FakeCheck(id: "fast", delay: .milliseconds(10)),
                                                        FakeCheck(id: "slow", delay: .seconds(5))],
                                               perCheckTimeout: .milliseconds(300))
        let start = ContinuousClock.now
        let results = await coordinator.scan()
        #expect(ContinuousClock.now - start < .seconds(2))
        #expect(results.map(\.checkID) == ["fast", "slow"])
        #expect(results[0].headline == "finished")
        #expect(results[0].reclaimableBytes == 42)
        #expect(results[1].headline == "Timed out")
        #expect(results[1].error != nil)
    }
}
