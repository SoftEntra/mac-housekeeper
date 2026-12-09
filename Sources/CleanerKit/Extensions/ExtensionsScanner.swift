import Foundation

/// Parsed `pluginkit -mAvvv` entry.
public struct PluginKitEntry: Sendable, Hashable {
    public var identifier: String
    public var version: String?
    public var path: String?
    public var displayName: String?
    public var parentBundle: String?
    /// "+" enabled, "-" disabled, "=" superseded, "!" debug, " " default.
    public var state: Character
}

public enum PluginKit {
    /// Parses verbose pluginkit output (blocks separated by indentation).
    public static func parse(_ output: String) -> [PluginKitEntry] {
        var entries: [PluginKitEntry] = []
        var current: PluginKitEntry?
        for raw in output.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if !raw.hasPrefix("\t\t") && !raw.hasPrefix("            ") && raw.range(of: #"^\s{0,4}[+\-=!]?\s*[A-Za-z0-9.\-_]+\(.*\)$"#, options: .regularExpression) != nil {
                if let current { entries.append(current) }
                let state: Character = raw.trimmingCharacters(in: .init(charactersIn: " ")).first.flatMap { "+-=!".contains($0) ? $0 : nil } ?? " "
                let body = line.trimmingCharacters(in: CharacterSet(charactersIn: "+-=! "))
                let id = body.components(separatedBy: "(").first ?? body
                let version = body.components(separatedBy: "(").dropFirst().first?.replacingOccurrences(of: ")", with: "")
                current = PluginKitEntry(identifier: id, version: version, path: nil, displayName: nil, parentBundle: nil, state: state)
                continue
            }
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else { continue }
            switch parts[0] {
            case "Path": current?.path = parts[1]
            case "Display Name": current?.displayName = parts[1]
            case "Parent Bundle": current?.parentBundle = parts[1]
            default: break
            }
        }
        if let current { entries.append(current) }
        return entries
    }
}

/// A system add-on (docs/features/13-extensions-manager.md).
public struct SystemExtensionItem: Identifiable, Sendable, Hashable {
    public enum Category: String, Sendable, CaseIterable, Identifiable {
        case appExtensions = "App Extensions", spotlight = "Spotlight Importers", quickLook = "Quick Look Plug-ins",
             preferencePanes = "Preference Panes", internetPlugins = "Internet Plug-ins", audioPlugins = "Audio Plug-ins",
             systemExtensions = "System & Kernel Extensions", browser = "Browser Extensions"
        public var id: String { rawValue }
        public var symbol: String {
            switch self {
            case .appExtensions: "puzzlepiece.extension"; case .spotlight: "magnifyingglass"; case .quickLook: "eye"
            case .preferencePanes: "gearshape"; case .internetPlugins: "globe"; case .audioPlugins: "waveform"
            case .systemExtensions: "cpu"; case .browser: "safari"
            }
        }
    }
    public var id: String { "\(category.rawValue)|\(identifier)|\(path ?? "")" }
    public let category: Category
    public let name: String
    public let identifier: String
    public let path: String?
    public let owner: String?
    public let isEnabled: Bool?
    public let size: Int64
    public let isOrphan: Bool
    public let canToggle: Bool
    public let canRemove: Bool
    public let requiresRoot: Bool
}

public enum ExtensionsScanner {
    public static func scan() async -> [SystemExtensionItem] {
        var items: [SystemExtensionItem] = []
        items += await appExtensions()
        items += folderItems(.spotlight, dirs: ["~/Library/Spotlight", "/Library/Spotlight"], ext: "mdimporter")
        items += folderItems(.quickLook, dirs: ["~/Library/QuickLook", "/Library/QuickLook"], ext: "qlgenerator")
        items += folderItems(.preferencePanes, dirs: ["~/Library/PreferencePanes", "/Library/PreferencePanes"], ext: "prefPane")
        items += folderItems(.internetPlugins, dirs: ["~/Library/Internet Plug-Ins", "/Library/Internet Plug-Ins"], ext: nil)
        items += folderItems(.audioPlugins, dirs: ["~/Library/Audio/Plug-Ins/Components", "~/Library/Audio/Plug-Ins/VST",
                                                   "~/Library/Audio/Plug-Ins/VST3", "/Library/Audio/Plug-Ins/Components",
                                                   "/Library/Audio/Plug-Ins/VST", "/Library/Audio/Plug-Ins/VST3"], ext: nil)
        items += await systemExtensions()
        items += BrowserExtensions.list().map {
            SystemExtensionItem(category: .browser, name: "\($0.name) — \($0.browser)", identifier: $0.identifier, path: $0.path,
                                owner: $0.browser, isEnabled: nil, size: $0.path.map { FileSizer.allocatedSize(of: URL(fileURLWithPath: $0)) } ?? 0,
                                isOrphan: false, canToggle: false, canRemove: $0.browser != "Safari" && $0.path != nil, requiresRoot: false)
        }
        return items
    }

    static func appExtensions() async -> [SystemExtensionItem] {
        guard let out = try? await Shell.run("pluginkit", ["-mAvvv"], timeout: 20) else { return [] }
        return PluginKit.parse(out.output).filter { !$0.identifier.hasPrefix("com.apple.") }.map { entry in
            let owner = entry.parentBundle ?? entry.path.flatMap { path -> String? in
                guard let r = path.range(of: ".app/") else { return nil }
                return URL(fileURLWithPath: String(path[..<r.lowerBound]) + ".app").deletingPathExtension().lastPathComponent
            }
            let orphan = entry.path.map { !FileManager.default.fileExists(atPath: $0) } ?? false
            return SystemExtensionItem(category: .appExtensions, name: entry.displayName ?? entry.identifier, identifier: entry.identifier,
                                       path: entry.path, owner: owner, isEnabled: entry.state != "-", size: 0, isOrphan: orphan,
                                       canToggle: true, canRemove: false, requiresRoot: false)
        }
    }

    static func folderItems(_ category: SystemExtensionItem.Category, dirs: [String], ext: String?) -> [SystemExtensionItem] {
        var items: [SystemExtensionItem] = []
        for dir in dirs.map(PathUtils.expand) {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where !name.hasPrefix(".") {
                if let ext, (name as NSString).pathExtension.lowercased() != ext.lowercased() { continue }
                let url = URL(fileURLWithPath: dir).appendingPathComponent(name)
                let bundle = Bundle(url: url)
                let isSystem = dir.hasPrefix("/Library")
                items.append(SystemExtensionItem(category: category, name: (name as NSString).deletingPathExtension,
                                                 identifier: bundle?.bundleIdentifier ?? name, path: url.path,
                                                 owner: isSystem ? "All users" : "You", isEnabled: nil,
                                                 size: FileSizer.allocatedSize(of: url), isOrphan: false, canToggle: false,
                                                 canRemove: true, requiresRoot: isSystem && !FileManager.default.isWritableFile(atPath: dir)))
            }
        }
        return items
    }

    static func systemExtensions() async -> [SystemExtensionItem] {
        var items: [SystemExtensionItem] = []
        if let out = try? await Shell.run("systemextensionsctl", ["list"], timeout: 10) {
            for line in out.output.components(separatedBy: "\n") where line.contains("[activated") || line.contains("[terminated") {
                let cols = line.components(separatedBy: "\t").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                guard cols.count >= 4 else { continue }
                let id = cols.first { $0.contains(".") && !$0.contains(" ") && $0 != "*" } ?? cols[2]
                let name = cols.first { $0.contains("(") } ?? id
                items.append(SystemExtensionItem(category: .systemExtensions, name: name, identifier: id, path: nil, owner: cols.first { $0.count == 10 },
                                                 isEnabled: line.contains("activated enabled"), size: 0, isOrphan: false,
                                                 canToggle: false, canRemove: false, requiresRoot: true))
            }
        }
        if let out = try? await Shell.run("kmutil", ["showloaded", "--list-only", "--variant-suffix", "release"], timeout: 20) {
            for line in out.output.components(separatedBy: "\n") {
                let cols = line.split(separator: " ").map(String.init)
                guard let id = cols.first(where: { $0.contains(".") && !$0.hasPrefix("0x") && !$0.hasPrefix("(") }),
                      !id.hasPrefix("com.apple.") else { continue }
                items.append(SystemExtensionItem(category: .systemExtensions, name: id, identifier: id, path: nil, owner: "Kernel extension",
                                                 isEnabled: true, size: 0, isOrphan: false, canToggle: false, canRemove: false, requiresRoot: true))
            }
        }
        return items
    }

    public static func setEnabled(_ item: SystemExtensionItem, enabled: Bool) async -> ShellResult {
        (try? await Shell.run("pluginkit", ["-e", enabled ? "use" : "ignore", "-i", item.identifier]))
            ?? ShellResult(status: -1, output: "", error: "pluginkit failed")
    }

    public static func remove(_ item: SystemExtensionItem) async -> CleanupReport {
        guard let path = item.path, let file = FileItem.make(URL(fileURLWithPath: path)) else {
            return CleanupReport(session: "")
        }
        return await CleanupExecutor().execute([CleanupRequest(items: [file], ruleID: "extension.\(item.identifier)",
                                                               requiresRoot: item.requiresRoot)], label: "extension")
    }
}
