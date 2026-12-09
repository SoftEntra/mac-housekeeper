import Foundation
import Yams

public enum RuleLoaderError: Error, LocalizedError {
    case invalidFile(URL, String)
    case duplicateID(String)

    public var errorDescription: String? {
        switch self {
        case let .invalidFile(url, reason): "Invalid rule file \(url.lastPathComponent): \(reason)"
        case let .duplicateID(id): "Duplicate rule id: \(id)"
        }
    }
}

/// Loads YAML rules bundled with the app plus user-provided rules.
public enum RuleLoader {
    /// Directory of bundled rules.
    public static var bundledRulesDirectory: URL? {
        Bundle.module.url(forResource: "Rules", withExtension: nil)
    }

    /// Loads every rule in a subfolder (e.g. "junk", "browsers") of the bundled and user rule directories.
    /// User rules with the same id override bundled ones.
    public static func load(_ subfolder: String) throws -> [Rule] {
        var byID: [String: Rule] = [:]
        var order: [String] = []
        let roots = [bundledRulesDirectory, AppPaths.userRulesDirectory].compactMap { $0 }
        for root in roots {
            let dir = root.appendingPathComponent(subfolder, isDirectory: true)
            for rule in try loadDirectory(dir) {
                if byID[rule.id] == nil { order.append(rule.id) }
                byID[rule.id] = rule
            }
        }
        return order.compactMap { byID[$0] }
    }

    /// Loads all `.yml`/`.yaml` files in a directory (non-recursive). Each file holds a list of rules or one rule.
    public static func loadDirectory(_ dir: URL) throws -> [Rule] {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return [] }
        var rules: [Rule] = []
        var seen = Set<String>()
        for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
        where ["yml", "yaml"].contains(file.pathExtension.lowercased()) {
            for rule in try decodeFile(file) {
                guard seen.insert(rule.id).inserted else { throw RuleLoaderError.duplicateID(rule.id) }
                rules.append(rule)
            }
        }
        return rules
    }

    public static func decodeFile(_ file: URL) throws -> [Rule] {
        let text = try String(contentsOf: file, encoding: .utf8)
        let decoder = YAMLDecoder()
        do {
            return try decoder.decode([Rule].self, from: text)
        } catch let listError {
            if let single = try? decoder.decode(Rule.self, from: text) { return [single] }
            throw RuleLoaderError.invalidFile(file, String(describing: listError))
        }
    }

    /// Generic YAML loader for non-rule data files (updater maps, security IOCs).
    public static func loadData<T: Decodable>(_ type: T.Type, file relativePath: String) -> T? {
        let roots = [AppPaths.userRulesDirectory, bundledRulesDirectory].compactMap { $0 }
        for root in roots {
            let url = root.appendingPathComponent(relativePath)
            if let text = try? String(contentsOf: url, encoding: .utf8),
               let value = try? YAMLDecoder().decode(T.self, from: text) {
                return value
            }
        }
        return nil
    }
}
