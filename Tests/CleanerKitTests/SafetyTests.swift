import Foundation
import Testing
@testable import CleanerKit
import CleanerHelperProtocol

@Suite("SafetyGuard")
struct SafetyGuardTests {
    let home = PathUtils.home

    @Test("System locations are protected", arguments: [
        "/", "/System", "/System/Library/CoreServices/Finder.app", "/bin/ls", "/usr/bin/ssh", "/usr/lib/libz.dylib",
        "/private/var/db/dslocal", "/Library/Apple/System", "/etc/hosts", "/Applications", "/Library", "/Users", "/Volumes",
    ])
    func systemPaths(_ path: String) {
        #expect(!SafetyGuard.isAllowed(URL(fileURLWithPath: path)))
    }

    @Test("Home folder roots and sensitive data are protected")
    func homePaths() {
        for rel in ["", "Library", "Library/Caches", "Library/Application Support", "Documents", "Desktop", "Downloads",
                    ".Trash", "Library/Keychains/login.keychain-db", "Library/Mobile Documents/com~apple~CloudDocs/x",
                    "Library/Mail/V10", "Library/Messages/chat.db", ".ssh/id_ed25519", "Library/Photos"] {
            let url = rel.isEmpty ? home : home.appendingPathComponent(rel)
            #expect(!SafetyGuard.isAllowed(url), "should protect ~/\(rel)")
        }
    }

    @Test("Ordinary junk locations are allowed")
    func allowed() {
        for rel in ["Library/Caches/com.example.app", "Library/Logs/Example", ".Trash/old.txt", "Downloads/setup.dmg",
                    "Library/Containers/com.example.app"] {
            #expect(SafetyGuard.isAllowed(home.appendingPathComponent(rel)), "should allow ~/\(rel)")
        }
        #expect(SafetyGuard.isAllowed(URL(fileURLWithPath: "/Applications/Example.app")))
        #expect(SafetyGuard.isAllowed(URL(fileURLWithPath: "/private/var/db/receipts/com.example.pkg.bom")))
    }

    @Test("Files inside app bundles are never allowed")
    func insideBundles() {
        #expect(!SafetyGuard.isAllowed(URL(fileURLWithPath: "/Applications/Example.app/Contents/Resources/en.lproj")))
        #expect(!SafetyGuard.isAllowed(URL(fileURLWithPath: "/Applications/Example.app/Contents/MacOS/Example")))
    }

    @Test("Volume roots and Cleaner's own data are protected")
    func volumesAndOwnData() {
        #expect(!SafetyGuard.isAllowed(URL(fileURLWithPath: "/Volumes/External")))
        #expect(SafetyGuard.isAllowed(URL(fileURLWithPath: "/Volumes/External/old.iso")))
        #expect(!SafetyGuard.isAllowed(AppPaths.supportDirectory.appendingPathComponent("history.json")))
        #expect(!SafetyGuard.isAllowed(AppPaths.supportDirectory))
        // Another app whose folder merely starts with the same name is not Cleaner's data.
        let sibling = AppPaths.supportDirectory.deletingLastPathComponent()
            .appendingPathComponent(AppPaths.supportDirectory.lastPathComponent + " Pro")
        #expect(SafetyGuard.isAllowed(sibling))
    }

    @Test("Open-file snapshot finds files held open by another process")
    func openFileSnapshot() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cleaner-open-\(UUID().uuidString).txt")
        try Data("x".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let holder = Process()
        holder.executableURL = URL(fileURLWithPath: "/usr/bin/tail")
        holder.arguments = ["-f", url.path]
        try holder.run()
        defer { holder.terminate() }
        var found: String?
        for _ in 0..<50 where found == nil {
            found = OpenFiles.Snapshot().holder(of: url)
            if found == nil { usleep(20_000) }
        }
        #expect(found == "tail")
        #expect(OpenFiles.Snapshot().holder(of: url.deletingLastPathComponent().appendingPathComponent("not-open.txt")) == nil)
    }

    @Test("/private aliases are protected the same way", arguments: ["/var/db/dslocal", "/private/var/db/dslocal", "/etc/hosts", "/private/etc/hosts"])
    func privateAliases(_ path: String) {
        #expect(!SafetyGuard.isAllowed(URL(fileURLWithPath: path)))
    }

    @Test("Path traversal cannot escape protection")
    func traversal() {
        #expect(!SafetyGuard.isAllowed(home.appendingPathComponent("Library/Caches/../Keychains/login.keychain-db")))
        #expect(!SafetyGuard.isAllowed(URL(fileURLWithPath: "/Library/Caches/../../System")))
    }
}

@Suite("HelperPathPolicy")
struct HelperPathPolicyTests {
    @Test("Allowed system junk paths", arguments: [
        "/Library/Caches/com.example", "/Library/Logs/Example.log", "/private/var/log/system.log.0.gz",
        "/Library/LaunchDaemons/com.example.helper.plist", "/Library/PrivilegedHelperTools/com.example.helper",
        "/Applications/Example.app", "/Applications/Vendor/Example.app", "/private/var/db/receipts/com.example.bom",
        "/var/log/install.log.1.gz",
    ])
    func allowed(_ path: String) { #expect(HelperPathPolicy.isAllowed(path)) }

    @Test("Rejected paths", arguments: [
        "/", "/System/Library", "/Library/Caches", "/Applications", "/Applications/Example.app/Contents/MacOS/x",
        "/Applications/a/b/c/Example.app", "/Applications/NotAnApp", "/usr/bin/sudo", "relative/path",
        "/Library/Caches/../../etc/passwd", "/Library/Application Support/Apple/x",
        "/Library/Preferences/SystemConfiguration/preferences.plist", "/Users/someone/Documents",
    ])
    func rejected(_ path: String) { #expect(!HelperPathPolicy.isAllowed(path)) }
}
