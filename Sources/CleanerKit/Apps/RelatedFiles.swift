import Foundation

/// A file that belongs to an app (or is suspected to).
public struct RelatedFile: Identifiable, Sendable, Hashable {
    public enum Kind: String, Sendable, CaseIterable {
        case bundle = "Application", preferences = "Preferences", caches = "Caches", appSupport = "Application Support",
             containers = "Containers", groupContainers = "Group Containers", savedState = "Saved State", logs = "Logs",
             cookies = "Cookies", webData = "Web Data", launchAgents = "Launch Agents", launchDaemons = "Launch Daemons",
             helpers = "Privileged Helpers", plugins = "Plug-ins", receipts = "Install Receipts", other = "Other"
    }
    public enum Confidence: Int, Sendable, Comparable {
        case weak, strong
        public static func < (l: Self, r: Self) -> Bool { l.rawValue < r.rawValue }
    }
    public var id: String { item.id }
    public let item: FileItem
    public let kind: Kind
    public let confidence: Confidence
    public let requiresRoot: Bool
}

/// Identifiers used to match files to an app.
public struct AppIdentifiers: Sendable, Hashable {
    public var bundleIDs: Set<String>
    public var names: Set<String>
    public var teamID: String?

    public init(bundleIDs: Set<String>, names: Set<String>, teamID: String?) {
        self.bundleIDs = bundleIDs; self.names = names; self.teamID = teamID
    }

    /// Collects the main and embedded bundle ids plus name variants of an app bundle.
    public static func of(_ app: AppInfo) -> AppIdentifiers {
        var ids: Set<String> = [app.bundleID.lowercased()]
        var names: Set<String> = [app.name.lowercased(), app.url.deletingPathExtension().lastPathComponent.lowercased()]
        if let exec = Bundle(url: app.url)?.infoDictionary?["CFBundleExecutable"] as? String { names.insert(exec.lowercased()) }
        let embedded = ["Contents/Library/LoginItems", "Contents/PlugIns", "Contents/XPCServices",
                        "Contents/Library/LaunchServices", "Contents/Helpers", "Contents/Frameworks"]
        for sub in embedded {
            let dir = app.url.appendingPathComponent(sub)
            for child in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] {
                if let id = Bundle(url: child)?.bundleIdentifier, !id.hasPrefix("com.apple.") {
                    ids.insert(id.lowercased())
                } else if sub == "Contents/Library/LaunchServices" {
                    ids.insert(child.lastPathComponent.lowercased())
                }
            }
        }
        if let privileged = Bundle(url: app.url)?.infoDictionary?["SMPrivilegedExecutables"] as? [String: Any] {
            privileged.keys.forEach { ids.insert($0.lowercased()) }
        }
        // Names shorter than 4 characters produce too many false matches.
        names = names.filter { $0.count >= 4 }
        return AppIdentifiers(bundleIDs: ids, names: names, teamID: app.teamID)
    }

    /// Returns the match confidence of a file name, or nil when it does not match.
    func match(_ fileName: String) -> RelatedFile.Confidence? {
        var name = fileName.lowercased()
        for ext in [".plist", ".savedstate", ".binarycookies", ".log", ".bom", ".helper"] where name.hasSuffix(ext) {
            name = String(name.dropLast(ext.count))
        }
        for id in bundleIDs {
            if name == id || name.hasPrefix(id + ".") || name.hasPrefix(id + "_") { return .strong }
            if let team = teamID?.lowercased(), name == "\(team).\(id)" || name.hasPrefix("\(team).\(id)") { return .strong }
            if name == "group.\(id)" || name.hasPrefix("group.\(id).") { return .strong }
        }
        if names.contains(name) { return .weak }
        return nil
    }
}

/// Finds files an app has scattered across Library folders.
public enum RelatedFilesFinder {
    struct Location: Sendable {
        let path: String
        let kind: RelatedFile.Kind
        let root: Bool
    }

    static var locations: [Location] {
        let lib = PathUtils.library.path
        return [
            .init(path: "\(lib)/Application Support", kind: .appSupport, root: false),
            .init(path: "\(lib)/Caches", kind: .caches, root: false),
            .init(path: "\(lib)/Preferences", kind: .preferences, root: false),
            .init(path: "\(lib)/Preferences/ByHost", kind: .preferences, root: false),
            .init(path: "\(lib)/Containers", kind: .containers, root: false),
            .init(path: "\(lib)/Group Containers", kind: .groupContainers, root: false),
            .init(path: "\(lib)/Saved Application State", kind: .savedState, root: false),
            .init(path: "\(lib)/Logs", kind: .logs, root: false),
            .init(path: "\(lib)/Cookies", kind: .cookies, root: false),
            .init(path: "\(lib)/HTTPStorages", kind: .webData, root: false),
            .init(path: "\(lib)/WebKit", kind: .webData, root: false),
            .init(path: "\(lib)/LaunchAgents", kind: .launchAgents, root: false),
            .init(path: "\(lib)/Application Scripts", kind: .other, root: false),
            .init(path: "\(lib)/Internet Plug-Ins", kind: .plugins, root: false),
            .init(path: "\(lib)/Services", kind: .plugins, root: false),
            .init(path: "/Library/Application Support", kind: .appSupport, root: true),
            .init(path: "/Library/Caches", kind: .caches, root: true),
            .init(path: "/Library/Preferences", kind: .preferences, root: true),
            .init(path: "/Library/LaunchAgents", kind: .launchAgents, root: true),
            .init(path: "/Library/LaunchDaemons", kind: .launchDaemons, root: true),
            .init(path: "/Library/PrivilegedHelperTools", kind: .helpers, root: true),
            .init(path: "/Library/Logs", kind: .logs, root: true),
            .init(path: "/Library/Internet Plug-Ins", kind: .plugins, root: true),
            .init(path: "/private/var/db/receipts", kind: .receipts, root: true),
        ]
    }

    /// Files related to `app` (not including the bundle itself).
    public static func find(for app: AppInfo) -> [RelatedFile] {
        find(identifiers: AppIdentifiers.of(app), bundleURL: app.url)
    }

    /// Files matching `ids`; `bundleURL` is used to match launch items whose program lives in the bundle.
    public static func find(identifiers ids: AppIdentifiers, bundleURL: URL) -> [RelatedFile] {
        var found: [RelatedFile] = []
        let fm = FileManager.default
        for location in locations {
            guard let entries = try? fm.contentsOfDirectory(atPath: location.path) else { continue }
            for entry in entries {
                let full = URL(fileURLWithPath: location.path).appendingPathComponent(entry)
                var confidence = ids.match(entry)
                // Launch items whose program lives inside the app bundle.
                if confidence == nil, [.launchAgents, .launchDaemons].contains(location.kind),
                   LaunchPlist.programPath(full)?.hasPrefix(bundleURL.path + "/") == true {
                    confidence = .strong
                }
                guard let confidence, SafetyGuard.isAllowed(full), let item = FileItem.make(full) else { continue }
                found.append(RelatedFile(item: item, kind: location.kind, confidence: confidence,
                                         requiresRoot: location.root && !fm.isWritableFile(atPath: full.path)))
            }
        }
        return found.sorted { ($0.kind.rawValue, -$0.item.size) < ($1.kind.rawValue, -$1.item.size) }
    }
}

/// Minimal launchd plist parsing shared by several modules.
public enum LaunchPlist {
    public static func dictionary(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
    }

    public static func programPath(_ url: URL) -> String? {
        guard let dict = dictionary(url) else { return nil }
        if let program = dict["Program"] as? String { return program }
        if let args = dict["ProgramArguments"] as? [String], let first = args.first { return first }
        if let bundleProgram = dict["BundleProgram"] as? String { return bundleProgram }
        return nil
    }

    public static func label(_ url: URL) -> String? {
        dictionary(url)?["Label"] as? String
    }
}
