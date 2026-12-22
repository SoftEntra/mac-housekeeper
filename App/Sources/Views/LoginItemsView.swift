import SwiftUI
import CleanerKit

struct LoginItemsView: View {
    @Environment(AppState.self) private var state
    @State private var items: [LaunchItem] = []
    @State private var loading = true
    @State private var selection: LaunchItem.ID?
    @State private var removing: LaunchItem?
    @State private var showOnlyIssues = false

    private var visible: [LaunchItem] {
        showOnlyIssues ? items.filter { $0.isOrphan || $0.signature.map { !$0.isTrusted } ?? false } : items
    }

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(title: "Login & Background Items",
                         subtitle: "\(Plural.count(items.filter { !$0.isDisabled && $0.kind != .helper }.count, "item")) start automatically. Disabling is reversible.") {
                Toggle("Only issues", isOn: $showOnlyIssues)
                Button("Login Items Settings") { Permissions.open(.loginItems) }
                Button { Task { await load() } } label: { Label("Refresh", systemImage: "arrow.clockwise").labelStyle(.iconOnly) }.help("Refresh")
            }
            if state.helperStatus != .enabled {
                NoticeBanner(symbol: "person.badge.key", text: "Managing system-wide daemons needs the admin helper.",
                             buttonTitle: "Install Helper") { state.installHelper() }
            }
            if loading {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if visible.isEmpty {
                ContentUnavailableView(showOnlyIssues ? "No issues found" : "No login items", systemImage: "power")
            } else {
                Table(visible, selection: $selection) {
                    TableColumn("Name") { item in
                        HStack {
                            if let app = item.ownerApp {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 26, height: 26)
                            } else {
                                Image(systemName: "gearshape").frame(width: 18)
                            }
                            VStack(alignment: .leading) {
                                Text(item.displayName).fontWeight(.medium).lineLimit(1).help(item.displayName)
                                Text(item.label).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                    TableColumn("Kind") { Text($0.kind.rawValue).foregroundStyle(.secondary) }.width(150)
                    TableColumn("Signed") { item in
                        Text(item.signature?.rawValue ?? "—")
                            .foregroundStyle(item.signature?.isTrusted == false ? Color.warning : .secondary)
                    }.width(100)
                    TableColumn("Status") { item in
                        if item.isOrphan {
                            Tag(text: "Broken", tint: .danger)
                        } else if item.isDisabled {
                            Tag(text: "Disabled")
                        } else if item.isLoaded {
                            Tag(text: "Running", tint: .success)
                        } else {
                            Tag(text: "Enabled", tint: .accentColor)
                        }
                    }.width(90)
                    TableColumn("") { item in
                        HStack {
                            if item.kind != .helper {
                                Toggle("Enabled", isOn: Binding(get: { !item.isDisabled }, set: { enabled in
                                    Task {
                                        let r = await LaunchItemsScanner.setEnabled(item, enabled: enabled)
                                        if !r.succeeded { state.show("Could not change \(item.displayName): \(r.combined)", isError: true) }
                                        await load()
                                    }
                                }))
                                .toggleStyle(.switch).labelsHidden().controlSize(.small)
                                .disabled(item.requiresRoot && state.helperStatus != .enabled && item.kind == .daemon)
                            }
                            Button { removing = item } label: { Label("Remove \(item.displayName)", systemImage: "trash").labelStyle(.iconOnly) }
                                .buttonStyle(.borderless).help("Remove")
                        }
                    }.width(90)
                }
                .contextMenu(forSelectionType: LaunchItem.ID.self) { ids in
                    if let item = items.first(where: { ids.contains($0.id) }) {
                        if let plist = item.plistURL { FileActions(url: plist) }
                        if let program = item.programPath { Button("Reveal Program") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: program)]) } }
                    }
                }
            }
        }
        .navigationTitle("Login Items")
        .task { await load() }
        .confirmationDialog("Remove \(removing?.displayName ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("Remove", role: .destructive) {
                guard let item = removing else { return }
                Task {
                    let report = await LaunchItemsScanner.remove(item)
                    state.finished(report, module: .loginItems, summary: "Removed \(item.displayName)")
                    state.show(report.failures.isEmpty ? "Removed \(item.displayName)" : report.failures.first?.reason ?? "Something went wrong.",
                               isError: !report.failures.isEmpty)
                    await load()
                }
            }
        } message: {
            Text("The item is unloaded and its file is moved to the Trash. The app that installed it may add it again.")
        }
    }

    private func load() async {
        loading = items.isEmpty
        items = await LaunchItemsScanner.scan()
        loading = false
    }
}
