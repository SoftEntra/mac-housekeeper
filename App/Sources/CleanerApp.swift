import SwiftUI
import CleanerKit
import Sparkle

@main
struct CleanerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var state = AppState.shared
    @AppStorage("menuBarEnabled") private var menuBarEnabled = true

    var body: some Scene {
        WindowGroup("Cleaner", id: "main") {
            MainView()
                .environment(state)
                .frame(minWidth: 960, minHeight: 640)
        }
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .appInfo) {
                CheckForUpdatesView(updater: appDelegate.updaterController?.updater)
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo Last Cleanup") { Task { await state.undoLastCleanup() } }
                    .keyboardShortcut("z", modifiers: [.command])
            }
            CommandMenu("Modules") {
                ForEach(Array(Module.allCases.enumerated()), id: \.element) { index, module in
                    if index < 9 {
                        Button(module.title) { state.selection = module }
                            .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [.command])
                    } else {
                        Button(module.title) { state.selection = module }
                    }
                }
            }
        }

        Settings {
            SettingsView()
                .environment(state)
        }

        MenuBarExtra(isInserted: $menuBarEnabled) {
            MenuBarView()
                .environment(state)
        } label: {
            Image(systemName: "sparkles")
                .accessibilityLabel("Cleaner")
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Sparkle self-updates. Only started when the build has a public EdDSA key configured.
    private(set) var updaterController: SPUStandardUpdaterController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
        let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String ?? ""
        if !key.isEmpty && !feed.isEmpty {
            updaterController = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        }
        Task { @MainActor in AppState.shared.refreshEnvironment() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !(UserDefaults.standard.object(forKey: "menuBarEnabled") as? Bool ?? true)
    }

    /// Drag & drop of .app bundles onto the Dock icon opens the uninstaller.
    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in
            for url in urls where url.pathExtension == "app" {
                AppState.shared.pendingUninstall = url
                AppState.shared.selection = .uninstaller
            }
        }
    }
}

struct CheckForUpdatesView: View {
    let updater: SPUUpdater?
    var body: some View {
        Button("Check for Updates…") { updater?.checkForUpdates() }
            .disabled(updater == nil)
    }
}
