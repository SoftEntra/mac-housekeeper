import SwiftUI
import CleanerKit

@MainActor
@Observable
final class DuplicatesModel {
    var phase: ScanPhase = .intro
    var roots: [URL] = ["Downloads", "Documents", "Desktop", "Pictures"].map { PathUtils.home.appendingPathComponent($0) }
    var groups: [DuplicateGroup] = []
    var selection = Set<String>()
    var keepRule: KeepRule = .newest
    var paranoid = false
    var minimumKB = 1024
    private var task: Task<Void, Never>?

    var selectedItems: [FileItem] { groups.flatMap(\.files).filter { selection.contains($0.id) } }

    func scan() {
        phase = .scanning(progress: 0, message: "")
        task = Task {
            groups = await DuplicateFinder(roots: roots, minimumSize: Int64(minimumKB) * 1024).scan { f, m in
                Task { @MainActor in self.phase = .scanning(progress: f, message: m) }
            }
            guard !Task.isCancelled else { return }
            selection = DuplicateFinder.autoSelect(groups, rule: keepRule)
            phase = .results
        }
    }

    func cancel() { task?.cancel(); phase = .intro }

    func toggle(_ file: FileItem, in group: DuplicateGroup) {
        if selection.contains(file.id) { selection.remove(file.id); return }
        // Never allow selecting the last remaining copy.
        let othersUnselected = group.files.filter { $0 != file && !selection.contains($0.id) }
        if !othersUnselected.isEmpty { selection.insert(file.id) }
    }

    func remove(state: AppState) {
        guard DuplicateFinder.validate(selection, groups: groups) else { state.show("Each group must keep one copy.", isError: true); return }
        var items = selectedItems
        if paranoid {
            items = items.filter { item in
                guard let group = groups.first(where: { $0.files.contains(item) }),
                      let keeper = group.files.first(where: { !selection.contains($0.id) }) else { return false }
                return DuplicateFinder.identical(item.url, keeper.url)
            }
        }
        phase = .working("Moving duplicates to the Trash…")
        Task {
            let report = await CleanupExecutor().execute([CleanupRequest(items: items, ruleID: "duplicates")], label: "duplicates")
            state.finished(report, module: .duplicates, summary: "Removed duplicates")
            phase = .done(freed: report.freedBytes, count: report.removedCount, failures: report.failures.count, session: report.session)
        }
    }
}

struct DuplicatesView: View {
    @Environment(AppState.self) private var state
    @State private var model = DuplicatesModel()
    @State private var confirming = false

    var body: some View {
        Group {
            switch model.phase {
            case .intro:
                ModuleIntro(module: .duplicates, headline: "Find duplicate files",
                            detail: "Find byte-identical copies. One copy in every group is always kept.",
                            extra: AnyView(FolderPicker(roots: Binding(get: { model.roots }, set: { model.roots = $0 })))) { model.scan() }
            case let .scanning(p, m): ScanningView(title: "Comparing files…", progress: p, message: m) { model.cancel() }
            case let .working(m): ScanningView(title: m, progress: nil, message: "")
            case let .done(freed, count, failures, session):
                DoneView(freed: freed, count: count, failures: failures, session: session, verb: "Removed") { model.scan() }
            case .results: results
            }
        }
        .phaseTransition(model.phase)
        .navigationTitle("Duplicates")
    }

    private var results: some View {
        @Bindable var model = model
        let wasted = model.groups.reduce(Int64(0)) { $0 + $1.wastedBytes }
        return VStack(spacing: 0) {
            ModuleHeader(title: "\(Plural.count(model.groups.count, "group")) · \(ByteFormat.string(wasted)) wasted",
                         subtitle: "Hard links are skipped. APFS clones may not free space when deleted.") {
                Picker("Auto-select", selection: $model.keepRule) {
                    ForEach(KeepRule.allCases) { Text($0.rawValue).tag($0) }
                }
                .frame(width: 200)
                .onChange(of: model.keepRule) { _, rule in model.selection = DuplicateFinder.autoSelect(model.groups, rule: rule) }
                Button("New Scan") { model.phase = .intro }
                Toggle("Verify byte-by-byte", isOn: $model.paranoid).help("Compare files again before removing them")
            }
            List {
                ForEach(model.groups) { group in
                    Section {
                        ForEach(group.files) { file in
                            HStack {
                                TriStateToggle(state: model.selection.contains(file.id)) { model.toggle(file, in: group) }
                                FileRow(url: file.url, size: file.size,
                                        subtitle: "\((file.url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)"
                                            + (file.modified.map { " · modified \($0.relative)" } ?? ""))
                                if !model.selection.contains(file.id) { Tag(text: "Keep", tint: .success, symbol: "checkmark") }
                            }
                        }
                    } header: {
                        GroupHeader(title: "\(group.files.count) identical copies", symbol: "doc.on.doc",
                                    detail: "\(ByteFormat.string(group.size)) each")
                    }
                }
            }
            .listStyle(.inset)
            .overlay { if model.groups.isEmpty { ContentUnavailableView("No duplicate files found", systemImage: "doc.on.doc") } }
            ActionBar(selectedBytes: model.selectedItems.totalSize, selectedCount: model.selectedItems.count, actionTitle: "Move to Trash") {
                confirming = true
            }
        }
        .confirmRemoval(isPresented: $confirming, count: model.selectedItems.count, bytes: model.selectedItems.totalSize) {
            model.remove(state: state)
        }
    }
}

/// Editable list of folders to scan.
struct FolderPicker: View {
    @Binding var roots: [URL]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Folders to scan").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(roots, id: \.self) { url in
                HStack(spacing: 8) {
                    Image(systemName: "folder.fill").foregroundStyle(.tint)
                    Text((url.path as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle).help(url.path)
                    Spacer()
                    Button { roots.removeAll { $0 == url } } label: { Label("Remove \(url.lastPathComponent)", systemImage: "minus.circle").labelStyle(.iconOnly) }
                        .buttonStyle(.borderless).foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }
            if roots.isEmpty { Text("Add at least one folder.").font(.callout).foregroundStyle(Color.warning) }
            Button {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.allowsMultipleSelection = true
                if panel.runModal() == .OK { roots += panel.urls.filter { !roots.contains($0) } }
            } label: { Label("Add Folder…", systemImage: "plus") }
            .buttonStyle(.borderless)
            .padding(.top, 2)
        }
        .padding(14)
        .frame(width: 380)
        .modifier(Panel())
    }
}
