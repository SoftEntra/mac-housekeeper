import SwiftUI
import CleanerKit

@MainActor
@Observable
final class JunkModel {
    var phase: ScanPhase = .intro
    var results: [RuleScanResult] = []
    var selection = Set<String>()
    var expanded = Set<String>()
    private var task: Task<Void, Never>?

    var selectedBytes: Int64 {
        results.reduce(0) { sum, r in
            sum + (r.rule.action == .command ? (selection.contains(r.rule.id) ? r.totalSize : 0)
                                              : r.items.filter { selection.contains($0.id) }.totalSize)
        }
    }
    var selectedCount: Int {
        results.reduce(0) { $0 + ($1.rule.action == .command ? (selection.contains($1.rule.id) ? 1 : 0)
                                                               : $1.items.filter { selection.contains($0.id) }.count) }
    }
    var permanentSelected: Bool {
        results.contains { r in r.rule.action == .delete && r.items.contains { selection.contains($0.id) } }
    }

    func scan(settings: CleanerSettings) {
        phase = .scanning(progress: 0, message: "Preparing…")
        task = Task {
            let results = await JunkScanner(settings: settings).scan { fraction, name in
                Task { @MainActor in self.phase = .scanning(progress: fraction, message: name) }
            }
            guard !Task.isCancelled else { return }
            self.results = results
            self.selection = JunkScanner.defaultSelection(results)
            self.phase = .results
        }
    }

    func cancel() { task?.cancel(); phase = .intro }

    func clean(state: AppState) {
        let results = self.results, selection = self.selection
        phase = .working("Cleaning…")
        Task {
            let report = await CleanupExecutor().execute(results: results, selected: selection, label: "junk")
            state.finished(report, module: .junk, summary: "System Junk cleanup")
            phase = .done(freed: report.freedBytes, count: report.removedCount, failures: report.failures.count, session: report.session)
        }
    }

    func ruleState(_ r: RuleScanResult) -> Bool? {
        if r.rule.action == .command { return selection.contains(r.rule.id) }
        let count = r.items.filter { selection.contains($0.id) }.count
        return count == 0 ? false : (count == r.items.count ? true : nil)
    }

    func toggle(_ r: RuleScanResult) {
        guard r.blockedReason == nil else { return }
        if r.rule.action == .command {
            if selection.contains(r.rule.id) { selection.remove(r.rule.id) } else { selection.insert(r.rule.id) }
            return
        }
        if ruleState(r) == true { r.items.forEach { selection.remove($0.id) } } else { r.items.forEach { selection.insert($0.id) } }
    }

    func toggle(_ item: FileItem) {
        if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
    }
}

struct JunkView: View {
    @Environment(AppState.self) private var state
    @State private var model = JunkModel()
    @State private var confirming = false

    var body: some View {
        Group {
            switch model.phase {
            case .intro:
                ModuleIntro(module: .junk, headline: "Clean up system junk",
                            detail: "Find caches, logs, leftovers and developer data that are safe to remove.",
                            bullets: ["Only regenerable data is pre-selected", "Everything goes to the Trash first",
                                      "Xcode, Homebrew, npm, Docker and more"]) {
                    model.scan(settings: state.settings)
                }
            case let .scanning(progress, message):
                ScanningView(title: "Scanning for junk…", progress: progress, message: message) { model.cancel() }
            case let .working(message):
                ScanningView(title: message, progress: nil, message: "")
            case let .done(freed, count, failures, session):
                DoneView(freed: freed, count: count, failures: failures, session: session) { model.scan(settings: state.settings) }
            case .results:
                results
            }
        }
        .phaseTransition(model.phase)
        .navigationTitle("System Junk")
    }

    private var results: some View {
        VStack(spacing: 0) {
            ModuleHeader(title: "\(ByteFormat.string(model.results.reduce(0) { $0 + $1.totalSize })) of junk found",
                         subtitle: "Review the categories. Items marked Review or Expert are not selected by default.") {
                Button("Rescan") { model.scan(settings: state.settings) }
            }
            if !state.hasFullDiskAccess {
                NoticeBanner(symbol: "lock", text: "Some locations were skipped without Full Disk Access.",
                             buttonTitle: "Grant Access") { Permissions.open(.fullDiskAccess) }
            }
            if state.helperStatus != .enabled, model.results.contains(where: \.rule.requiresRoot) {
                NoticeBanner(symbol: "person.badge.key", text: "System items need the admin helper.",
                             buttonTitle: "Install Helper") { state.installHelper() }
            }
            List {
                ForEach(RuleCategory.allCases, id: \.self) { category in
                    let group = model.results.filter { $0.rule.category == category }
                    if !group.isEmpty {
                        Section {
                            ForEach(group) { result in ruleRow(result) }
                        } header: {
                            GroupHeader(title: category.title, symbol: category.symbol,
                                        detail: ByteFormat.string(group.reduce(0) { $0 + $1.totalSize }))
                        }
                    }
                }
            }
            .listStyle(.inset)
            .overlay { if model.results.isEmpty { ContentUnavailableView("No junk found in scanned locations", systemImage: "trash") } }
            ActionBar(selectedBytes: model.selectedBytes, selectedCount: model.selectedCount,
                      actionTitle: model.permanentSelected ? "Clean" : "Move to Trash") {
                confirming = true
            }
        }
        .confirmRemoval(isPresented: $confirming, count: model.selectedCount, bytes: model.selectedBytes,
                        permanently: model.permanentSelected || state.settings.permanentlyDelete) {
            model.clean(state: state)
        }
    }

    @ViewBuilder
    private func ruleRow(_ result: RuleScanResult) -> some View {
        let isExpanded = Binding(get: { model.expanded.contains(result.id) },
                                 set: { if $0 { model.expanded.insert(result.id) } else { model.expanded.remove(result.id) } })
        DisclosureGroup(isExpanded: isExpanded) {
            if result.rule.action == .command {
                Text("Runs: \(result.rule.command?.executable ?? "") \(result.rule.command?.arguments.joined(separator: " ") ?? "")")
                    .font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
            } else {
                ForEach(result.items.prefix(500)) { item in
                    HStack {
                        TriStateToggle(state: model.selection.contains(item.id)) { model.toggle(item) }
                            .disabled(result.blockedReason != nil)
                        FileRow(url: item.url, size: item.size)
                    }
                }
                if result.items.count > 500 {
                    Text("+ \(Plural.count(result.items.count - 500, "more item"))").font(.caption).foregroundStyle(.secondary)
                }
            }
        } label: {
            HStack(spacing: 10) {
                TriStateToggle(state: model.ruleState(result)) { model.toggle(result) }
                    .disabled(result.blockedReason != nil)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(result.rule.name).fontWeight(.medium)
                        SafetyBadge(level: result.rule.safety)
                        if result.rule.requiresRoot {
                            Tag(text: "Admin", symbol: "lock.fill").help("Needs the admin helper")
                        }
                    }
                    Text(result.blockedReason ?? result.rule.description)
                        .font(.caption).foregroundStyle(result.blockedReason == nil ? Color.secondary : Color.warning).lineLimit(2)
                }
                Spacer()
                if result.blockedReason != nil, let bundle = result.rule.requiresAppClosed.first {
                    Button("Quit App") {
                        Task {
                            await RunningApps.quit(bundle)
                            model.scan(settings: state.settings)
                        }
                    }
                }
                Text(result.rule.action == .command && result.totalSize == 0 ? "—" : ByteFormat.string(result.totalSize))
                    .monospacedDigit().foregroundStyle(.secondary)
            }
            .help(result.rule.description)
        }
    }
}
