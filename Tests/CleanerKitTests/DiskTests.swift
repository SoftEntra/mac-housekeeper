import Foundation
import Testing
@testable import CleanerKit

@Suite("FileSizer & DiskAnalyzer")
struct DiskTests {
    /// Allocated size reported by `du -sk` (in bytes).
    func du(_ url: URL) throws -> Int64 {
        let r = try Shell.runSync("du", ["-sk", url.path])
        return (Int64(r.output.split(separator: "\t").first ?? "0") ?? 0) * 1024
    }

    func makeTree(_ f: Fixture) {
        for i in 0..<20 { f.file("tree/a/file\(i).bin", size: 10_000 + i) }
        f.file("tree/b/big.bin", size: 3_000_000)
        f.file("tree/b/c/d/deep.bin", size: 50_000)
        f.file("tree/top.bin", size: 1_500_000)
    }

    @Test("FileSizer matches du within 1%")
    func sizerMatchesDu() throws {
        let f = Fixture()
        makeTree(f)
        let ours = FileSizer.allocatedSize(of: f.url("tree"))
        let theirs = try du(f.url("tree"))
        #expect(abs(Double(ours - theirs)) <= Double(theirs) * 0.01 + 8192)
    }

    @Test("Hard links are counted once")
    func hardLinks() throws {
        let f = Fixture()
        let original = f.file("links/original.bin", size: 1_000_000)
        try FileManager.default.linkItem(at: original, to: f.url("links/link.bin"))
        let size = FileSizer.allocatedSize(of: f.url("links"))
        #expect(size < 1_500_000)
    }

    @Test("Analyzer tree is consistent with FileSizer")
    func analyzerTotals() async {
        let f = Fixture()
        makeTree(f)
        let root = await DiskAnalyzer().scan(f.url("tree"))
        let expected = FileSizer.allocatedSize(of: f.url("tree"))
        #expect(abs(root.size - expected) <= 16_384)
        #expect(root.fileCount == 23)
        // Children sizes + small files never exceed the parent.
        func check(_ node: DiskNode) {
            let sum = node.children.reduce(0) { $0 + $1.size } + node.smallFilesSize
            #expect(sum <= node.size)
            node.children.forEach(check)
        }
        check(root)
        // Large files become nodes; small files are aggregated.
        let b = root.children.first { $0.name == "b" }
        #expect(b?.children.contains { $0.name == "big.bin" } == true)
        let a = root.children.first { $0.name == "a" }
        #expect(a?.smallFilesCount == 20)
    }

    @Test("Detaching a node updates every ancestor")
    func detach() async {
        let f = Fixture()
        makeTree(f)
        let root = await DiskAnalyzer().scan(f.url("tree"))
        let b = root.children.first { $0.name == "b" }!
        let d = b.children.first { $0.name == "c" }!.children.first { $0.name == "d" }!
        let before = root.size, size = d.size
        d.detach()
        #expect(root.size == before - size)
        #expect(d.parent == nil)
    }

    @Test("Scan cache round-trips the tree")
    func cacheRoundTrip() async {
        let f = Fixture()
        makeTree(f)
        let url = f.url("tree")
        let root = await DiskAnalyzer().scan(url)
        DiskScanCache.save(root, for: url)
        defer { try? FileManager.default.removeItem(at: DiskScanCache.file(for: url)) }
        let loaded = DiskScanCache.load(for: url)
        #expect(loaded != nil)
        #expect(loaded?.0.size == root.size)
        #expect(loaded?.0.path == url.path)
        #expect(loaded?.0.children.count == root.children.count)
        #expect(loaded?.0.children.first?.parent === loaded?.0)
    }

    @Test("Rescanning a folder picks up changes")
    func rescan() async {
        let f = Fixture()
        makeTree(f)
        let root = await DiskAnalyzer().scan(f.url("tree"))
        let a = root.children.first { $0.name == "a" }!
        f.file("tree/a/new-large.bin", size: 2_000_000)
        let before = root.size
        await DiskAnalyzer().rescan(a)
        #expect(root.size > before + 1_900_000)
        #expect(a.children.contains { $0.name == "new-large.bin" })
    }
}

@Suite("Large files")
struct LargeFilesTests {
    @Test("Walk scan finds big files and skips packages")
    func walk() {
        let f = Fixture()
        f.file("big.mov", size: 2_000_000)
        f.file("small.txt", size: 100)
        f.file("Some.app/Contents/Resources/huge.bin", size: 3_000_000)
        let files = LargeFilesScanner(roots: [f.root], minimumSize: 1_000_000).walkScan(progress: nil)
        #expect(files.map(\.item.name) == ["big.mov"])
        #expect(files.first?.kind == .video)
    }

    @Test("Age filter")
    func age() {
        let f = Fixture()
        let old = f.file("old.zip", size: 2_000_000)
        f.file("new.zip", size: 2_000_000)
        try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -400 * 86_400)], ofItemAtPath: old.path)
        // Access date follows reads; set it explicitly through utimes.
        var times = [timeval(tv_sec: Int(Date().timeIntervalSince1970) - 400 * 86_400, tv_usec: 0),
                     timeval(tv_sec: Int(Date().timeIntervalSince1970) - 400 * 86_400, tv_usec: 0)]
        utimes(old.path, &times)
        let files = LargeFilesScanner(roots: [f.root], minimumSize: 1_000_000, olderThanDays: 365).walkScan(progress: nil)
        #expect(files.map(\.item.name) == ["old.zip"])
    }
}

@Suite("Disk analyzer skip paths")
struct SkipPathTests {
    @Test("Full-disk scans skip the firmlinked data volume at any depth")
    func skipsDataVolume() {
        let skip = DiskAnalyzer.skipPaths(for: URL(fileURLWithPath: "/"))
        #expect(skip.contains("/System/Volumes/Data"))
        #expect(skip.contains("/Volumes"))
    }

    @Test("Scanning inside a skipped path is still possible")
    func explicitTarget() {
        #expect(!DiskAnalyzer.skipPaths(for: URL(fileURLWithPath: "/System/Volumes/Data")).contains("/System/Volumes/Data"))
        #expect(!DiskAnalyzer.skipPaths(for: URL(fileURLWithPath: "/Volumes/External")).contains("/Volumes"))
    }
}

@Suite("Bulk walker")
struct BulkWalkerTests {
    @Test("getattrlistbulk sizes match du and the fts walker")
    func matchesDu() throws {
        let f = Fixture()
        for i in 0..<300 { f.file("bulk/d\(i % 7)/sub\(i % 3)/file\(i).bin", size: 1000 + i * 37) }
        f.file("bulk/big.bin", size: 2_500_000)
        let url = f.url("bulk")
        let bulk = FileSizer.allocatedSize(of: url, parallel: true)
        let du = try Shell.runSync("du", ["-sk", url.path])
        let duBytes = (Int64(du.output.split(separator: "\t").first ?? "0") ?? 0) * 1024
        #expect(abs(Double(bulk - duBytes)) <= Double(duBytes) * 0.01 + 64 * 1024)
        let totals = BulkWalker.totals(url.path, rootDevice: nil, crossMounts: true)
        #expect(totals?.files == 301)
    }

    @Test("Unreadable or missing folders yield nil (so callers fall back), not a crash")
    func missing() {
        #expect(BulkWalker.totals("/nonexistent-\(UUID().uuidString)", rootDevice: nil, crossMounts: false) == nil)
        #expect(FileSizer.allocatedSize(of: URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)")) == 0)
    }

    @Test("An empty folder tree is measured by one walk and sizes to its folders only")
    func emptyTree() {
        let f = Fixture()
        _ = f.dir("empty/a/b/c")
        let totals = BulkWalker.totals(f.url("empty").path, rootDevice: nil, crossMounts: false)
        #expect(totals?.files == 0)
        #expect(totals?.bytes == 0)
    }
}
