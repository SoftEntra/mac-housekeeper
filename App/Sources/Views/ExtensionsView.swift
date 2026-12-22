import SwiftUI
import CleanerKit

struct ExtensionsView: View {
    @Environment(AppState.self) private var state
    @State private var items: [SystemExtensionItem] = []
    @State private var category: SystemExtensionItem.Category = .appExtensions
    @State private var loading = true
    @State private var removing: SystemExtensionItem?

    var body: some View {
        HSplitView {
            List(SystemExtensionItem.Category.allCases, selection: Binding(get: { category }, set: { if let c = $0 { category = c } })) { c in
                HStack {
                    Label(c.rawValue, systemImage: c.symbol)
                    Spacer()
                    Text("\(items.filter { $0.category == c }.count)").monospacedDigit().foregroundStyle(.secondary)
                }
                .tag(c)
            }
            .listStyle(.inset)
            .frame(minWidth: 220, maxWidth: 260)

            VStack(spacing: 0) {
                ModuleHeader(title: category.rawValue, subtitle: subtitle) {
                    if category == .appExtensions || category == .systemExtensions { Button("Open Settings") { Permissions.open(.extensions) } }
                    Button { Task { await load() } } label: { Label("Refresh", systemImage: "arrow.clockwise").labelStyle(.iconOnly) }.help("Refresh")
                }
                if loading {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    let list = items.filter { $0.category == category }
                    if list.isEmpty {
                        ContentUnavailableView("Nothing installed", systemImage: category.symbol)
                    } else {
                        List(list) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text(item.name).fontWeight(.medium).lineLimit(1).help(item.name)
                                        if item.isOrphan { Tag(text: "Orphaned", tint: .warning) }
                                    }
                                    Text([item.owner, item.identifier].compactMap { $0 }.joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                if item.size > 0 { Text(ByteFormat.string(item.size)).foregroundStyle(.secondary).monospacedDigit() }
                                if item.canToggle, let enabled = item.isEnabled {
                                    Toggle("Enabled", isOn: Binding(get: { enabled }, set: { value in
                                        Task {
                                            let r = await ExtensionsScanner.setEnabled(item, enabled: value)
                                            if !r.succeeded { state.show(r.combined, isError: true) }
                                            await load()
                                        }
                                    }))
                                    .toggleStyle(.switch).labelsHidden().controlSize(.small)
                                }
                                if item.canRemove {
                                    Button { removing = item } label: { Label("Remove \(item.name)", systemImage: "trash").labelStyle(.iconOnly) }.buttonStyle(.borderless).help("Remove")
                                }
                            }
                            .contextMenu { if let path = item.path { FileActions(url: URL(fileURLWithPath: path)) } }
                        }
                        .listStyle(.inset)
                    }
                }
            }
        }
        .navigationTitle("Extensions")
        .task { await load() }
        .confirmationDialog("Remove \(removing?.name ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("Move to Trash", role: .destructive) {
                guard let item = removing else { return }
                Task {
                    let report = await ExtensionsScanner.remove(item)
                    state.finished(report, module: .extensions, summary: "Removed \(item.name)")
                    state.show(report.failures.isEmpty ? "Removed \(item.name)" : report.failures.first?.reason ?? "Something went wrong.",
                               isError: !report.failures.isEmpty)
                    await load()
                }
            }
        }
    }

    private var subtitle: String {
        switch category {
        case .appExtensions: "Finder, Share, Widget, Quick Look and Safari extensions provided by apps."
        case .systemExtensions: "Listed for reference. Remove them through the app that installed them."
        case .audioPlugins: "Audio Units and VST plug-ins. Remove only if you no longer use them."
        default: "Add-ons installed for you or for all users."
        }
    }

    private func load() async {
        loading = items.isEmpty
        items = await ExtensionsScanner.scan()
        loading = false
    }
}
