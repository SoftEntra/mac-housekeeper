// Opt-in benchmarks: CLEANER_PROFILE=1 swift test -c release --filter "profile"
import Foundation
import Testing
@testable import CleanerKit
@Test(.enabled(if: ProcessInfo.processInfo.environment["CLEANER_PROFILE"] != nil)) func profileRules() {
    let engine = RuleEngine(isAppRunning: { _ in false })
    var times: [(String, Double, Int)] = []
    for rule in JunkScanner.rules() {
        let t = Date()
        let r = engine.scan(rule)
        times.append((rule.id, Date().timeIntervalSince(t), r.items.count))
    }
    for (id, t, n) in times.sorted(by: { $0.1 > $1.1 }).prefix(8) { print("PROFILE", id, String(format: "%.2fs", t), n, "items") }
}
@Test(.enabled(if: ProcessInfo.processInfo.environment["CLEANER_PROFILE"] != nil)) func profileJunkStages() async {
    var t = Date()
    let rules = JunkScanner.rules()
    print("PROFILE load rules", Date().timeIntervalSince(t)); t = Date()
    _ = rules.filter(\.isApplicable)
    print("PROFILE isApplicable", Date().timeIntervalSince(t)); t = Date()
    _ = await RuleEngine().scan(rules)
    print("PROFILE parallel engine scan", Date().timeIntervalSince(t)); t = Date()
    _ = JunkScanner().brokenPreferences()
    print("PROFILE broken prefs", Date().timeIntervalSince(t)); t = Date()
    _ = await JunkScanner().scan()
    print("PROFILE full JunkScanner.scan", Date().timeIntervalSince(t))
}
@Test(.enabled(if: ProcessInfo.processInfo.environment["CLEANER_PROFILE"] != nil)) func profileMonitor() async {
    let monitor = SystemMonitor()
    _ = await monitor.sample()
    let start = ProcessInfo.processInfo.systemUptime
    var cpuStart = rusage(); getrusage(RUSAGE_SELF, &cpuStart)
    for _ in 0..<20 { _ = await monitor.sample() }
    var cpuEnd = rusage(); getrusage(RUSAGE_SELF, &cpuEnd)
    func secs(_ t: timeval) -> Double { Double(t.tv_sec) + Double(t.tv_usec) / 1e6 }
    let cpu = (secs(cpuEnd.ru_utime) + secs(cpuEnd.ru_stime)) - (secs(cpuStart.ru_utime) + secs(cpuStart.ru_stime))
    print("PROFILE monitor sample cpu ms", cpu / 20 * 1000, "wall ms", (ProcessInfo.processInfo.systemUptime - start) / 20 * 1000)
    print("PROFILE CPU% at 2s interval", cpu / 20 / 2 * 100, "at 30s interval", cpu / 20 / 30 * 100)
}
