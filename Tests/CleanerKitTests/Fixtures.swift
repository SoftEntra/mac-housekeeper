import Foundation
@testable import CleanerKit

/// Temporary fixture folder, removed when the value is deallocated.
final class Fixture {
    let root: URL

    init(_ name: String = #function) {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanerTests-\(UUID().uuidString.prefix(8))", isDirectory: true)
        root = base.resolvingSymlinksInPath()
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func url(_ relative: String) -> URL { root.appendingPathComponent(relative) }

    /// Creates a file with `size` bytes of (optionally seeded) content.
    @discardableResult
    func file(_ relative: String, size: Int = 1024, byte: UInt8 = 0x41, ageDays: Int? = nil) -> URL {
        let url = self.url(relative)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: url.path, contents: Data(repeating: byte, count: size))
        if let ageDays { setAge(url, days: ageDays) }
        return url
    }

    @discardableResult
    func dir(_ relative: String) -> URL {
        let url = self.url(relative)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func setAge(_ url: URL, days: Int) {
        let date = Date().addingTimeInterval(-Double(days) * 86_400)
        try? FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
    }

    func exists(_ relative: String) -> Bool { FileManager.default.fileExists(atPath: url(relative).path) }
}

/// Journal in an isolated folder so tests never touch real user data.
func makeJournal(_ fixture: Fixture) -> Journal {
    Journal(directory: fixture.dir(".journal"))
}

func rule(_ id: String, targets: [RuleTarget], exclude: [String] = [], safety: SafetyLevel = .safe,
          action: RuleAction = .trash, appClosed: [String] = []) -> Rule {
    Rule(id: id, name: id, category: .user, description: "test", safety: safety, requiresAppClosed: appClosed,
         targets: targets, exclude: exclude, action: action)
}
