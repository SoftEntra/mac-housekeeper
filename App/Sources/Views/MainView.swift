import SwiftUI
import CleanerKit
import DesignTokens

/// The main window: one scene across the whole window, the floating glass sidebar on it, and the selected tool
/// beside it. Immersive screens (the Checkup) sit straight on the scene and choose its colours; screens that are
/// not redesigned yet sit in a plain rounded card, so they keep their system look until Phase 3 moves them over.
struct MainView: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("sidebarCollapsed") private var sidebarCollapsed = false
    /// The scene the current screen asked for (see `immersiveScene(_:)`), or nil for the area's own scene.
    @State private var requestedScene: SceneKey?

    private var module: Module { state.selection ?? .smartCare }
    private var scene: SceneStyle { SceneStyle(requestedScene ?? module.area.scene) }

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(collapsed: sidebarCollapsed)
                .padding(8)
                .ignoresSafeArea(edges: .top)
                .onScene(scene)
            detailColumn
        }
        .background { SceneBackground(style: scene) }
        .environment(\.windowDrawsScene, true)
        .onPreferenceChange(RequestedScenePreference.self) { requestedScene = $0 }
        .animation(reduceMotion ? nil : Motion.snappy, value: sidebarCollapsed)
        .toolbar {
            // Without a window title the toolbar has no flexible space, so this pushes Settings to the trailing edge.
            ToolbarItem(placement: .automatic) { Spacer() }
            ToolbarItem(placement: .automatic) {
                SettingsLink { Label("Settings", systemImage: "gearshape") }.help("Settings")
            }
        }
        .toolbarBackground(.hidden, for: .windowToolbar)
        // The toolbar sits on the scene, which is dark in light mode too.
        .toolbarColorScheme(.dark, for: .windowToolbar)
        .modifier(HiddenWindowTitle())
        .sheet(isPresented: Binding(get: { !state.settings.hasCompletedOnboarding },
                                    set: { if !$0 { state.settings.hasCompletedOnboarding = true } })) {
            OnboardingView()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            state.refreshEnvironment()
        }
    }

    private var detailColumn: some View {
        ZStack(alignment: .bottom) {
            Group {
                if module.isImmersive {
                    detail(for: module)
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        if module.area.tools.count > 1 { toolTabs.onScene(scene) }
                        detail(for: module)
                            .environment(\.defaultMinListRowHeight, 42)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color(nsColor: .windowBackgroundColor))
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.08)))
                    }
                    .padding(.trailing, 8)
                    .padding(.bottom, 8)
                }
            }
            .id(module)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
            if let toast = state.toast {
                ToastView(toast: toast)
                    .padding(.bottom, 80)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(toast.id)
            }
        }
        .animation(reduceMotion ? nil : Motion.snappy, value: state.toast)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: module)
    }

    /// Switches between the tools of the current area.
    private var toolTabs: some View {
        @Bindable var state = state
        return GlassTabStrip(selection: Binding(get: { module }, set: { state.selection = $0 }),
                             items: module.area.tools.map { GlassTabStrip.Item(value: $0, title: $0.title) },
                             label: module.area.title)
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

private extension Module {
    /// Screens built for the scene. Everything else still uses the system look inside a card.
    var isImmersive: Bool { self == .smartCare }
}

private extension View {
    /// Styles chrome that sits on the window's scene (the sidebar, the tab strip) without drawing a second
    /// background: white text, the scene's tint and dark system controls.
    func onScene(_ style: SceneStyle) -> some View {
        foregroundStyle(.scenePrimary)
            .tint(style.tint)
            .environment(\.sceneStyle, style)
            .environment(\.colorScheme, .dark)
    }
}

/// Hides the window title: the sidebar and tab strip already say where you are, and the title would sit on the
/// sidebar next to the traffic lights. The title still names the window in the Window menu and Mission Control.
private struct HiddenWindowTitle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15, *) {
            content.toolbar(removing: .title)
        } else {
            content.background(TitleHider())
        }
    }
}

/// macOS 14 has no `toolbar(removing: .title)`, so hide it on the window directly.
private struct TitleHider: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { HiderView() }
    func updateNSView(_ nsView: NSView, context: Context) { nsView.window?.titleVisibility = .hidden }

    private final class HiderView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.titleVisibility = .hidden
        }
    }
}

private struct ToastView: View {
    let toast: Toast
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: toast.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(toast.isError ? Color.warning : Color.success)
                .font(.title3)
                .accessibilityHidden(true)
            Text(toast.message).fontWeight(.medium).lineLimit(3)
        }
        .padding(.horizontal, 18).padding(.vertical, 11)
        .frame(maxWidth: 560)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.primary.opacity(0.08)))
        .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}
