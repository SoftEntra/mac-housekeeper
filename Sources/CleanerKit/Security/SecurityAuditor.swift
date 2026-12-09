import Foundation
import CryptoKit

/// A finding of the security audit (docs/features/11-security-audit.md).
public struct SecurityFinding: Identifiable, Sendable, Hashable {
    public enum Severity: Int, Sendable, Comparable, CaseIterable {
        case info, notice, warning, threat
        public static func < (l: Self, r: Self) -> Bool { l.rawValue < r.rawValue }
        public var title: String { switch self { case .info: "Info"; case .notice: "Notice"; case .warning: "Warning"; case .threat: "Known threat" } }
    }
    public enum Category: String, Sendable, CaseIterable {
        case persistence = "Persistence", knownBad = "Known Threats", browserExtension = "Browser Extensions",
             shellProfile = "Shell Profiles", profiles = "Configuration Profiles", posture = "System Protection", downloads = "Downloads"
    }
    public var id: String { "\(category.rawValue)|\(title)|\(path ?? "")" }
    public let category: Category
    public let severity: Severity
    public let title: String
    public let detail: String
    public let path: String?
    /// True when the item can be quarantined or disabled from the app.
    public let isRemediable: Bool
}

public enum ScanLevel: String, Sendable, CaseIterable, Identifiable {
    case quick = "Quick", normal = "Normal", deep = "Deep"
    public var id: String { rawValue }
    public var detail: String {
        switch self {
        case .quick: "Startup items and system protection"
        case .normal: "Adds Applications, Downloads and browser extensions"
        case .deep: "Adds your whole home folder, /Library and /Users/Shared"
        }
    }
}

/// Open indicator-of-compromise rules (Rules/security/iocs.yml).
struct IOCRules: Decodable {
    struct Entry: Decodable { let name: String; let value: String; let note: String? }
    var bundleIDs: [Entry] = []
    var teamIDs: [Entry] = []
    var sha256: [Entry] = []
    var pathPatterns: [Entry] = []
    var launchLabelPatterns: [Entry] = []
    var extensionIDs: [Entry] = []
    var shellPatterns: [Entry] = []
}

public struct SecurityAuditor: Sendable {
    public var level: ScanLevel
    let rules: IOCRules

    public init(level: ScanLevel) {
        self.level = level
        self.rules = RuleLoader.loadData(IOCRules.self, file: "security/iocs.yml") ?? IOCRules()
    }

    public func scan(progress: ProgressHandler? = nil) async -> [SecurityFinding] {
        var findings: [SecurityFinding] = []
        progress?(0.05, "Checking system protection…")
        findings += await posture()
        progress?(0.2, "Checking startup items…")
        findings += await persistence()
        findings += shellProfiles()
        findings += await configurationProfiles()
        if level != .quick {
            progress?(0.45, "Checking browser extensions…")
            findings += browserExtensions()
            progress?(0.6, "Checking applications and downloads…")
            findings += scanFiles(roots: [URL(fileURLWithPath: "/Applications"), PathUtils.home.appendingPathComponent("Downloads")], depthLimited: true)
        }
        if level == .deep {
            progress?(0.75, "Deep scan of your files…")
            findings += scanFiles(roots: [PathUtils.home, URL(fileURLWithPath: "/Library"), URL(fileURLWithPath: "/Users/Shared")], depthLimited: false)
        }
        progress?(1, "Done")
        var unique: [String: SecurityFinding] = [:]
        for f in findings { unique[f.id] = f }
        return unique.values.sorted { ($0.severity, $0.title) > ($1.severity, $1.title) }
    }

    // MARK: System posture

    func posture() async -> [SecurityFinding] {
        var f: [SecurityFinding] = []
        func check(_ tool: String, _ args: [String], ok: (String) -> Bool, title: String, bad: String, good: String) async {
            guard let out = try? await Shell.run(tool, args, timeout: 15) else { return }
            let passed = ok(out.combined.lowercased())
            f.append(SecurityFinding(category: .posture, severity: passed ? .info : .warning,
                                     title: title, detail: passed ? good : bad, path: nil, isRemediable: false))
        }
        await check("csrutil", ["status"], ok: { $0.contains("enabled") }, title: "System Integrity Protection",
                    bad: "SIP is disabled. Re-enable it from Recovery unless you need it off.", good: "Enabled")
        await check("spctl", ["--status"], ok: { $0.contains("enabled") }, title: "Gatekeeper",
                    bad: "Gatekeeper is disabled; apps are not checked before opening.", good: "Enabled")
        await check("fdesetup", ["status"], ok: { $0.contains("on") }, title: "FileVault",
                    bad: "Disk encryption is off. Turn on FileVault in System Settings → Privacy & Security.", good: "On")
        await check("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"], ok: { $0.contains("enabled") },
                    title: "Firewall", bad: "The firewall is off.", good: "On")
        if let data = try? Data(contentsOf: URL(fileURLWithPath: "/Library/Preferences/com.apple.SoftwareUpdate.plist")),
           let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            let critical = dict["CriticalUpdateInstall"] as? Bool ?? true
            let config = dict["ConfigDataInstall"] as? Bool ?? true
            f.append(SecurityFinding(category: .posture, severity: critical && config ? .info : .warning,
                                     title: "Automatic security updates",
                                     detail: critical && config ? "On" : "Security responses and system files are not installed automatically.",
                                     path: nil, isRemediable: false))
        }
        if let xprotect = Bundle(path: "/Library/Apple/System/Library/CoreServices/XProtect.bundle")?.infoDictionary?["CFBundleShortVersionString"] as? String {
            f.append(SecurityFinding(category: .posture, severity: .info, title: "XProtect", detail: "Version \(xprotect)", path: nil, isRemediable: false))
        }
        return f
    }

    // MARK: Persistence

    func persistence() async -> [SecurityFinding] {
        var f: [SecurityFinding] = []
        for item in await LaunchItemsScanner.scan() {
            let path = item.plistURL?.path ?? item.programPath
            if let rule = rules.launchLabelPatterns.first(where: { PathUtils.matches(item.label, pattern: $0.value) }) {
                f.append(SecurityFinding(category: .knownBad, severity: .threat, title: "\(rule.name): \(item.label)",
                                         detail: rule.note ?? "Matches a known adware/malware launch item.", path: path, isRemediable: true))
                continue
            }
            if let program = item.programPath, let bad = knownBad(URL(fileURLWithPath: program)) {
                f.append(SecurityFinding(category: .knownBad, severity: .threat, title: bad, detail: "Startup item runs \(program)",
                                         path: path, isRemediable: true))
                continue
            }
            if item.isOrphan {
                f.append(SecurityFinding(category: .persistence, severity: .notice, title: "Broken startup item: \(item.label)",
                                         detail: "Points to a program that no longer exists.", path: path, isRemediable: true))
                continue
            }
            let isHomebrew = item.programPath.map { $0.hasPrefix("/opt/homebrew/") || $0.hasPrefix("/usr/local/Cellar/") || $0.hasPrefix("/usr/local/opt/") } ?? false
            switch item.signature {
            case let status? where status == .unsigned || status == .invalid:
                f.append(SecurityFinding(category: .persistence, severity: isHomebrew ? .notice : .warning,
                                         title: "\(item.displayName) is \(status.rawValue.lowercased())",
                                         detail: isHomebrew ? "Homebrew service running \(item.programPath ?? "") (Homebrew builds are not signed by a developer)."
                                                            : "\(item.kind.rawValue) runs \(item.programPath ?? "an unknown program") without a valid signature.",
                                         path: path, isRemediable: true))
            case .adHoc?:
                f.append(SecurityFinding(category: .persistence, severity: .notice, title: "\(item.displayName) is ad-hoc signed",
                                         detail: isHomebrew ? "Homebrew service (ad-hoc signed by Homebrew)." : "\(item.kind.rawValue) is not signed by an identified developer.",
                                         path: path, isRemediable: true))
            default:
                break
            }
            // Scripts launched via interpreters are a common adware technique.
            if let program = item.programPath, ["/bin/sh", "/bin/bash", "/bin/zsh", "/usr/bin/python3", "/usr/bin/osascript"].contains(program),
               let plist = item.plistURL, !plist.path.contains("com.apple.") {
                f.append(SecurityFinding(category: .persistence, severity: .notice, title: "\(item.label) runs a script",
                                         detail: "Startup items that run shell scripts are sometimes used by adware. Review it.",
                                         path: plist.path, isRemediable: true))
            }
        }
        // Cron jobs
        if let out = try? await Shell.run("crontab", ["-l"], timeout: 5), out.succeeded, !out.output.isEmpty {
            let lines = out.output.split(separator: "\n").filter { !$0.hasPrefix("#") }
            if !lines.isEmpty {
                f.append(SecurityFinding(category: .persistence, severity: .notice, title: Plural.count(lines.count, "cron job"),
                                         detail: lines.prefix(3).joined(separator: "\n"), path: nil, isRemediable: false))
            }
        }
        // Authorization plugins
        for plugin in (try? FileManager.default.contentsOfDirectory(atPath: "/Library/Security/SecurityAgentPlugins")) ?? [] {
            let url = URL(fileURLWithPath: "/Library/Security/SecurityAgentPlugins/\(plugin)")
            let status = CodeSignature.status(of: url)
            f.append(SecurityFinding(category: .persistence, severity: status.isTrusted ? .info : .warning,
                                     title: "Authorization plugin: \(plugin)", detail: "Loaded at login. Signature: \(status.rawValue)",
                                     path: url.path, isRemediable: false))
        }
        return f
    }

    func shellProfiles() -> [SecurityFinding] {
        let files = [".zshrc", ".zprofile", ".zshenv", ".bash_profile", ".bashrc", ".profile"].map { PathUtils.home.appendingPathComponent($0) }
        let patterns = rules.shellPatterns.isEmpty
            ? [IOCRules.Entry(name: "Remote script execution", value: #"(curl|wget)[^|\n]*\|\s*(ba|z)?sh"#, note: nil),
               IOCRules.Entry(name: "Encoded payload", value: #"base64\s+(-d|--decode)[^\n]*\|\s*(ba|z)?sh"#, note: nil),
               IOCRules.Entry(name: "Eval of remote content", value: #"eval\s+"?\$\((curl|wget)"#, note: nil)]
            : rules.shellPatterns
        var f: [SecurityFinding] = []
        for file in files {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            for p in patterns where text.range(of: p.value, options: .regularExpression) != nil {
                f.append(SecurityFinding(category: .shellProfile, severity: .warning, title: "\(p.name) in \(file.lastPathComponent)",
                                         detail: p.note ?? "Your shell runs code downloaded from the internet at startup. Make sure you added it.",
                                         path: file.path, isRemediable: false))
            }
        }
        return f
    }

    func configurationProfiles() async -> [SecurityFinding] {
        guard let out = try? await Shell.run("profiles", ["list"], timeout: 10), out.succeeded else { return [] }
        let names = out.output.components(separatedBy: "\n").filter { $0.contains("attribute: name:") || $0.contains("profileIdentifier:") }
        guard !names.isEmpty, !out.output.contains("There are no configuration profiles") else { return [] }
        return [SecurityFinding(category: .profiles, severity: .notice, title: "\(Plural.count(names.count, "configuration profile")) installed",
                                detail: "Profiles can change browser, proxy and DNS settings. Make sure you recognize them (System Settings → Profiles).\n"
                                    + names.prefix(5).map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n"),
                                path: nil, isRemediable: false)]
    }

    // MARK: Browser extensions

    func browserExtensions() -> [SecurityFinding] {
        var f: [SecurityFinding] = []
        for ext in BrowserExtensions.list() {
            if let bad = rules.extensionIDs.first(where: { $0.value == ext.identifier }) {
                f.append(SecurityFinding(category: .knownBad, severity: .threat, title: "\(bad.name): \(ext.name)",
                                         detail: bad.note ?? "Known malicious extension in \(ext.browser).", path: ext.path, isRemediable: true))
            } else if ext.hasBroadPermissions {
                f.append(SecurityFinding(category: .browserExtension, severity: .notice, title: "\(ext.name) (\(ext.browser))",
                                         detail: "Can read and change data on all websites.", path: ext.path, isRemediable: true))
            }
        }
        return f
    }

    // MARK: Files

    func scanFiles(roots: [URL], depthLimited: Bool) -> [SecurityFinding] {
        var f: [SecurityFinding] = []
        let hashSet = Set(rules.sha256.map { $0.value.lowercased() })
        for root in roots {
            guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                                                         options: [.skipsHiddenFiles]) else { continue }
            for case let url as URL in e {
                if Task.isCancelled { return f }
                if depthLimited && e.level > 2 { e.skipDescendants(); continue }
                if url.pathExtension == "app" {
                    if let bad = knownBad(url) {
                        f.append(SecurityFinding(category: .knownBad, severity: .threat, title: bad, detail: url.path, path: url.path, isRemediable: true))
                    }
                    e.skipDescendants()
                    continue
                }
                if let rule = rules.pathPatterns.first(where: { PathUtils.matches(url.path, pattern: $0.value) }) {
                    f.append(SecurityFinding(category: .knownBad, severity: .threat, title: rule.name, detail: rule.note ?? url.path,
                                             path: url.path, isRemediable: true))
                }
                guard !hashSet.isEmpty, let v = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                      v.isRegularFile == true, (v.fileSize ?? 0) < 200_000_000,
                      ["", "dmg", "pkg", "zip", "app", "command", "sh", "dylib", "so", "plist", "js"].contains(url.pathExtension.lowercased())
                        || isMachO(url) else { continue }
                if let hash = sha256(url), hashSet.contains(hash) {
                    let name = rules.sha256.first { $0.value.lowercased() == hash }?.name ?? "Known malware"
                    f.append(SecurityFinding(category: .knownBad, severity: .threat, title: name, detail: url.path, path: url.path, isRemediable: true))
                }
            }
        }
        // Quarantine origin for unsigned apps in Downloads.
        return f
    }

    /// Name of the known threat matching an app or executable, if any.
    func knownBad(_ url: URL) -> String? {
        if let id = Bundle(url: url)?.bundleIdentifier, let rule = rules.bundleIDs.first(where: { PathUtils.matches(id, pattern: $0.value) }) {
            return rule.name
        }
        if let team = CodeSignature.teamID(of: url), let rule = rules.teamIDs.first(where: { $0.value == team }) {
            return rule.name
        }
        return nil
    }

    func isMachO(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url), let magic = try? handle.read(upToCount: 4), magic.count == 4 else { return false }
        try? handle.close()
        let value = magic.withUnsafeBytes { $0.load(as: UInt32.self) }
        return [0xfeedface, 0xfeedfacf, 0xcefaedfe, 0xcffaedfe, 0xcafebabe, 0xbebafeca].contains(value)
    }

    func sha256(_ url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Checks a single new file (used by the real-time Downloads watcher).
    public func check(file url: URL) -> SecurityFinding? {
        if url.pathExtension == "app", let bad = knownBad(url) {
            return SecurityFinding(category: .knownBad, severity: .threat, title: bad, detail: url.path, path: url.path, isRemediable: true)
        }
        if let rule = rules.pathPatterns.first(where: { PathUtils.matches(url.path, pattern: $0.value) }) {
            return SecurityFinding(category: .knownBad, severity: .threat, title: rule.name, detail: url.path, path: url.path, isRemediable: true)
        }
        let hashes = Set(rules.sha256.map { $0.value.lowercased() })
        if !hashes.isEmpty, (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
           FileSizer.allocatedSize(of: url) < 200_000_000, let hash = sha256(url), hashes.contains(hash) {
            let name = rules.sha256.first { $0.value.lowercased() == hash }?.name ?? "Known malware"
            return SecurityFinding(category: .knownBad, severity: .threat, title: name, detail: url.path, path: url.path, isRemediable: true)
        }
        if url.pathExtension == "app" || url.pathExtension == "pkg" {
            let status = CodeSignature.status(of: url)
            if status == .unsigned || status == .invalid {
                return SecurityFinding(category: .downloads, severity: .warning, title: "\(url.lastPathComponent) is \(status.rawValue.lowercased())",
                                       detail: "Downloaded software without a valid signature. Open it only if you trust the source.",
                                       path: url.path, isRemediable: true)
            }
        }
        return nil
    }

    // MARK: Remediation

    /// Moves an item into Cleaner's quarantine folder (restorable through Undo).
    public static func quarantine(_ finding: SecurityFinding) async -> CleanupReport {
        let session = await Journal.shared.newSession(label: "quarantine")
        var report = CleanupReport(session: session)
        guard let path = finding.path else { return report }
        let url = URL(fileURLWithPath: path)
        // Unload launch items first.
        if path.contains("/LaunchAgents/") || path.contains("/LaunchDaemons/"), let label = LaunchPlist.label(url) {
            if path.hasPrefix(PathUtils.home.path) {
                _ = try? await Shell.run("launchctl", ["bootout", "gui/\(getuid())/\(label)"])
            } else {
                _ = await HelperClient.shared.launchctl("bootout", label: label)
            }
        }
        guard SafetyGuard.isAllowed(url) else {
            report.failures.append(CleanupFailure(path: path, reason: "Protected location")); return report
        }
        let destination = AppPaths.quarantineDirectory.appendingPathComponent("\(UUID().uuidString)-\(url.lastPathComponent)")
        do {
            let size = FileSizer.allocatedSize(of: url)
            try FileManager.default.moveItem(at: url, to: destination)
            // Strip execute permission so the quarantined copy cannot run.
            _ = try? await Shell.run("chmod", ["-R", "a-x", destination.path])
            await Journal.shared.record(.init(date: Date(), session: session, kind: .quarantined, ruleID: "security",
                                              originalPath: path, newPath: destination.path, size: size))
            report.removedCount = 1
            report.freedBytes = size
        } catch {
            // System locations need the helper; they are removed (to root's Trash) rather than quarantined.
            let failed = await HelperClient.shared.removeItems([path], permanently: false)
            if failed.isEmpty { report.removedCount = 1 } else {
                report.failures.append(CleanupFailure(path: path, reason: error.localizedDescription))
            }
        }
        HistoryStore.append(HistoryEvent(module: .security, summary: "Quarantined \(url.lastPathComponent)",
                                         itemCount: report.removedCount, session: session))
        return report
    }
}

/// Smart Care check for security.
public struct SecurityHealthCheck: HealthCheck {
    public let id = "security"
    public let title = "Protection"
    let quick: Bool
    public init(quick: Bool = true) { self.quick = quick }

    public func run(progress: @escaping ProgressHandler) async -> CheckResult {
        let findings = await SecurityAuditor(level: quick ? .quick : .normal).scan(progress: progress)
        let threats = findings.filter { $0.severity == .threat }
        let warnings = findings.filter { $0.severity == .warning }
        var recs: [Recommendation] = []
        if !threats.isEmpty {
            recs.append(Recommendation(id: "security.threats", title: "\(Plural.count(threats.count, "known threat")) found",
                                       detail: SecurityAuditor.summarize(threats.map(\.title)), severity: .critical, module: .security))
        }
        if !warnings.isEmpty {
            recs.append(Recommendation(id: "security.warnings", title: Plural.count(warnings.count, "security warning"),
                                       detail: SecurityAuditor.summarize(warnings.map(\.title)), severity: .warning, module: .security))
        }
        return CheckResult(checkID: id, title: title,
                           headline: threats.isEmpty ? (warnings.isEmpty ? "No issues found" : "\(warnings.count) to review") : Plural.count(threats.count, "threat"),
                           recommendations: recs)
    }
}

extension SecurityAuditor {
    /// "A, B, C" or "A, B, C and 2 more".
    static func summarize(_ titles: [String], limit: Int = 3) -> String {
        let shown = titles.prefix(limit).joined(separator: ", ")
        return titles.count > limit ? "\(shown) and \(titles.count - limit) more" : shown
    }
}
