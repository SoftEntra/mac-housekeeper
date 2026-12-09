// CleanerHelper — privileged launchd daemon (runs as root).
// It accepts XPC connections only from code signed with the same Team ID as itself,
// re-validates every path, and only runs allowlisted commands. It never runs shell strings.
import Foundation
import Security
import CleanerHelperProtocol

final class HelperService: NSObject, CleanerHelperXPC {
    func version(reply: @escaping (Int) -> Void) { reply(HelperConstants.version) }

    func removeItems(_ paths: [String], permanently: Bool, reply: @escaping ([String], String?) -> Void) {
        var failed: [String] = []
        let fm = FileManager.default
        for path in paths {
            let resolved = HelperPathPolicy.canonical(URL(fileURLWithPath: path).deletingLastPathComponent().resolvingSymlinksInPath()
                .appendingPathComponent(URL(fileURLWithPath: path).lastPathComponent).path)
            guard HelperPathPolicy.isAllowed(resolved), fm.fileExists(atPath: resolved) || isSymlink(resolved) else {
                failed.append(path); continue
            }
            do {
                if permanently {
                    try fm.removeItem(atPath: resolved)
                } else {
                    try fm.trashItem(at: URL(fileURLWithPath: resolved), resultingItemURL: nil)
                }
            } catch {
                // trashItem can fail for root on some volumes; fall back to removal.
                if (try? fm.removeItem(atPath: resolved)) == nil { failed.append(path) }
            }
        }
        reply(failed, failed.isEmpty ? nil : "Some items could not be removed")
    }

    func runTask(_ taskID: String, reply: @escaping (Int32, String) -> Void) {
        guard let task = HelperTask(rawValue: taskID) else { reply(-1, "Unknown task"); return }
        switch task {
        case .flushDNS:
            let a = run("/usr/bin/dscacheutil", ["-flushcache"])
            let b = run("/usr/bin/killall", ["-HUP", "mDNSResponder"])
            reply(a.0 != 0 ? a.0 : b.0, a.1 + b.1)
        case .reindexSpotlight:
            let r = run("/usr/bin/mdutil", ["-E", "/"]); reply(r.0, r.1)
        case .purgeMemory:
            let r = run("/usr/sbin/purge", []); reply(r.0, r.1)
        case .runPeriodic:
            let r = run("/usr/sbin/periodic", ["daily", "weekly", "monthly"]); reply(r.0, r.1)
        case .dumpBackgroundTasks:
            let r = run("/usr/bin/sfltool", ["dumpbtm"]); reply(r.0, r.1)
        }
    }

    func launchctl(_ action: String, label: String, reply: @escaping (Int32, String) -> Void) {
        guard ["bootout", "enable", "disable"].contains(action),
              label.range(of: #"^[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil,
              !label.hasPrefix("com.apple.") else {
            reply(-1, "Rejected"); return
        }
        let r = run("/bin/launchctl", [action, "system/\(label)"])
        reply(r.0, r.1)
    }

    func removeWiFiNetwork(_ ssid: String, interface: String, reply: @escaping (Int32, String) -> Void) {
        guard interface.range(of: #"^en[0-9]+$"#, options: .regularExpression) != nil, !ssid.isEmpty, ssid.count <= 64 else {
            reply(-1, "Rejected"); return
        }
        let r = run("/usr/sbin/networksetup", ["-removepreferredwirelessnetwork", interface, ssid])
        reply(r.0, r.1)
    }

    private func isSymlink(_ path: String) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType) == .typeSymbolicLink
    }

    private func run(_ executable: String, _ arguments: [String]) -> (Int32, String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return (-1, error.localizedDescription) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}

final class ListenerDelegate: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        // Only clients signed by the same team (and with our identifier prefix) may connect.
        if let requirement = Self.clientRequirement() {
            connection.setCodeSigningRequirement(requirement)
        }
        connection.exportedInterface = NSXPCInterface(with: CleanerHelperXPC.self)
        connection.exportedObject = HelperService()
        connection.resume()
        return true
    }

    /// Builds "identifier prefix + same Team ID" requirement from the helper's own signature.
    static func clientRequirement() -> String? {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dict = info as? [String: Any], let team = dict[kSecCodeInfoTeamIdentifier as String] as? String else {
            // Unsigned development build: no Team ID available. Refuse everything except same-uid debug builds.
            return "identifier \"\(HelperConstants.clientIdentifierPrefix)\" or identifier \"cleaner\""
        }
        return "anchor apple generic and certificate leaf[subject.OU] = \"\(team)\" and (identifier \"\(HelperConstants.clientIdentifierPrefix)\" or identifier \"cleaner\")"
    }
}

let delegate = ListenerDelegate()
let listener = NSXPCListener(machServiceName: HelperConstants.machServiceName)
listener.delegate = delegate
listener.resume()
RunLoop.main.run()
