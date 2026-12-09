import Foundation
import Testing
@testable import CleanerKit

@Suite("Rules")
struct RuleLoaderTests {
    @Test("All bundled rules load with unique ids")
    func bundledRules() throws {
        let junk = try RuleLoader.load("junk")
        let browsers = try RuleLoader.load("browsers")
        let all = junk + browsers
        #expect(all.count >= 40)
        #expect(Set(all.map(\.id)).count == all.count)
        for rule in all {
            #expect(!rule.name.isEmpty)
            #expect(!rule.description.isEmpty, "\(rule.id) needs a description")
            if rule.action == .command { #expect(rule.command != nil, "\(rule.id) is a command rule without a command") }
            else { #expect(!rule.targets.isEmpty, "\(rule.id) has no targets") }
            for target in rule.targets {
                #expect(target.path.hasPrefix("~") || target.path.hasPrefix("/"), "\(rule.id): path must be absolute")
            }
            // Every rule that permanently deletes must require review.
            if rule.action == .delete { #expect(rule.safety != .safe, "\(rule.id) deletes permanently but is marked safe") }
        }
    }

    @Test("Security IOC and updater data files decode")
    func dataFiles() {
        #expect(RuleLoader.loadData(IOCRules.self, file: "security/iocs.yml") != nil)
        #expect(RuleLoader.loadData(UpdaterMap.self, file: "updaters/github.yml") != nil)
    }

    @Test("Single-rule files, string requiresAppClosed and defaults")
    func decodeVariants() throws {
        let fixture = Fixture()
        let file = fixture.file("single.yml", size: 0)
        try """
        id: test.single
        name: Single
        category: developer
        requiresAppClosed: com.example.App
        targets:
          - path: ~/Library/Caches/Example
        """.write(to: file, atomically: true, encoding: .utf8)
        let rules = try RuleLoader.decodeFile(file)
        #expect(rules.count == 1)
        #expect(rules[0].requiresAppClosed == ["com.example.App"])
        #expect(rules[0].safety == .review, "safety defaults to review")
        #expect(rules[0].action == .trash)
    }

    @Test("Duplicate ids in one folder are rejected")
    func duplicateIDs() throws {
        let fixture = Fixture()
        let yaml = "- id: dup\n  name: A\n  category: user\n"
        try yaml.write(to: fixture.file("a.yml", size: 0), atomically: true, encoding: .utf8)
        try yaml.write(to: fixture.file("b.yml", size: 0), atomically: true, encoding: .utf8)
        #expect(throws: RuleLoaderError.self) { try RuleLoader.loadDirectory(fixture.root) }
    }

    @Test("Invalid YAML is reported")
    func invalid() throws {
        let fixture = Fixture()
        try "- id: x\n  category: nope\n".write(to: fixture.file("bad.yml", size: 0), atomically: true, encoding: .utf8)
        #expect(throws: RuleLoaderError.self) { try RuleLoader.loadDirectory(fixture.root) }
    }
}

@Suite("RuleEngine")
struct RuleEngineTests {
    let engine = RuleEngine(isAppRunning: { _ in false })

    @Test("Glob targets match children only")
    func globMatching() {
        let f = Fixture()
        f.file("Caches/a/data.bin", size: 5000)
        f.file("Caches/b.bin", size: 3000)
        f.file("Other/c.bin", size: 3000)
        let result = engine.scan(rule("t", targets: [RuleTarget(path: f.root.path + "/Caches/*")]))
        #expect(Set(result.items.map(\.name)) == ["a", "b.bin"])
        #expect(result.totalSize >= 8000)
    }

    @Test("Excludes, age and size filters")
    func filters() {
        let f = Fixture()
        // Sizes are allocated sizes (4 KB blocks), so use clearly separated values.
        f.file("C/old.log", size: 64_000, ageDays: 40)
        f.file("C/new.log", size: 64_000, ageDays: 1)
        f.file("C/keep.log", size: 64_000, ageDays: 40)
        f.file("C/tiny.log", size: 10, ageDays: 40)
        let r = rule("t", targets: [RuleTarget(path: f.root.path + "/C/*.log", minAgeDays: 30, minSize: 32_000)],
                     exclude: [f.root.path + "/C/keep.log"])
        #expect(engine.scan(r).items.map(\.name) == ["old.log"])
    }

    @Test("Brace expansion")
    func braces() {
        let f = Fixture()
        f.file("D/a.dmg"); f.file("D/b.pkg"); f.file("D/c.txt")
        let r = rule("t", targets: [RuleTarget(path: f.root.path + "/D/*.{dmg,pkg}")])
        #expect(Set(engine.scan(r).items.map(\.name)) == ["a.dmg", "b.pkg"])
    }

    @Test("Running apps block their rules")
    func runningAppBlocks() {
        let f = Fixture()
        f.file("X/cache.bin")
        let blocking = RuleEngine(isAppRunning: { $0 == "com.example.App" })
        let r = rule("t", targets: [RuleTarget(path: f.root.path + "/X/*")], appClosed: ["com.example.App"])
        #expect(blocking.scan(r).blockedReason != nil)
        #expect(engine.scan(r).blockedReason == nil)
    }

    @Test("Expert rules are skipped unless expert mode is on")
    func expertFiltering() async {
        let f = Fixture()
        f.file("E/x.bin")
        let r = rule("expert", targets: [RuleTarget(path: f.root.path + "/E/*")], safety: .expert)
        #expect(await engine.scan([r]).isEmpty)
        #expect(await RuleEngine(includeExpert: true, isAppRunning: { _ in false }).scan([r]).count == 1)
    }

    @Test("User exclusions apply to whole folders")
    func userExclusions() {
        let f = Fixture()
        f.file("U/skip/x.bin"); f.file("U/take/y.bin")
        let e = RuleEngine(userExclusions: [f.root.path + "/U/skip"], isAppRunning: { _ in false })
        #expect(e.scan(rule("t", targets: [RuleTarget(path: f.root.path + "/U/*")])).items.map(\.name) == ["take"])
    }

    @Test("Property: never selects anything outside the target globs", arguments: 0..<25)
    func neverOutsideTargets(seed: Int) {
        var rng = SeededRandom(seed: UInt64(seed + 1))
        let f = Fixture()
        let folders = ["A", "B", "C", "A/sub", "B/deep/er"]
        for i in 0..<30 {
            let folder = folders[Int(rng.next() % UInt64(folders.count))]
            f.file("\(folder)/file\(i).\(["log", "bin", "tmp"][Int(rng.next() % 3)])", size: Int(rng.next() % 4000) + 1)
        }
        let target = ["A/*", "B/*.log", "C/*.{bin,tmp}"][seed % 3]
        let pattern = f.root.path + "/" + target
        let result = engine.scan(rule("p", targets: [RuleTarget(path: pattern)]))
        for item in result.items {
            #expect(PathUtils.matches(item.path, pattern: pattern), "\(item.path) is outside \(pattern)")
            #expect(SafetyGuard.isAllowed(item.url))
        }
    }
}

/// Deterministic xorshift generator for property tests.
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return state
    }
}
