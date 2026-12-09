import Foundation
import ServiceManagement
import CleanerHelperProtocol

/// Client for the privileged helper daemon (registered with `SMAppService.daemon`).
public final class HelperClient: Sendable {
    public static let shared = HelperClient()

    public enum Status: Sendable, Equatable {
        case notRegistered, requiresApproval, enabled, notFound
        public var title: String {
            switch self {
            case .notRegistered: "Not installed"
            case .requiresApproval: "Waiting for approval in System Settings"
            case .enabled: "Installed"
            case .notFound: "Unavailable in this build"
            }
        }
    }

    private var service: SMAppService { SMAppService.daemon(plistName: HelperConstants.daemonPlistName) }

    public var status: Status {
        switch service.status {
        case .enabled: .enabled
        case .requiresApproval: .requiresApproval
        case .notRegistered: .notRegistered
        case .notFound: .notFound
        @unknown default: .notFound
        }
    }

    public var isInstalled: Bool { status == .enabled }

    /// Registers the daemon. The user must approve it in System Settings → Login Items.
    public func install() throws {
        try service.register()
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    public func uninstall() async throws {
        try await service.unregister()
    }

    private func proxy(onError: @escaping @Sendable (Error) -> Void) -> (CleanerHelperXPC, NSXPCConnection)? {
        let connection = NSXPCConnection(machServiceName: HelperConstants.machServiceName, options: .privileged)
        connection.remoteObjectInterface = NSXPCInterface(with: CleanerHelperXPC.self)
        connection.resume()
        guard let proxy = connection.remoteObjectProxyWithErrorHandler({ error in
            onError(error)
            connection.invalidate()
        }) as? CleanerHelperXPC else {
            connection.invalidate()
            return nil
        }
        return (proxy, connection)
    }

    /// Protocol version reported by the running helper, or nil when it does not answer.
    public func ping() async -> Int? {
        guard isInstalled else { return nil }
        return await withCheckedContinuation { continuation in
            let once = ResumeOnce()
            guard let (proxy, connection) = proxy(onError: { _ in
                if once.claim() { continuation.resume(returning: nil) }
            }) else { continuation.resume(returning: nil); return }
            proxy.version { version in
                connection.invalidate()
                if once.claim() { continuation.resume(returning: version) }
            }
        }
    }

    /// Returns the paths that could not be removed.
    public func removeItems(_ paths: [String], permanently: Bool) async -> [String] {
        guard !paths.isEmpty else { return [] }
        return await withCheckedContinuation { continuation in
            let once = ResumeOnce()
            guard let (proxy, connection) = proxy(onError: { _ in
                if once.claim() { continuation.resume(returning: paths) }
            }) else { continuation.resume(returning: paths); return }
            proxy.removeItems(paths, permanently: permanently) { failed, _ in
                connection.invalidate()
                if once.claim() { continuation.resume(returning: failed) }
            }
        }
    }

    public func runTask(_ task: HelperTask) async -> ShellResult {
        await call { proxy, done in
            proxy.runTask(task.rawValue) { status, output in done(ShellResult(status: status, output: output, error: "")) }
        }
    }

    public func launchctl(_ action: String, label: String) async -> ShellResult {
        await call { proxy, done in
            proxy.launchctl(action, label: label) { status, output in done(ShellResult(status: status, output: output, error: "")) }
        }
    }

    public func removeWiFiNetwork(_ ssid: String, interface: String) async -> ShellResult {
        await call { proxy, done in
            proxy.removeWiFiNetwork(ssid, interface: interface) { status, output in
                done(ShellResult(status: status, output: output, error: ""))
            }
        }
    }

    private func call(_ body: @escaping (CleanerHelperXPC, @escaping (ShellResult) -> Void) -> Void) async -> ShellResult {
        let failure = ShellResult(status: -1, output: "", error: "The Cleaner helper is not available")
        guard isInstalled else { return failure }
        return await withCheckedContinuation { continuation in
            let once = ResumeOnce()
            guard let (proxy, connection) = proxy(onError: { error in
                if once.claim() { continuation.resume(returning: ShellResult(status: -1, output: "", error: error.localizedDescription)) }
            }) else { continuation.resume(returning: failure); return }
            body(proxy) { result in
                connection.invalidate()
                if once.claim() { continuation.resume(returning: result) }
            }
        }
    }
}

/// Guards a continuation against double resumption.
final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    func claim() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if done { return false }
        done = true
        return true
    }
}
