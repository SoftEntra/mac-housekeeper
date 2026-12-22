import SwiftUI
import CleanerKit

@MainActor
@Observable
final class LargeFilesModel {
    enum Grouping: String, CaseIterable, Identifiable { case kind = "Kind", size = "Size", date = "Last Opened"; var id: String { rawValue } }

    var phase: ScanPhase = .intro
    var files: [LargeFilesScanner.LargeFile] = []
    var selection = Set<String>()
    var minimumMB = 100
    var olderThanDays = 0
    var kindFilter: LargeFilesScanner.Kind?
    var grouping: Grouping = .kind
    var roots: [URL] = [PathUtils.home]

    var visible: [LargeFilesScanner.LargeFile] {
        files.filter { kindFilter == nil || $0.kind == kindFilter }
    }

    var groups: [(String, [LargeFilesScanner.LargeFile])] {
        let visible = self.visible
        switch grouping {
        case .kind:
            return LargeFilesScanner.Kind.allCases.compactMap { kind in
                let g = visible.filter { $0.kind == kind }
                return g.isEmpty ? nil : (kind.rawValue, g)
            }
        case .size:
            let buckets: [(String, ClosedRange<Int64>)] = [("Over 5 GB", 5_000_000_000...Int64.max), ("1 – 5 GB", 1_000_000_000...4_999_999_999),
                                                           ("500 MB – 1 GB", 500_000_000...999_999_999), ("Under 500 MB", 0...499_999_999)]
            return buckets.compactMap { name, range in
                let g = visible.filter { range.contains($0.item.size) }
                return g.isEmpty ? nil : (name, g)
            }
        case .date:
            let now = Date()
            let buckets: [(String, (Date?) -> Bool)] = [
                ("Over a year ago", { ($0 ?? .distantPast) < now.addingTimeInterval(-365 * 86_400) }),
                ("6 – 12 months ago", { guard let d = $0 else { return false }; return d >= now.addingTimeInterval(-365 * 86_400) && d < now.addingTimeInterval(-182 * 86_400) }),
                ("1 – 6 months ago", { guard let d = $0 else { return false }; return d >= now.addingTimeInterval(-182 * 86_400) && d < now.addingTimeInterval(-30 * 86_400) }),
                ("Last month", { guard let d = $0 else { return false }; return d >= now.addingTimeInterval(-30 * 86_400) }),
            ]
            return buckets.compactMap { name, test in
                let g = visible.filter { test($0.lastOpened) }
                return g.isEmpty ? nil : (name, g)
            }
        }
    }

    func scan() {
        phase = .scanning(progress: 0, message: "Searching…")
        let scanner = LargeFilesScanner(roots: roots, minimumSize: Int64(minimumMB) * 1_000_000,
                                        olderThanDays: olderThanDays > 0 ? olderThanDays : nil)
        Task {
            files = await scanner.scan { f, m in Task { @MainActor in self.phase = .scanning(progress: f, message: m) } }
            selection = []
            phase = .results
        }
    }

    func remove(state: AppState) {
        let items = files.filter { selection.contains($0.id) }.map(\.item)
        phase = .working("Moving to Trash…")
        Task {
            let report = await CleanupExecutor().execute([CleanupRequest(items: items, ruleID: "large-files")], label: "large-files")
            state.finished(report, module: .largeFiles, summary: "Removed large files")
            phase = .done(freed: report.freedBytes, count: report.removedCount, failures: report.failures.count, session: report.session)
        }
    }
}

struct LargeFilesView: View {
    @Environment(AppState.self) private var state
    @State private var model = LargeFilesModel()
    @State private var confirming = false

    var body: some View {
        @Bindable var model = model
        Group {
            switch model.phase {
            case .intro:
                ModuleIntro(module: .largeFiles, headline: "Find large and forgotten files",
                            detail: "List the biggest files in your folders and when you last opened them.",
                            extra: AnyView(filters), action: { model.scan() })
            case let .scanning(p, m): ScanningView(title: "Searching for large files…", progress: p, message: m)
            case let .working(m): ScanningView(title: m, progress: nil, message: "")
            case let .done(freed, count, failures, session):
                DoneView(freed: freed, count: count, failures: failures, session: session, verb: "Removed") { model.scan() }
            case .results: results
            }
        }
        .phaseTransition(model.phase)
        .navigationTitle("Large & Old Files")
        .onAppear {
            model.minimumMB = state.settings.largeFileMinimumMB
        }
    }

    private var filters: some View {
        @Bindable var model = model
        return Form {
            Picker("Larger than", selection: $model.minimumMB) {
                Text("50 MB").tag(50); Text("100 MB").tag(100); Text("500 MB").tag(500); Text("1 GB").tag(1000); Text("5 GB").tag(5000)
            }
            Picker("Not opened for", selection: $model.olderThanDays) {
                Text("Any time").tag(0); Text("1 month").tag(30); Text("6 months").tag(182); Text("1 year").tag(365)
            }
            LabeledContent("Folders") {
                HStack {
                    Text(model.roots.map { ($0.path as NSString).abbreviatingWithTildeInPath }.joined(separator: ", ")).lineLimit(1)
                    Button("Change…") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.allowsMultipleSelection = true
                        if panel.runModal() == .OK, !panel.urls.isEmpty { model.roots = panel.urls }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 170)
    }

    private var results: some View {
        @Bindable var model = model
        let selected = model.files.filter { model.selection.contains($0.id) }
        return VStack(spacing: 0) {
            ModuleHeader(title: "\(model.files.count) large files · \(ByteFormat.string(model.files.reduce(0) { $0 + $1.item.size }))",
                         subtitle: "Bigger than \(model.minimumMB) MB\(model.olderThanDays > 0 ? ", not opened for \(model.olderThanDays) days" : "")") {
                Picker("Kind", selection: $model.kindFilter) {
                    Text("All Kinds").tag(LargeFilesScanner.Kind?.none)
                    ForEach(LargeFilesScanner.Kind.allCases) { Label($0.rawValue, systemImage: $0.symbol).tag(LargeFilesScanner.Kind?.some($0)) }
                }.frame(width: 150)
                Picker("Group by", selection: $model.grouping) {
                    ForEach(LargeFilesModel.Grouping.allCases) { Text($0.rawValue).tag($0) }
                }.frame(width: 170)
                Button("New Search") { model.phase = .intro }
            }
            let groups = model.groups
            List {
                ForEach(groups, id: \.0) { name, files in
                    Section {
                        ForEach(files) { file in
                            HStack {
                                TriStateToggle(state: model.selection.contains(file.id)) {
                                    if model.selection.contains(file.id) { model.selection.remove(file.id) } else { model.selection.insert(file.id) }
                                }
                                FileRow(url: file.item.url, size: file.item.size,
                                        subtitle: "\((file.item.url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath) · "
                                            + (file.lastOpened.map { "opened \($0.relative)\(file.lastOpenedIsApproximate ? " (approx.)" : "")" } ?? "never opened"),
                                        thumbnail: true)
                            }
                        }
                    } header: {
                        GroupHeader(title: name, detail: ByteFormat.string(files.reduce(0) { $0 + $1.item.size }))
                    }
                }
            }
            .listStyle(.inset)
            .overlay { if groups.isEmpty { ContentUnavailableView("No files match your filters", systemImage: "doc.text.magnifyingglass") } }
            ActionBar(selectedBytes: selected.reduce(0) { $0 + $1.item.size }, selectedCount: selected.count, actionTitle: "Move to Trash") {
                confirming = true
            }
        }
        .confirmRemoval(isPresented: $confirming, count: selected.count, bytes: selected.reduce(0) { $0 + $1.item.size }) {
            model.remove(state: state)
        }
    }
}
