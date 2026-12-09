import Foundation
import AppKit

/// Privacy permissions the app depends on, and deep links to grant them.
public enum Permissions {
    /// Full Disk Access is detected by reading a TCC-protected file.
    public static var hasFullDiskAccess: Bool {
        let probes = [
            PathUtils.library.appendingPathComponent("Application Support/com.apple.TCC/TCC.db"),
            PathUtils.library.appendingPathComponent("Safari/Bookmarks.plist"),
            PathUtils.library.appendingPathComponent("Containers/com.apple.stocks"),
        ]
        for url in probes where FileManager.default.fileExists(atPath: url.path) {
            if let handle = try? FileHandle(forReadingFrom: url) {
                try? handle.close()
                return true
            }
            if (try? FileManager.default.contentsOfDirectory(atPath: url.path)) != nil { return true }
            return false
        }
        return false
    }

    public enum Pane: String, Sendable {
        case fullDiskAccess = "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        case appManagement = "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles"
        case loginItems = "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"
        case notifications = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
        case automation = "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
        case camera = "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"
        case microphone = "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
        case screenRecording = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        case accessibility = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        case location = "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices"
        case privacy = "x-apple.systempreferences:com.apple.preference.security?Privacy"
        case extensions = "x-apple.systempreferences:com.apple.ExtensionsPreferences"
        case profiles = "x-apple.systempreferences:com.apple.Profiles-Settings.extension"
        case storage = "x-apple.systempreferences:com.apple.settings.Storage"
    }

    @MainActor
    public static func open(_ pane: Pane) {
        if let url = URL(string: pane.rawValue) { NSWorkspace.shared.open(url) }
    }
}
