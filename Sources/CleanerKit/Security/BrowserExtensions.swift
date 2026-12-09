import Foundation

/// A browser extension installed in Safari, a Chromium browser or Firefox.
public struct BrowserExtension: Identifiable, Sendable, Hashable {
    public var id: String { "\(browser)|\(profile)|\(identifier)" }
    public let browser: String
    public let profile: String
    public let identifier: String
    public let name: String
    public let version: String
    public let permissions: [String]
    public let path: String?

    public var hasBroadPermissions: Bool {
        permissions.contains { ["<all_urls>", "*://*/*", "http://*/*", "https://*/*", "tabs", "webRequest", "debugger", "nativeMessaging"].contains($0) }
    }
}

public enum BrowserExtensions {
    public static func list() -> [BrowserExtension] {
        chromium() + firefox() + safari()
    }

    static func chromium() -> [BrowserExtension] {
        var result: [BrowserExtension] = []
        for profile in PrivacyScanner.profiles() where profile.engine == .chromium {
            let dir = profile.directory.appendingPathComponent("Extensions")
            for id in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] where id.count == 32 {
                let extDir = dir.appendingPathComponent(id)
                guard let version = (try? FileManager.default.contentsOfDirectory(atPath: extDir.path))?.sorted().last,
                      let data = try? Data(contentsOf: extDir.appendingPathComponent(version).appendingPathComponent("manifest.json")),
                      let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                var name = manifest["name"] as? String ?? id
                if name.hasPrefix("__MSG_") {
                    name = localized(name, dir: extDir.appendingPathComponent(version), defaultLocale: manifest["default_locale"] as? String) ?? id
                }
                let perms = ((manifest["permissions"] as? [Any]) ?? []).compactMap { $0 as? String }
                    + ((manifest["host_permissions"] as? [String]) ?? [])
                    + (((manifest["content_scripts"] as? [[String: Any]]) ?? []).flatMap { ($0["matches"] as? [String]) ?? [] })
                result.append(BrowserExtension(browser: profile.browser, profile: profile.name, identifier: id, name: name,
                                               version: manifest["version"] as? String ?? version, permissions: perms, path: extDir.path))
            }
        }
        return result
    }

    static func localized(_ key: String, dir: URL, defaultLocale: String?) -> String? {
        let messageKey = String(key.dropFirst(6).dropLast(2))
        for locale in [defaultLocale, "en", "en_US"].compactMap({ $0 }) {
            let file = dir.appendingPathComponent("_locales/\(locale)/messages.json")
            if let data = try? Data(contentsOf: file),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let match = json.first { $0.key.lowercased() == messageKey.lowercased() }
                if let entry = match?.value as? [String: Any], let message = entry["message"] as? String { return message }
            }
        }
        return nil
    }

    static func firefox() -> [BrowserExtension] {
        var result: [BrowserExtension] = []
        for profile in PrivacyScanner.profiles() where profile.engine == .firefox {
            guard let data = try? Data(contentsOf: profile.directory.appendingPathComponent("extensions.json")),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let addons = json["addons"] as? [[String: Any]] else { continue }
            for addon in addons where (addon["location"] as? String) == "app-profile" {
                let id = addon["id"] as? String ?? ""
                let name = (addon["defaultLocale"] as? [String: Any])?["name"] as? String ?? id
                let perms = (addon["userPermissions"] as? [String: Any]).map {
                    (($0["permissions"] as? [String]) ?? []) + (($0["origins"] as? [String]) ?? [])
                } ?? []
                result.append(BrowserExtension(browser: "Firefox", profile: profile.name, identifier: id, name: name,
                                               version: addon["version"] as? String ?? "", permissions: perms, path: addon["path"] as? String))
            }
        }
        return result
    }

    /// Safari web extensions are app extensions registered with pluginkit.
    static func safari() -> [BrowserExtension] {
        guard let out = try? Shell.runSync("pluginkit", ["-mAvvv", "-p", "com.apple.Safari.web-extension"], timeout: 10) else { return [] }
        return PluginKit.parse(out.output).map {
            BrowserExtension(browser: "Safari", profile: "Default", identifier: $0.identifier, name: $0.displayName ?? $0.identifier,
                             version: $0.version ?? "", permissions: [], path: $0.path)
        }
    }
}
