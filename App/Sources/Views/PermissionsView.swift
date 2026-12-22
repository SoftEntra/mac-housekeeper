import SwiftUI
import CleanerKit

struct PermissionsView: View {
    @Environment(AppState.self) private var state
    @State private var grants: [PermissionGrant] = []
    @State private var apps: [String: AppInfo] = [:]
    @State private var loading = true
    @State private var onlyUnused = false
    @State private var serviceFilter: PermissionService?

    private var clients: [String] {
        var list = Array(Set(grants.filter { $0.allowed && (serviceFilter == nil || $0.service == serviceFilter) }.map(\.client))).sorted()
        if onlyUnused {
            list = list.filter { apps[$0]?.isUnused ?? false }
        }
        return list
    }

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(title: "App Permissions", subtitle: "Apps that can use your camera, microphone, screen, files and more.") {
                Picker("Permission", selection: $serviceFilter) {
                    Text("All Permissions").tag(PermissionService?.none)
                    ForEach(PermissionService.allCases) { Text($0.title).tag(PermissionService?.some($0)) }
                }.frame(width: 200)
                Toggle("Unused apps only", isOn: $onlyUnused)
            }
            if !state.hasFullDiskAccess {
                NoticeBanner(symbol: "lock", text: "Reading permissions needs Full Disk Access. You can still open each System Settings pane.",
                             buttonTitle: "Grant Access") { Permissions.open(.fullDiskAccess) }
            }
            if loading {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if grants.isEmpty {
                ContentUnavailableView {
                    Label("No permission data", systemImage: "lock.shield")
                } description: {
                    Text("Open System Settings to review permissions.")
                } actions: {
                    Button("Open Privacy & Security") { Permissions.open(.privacy) }
                }
            } else if clients.isEmpty {
                ContentUnavailableView("No matching apps", systemImage: "line.3.horizontal.decrease.circle", description: Text("Try a different permission or include recently used apps."))
            } else {
                List(clients, id: \.self) { client in
                    let app = apps[client]
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            if let app { Image(nsImage: app.icon).resizable().frame(width: 28, height: 28) } else { Image(systemName: "terminal").frame(width: 28) }
                            VStack(alignment: .leading) {
                                Text(app?.name ?? (client as NSString).lastPathComponent)
                                Text(app?.lastUsed.map { "Last opened \($0.relative)" } ?? client).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        FlowLayout(spacing: 6) {
                            ForEach(grants.filter { $0.client == client && $0.allowed }) { grant in
                                Menu {
                                    Button("Reset Permission") {
                                        Task {
                                            let r = await AppPermissionsReader.reset(grant.service, bundleID: client)
                                            state.show(r.succeeded ? "Reset \(grant.service.title) for \(app?.name ?? client)" : r.combined, isError: !r.succeeded)
                                            await load()
                                        }
                                    }
                                    Button("Open System Settings") { Permissions.open(grant.service.pane) }
                                } label: {
                                    Text(grant.service.title)
                                }
                                .menuStyle(.button)
                                .buttonStyle(.bordered)
                                .tint(grant.service.isSensitive ? .orange : .accentColor)
                                .controlSize(.small)
                                .fixedSize()
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.inset)
            }
        }
        .navigationTitle("App Permissions")
        .task { await load() }
    }

    private func load() async {
        loading = true
        let (grants, apps) = await Task.detached {
            let grants = AppPermissionsReader.read()
            var apps = Dictionary(await AppInventory.scan(measureSizes: false).map { ($0.bundleID, $0) }, uniquingKeysWith: { a, _ in a })
            // Apps outside the scanned folders (system apps such as Terminal, this app's own build) are
            // resolved through Launch Services so they show a name and icon instead of a bundle id.
            for client in Set(grants.map(\.client)) where apps[client] == nil && !client.hasPrefix("/") {
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: client),
                   let app = AppInventory.load(url) {
                    apps[client] = app
                }
            }
            return (grants, apps)
        }.value
        self.grants = grants
        self.apps = apps
        loading = false
    }
}

/// Simple wrapping layout for tags.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 600
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
