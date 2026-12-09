import SwiftUI
import CleanerKit

struct MainView: View {
    @Environment(AppState.self) private var state

    private var sections: [(String, [Module])] {
        let order = ["", "Cleanup", "Protection", "Performance", "Applications", "Files"]
        let grouped = Dictionary(grouping: Module.allCases.filter { $0 != .history }, by: \.section)
        return order.compactMap { key in grouped[key].map { (key, $0) } }
    }

    var body: some View {
        @Bindable var state = state
        NavigationSplitView {
            List(selection: $state.selection) {
                ForEach(sections, id: \.0) { section, modules in
                    Section(section) {
                        ForEach(modules) { module in
                            Label(module.title, systemImage: module.symbol).tag(module)
                        }
                    }
                }
                Section {
                    Label(Module.history.title, systemImage: Module.history.symbol).tag(Module.history)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
            .safeAreaInset(edge: .bottom) { SidebarStatus() }
        } detail: {
            ZStack(alignment: .bottom) {
                detail(for: state.selection ?? .smartCare)
                    .id(state.selection)
                if let toast = state.toast {
                    Text(toast)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 80)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .accessibilityAddTraits(.isStaticText)
                }
            }
            .animation(.snappy, value: state.toast)
        }
        .sheet(isPresented: Binding(get: { !state.settings.hasCompletedOnboarding },
                                    set: { if !$0 { state.settings.hasCompletedOnboarding = true } })) {
            OnboardingView()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            state.refreshEnvironment()
        }
    }

    @ViewBuilder
    private func detail(for module: Module) -> some View {
        switch module {
        case .smartCare: SmartCareView()
        case .junk: JunkView()
        case .uninstaller: UninstallerView()
        case .updater: UpdaterView()
        case .spaceLens: SpaceLensView()
        case .largeFiles: LargeFilesView()
        case .duplicates: DuplicatesView()
        case .similarPhotos: SimilarPhotosView()
        case .cloud: CloudView()
        case .privacy: PrivacyView()
        case .permissions: PermissionsView()
        case .security: SecurityView()
        case .loginItems: LoginItemsView()
        case .maintenance: MaintenanceView()
        case .extensions: ExtensionsView()
        case .monitor: MonitorView()
        case .history: HistoryView()
        }
    }
}

private struct SidebarStatus: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !state.hasFullDiskAccess {
                Button {
                    Permissions.open(.fullDiskAccess)
                } label: {
                    Label("Grant Full Disk Access", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color.warning)
                }
                .buttonStyle(.plain)
                .help("Some files can't be scanned without Full Disk Access.")
            }
            if let startup = VolumeInfo.startup {
                VStack(alignment: .leading, spacing: 3) {
                    ProgressView(value: Double(startup.used), total: Double(max(startup.total, 1)))
                        .tint(Double(startup.available) / Double(max(startup.total, 1)) < 0.1 ? .red : .accentColor)
                    Text("\(ByteFormat.string(startup.available)) free of \(ByteFormat.string(startup.total))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Startup disk")
                .accessibilityValue("\(ByteFormat.string(startup.available)) free of \(ByteFormat.string(startup.total))")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Opaque bar so sidebar rows scrolling underneath don't show through the status text.
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}
