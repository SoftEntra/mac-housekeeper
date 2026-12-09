import Foundation

public enum SafetyLevel: String, Codable, Sendable, CaseIterable, Comparable {
    /// Pre-selected; regenerable data.
    case safe
    /// Shown but not pre-selected.
    case review
    /// Hidden unless Expert mode is on.
    case expert

    private var order: Int { switch self { case .safe: 0; case .review: 1; case .expert: 2 } }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.order < rhs.order }
}

public enum RuleCategory: String, Codable, Sendable, CaseIterable {
    case system, user, logs, browser, developer, app, trash, downloads, mail, ios, maintenance, privacy

    public var title: String {
        switch self {
        case .system: "System Junk"
        case .user: "User Cache"
        case .logs: "Logs & Crash Reports"
        case .browser: "Browser Data"
        case .developer: "Developer Junk"
        case .app: "App Data"
        case .trash: "Trash Bins"
        case .downloads: "Downloads"
        case .mail: "Mail Attachments"
        case .ios: "iOS Backups & Updates"
        case .maintenance: "Maintenance"
        case .privacy: "Privacy"
        }
    }

    public var symbol: String {
        switch self {
        case .system: "gearshape.2"
        case .user: "person.crop.circle"
        case .logs: "doc.text.magnifyingglass"
        case .browser: "safari"
        case .developer: "hammer"
        case .app: "app.badge"
        case .trash: "trash"
        case .downloads: "arrow.down.circle"
        case .mail: "envelope"
        case .ios: "iphone"
        case .maintenance: "wrench.and.screwdriver"
        case .privacy: "hand.raised"
        }
    }
}

public enum RuleAction: String, Codable, Sendable {
    /// Move matched items to the Trash (default).
    case trash
    /// Permanently delete (e.g. emptying the Trash itself).
    case delete
    /// Run `command` instead of removing files.
    case command
}

public struct RuleTarget: Codable, Sendable, Hashable {
    /// Glob pattern. Supports `~`, `*`, `?`, `{a,b}`.
    public var path: String
    /// Only items whose modification date is older than this.
    public var minAgeDays: Int?
    /// Only items larger than this many bytes.
    public var minSize: Int64?
    /// When true, match files recursively under `path` (for age-filtered cleanups) instead of the glob matches themselves.
    public var recursive: Bool?

    public init(path: String, minAgeDays: Int? = nil, minSize: Int64? = nil, recursive: Bool? = nil) {
        self.path = path; self.minAgeDays = minAgeDays; self.minSize = minSize; self.recursive = recursive
    }
}

public struct RuleCommand: Codable, Sendable, Hashable {
    /// Executable name or absolute path (resolved with `PathUtils.which`).
    public var executable: String
    public var arguments: [String]
    /// Paths whose size approximates what the command frees (for display).
    public var sizePaths: [String]?
    public var timeoutSeconds: Double?
}

/// Declarative cleanup rule loaded from YAML (see Rules/ and docs/features/README.md §S3).
public struct Rule: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var name: String
    public var category: RuleCategory
    public var description: String
    public var safety: SafetyLevel
    public var requiresRoot: Bool
    public var requiresAppClosed: [String]
    public var requiresTool: String?
    public var targets: [RuleTarget]
    public var exclude: [String]
    public var action: RuleAction
    public var command: RuleCommand?
    /// Minimum macOS major version.
    public var minOS: Int?
    /// Maximum macOS major version.
    public var maxOS: Int?

    enum CodingKeys: String, CodingKey {
        case id, name, category, description, safety, requiresRoot, requiresAppClosed, requiresTool,
             targets, exclude, action, command, minOS, maxOS
    }

    public init(id: String, name: String, category: RuleCategory, description: String, safety: SafetyLevel = .safe,
                requiresRoot: Bool = false, requiresAppClosed: [String] = [], requiresTool: String? = nil,
                targets: [RuleTarget] = [], exclude: [String] = [], action: RuleAction = .trash,
                command: RuleCommand? = nil, minOS: Int? = nil, maxOS: Int? = nil) {
        self.id = id; self.name = name; self.category = category; self.description = description
        self.safety = safety; self.requiresRoot = requiresRoot; self.requiresAppClosed = requiresAppClosed
        self.requiresTool = requiresTool; self.targets = targets; self.exclude = exclude; self.action = action
        self.command = command; self.minOS = minOS; self.maxOS = maxOS
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        category = try c.decode(RuleCategory.self, forKey: .category)
        description = try c.decodeIfPresent(String.self, forKey: .description) ?? ""
        safety = try c.decodeIfPresent(SafetyLevel.self, forKey: .safety) ?? .review
        requiresRoot = try c.decodeIfPresent(Bool.self, forKey: .requiresRoot) ?? false
        if let single = try? c.decodeIfPresent(String.self, forKey: .requiresAppClosed) {
            requiresAppClosed = [single]
        } else {
            requiresAppClosed = try c.decodeIfPresent([String].self, forKey: .requiresAppClosed) ?? []
        }
        requiresTool = try c.decodeIfPresent(String.self, forKey: .requiresTool)
        targets = try c.decodeIfPresent([RuleTarget].self, forKey: .targets) ?? []
        exclude = try c.decodeIfPresent([String].self, forKey: .exclude) ?? []
        command = try c.decodeIfPresent(RuleCommand.self, forKey: .command)
        action = try c.decodeIfPresent(RuleAction.self, forKey: .action) ?? (command == nil ? .trash : .command)
        minOS = try c.decodeIfPresent(Int.self, forKey: .minOS)
        maxOS = try c.decodeIfPresent(Int.self, forKey: .maxOS)
    }

    /// Whether this rule applies to the running macOS version and has its tool installed.
    public var isApplicable: Bool {
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        if let minOS, major < minOS { return false }
        if let maxOS, major > maxOS { return false }
        if let tool = requiresTool, PathUtils.which(tool) == nil { return false }
        return true
    }
}
