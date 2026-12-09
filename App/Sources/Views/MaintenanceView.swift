import SwiftUI
import CleanerKit

struct MaintenanceView: View {
    @Environment(AppState.self) private var state
    @State private var selection = Set<String>()
    @State private var running: String?
    @State private var outputs: [String: ShellResult] = [:]

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(title: "Maintenance", subtitle: "Honest fixes for common problems. Run them only when you need them.")
            if state.helperStatus != .enabled {
                NoticeBanner(symbol: "person.badge.key", text: "Tasks marked Admin need the helper.", buttonTitle: "Install Helper") {
                    state.installHelper()
                }
            }
            List(MaintenanceTask.all) { task in
                HStack(alignment: .top, spacing: 12) {
                    TriStateToggle(state: selection.contains(task.id)) {
                        if selection.contains(task.id) { selection.remove(task.id) } else { selection.insert(task.id) }
                    }
                    .disabled(task.requiresHelper && state.helperStatus != .enabled)
                    Image(systemName: task.symbol).font(.title2).frame(width: 32).foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(task.name).font(.headline)
                            if task.requiresHelper { Text("Admin").font(.caption2).padding(.horizontal, 5).background(.quaternary, in: Capsule()) }
                            if task.isDue { Text("Recommended").font(.caption2).foregroundStyle(Color.success) }
                            if task.isRarelyNeeded { Text("Rarely needed").font(.caption2).foregroundStyle(Color.warning) }
                        }
                        Text(task.detail).foregroundStyle(.secondary)
                        Text(task.lastRun.map { "Last run \($0.relative)" } ?? "Never run").font(.caption).foregroundStyle(.secondary)
                        if let output = outputs[task.id] {
                            Text(output.succeeded ? "✓ Done" : "✗ Failed (\(output.status))")
                                .foregroundStyle(output.succeeded ? Color.success : Color.danger)
                            if !output.combined.isEmpty {
                                Text(Self.tail(output.combined)).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }
                    }
                    Spacer()
                    if running == task.id { ProgressView().controlSize(.small) }
                }
                .padding(.vertical, 6)
            }
            .listStyle(.inset)
            ActionBar(selectedBytes: 0, selectedCount: selection.count, actionTitle: "Run", destructive: false, disabled: running != nil || selection.isEmpty) {
                Task {
                    for task in MaintenanceTask.all where selection.contains(task.id) {
                        running = task.id
                        outputs[task.id] = await task.run()
                    }
                    running = nil
                    selection = []
                }
            }
        }
        .navigationTitle("Maintenance")
        .onAppear { selection = Set(MaintenanceTask.all.filter(\.isDue).map(\.id)) }
    }

    /// The last ~600 characters of command output, starting at a line boundary.
    static func tail(_ text: String, limit: Int = 600) -> String {
        guard text.count > limit else { return text }
        let cut = text.suffix(limit)
        guard let newline = cut.firstIndex(of: "\n") else { return String(cut) }
        return "…\n" + cut[cut.index(after: newline)...]
    }
}
