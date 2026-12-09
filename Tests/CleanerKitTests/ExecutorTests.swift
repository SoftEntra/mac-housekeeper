import Foundation
import Testing
@testable import CleanerKit

@Suite("CleanupExecutor & Journal", .serialized)
struct ExecutorTests {
    @Test("Dry run never modifies files")
    func dryRun() async {
        let f = Fixture()
        let url = f.file("junk/a.bin", size: 4096)
        let executor = CleanupExecutor(journal: makeJournal(f), dryRun: true)
        let report = await executor.execute([CleanupRequest(items: [FileItem.make(url)!])], label: "test")
        #expect(report.removedCount == 1)
        #expect(f.exists("junk/a.bin"))
    }

    @Test("Permanent deletion removes items and records them")
    func permanentDelete() async {
        let f = Fixture()
        let journal = makeJournal(f)
        let url = f.file("junk/b.bin", size: 8192)
        let report = await CleanupExecutor(journal: journal).execute(
            [CleanupRequest(items: [FileItem.make(url)!], ruleID: "r", permanently: true)], label: "test")
        #expect(report.removedCount == 1)
        #expect(report.freedBytes >= 8192)
        #expect(!f.exists("junk/b.bin"))
        let entries = await journal.entries(session: report.session)
        #expect(entries.count == 1)
        #expect(entries.first?.kind == .deleted)
    }

    @Test("Move to Trash, then Undo restores the original path")
    func trashAndUndo() async {
        let f = Fixture()
        let journal = makeJournal(f)
        let url = f.file("junk/restore-me.txt", size: 100, byte: 0x42)
        let report = await CleanupExecutor(journal: journal).execute([CleanupRequest(items: [FileItem.make(url)!])], label: "test")
        #expect(report.removedCount == 1)
        #expect(!f.exists("junk/restore-me.txt"))
        #expect(await journal.lastUndoableSession() == report.session)
        let undo = await journal.undo(session: report.session)
        #expect(undo.restored == 1)
        #expect(undo.failed.isEmpty)
        #expect(try! Data(contentsOf: url) == Data(repeating: 0x42, count: 100))
    }

    @Test("Protected paths are refused even when requested directly")
    func protectedRefused() async {
        let f = Fixture()
        let item = FileItem(url: PathUtils.home.appendingPathComponent("Library/Keychains"), size: 1, isDirectory: true)
        let report = await CleanupExecutor(journal: makeJournal(f), dryRun: false).execute([CleanupRequest(items: [item])], label: "test")
        #expect(report.removedCount == 0)
        #expect(report.failures.count == 1)
    }

    @Test("Files held open by another process are skipped")
    func openFileGuard() async throws {
        let f = Fixture()
        let url = f.file("busy/open.log", size: 100)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tail")
        process.arguments = ["-f", url.path]
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        defer { process.terminate() }
        try await Task.sleep(for: .milliseconds(300))
        #expect(OpenFiles.holder(of: url) != nil)
        let report = await CleanupExecutor(journal: makeJournal(f)).execute(
            [CleanupRequest(items: [FileItem.make(url)!], permanently: true)], label: "test")
        #expect(report.removedCount == 0)
        #expect(f.exists("busy/open.log"))
    }

    @Test("Executing rule results honours the selection")
    func selectionHonoured() async {
        let f = Fixture()
        f.file("S/keep.bin"); f.file("S/remove.bin")
        let r = rule("sel", targets: [RuleTarget(path: f.root.path + "/S/*")], action: .delete)
        let result = RuleEngine(isAppRunning: { _ in false }).scan(r)
        let selected = Set(result.items.filter { $0.name == "remove.bin" }.map(\.id))
        let report = await CleanupExecutor(journal: makeJournal(f)).execute(results: [result], selected: selected, label: "test")
        #expect(report.removedCount == 1)
        #expect(f.exists("S/keep.bin"))
        #expect(!f.exists("S/remove.bin"))
    }

    @Test("Blocked rules are never executed")
    func blockedRules() async {
        let f = Fixture()
        f.file("B/x.bin")
        let r = rule("blocked", targets: [RuleTarget(path: f.root.path + "/B/*")], action: .delete, appClosed: ["com.example.running"])
        let result = RuleEngine(isAppRunning: { _ in true }).scan(r)
        let report = await CleanupExecutor(journal: makeJournal(f)).execute(results: [result], selected: Set(result.items.map(\.id)), label: "test")
        #expect(report.removedCount == 0)
        #expect(f.exists("B/x.bin"))
    }
}
