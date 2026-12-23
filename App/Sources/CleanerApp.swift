import SwiftUI
import CleanerKit
import Sparkle

@main
struct CleanerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var state = AppState.shared
    @AppStorage("menuBarEnabled") private var menuBarEnabled = true

    var body: some Scene {
        WindowGroup("Mac Housekeeper", id: "main") {
            MainView()
                .environment(state)
                #if DEBUG
                .debugAccessibilityOverrides()
                #endif
                .frame(minWidth: 960, minHeight: 640)
        }
        .defaultSize(width: 1160, height: 810)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .appInfo) {
                CheckForUpdatesView(updater: appDelegate.updaterController?.updater)
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo Last Cleanup") { Task { await state.undoLastCleanup() } }
                    .keyboardShortcut("z", modifiers: [.command])
            }
            CommandGroup(replacing: .sidebar) {
                SidebarCommand()
            }
            CommandMenu("Go") {
                ForEach(Array((Area.sidebarAreas + [.history]).enumerated()), id: \.element) { index, area in
                    Button(area.title) { state.select(area) }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [.command])
                }
                Divider()
                ForEach(Area.sidebarAreas.filter { $0.tools.count > 1 }) { area in
                    Section(area.title) {
                        ForEach(area.tools) { module in
                            Button(module.title) { state.selection = module }
                        }
                    }
                }
            }
            #if DEBUG
            DesignGalleryCommands()
            #endif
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
                .accessibilityLabel("Mac Housekeeper")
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
        #if DEBUG
        // `-DarkAppearance YES` shows the app in dark mode on a light system, for screenshots.
        if UserDefaults.standard.bool(forKey: "DarkAppearance") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        if UserDefaults.standard.bool(forKey: "OpenDesignGallery") {
            Task { @MainActor in DesignGallery.show() }
        }
        #endif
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

/// View ▸ Collapse Sidebar (⌃⌘S): switches the sidebar between the full panel and the icon rail.
private struct SidebarCommand: View {
    @AppStorage("sidebarCollapsed") private var collapsed = false

    var body: some View {
        Button(collapsed ? "Expand Sidebar" : "Collapse Sidebar") { collapsed.toggle() }
            .keyboardShortcut("s", modifiers: [.control, .command])
    }
}

struct CheckForUpdatesView: View {
    let updater: SPUUpdater?
    var body: some View {
        Button("Check for Updates…") { updater?.checkForUpdates() }
            .disabled(updater == nil)
    }
}
