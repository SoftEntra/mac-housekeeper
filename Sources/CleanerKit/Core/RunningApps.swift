import AppKit

/// Queries about running applications (used by the running-app guard).
public enum RunningApps {
    public static let isRunning: @Sendable (String) -> Bool = { bundleID in
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    public static func displayName(for bundleID: String) -> String {
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
           let name = app.localizedName { return name }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return url.deletingPathExtension().lastPathComponent
        }
        return bundleID
    }

    /// Asks an app to quit and waits up to `timeout` seconds. Returns true when it is gone.
    @discardableResult
    public static func quit(_ bundleID: String, force: Bool = false, timeout: TimeInterval = 10) async -> Bool {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        guard !apps.isEmpty else { return true }
        for app in apps { _ = force ? app.forceTerminate() : app.terminate() }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if apps.allSatisfy(\.isTerminated) { return true }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return apps.allSatisfy(\.isTerminated)
    }

    /// Bundle id of the app owning the given bundle URL, if running.
    public static func isRunning(bundleURL: URL) -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleURL?.standardizedFileURL == bundleURL.standardizedFileURL }
    }
}
