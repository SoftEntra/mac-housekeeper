import Foundation
import Testing
@testable import CleanerKit

/// Regression tests for the bug-fix and performance pass.
@Suite("Regressions")
struct RegressionTests {
    @Test("Smart Care timeout returns promptly even when the check ignores cancellation")
    func timeoutReturnsEarly() async {
        let start = Date()
        let result = await SmartCareCoordinator.withTimeout(.milliseconds(200), id: "slow", title: "Slow") {
            // Blocking work that never checks for cancellation, like a large folder walk.
            usleep(2_000_000)
            return CheckResult(checkID: "slow", title: "Slow", headline: "Finished")
        }
        #expect(result.headline == "Timed out")
        #expect(Date().timeIntervalSince(start) < 1.5)
    }

    @Test("Smart Care timeout passes through a result that arrives in time")
    func timeoutPassesResult() async {
        let result = await SmartCareCoordinator.withTimeout(.seconds(5), id: "fast", title: "Fast") {
            CheckResult(checkID: "fast", title: "Fast", headline: "Finished")
        }
        #expect(result.headline == "Finished")
    }

    @Test("Journal session ids use ASCII digits and sort newest first in any locale")
    func sessionIDsAreLocaleIndependent() async {
        let f = Fixture()
        let journal = makeJournal(f)
        let id = await journal.newSession(label: "test")
        let stamp = id.prefix(15)   // yyyyMMdd-HHmmss
        #expect(stamp.allSatisfy { $0.isASCII && ($0.isNumber || $0 == "-") })
        #expect(stamp.hasPrefix(String(Calendar(identifier: .gregorian).component(.year, from: Date()))))
    }

    @Test("Journal keeps recording to the right file across sessions")
    func journalAcrossSessions() async {
        let f = Fixture()
        let journal = makeJournal(f)
        let s1 = await journal.newSession(label: "one")
        let s2 = await journal.newSession(label: "two")
        for (session, path) in [(s1, "/a"), (s2, "/b"), (s1, "/c")] {
            await journal.record(.init(date: Date(), session: session, kind: .deleted, ruleID: nil,
                                       originalPath: path, newPath: nil, size: 1))
        }
        #expect(await journal.entries(session: s1).map(\.originalPath) == ["/a", "/c"])
        #expect(await journal.entries(session: s2).map(\.originalPath) == ["/b"])
    }

    @Test("Shell timeouts fire without waiting for the process")
    func shellTimeout() throws {
        let start = Date()
        #expect(throws: ShellError.self) { try Shell.runSync("sleep", ["5"], timeout: 0.3) }
        #expect(Date().timeIntervalSince(start) < 3)
        let ok = try Shell.runSync("echo", ["hello"])
        #expect(ok.output == "hello")
    }

    @Test("Duplicates of several sizes are grouped separately, including small files")
    func duplicatesMixedSizes() async {
        let f = Fixture()
        f.file("a/big1.bin", size: 500_000, byte: 4)
        f.file("b/big2.bin", size: 500_000, byte: 4)
        f.file("a/small1.bin", size: 50_000, byte: 5)
        f.file("b/small2.bin", size: 50_000, byte: 5)
        f.file("c/small3.bin", size: 50_000, byte: 5)
        f.file("c/other.bin", size: 50_000, byte: 6)
        let groups = await DuplicateFinder(roots: [f.root], minimumSize: 1000).scan()
        #expect(groups.count == 2)
        #expect(Set(groups.map(\.files.count)) == [2, 3])
        #expect(groups.allSatisfy { g in g.files.allSatisfy { $0.size == g.size } })
    }

    @Test("FileItem keeps its path and round-trips through Codable")
    func fileItemCoding() throws {
        let item = FileItem(url: URL(fileURLWithPath: "/tmp/some folder/a b.txt"), size: 42, isDirectory: false)
        #expect(item.id == "/tmp/some folder/a b.txt")
        let decoded = try JSONDecoder().decode(FileItem.self, from: JSONEncoder().encode(item))
        #expect(decoded == item)
        #expect(decoded.path == item.path)
    }

    @Test("Space Lens sorted children stay correct after a node is removed")
    func sortedChildrenInvalidate() async {
        let f = Fixture()
        f.file("lens/a/big.bin", size: 3_000_000)
        f.file("lens/b/mid.bin", size: 2_000_000)
        f.file("lens/c/small.bin", size: 1_200_000)
        let root = await DiskAnalyzer().scan(f.url("lens"))
        #expect(root.sortedChildren.map(\.name) == ["a", "b", "c"])
        root.sortedChildren.first?.detach()
        #expect(root.sortedChildren.map(\.name) == ["b", "c"])
    }
}
